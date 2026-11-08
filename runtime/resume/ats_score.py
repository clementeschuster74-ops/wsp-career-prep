"""ATS-style read-back score (in-repo source, not an upstream snapshot).

The exported PDF is parsed with this app's own importer and compared, field by field, with the
resume it came from. Deterministic and offline; it estimates what a resume parser reads and never
claims to be any vendor's ATS. Ideas follow OpenResume (show what was read) and Resume-Matcher
(transparent weighted parts); no code is taken from either.
"""
from __future__ import annotations

from datetime import date
import re
import unicodedata

from document_io import INVISIBLE_MARKS, _parse_pdf, _presentation, audit_with_page_fit, pdf_glyphs, printable
from resume_import import _DATE, heading_kind
from keyword_gaps import _phrases
from resume_core import MONTH_PATTERN, _job_phrase_present, analyze_resume, parse_job, display_entry_date, not_scored_reason, resolve_design, text_fragments, unread_parts, visible_node_ids

CONTACT_FIELDS = (("name", "Name", 3), ("email", "Email", 3), ("phone", "Phone", 2), ("address", "Location", 1), ("website", "Link", 1))
# Points per part. The read-back of the Builder's own PDF is nearly always clean, so it is under half the score: what
# separates resumes in an ATS is whether they hold the role's hard skills (keywords, its largest part), then content.
POINTS = {"contact": 10, "sections": 10, "entries": 15, "text": 10, "keywords": 30, "content": 25}
# Hard skills an ATS search for the role uses when no job is saved: each a list of spellings that count as one skill.
# Full points once half of them appear, or three quarters of a saved job's keywords.
FIELD_SKILLS = {
    "finance": (("financial modeling", "financial model", "financial modelling"), ("valuation",), ("DCF", "discounted cash flow"),
                ("LBO", "leveraged buyout"), ("M&A", "mergers and acquisitions", "sell-side", "buy-side"),
                ("comparable companies", "trading comps", "comps", "trading comparables"), ("precedent transactions", "precedent transaction"),
                ("accretion/dilution", "accretion", "merger model"), ("three-statement", "3-statement", "financial statements"),
                ("accounting",), ("due diligence",), ("pitch book", "pitch books", "pitchbook", "pitch materials"),
                ("Excel",), ("PowerPoint",), ("Capital IQ", "CapIQ"), ("FactSet",), ("Bloomberg",),
                ("capital markets", "IPO", "debt financing", "equity offering"), ("credit analysis", "credit risk", "leveraged finance"), ("equity research",),
                ("private equity",), ("investment banking",), ("restructuring",), ("financial analysis", "industry research", "market research")),
    "software": (("Python",), ("Java",), ("JavaScript", "TypeScript"), ("C++", "C#"), ("SQL",), ("Git",),
                 ("AWS", "GCP", "Azure", "cloud"), ("React", "Node.js"), ("API", "APIs", "RESTful"), ("data structures",), ("algorithms",),
                 ("unit tests", "testing", "CI/CD"), ("Linux",), ("Docker", "Kubernetes"), ("distributed systems",), ("machine learning",)),
    "marketing": (("SEO",), ("SEM", "paid search", "paid media"), ("Google Analytics",), ("content marketing", "content strategy"),
                  ("social media",), ("email marketing",), ("campaign", "campaigns"), ("brand", "branding"), ("market research",),
                  ("A/B testing", "A/B test"), ("CRM", "HubSpot", "Salesforce"), ("copywriting",), ("conversion",), ("Excel",)),
    "design": (("Figma",), ("Adobe Creative Suite", "Photoshop", "Illustrator", "InDesign"), ("user research",), ("wireframes", "wireframing"),
               ("prototyping", "prototypes"), ("UX", "UI"), ("typography",), ("design systems", "design system"), ("usability testing",),
               ("interaction design",), ("visual design",)),
}
# Parse points scale with what there is to read: a full resume has these headings, fields and words.
FULL_HEADINGS, FULL_ENTRY_FIELDS, FULL_WORDS = 3, 6, 100
READBACK_CHARS = 6000  # of the parsed text the quality review sees
SEASONS = {"spring": 3, "summer": 6, "fall": 9, "autumn": 9, "winter": 12}
# Orders the two ends of a range; whether a date is readable at all is the importer's _DATE, the one rule for both.
SINGLE_DATE = re.compile(
    rf"(?:expected\s+)?(?:(?P<month>{MONTH_PATTERN})\.?(?:\s+\d{{1,2}}(?:st|nd|rd|th)?,?)?(?:\s+|/)(?P<year>\d{{4}})|(?:\d{{1,2}}\.)?(?P<mm>\d{{1,2}})(?:/\d{{1,2}})?[/.](?P<mmyear>\d{{4}})|(?P<isoyear>\d{{4}})-(?P<iso>\d{{2}})"
    rf"|(?P<season>spring|summer|fall|autumn|winter)\s+(?P<seasonyear>\d{{4}})|(?P<only>\d{{4}}))", re.I)
