"""ATS score (in-repo source, not an upstream snapshot).

Scored the way Resume-Matcher scores a resume (https://github.com/srbhr/Resume-Matcher, Apache License 2.0;
apps/backend/app/services/ats.py and ats_parse/checks.py): a parse check of the exported PDF, read back with this
app's own importer (start at 100; a failed check costs 30, 12 or 4 by severity, a warning half), and a match score
(keywords 40%, required skills 20%, job title 15%, standard sections 15%, date format 10%; a part that can't be scored
is dropped and the rest reweighted). Its penalties, weights and date styles are adapted here; a summary section is not
required, since banking resumes don't have one. Deterministic and offline; no vendor publishes its weights, so this is
an estimate, not any vendor's ATS.
"""
from __future__ import annotations

from datetime import date
import re
import unicodedata

from document_io import INVISIBLE_MARKS, _parse_pdf, _presentation, audit_with_page_fit, pdf_glyphs, printable
from resume_import import _DATE, heading_kind
from keyword_gaps import _phrases
from resume_core import MONTH_PATTERN, _job_phrase_present, iter_nodes, parse_job, display_entry_date, not_scored_reason, resolve_design, text_fragments, unread_parts, visible_node_ids

CONTACT_FIELDS = (("name", "Name"), ("email", "Email"), ("phone", "Phone"), ("address", "Location"), ("website", "Link"))
# The parse check is 40 points and the match 60: the Builder's own PDF nearly always reads back clean, so what separates
# resumes is the match. Resume-Matcher's severities: a failed check costs these points of 100, a warning half.
PARSE_POINTS, MATCH_POINTS = 40, 60
PENALTY = {"high": 30, "medium": 12, "low": 4}
MATCH = {"keywords": ("Keywords", 0.40), "skills": ("Required skills", 0.20), "title": ("Job title", 0.15),
         "sections": ("Standard sections", 0.15), "dates": ("Date format", 0.10)}
# Resume-Matcher's date styles: a resume reads consistently when one of them carries every date.
_YEAR = r"(?:19|20)\d{2}"
_MONTH = r"(?i:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"
DATE_STYLES = re.compile(rf"(?P<iso>\b{_YEAR}[-/]\d{{1,2}}\b)|(?P<numeric>\b\d{{1,2}}[/.-]{_YEAR}\b)|(?P<name_year>\b{_MONTH}\.?,?\s+{_YEAR}\b)"
                         rf"|(?P<name_short_year>\b{_MONTH}\.?\s+'\d{{2}}\b)|(?P<year>\b{_YEAR}\b)")
LISTED_ONLY = 0.25  # credit for a skill or concept that appears only in a skills list
# Tools belong in a skills list, so one listed there is never flagged. Against a saved job it counts in full (the posting
# asks for it by name); against the field's core skills it counts half, since no work shows it in use.
TOOL_LISTED = 0.5
FIELD_TOOLS = {"Excel", "PowerPoint", "Capital IQ", "FactSet", "Bloomberg", "Python", "Java", "JavaScript", "C++", "SQL", "Git", "AWS",
               "React", "Linux", "Docker", "Google Analytics", "CRM", "Figma", "Adobe Creative Suite"}
TITLE_STOPWORDS = {"a", "an", "and", "the", "of", "for", "in", "to", "at", "&"}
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
# A full resume has these headings, fields and words; fewer is said in the summary, never charged.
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
EXPLANATION = ("Scored the way the open-source Resume-Matcher scores a resume. Parse check (40 points): we export your resume "
               "to PDF, read it back with a resume parser and compare it with what you wrote; a serious problem (no email, "
               "unreadable text) costs far more than a minor one. Match (60): the hard skills an ATS searches for (your saved "
               "job's, or the core skills for your field), the job's required skills and title, standard sections (contact, "
               "Experience, Education, Skills) and one date format. A part with nothing to compare, such as the job title "
               "before you save a job, is left out. Writing quality isn't an ATS question: the banker's read and the AI review "
               "judge it. No vendor publishes its weights, so this is an estimate, not any vendor's score.")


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