BAD_GLYPHS = re.compile(r"\(cid:\d+\)|�|[\ue000-\uf8ff]")
# A part the importer couldn't read from the uploaded file is shown as such, never charged as missing: its rows keep
# what the resume holds now and are not checked (ok None).
UNREAD = "Couldn't read from your file"
DATE_HINT = "write Month YYYY, or a range such as Jun 2026 – Aug 2026 or Sep 2024 – Present"
EXPLANATION = ("We export your resume to PDF, read that file back with this app's resume parser and compare what was "
               "read with what you wrote: contact details (10 points), section headings (10), roles, schools and dates (15) "
               "and readable text (10). Keywords (30) are the hard skills an ATS searches for: your saved job's, or the core "
               "skills for your field. Content checks (25) are 25% of the objective checks. Employers use many different "
               "applicant tracking systems; this is a deterministic estimate, not a vendor's score.")


def _norm(value: str) -> str:
    value = unicodedata.normalize("NFKC", value or "").casefold().replace("’", "'")
    return " ".join(re.sub(r"[‐-―−]", "-", value).split()).strip(" .,;:|")


def _link(value: str) -> str:
    return re.sub(r"^(?:https?://)?(?:www\.)?", "", _norm(value)).rstrip("/")


def _plural(count: int, noun: str) -> str:
    return f"{count} {noun}{'' if count == 1 else 's'}"


def _date_point(text: str) -> tuple[int, int | None] | None:
    match = SINGLE_DATE.fullmatch(text.strip())
    if not match:
        return None
    if match["year"]:
        return int(match["year"]), ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"].index(match["month"][:3].lower()) + 1
    if match["mm"] or match["iso"]:
        year, month = (match["mmyear"], match["mm"]) if match["mm"] else (match["isoyear"], match["iso"])
        return (int(year), int(month)) if 1 <= int(month) <= 12 else None
    if match["season"]:
        return int(match["seasonyear"]), SEASONS[match["season"].lower()]
    return int(match["only"]), None


def date_problem(text: str, today: date) -> str | None:
    """'not-a-date' unless this app's importer reads the whole text as a date; 'reversed' for a range that ends before it starts."""
    text = _norm(text)
    # The importer reads a range whose start has no year ('Jun–Aug 2026') from the user's file, but many parsers split it apart.
    if not _DATE.fullmatch(text) or re.match(rf"(?:{MONTH_PATTERN}\.?|spring|summer|fall|autumn|winter)\s*(?:-|to\b)", text, re.I):
        return "not-a-date"
    for cut in re.finditer(r"\s*(?:-|\bto\b|\buntil\b|\bthrough\b)\s*", text):  # '2022-09 - present' has dashes inside its dates too
        start, rest = _date_point(text[:cut.start()]), text[cut.end():]
        end = (today.year, today.month) if re.fullmatch(r"present|current|now|today|ongoing", rest) else _date_point(rest)
        if start and end:
            return "reversed" if (start[0], start[1] or 1) > (end[0], end[1] or 12) else None
    return None


def _heading_key(text: str) -> str:
    return " ".join(text.split()).lower().strip(":! ")


def _component(component_id: str, label: str, earned: float, maximum: int, summary: str) -> dict:
    return {"id": component_id, "label": label, "earned": max(0, min(maximum, round(earned))), "max": maximum, "summary": summary}


def _row(group, label, expected, read, ok, cause=None, node_id=None, field=None) -> dict:
    return {"group": group, "label": label, "expected": expected, "read": read, "ok": ok,
            "cause": None if ok else cause, "nodeId": node_id, "field": field}


def _contact(resume: dict, parsed: dict | None, rows: list) -> dict:
    visible = visible_node_ids(resume)
    personal = next((entry for section in resume["sections"] if section["type"] == "personal" and section["id"] in visible
                     for entry in section.get("entries", []) if entry["id"] in visible), None)
    if "contact" in unread_parts(resume):
        rows.extend(_row("contact", label, (personal or {}).get(field, "").strip() or None, None, None, UNREAD, personal and personal["id"], personal and field)
                    for field, label, _ in CONTACT_FIELDS)
        return _component("contact", "Contact", 0, POINTS["contact"], UNREAD)
    read = next((entry for section in (parsed or {}).get("sections", []) if section["type"] == "personal"
                 for entry in section.get("entries", [])), {})
    earned, missing, unread = 0, [], []
    for field, label, weight in CONTACT_FIELDS:
        expected = (personal or {}).get(field, "").strip()
        got = read.get(field, "").strip()
        if not expected:  # A detail that isn't on the resume can't be read by any parser.
            missing.append(label.lower())
            rows.append(_row("contact", label, None, None, False, f"Your resume has no {label.lower()}, so there is nothing for a parser to read",
                             personal and personal["id"], personal and field))
            continue
        if field == "phone":
            ok = bool(got) and re.sub(r"\D", "", got) == re.sub(r"\D", "", expected)
        elif field == "website":
            ok = _link(expected) in {_link(part) for part in got.split("|")}
        else:
            ok = _norm(got) == _norm(expected)
        earned += weight * ok
        if not ok:
            unread.append(label.lower())
        cause = f"Your {label.lower()} reads back from this PDF as “{got}”" if got else f"We couldn't read your {label.lower()} from this PDF"
        rows.append(_row("contact", label, expected, got or None, ok, cause, personal["id"], field))
    summary = "; ".join(filter(None, (f"{', '.join(missing).capitalize()} missing" if missing else "",
                                      f"{', '.join(unread).capitalize()} not read from your PDF" if unread else ""))) or "All contact details read"
    return _component("contact", "Contact", earned, POINTS["contact"], summary)


def _has_text(node: dict) -> bool:
    return any(isinstance(value, str) and value.strip() for key, value in node.items() if key not in {"id", "type", "title", "label"}) or any(
        _has_text(child) for key in ("entries", "details", "bullets") for child in node.get(key, []) if not child.get("hidden"))


def _sections(resume: dict, text: str, rows: list) -> dict:
    lines = {_heading_key(line) for line in text.splitlines()}
    # References are a content finding (references-line), not charged again as an unknown heading.
    unread = [section for section in resume["sections"] if section["id"] in unread_parts(resume)]
    rows.extend(_row("section", f"{section.get('title') or 'Untitled'} heading", section.get("title") or None, None, None, UNREAD, section["id"], "title") for section in unread)
    sections = [section for section in resume["sections"] if section["type"] != "personal" and not section.get("hidden") and section not in unread
                and _has_text(section) and not re.fullmatch(r"references?", section.get("title", "").strip(), re.I)]
    ok_count = 0
    for section in sections:
        title = section.get("title", "").strip()
        key = _heading_key(title)
        read, standard = bool(key) and key in lines, heading_kind(title, typos=False) is not None  # a misspelled heading is not standard
        ok = read and standard
        ok_count += ok
        cause = ("This section has no heading, so a parser can't tell what it holds" if not key
                 else "This heading wasn't read as its own line in the PDF" if not read
                 else f"Parsers may not recognize “{title}” as a standard section; headings such as Experience, Education or Skills read reliably")
        rows.append(_row("section", f"{title or 'Untitled'} heading", title or None, title if read else None, ok, cause, section["id"], "title"))
    if not sections:
        summary = "No sections with content to read"
    elif ok_count < len(sections):
        summary = f"{len(sections) - ok_count} of {_plural(len(sections), 'heading')} not recognized"
    else:
        summary = f"{_plural(ok_count, 'heading')} recognized" + ("; a full resume has Education, Experience and Skills" if ok_count < FULL_HEADINGS else "")
    return _component("sections", "Section headings", POINTS["sections"] * ok_count / max(len(sections), FULL_HEADINGS - len(unread), 1), POINTS["sections"], summary)