def _shares(exact: list[float]) -> list[int]:
    """Whole points that add up to the rounded total: each rounded down, then the largest remainders up."""
    points = [int(value + 1e-9) for value in exact]
    for index in sorted(range(len(exact)), key=lambda index: points[index] - exact[index])[:round(sum(exact)) - sum(points)]:
        points[index] += 1
    return points


def _row(group, label, expected, read, ok, cause=None, node_id=None, field=None) -> dict:
    return {"group": group, "label": label, "expected": expected, "read": read, "ok": ok,
            "cause": None if ok else cause, "nodeId": node_id, "field": field}


def _personal(resume: dict) -> dict | None:
    """The contact entry the resume shows, or None."""
    visible = visible_node_ids(resume)
    return next((entry for section in resume["sections"] if section["type"] == "personal" and section["id"] in visible
                 for entry in section.get("entries", []) if entry["id"] in visible), None)


def _contact(resume: dict, parsed: dict | None, rows: list) -> str:
    personal = _personal(resume)
    if "contact" in unread_parts(resume):
        rows.extend(_row("contact", label, (personal or {}).get(field, "").strip() or None, None, None, UNREAD, personal and personal["id"], personal and field)
                    for field, label in CONTACT_FIELDS)
        return UNREAD
    read = next((entry for section in (parsed or {}).get("sections", []) if section["type"] == "personal"
                 for entry in section.get("entries", [])), {})
    missing, unread = [], []
    for field, label in CONTACT_FIELDS:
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
        if not ok:
            unread.append(label.lower())
        cause = f"Your {label.lower()} reads back from this PDF as “{got}”" if got else f"We couldn't read your {label.lower()} from this PDF"
        rows.append(_row("contact", label, expected, got or None, ok, cause, personal["id"], field))
    summary = "; ".join(filter(None, (f"{', '.join(missing).capitalize()} missing" if missing else "",
                                      f"{', '.join(unread).capitalize()} not read from your PDF" if unread else ""))) or "All contact details read"
    return summary


def _has_text(node: dict) -> bool:
    return any(isinstance(value, str) and value.strip() for key, value in node.items() if key not in {"id", "type", "title", "label"}) or any(
        _has_text(child) for key in ("entries", "details", "bullets") for child in node.get(key, []) if not child.get("hidden"))


def _sections(resume: dict, text: str, rows: list) -> str:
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
    return summary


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


def _entries(resume: dict, parsed: dict | None, today: date, rows: list) -> str:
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
    return summary


def _text(resume: dict, text: str, rows: list) -> str:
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
    return summary


def _some(names: list[str], shown: int = 2) -> str:
    """“DCF, LBO and 4 more”: a few names in full and how many others, never a clipped list."""
    if len(names) <= shown + 1:
        return ", ".join(names[:-1]) + (" and " if len(names) > 1 else "") + names[-1]
    return f"{', '.join(names[:shown])} and {len(names) - shown} more"