def _words(*values: str) -> set[str]:
    return set(re.findall(r"\w+", _norm(" ".join(values)))) - {"of", "and", "the", "at", "in", "for"}


def _pair_entries(expected: list[dict], read: list[dict]) -> dict[int, dict]:
    """Pair each written entry with the read-back entry most similar in organization and title words (at least
    half of either must be read), best pairs first, each read entry used once, regardless of order or of the
    section a parser put it in."""
    pairs = []
    for i, entry in enumerate(expected):
        org, title = _words(entry.get("organization", "")), _words(entry.get("role", "") or entry.get("degree", ""))
        for j, got in enumerate(read):
            text = _words(got.get("organization", ""), got.get("role", ""), got.get("degree", ""))
            if max(len(org & text) / len(org) if org else 0, len(title & text) / len(title) if title else 0) >= 0.5:
                pairs.append((len((org | title) & text) / len(org | title | text), -j, -i, i, j))
    matched: dict[int, dict] = {}
    used: set[int] = set()
    for *_, i, j in sorted(pairs, reverse=True):
        if i not in matched and j not in used:
            matched[i] = read[j]
            used.add(j)
    return matched


def _entries(resume: dict, parsed: dict | None, today: date, rows: list) -> dict:
    fmt = resolve_design(_presentation(resume))["format"]
    visible = visible_node_ids(resume)
    read_entries = [entry for section in (parsed or {}).get("sections", []) for entry in section.get("entries", [])
                    if entry.get("type") in {"education", "experience"}]
    unread = unread_parts(resume)
    written = [entry for section in resume["sections"] if section["id"] not in unread for entry in section.get("entries", [])
               if entry.get("type") in {"education", "experience"} and entry["id"] in visible]
    matched = _pair_entries(written, read_entries)
    checked = passed = dates_missed = dates_absent = others_missed = 0
    for index, entry in enumerate(written):
        kind = entry["type"]
        org = entry.get("organization", "").strip()
        got = matched.get(index, {})
        name = org or ("Untitled school" if kind == "education" else "Untitled role")
        second = "degree" if kind == "education" else "role"
        written_date = display_entry_date(entry, fmt) if entry.get("date", "").strip() else ""
        # A date parsers can't read splits apart, and its pieces land in other fields: blame the date.
        # Every Design date style prints a readable date, so an unreadable one is what the user wrote.
        date_cause = (f"“{written_date}” is not a date parsers can read; {DATE_HINT}"
                      if written_date and date_problem(written_date, today) == "not-a-date" else None)
        for field, label in (("organization", "school" if kind == "education" else "organization"), (second, second), ("date", "dates")):
            expected = entry.get(field, "").strip()
            if not expected and field == "date" and (org or entry.get(second, "").strip()):
                # Like a missing contact detail: a role or school without dates can't be placed on a timeline.
                checked += 1
                dates_absent += 1
                rows.append(_row("entry", f"{name} — {label}", None, None, False, f"This {'school' if kind == 'education' else 'role'} has no dates, so a parser can't place it on a timeline; {DATE_HINT}", entry["id"], "date"))
            if not expected:
                continue
            value = (got.get(field) or (got.get("role") or got.get("degree") if field == second else "") or "").strip()
            shown = written_date if field == "date" else expected
            ok = bool(value) and _norm(value) == _norm(shown)
            noun = "date" if field == "date" else label
            cause = f"We couldn't read this {noun} from the PDF" if not value else f"This {noun} reads back from the PDF as “{value}”"
            blame_date = not ok and field != "date" and date_cause and value and _norm(value) in _norm(written_date)
            if blame_date:
                cause = f"Part of your date was read as the {noun} (“{value}”): " + date_cause[0].lower() + date_cause[1:]
            elif field == "date" and date_cause:
                ok, cause = False, date_cause
            elif ok and field == "date" and date_problem(value, today) == "reversed":
                ok, cause = False, "This date range ends before it starts, so parsers can't order it"
            if not blame_date:  # the date row already charges this once
                checked += 1
                passed += ok
                dates_missed += not ok and field == "date"
                others_missed += not ok and field != "date"
            rows.append(_row("entry", f"{name} — {label}", expected, value or None, ok, cause, entry["id"], "date" if blame_date else field))
    if not checked:
        summary = "No roles or schools to read"
    elif passed == checked:
        summary = "All roles, schools and dates read" + ("; a full resume has a school and a role" if checked < FULL_ENTRY_FIELDS else "")
    else:
        summary = ", ".join(filter(None, (f"{others_missed} name{'s' if others_missed != 1 else ''} or title{'s' if others_missed != 1 else ''} not read" if others_missed else "",
                                          f"{_plural(dates_missed, 'date')} not readable" if dates_missed else "",
                                          f"{_plural(dates_absent, 'date')} missing" if dates_absent else "")))
    return _component("entries", "Roles, schools and dates", POINTS["entries"] * passed / max(checked, FULL_ENTRY_FIELDS), POINTS["entries"], summary)