def _match(resume: dict, text: str, fmt: dict) -> dict:
    """Resume-Matcher's match parts, each 0-100 or None when there is nothing to compare. Keywords are the hard skills found
    in the text a parser read back: the saved job's (as Check job match lists them), else the core skills for the resume's
    field. Summaries only, never a field row: a missing skill is a gap to fill with real experience, not something the
    Coach may add."""
    target = resume.get("target", {})
    try:  # a saved job too long or malformed to parse falls back to the field's skills
        requirements = parse_job(target["jobText"]) if target.get("jobText", "").strip() else []
    except ValueError:
        requirements = []
    hard = [r for r in requirements if not r["excluded"] and r["kind"] == "hard" and _phrases(r)]
    skills = [tuple(_phrases(r)) for r in hard if r["category"] in {"must-have", "preferred", "tool"}]
    tools = {tuple(_phrases(r)) for r in hard if r["category"] == "tool"}
    required = [tuple(_phrases(r)) for r in hard if r["category"] == "must-have"]
    source, full = ("keywords from your saved job", 0.75) if skills else ("core skills for your field", 0.6)
    text = _norm(text)  # one dash and quote style, as everywhere else in this module
    tool_credit = 1 if skills else TOOL_LISTED  # skills from a saved job, or the field's core skills below
    skills = skills or list(FIELD_SKILLS.get(target.get("field", "finance"), FIELD_SKILLS["finance"]))
    # A keyword counts in full where the work shows it (a bullet, role, degree or detail); one only in a skills list is
    # a claim nothing backs, and a stuffed list must not earn the points the experience didn't.
    section_of: dict[str, dict] = {}
    for node, parent in iter_nodes(resume):
        section_of[node["id"]] = section_of[parent["id"]] if parent else node
    backed = _norm(" ".join(f["text"] for f in text_fragments(resume) if section_of.get(f["nodeId"], {}).get("type") not in {"skills", "personal"}))
    has = lambda names, where=text: any(_job_phrase_present(name, where) for name in names)
    tool = lambda names: names in tools or names[0] in FIELD_TOOLS
    credit = lambda found: sum(1 if has(names, backed) else tool_credit if tool(names) else LISTED_ONLY for names in found)
    found = [names for names in skills if has(names)]
    listed = [names[0] for names in found if not has(names, backed) and not tool(names)]
    missing = [names[0] for names in skills if names not in found]
    keywords = 100 * min(1, credit(found) / max(1, full * len(skills)))
    parts = {"keywords": (keywords, f"{len(found) - len(listed)} of {len(skills)} {source} found"
                          + (f"; {_some(listed)} only in a skills list, which counts for little" if listed else "")
                          + (f"; missing, for example, {_some(missing, 3)}" if keywords < 99 and missing else ""))}
    if required:
        got = [names for names in required if has(names)]
        lacking = [names[0] for names in required if names not in got]
        parts["skills"] = (100 * credit(got) / len(required), f"{len(got)} of {_plural(len(required), 'required skill')} in your saved job found"
                           + (f"; missing {_some(lacking)}" if lacking else ""))
    visible = visible_node_ids(resume)
    unread = unread_parts(resume)  # a section the importer couldn't read is never charged as missing
    sections = [s for s in resume["sections"] if s["id"] in visible and s["type"] != "personal" and (_has_text(s) or s["id"] in unread)]
    role = target.get("role", "").strip() if target.get("jobText", "").strip() else ""
    # A recruiter's title search: the posting's title without its class year or group ("2027 Investment Banking Summer
    # Analyst – Industrials" searches "Investment Banking Summer Analyst") anywhere a parser read, else the share of its
    # words in your role titles, at most half.
    core = re.sub(r"\b(?:19|20)\d{2}\b", "", re.split(r"\s[–—-]\s|[,|(:]", role)[0]).strip() if role else ""
    if core:
        titles = " ".join(e.get("role", "") for s in sections for e in s.get("entries", []) if e["id"] in visible)
        words = lambda value: set(re.findall(r"[\w&]+", value.lower())) - TITLE_STOPWORDS
        exact = _job_phrase_present(_norm(core), text)
        share = 100.0 if exact else 50 * len(words(core) & words(titles)) / max(1, len(words(core)))
        parts["title"] = (share, f"The job title “{core}” " + ("appears on your resume" if exact else
                          "doesn't appear as written; recruiters search titles word for word"))
    kinds = {heading_kind(s.get("title", ""), typos=False) for s in sections}
    personal = _personal(resume) or {}
    present = {"contact": bool(personal.get("email", "").strip()),  # the parse check fails a resume with no email, too
               "Experience": "experience" in kinds, "Education": "education" in kinds,
               "Skills": any(re.search(r"skill|technolog|competenc|technical", s.get("title", ""), re.I) for s in sections)}
    lacking = [name for name, ok in present.items() if not ok]
    parts["sections"] = (100 * (len(present) - len(lacking)) / len(present),
                         "Email, Experience, Education and Skills all present" if not lacking else
                         "No " + " or ".join("email" if name == "contact" else f"{name} section" for name in lacking))
    styles: dict[str, int] = {}
    for s in sections:
        for e in s.get("entries", []):
            if e["id"] in visible and e.get("date", "").strip():
                for m in DATE_STYLES.finditer(display_entry_date(e, fmt)):
                    styles[m.lastgroup] = styles.get(m.lastgroup, 0) + 1
    if sum(styles.values()) >= 2:
        share = 100 * max(styles.values()) / sum(styles.values())
        parts["dates"] = (share, "All dates in one format" if share == 100 else f"Dates mix {len(styles)} formats; write every one as Month YYYY")
    return parts