def _text(resume: dict, text: str, rows: list) -> dict:
    fmt = resolve_design(_presentation(resume))["format"]
    glyphs = pdf_glyphs(fmt["font"])
    personal_titles = {section["id"] for section in resume["sections"] if section["type"] == "personal"}
    entries = {entry["id"]: entry for section in resume["sections"] for entry in section.get("entries", [])}
    words: dict[str, dict] = {}
    unprintable = 0
    for fragment in text_fragments(resume):
        value = fragment["text"]
        lost = "".join(dict.fromkeys(char for char, out in zip(value, printable(value, glyphs)) if out != char and not INVISIBLE_MARKS.match(char)))
        if lost:
            unprintable += 1
            rows.append(_row("text", "Characters the font can't print", value, None, False,
                             f"Your resume font has no “{lost}”: the PDF prints symbols such as ★ as • and leaves other characters out, so parsers never see them",
                             fragment["nodeId"], fragment["field"]))
        if fragment["nodeId"] in personal_titles:
            continue  # The personal section prints no heading.
        if fragment["field"] == "date" and fragment["nodeId"] in entries:
            value = display_entry_date(entries[fragment["nodeId"]], fmt)
        # Characters the font can't print are charged once, above, not again as missing words.
        for word in re.findall(r"\w+", unicodedata.normalize("NFKC", "".join(printable(value, glyphs))).casefold()):
            words.setdefault(word, fragment)
    found = set(re.findall(r"\w+", unicodedata.normalize("NFKC", text).casefold()))
    missing = [word for word in words if word not in found]
    share = 1 - len(missing) / len(words) if words else 0
    glyph_errors = BAD_GLYPHS.findall(text)
    first = words[missing[0]] if missing else {}
    rows.append(_row("text", "Text recovered", _plural(len(words), "word"), _plural(len(words) - len(missing), "word"), not missing,
                     f"{len(missing)} word{'s' if len(missing) != 1 else ''} didn't come back from the PDF, for example “{'”, “'.join(missing[:3])}”",
                     first.get("nodeId"), first.get("field")))
    if glyph_errors:
        rows.append(_row("text", "Unreadable characters", None, f"{len(glyph_errors)} found", False,
                         f"{_plural(len(glyph_errors), 'character')} in this PDF can't be turned back into text"))
    flaws = ", ".join(filter(None, (_plural(unprintable, "field") + " with characters the font can't print" if unprintable else "",
                                    f"{len(glyph_errors)} unreadable characters" if glyph_errors else "")))
    summary = ("No text to read" if not words else f"Only {_plural(len(words), 'word')} to read" if len(words) < FULL_WORDS and not missing
               else f"{round(100 * share)}% of words read" + (f", {flaws}" if flaws else "") if missing or flaws else "All text read")
    return _component("text", "Readable text", POINTS["text"] * share * min(1, len(words) / FULL_WORDS) - (2 if glyph_errors or unprintable else 0), POINTS["text"], summary)


def _keywords(resume: dict, text: str) -> dict:
    """Hard skills found in the text a parser read back: the saved job's keywords (as Check job match lists them), else the
    core skills for the resume's field. Summary only, never a field row: a missing skill is a gap to fill with real
    experience, not something the Coach may add."""
    target = resume.get("target", {})
    skills = []
    try:  # a saved job too long or malformed to parse falls back to the field's skills
        requirements = parse_job(target["jobText"]) if target.get("jobText", "").strip() else []
    except ValueError:
        requirements = []
    for requirement in requirements:
        if not requirement["excluded"] and requirement["kind"] == "hard" and requirement["category"] in {"must-have", "preferred", "tool"} and _phrases(requirement):
            skills.append(tuple(_phrases(requirement)))
    source, full = ("keywords from your saved job", 0.75) if skills else ("core skills for your field", 0.5)
    text = _norm(text)  # one dash and quote style, as everywhere else in this module
    skills = skills or list(FIELD_SKILLS.get(target.get("field", "finance"), FIELD_SKILLS["finance"]))
    found = [names for names in skills if any(_job_phrase_present(name, text) for name in names)]
    missing = [names[0] for names in skills if names not in found]
    earned = POINTS["keywords"] * min(1, len(found) / max(1, full * len(skills)))
    summary = f"{len(found)} of {len(skills)} {source} found" + (f"; missing, for example, {', '.join(missing[:3])}" if earned < POINTS["keywords"] - 0.5 else "")
    return _component("keywords", "Keywords", earned, POINTS["keywords"], summary)


def ats_read(resume: dict, pdf: bytes | None, objective_score: int | None, page_fit: dict | None, as_of: str) -> tuple[dict, str]:
    """Score how this resume's exported PDF reads back, and return the text the parser read. `pdf` is None when no
    export exists. While contact or a core section couldn't be read from the uploaded file, the score is withheld
    (None) with that reason."""
    today = date.fromisoformat(as_of)
    rows: list[dict] = []
    parsed, text, failed = None, "", False
    if pdf is not None:
        try:
            parsed, text = _parse_pdf(pdf, "read-back.pdf", fit=False)
        except Exception:  # A parser defect must not break analysis; it shows as an unread file.
            failed = True
    not_scored = not_scored_reason(resume)
    content = (_component("content", "Content checks", 0, POINTS["content"], f"Not scored: {not_scored}") if not_scored
               else _component("content", "Content checks", objective_score * POINTS["content"] / 100, POINTS["content"], f"{POINTS['content']}% of the objective checks score ({objective_score})"))
    if pdf is None or failed:
        cause = ("Text collides on a line in your resume, so there's no PDF for a parser to read" if pdf is None
                 else "This app's parser couldn't read the exported PDF")
        rows.append(_row("text", "Exported PDF", None, None, False, cause, (page_fit or {}).get("nodeId"), (page_fit or {}).get("field")))
        components = [_component(cid, label, 0, POINTS[cid], "Not read: no readable PDF") for cid, label in
                      (("contact", "Contact"), ("sections", "Section headings"), ("entries", "Roles, schools and dates"), ("text", "Readable text"), ("keywords", "Keywords"))]
    else:
        components = [_contact(resume, parsed, rows), _sections(resume, text, rows), _entries(resume, parsed, today, rows), _text(resume, text, rows), _keywords(resume, text)]
    components.append(content)
    return {"score": None if not_scored else sum(item["earned"] for item in components), "notScored": not_scored, "components": components, "fields": rows,
            "parser": "read-back of the exported PDF by this app's resume parser", "explanation": EXPLANATION}, text


def ats_block(resume: dict, pdf: bytes | None, objective_score: int | None, page_fit: dict | None, as_of: str) -> dict:
    return ats_read(resume, pdf, objective_score, page_fit, as_of)[0]


def readback(resume: dict) -> dict:
    """What a parser read from this resume's exported PDF, for the AI quality review: the score, the text it read and
    every field it did not read as written (with the node and field to fix when known). Contact values are masked by
    the caller's ai_privacy scope when this goes to a provider."""
    audit = audit_with_page_fit(resume, "", keep_pdf=True)
    pdf = audit.pop("pdf", None)
    today = date.today().isoformat()
    analysis = analyze_resume(resume, page_fit=audit["pageFit"], bullet_lines=audit["bulletLines"], bullet_layouts=audit["bulletLayouts"], as_of=today)
    ats, text = ats_read(resume, pdf, analysis["score"], audit["pageFit"], today)
    clip = lambda value: value if value is None or len(value) <= 200 else value[:200] + "…"
    return {"score": ats["score"], "parsedText": text[:READBACK_CHARS],
            "misses": [{"label": row["label"], "wrote": clip(row["expected"]), "read": clip(row["read"]), "problem": row["cause"],
                        "nodeId": row["nodeId"], "field": row["field"]} for row in ats["fields"] if row["ok"] is False],
            "notChecked": [row["label"] for row in ats["fields"] if row["ok"] is None]}