def _parse_checks(rows: list, text: str, experience_id: str | None) -> list[dict]:
    """Resume-Matcher's parse checks, read from the read-back rows: failed and warned checks, each with its severity."""
    bad = lambda group: [row for row in rows if row["group"] == group and row["ok"] is False]
    checks = [("high", "fail", "Almost no text reads back from your PDF")] if len(text.strip()) < 50 else []
    contact = {row["label"]: row for row in bad("contact")}
    lost = [contact[label] for label in ("Name", "Email") if label in contact]
    if lost:
        checks.append(("high", "fail", f"No {' or '.join(row['label'].lower() for row in lost)} "
                       + ("on your resume" if all(row["expected"] is None for row in lost) else "read from your PDF")))
    elif "Phone" in contact:
        checks.append(("high", "warn", "No phone number " + ("on your resume" if contact["Phone"]["expected"] is None else "read from your PDF")))
    glyphs = len(BAD_GLYPHS.findall(text))
    if glyphs and glyphs > 0.05 * max(1, len(text)):
        checks.append(("high", "fail", "Much of the PDF's text can't be turned back into characters"))
    headings = bad("section")
    if headings:
        checks.append(("medium", "fail" if len(headings) > 1 or any(row["nodeId"] == experience_id for row in headings) else "warn",
                       f"{_plural(len(headings), 'heading')} not recognized"))
    entries = [row for row in rows if row["group"] == "entry"]
    misses = bad("entry")
    if misses:
        checks.append(("medium", "fail" if len(misses) * 2 > len(entries) else "warn", f"{len(misses)} {'role, school or date' if len(misses) == 1 else 'roles, schools or dates'} not read as written"))
    words = bad("text")
    if words:
        checks.append(("medium", "warn", "Some text doesn't read back from your PDF"))
    return [{"severity": severity, "status": status, "problem": problem} for severity, status, problem in checks]


def ats_read(resume: dict, pdf: bytes | None, page_fit: dict | None, as_of: str, ink: list | None = None) -> tuple[dict, str]:
    """Score how this resume's exported PDF reads back, and return the text the parser read. `pdf` is None when no
    export exists. While contact or a core section couldn't be read from the uploaded file, the score is withheld
    (None) with that reason. `ink` is filled as _parse_pdf fills it, for banker_block's layout."""
    today = date.fromisoformat(as_of)
    rows: list[dict] = []
    parsed, text, failed = None, "", False
    if pdf is not None:
        try:
            parsed, text = _parse_pdf(pdf, "read-back.pdf", fit=False, ink=ink)
        except Exception:  # A parser defect must not break analysis; it shows as an unread file.
            failed = True
    not_scored = not_scored_reason(resume)
    fmt = resolve_design(_presentation(resume))["format"]
    if pdf is None or failed:
        cause = ("Text collides on a line in your resume, so there's no PDF for a parser to read" if pdf is None
                 else "This app's parser couldn't read the exported PDF")
        rows.append(_row("text", "Exported PDF", None, None, False, cause, (page_fit or {}).get("nodeId"), (page_fit or {}).get("field")))
        checks = [{"severity": "high", "status": "fail", "problem": cause}]
        parse, summary = 0, cause
    else:
        details = [_contact(resume, parsed, rows), _sections(resume, text, rows), _entries(resume, parsed, today, rows), _text(resume, text, rows)]
        # Resume-Matcher fails the headings check when Experience itself isn't recognized: the first experience section.
        experience_id = next((s["id"] for s in resume["sections"] if s["type"] == "experience" and not s.get("hidden")), None)
        checks = _parse_checks(rows, text, experience_id)
        parse = max(0, 100 - sum(PENALTY[c["severity"]] / (1 if c["status"] == "fail" else 2) for c in checks))
        details = [d for d in details if d]
        summary = "; ".join(c["problem"] for c in checks) or "; ".join([details[0]] + [d[0].lower() + d[1:] for d in details[1:]])
    parts = _match(resume, text, fmt)
    # The parts that can be scored share the match points by their weights (whole points, largest remainder first).
    weight = sum(MATCH[key][1] for key in parts)
    points = dict(zip(parts, _shares([MATCH_POINTS * MATCH[key][1] / weight for key in parts])))
    components = [_component("parse", "Parse check", PARSE_POINTS * parse / 100, PARSE_POINTS, summary)]
    components += [_component(key, MATCH[key][0], points[key] * share / 100, points[key], note) for key, (share, note) in parts.items()]
    return {"score": None if not_scored else sum(c["earned"] for c in components), "notScored": not_scored, "components": components, "checks": checks, "fields": rows,
            "parser": "read-back of the exported PDF by this app's resume parser", "explanation": EXPLANATION}, text


def ats_block(resume: dict, pdf: bytes | None, page_fit: dict | None, as_of: str, ink: list | None = None) -> dict:
    return ats_read(resume, pdf, page_fit, as_of, ink)[0]


READ_SHARE = 0.2  # of the ring's score; the banker's read of content and layout is the rest
RING_EXPLANATION = ("A fifth of the Resume score is what an applicant tracking system reads: the parse check and keywords, scored the way "
                    "the open-source Resume-Matcher scores a resume. Four fifths is a banker's read of the page: experience, education, "
                    "structure (white space at the bottom, roles with uneven bullets), polish (typos, bullets that stop partway along a "
                    "line), skills, and how cleanly it reads back. A resume can't score high on keywords alone. Each part shows its "
                    "share of the 100 points.")


def ring_score(ats: dict, banker: dict) -> dict:
    """The number on the ring. A real ATS reads text and keywords, never layout or writing, so this module's score is a fifth
    of it and the banker's read (banker_score: content, white space, even bullets, bullets that end on a full line) is the
    rest. The ATS read keeps its own score and parts in readScore and readComponents."""
    if ats["score"] is None or banker.get("score") is None:
        return ats
    read = "; ".join(f"{c['label']} {c['earned']}/{c['max']}" for c in ats["components"])
    # The parts add up to the score (to what it would be, when a ceiling holds it): rounded together, not one by one.
    earned = _shares([READ_SHARE * ats["score"]] + [(1 - READ_SHARE) * c["earned"] for c in banker["components"]])
    parts = [_component("read", "ATS keywords and parsing", earned[0], round(READ_SHARE * 100), read)]
    parts += [_component(c["id"], c["label"], points, round((1 - READ_SHARE) * c["max"]), c["summary"]) for c, points in zip(banker["components"], earned[1:])]
    score = round(READ_SHARE * ats["score"] + (1 - READ_SHARE) * banker["score"])
    critical = next((f for f in banker["findings"] if f["severity"] == "critical"), None)
    held = banker["score"] < sum(c["earned"] for c in banker["components"])
    if banker.get("ceilingReason"):  # headings that don't match hold the ring itself, not only the banker's read
        held, score = held or score > banker["ceiling"], min(score, banker["ceiling"])
        note = f"Held to {score}: {banker['ceilingReason']}. Fix them first." if held else None
    else:
        note = f"Held to {score} by a critical problem: {critical['problem']}" if critical and banker["ceiling"] is not None and held else None
    return {**ats, "score": score, "readScore": ats["score"], "components": parts, "readComponents": ats["components"], "note": note,
            "explanation": RING_EXPLANATION}


def readback(resume: dict) -> dict:
    """What a parser read from this resume's exported PDF, for the AI quality review: the score, the text it read and
    every field it did not read as written (with the node and field to fix when known). Contact values are masked by
    the caller's ai_privacy scope when this goes to a provider."""
    audit = audit_with_page_fit(resume, "", keep_pdf=True)
    pdf = audit.pop("pdf", None)
    today = date.today().isoformat()
    ats, text = ats_read(resume, pdf, audit["pageFit"], today)
    clip = lambda value: value if value is None or len(value) <= 200 else value[:200] + "…"
    return {"score": ats["score"], "parsedText": text[:READBACK_CHARS],
            "misses": [{"label": row["label"], "wrote": clip(row["expected"]), "read": clip(row["read"]), "problem": row["cause"],
                        "nodeId": row["nodeId"], "field": row["field"]} for row in ats["fields"] if row["ok"] is False],
            "notChecked": [row["label"] for row in ats["fields"] if row["ok"] is None]}
