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

from document_io import ImportUploadError, _parse_pdf, _presentation
from resume_import import heading_kind
from resume_core import MONTH_PATTERN, display_entry_date, resolve_design, text_fragments, visible_node_ids

CONTACT_FIELDS = (("name", "Name", 4), ("email", "Email", 4), ("phone", "Phone", 3), ("address", "Location", 2), ("website", "Link", 2))
SEASONS = {"spring": 3, "summer": 6, "fall": 9, "autumn": 9, "winter": 12}
SINGLE_DATE = re.compile(
    rf"(?:expected\s+)?(?:(?P<month>{MONTH_PATTERN})\.?\s+(?P<year>\d{{4}})|(?P<mm>\d{{1,2}})/(?P<mmyear>\d{{4}})"
    rf"|(?P<season>spring|summer|fall|autumn|winter)\s+(?P<seasonyear>\d{{4}})|(?P<only>\d{{4}}))", re.I)
BAD_GLYPHS = re.compile(r"\(cid:\d+\)|�|[-]")
EXPLANATION = ("We export your resume to PDF, read that file back with this app's resume parser and compare what was "
               "read with what you wrote: contact details (15 points), section headings (15), roles, schools and dates (25) "
               "and readable text (15). Content checks (30) are 30% of the objective checks. Employers use many different "
               "applicant tracking systems; this is a deterministic estimate of how cleanly the file parses, not a vendor's score.")


def _norm(value: str) -> str:
    value = unicodedata.normalize("NFKC", value or "").casefold().replace("’", "'")
    return " ".join(re.sub(r"[‐-―−]", "-", value).split()).strip(" .,;:|")


def _link(value: str) -> str:
    return re.sub(r"^(?:https?://)?(?:www\.)?", "", _norm(value)).rstrip("/")


def _date_point(text: str) -> tuple[int, int | None] | None:
    match = SINGLE_DATE.fullmatch(text.strip())
    if not match:
        return None
    if match["year"]:
        return int(match["year"]), ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"].index(match["month"][:3].lower()) + 1
    if match["mm"]:
        return (int(match["mmyear"]), int(match["mm"])) if 1 <= int(match["mm"]) <= 12 else None
    if match["season"]:
        return int(match["seasonyear"]), SEASONS[match["season"].lower()]
    return int(match["only"]), None


def date_problem(text: str, today: date) -> str | None:
    """None when the date reads as Month YYYY, MM/YYYY, YYYY, Season YYYY, Expected ..., or a forward range."""
    text = _norm(text)
    if _date_point(text):
        return None
    parts = re.fullmatch(r"(.+?)\s*(?:-|\bto\b)\s*(.+)", text)
    start = _date_point(parts[1]) if parts else None
    end = (today.year, today.month) if parts and re.fullmatch(r"present|current|now", parts[2]) else _date_point(parts[2]) if parts else None
    if not start or not end:
        return "not-a-date"
    return "reversed" if (start[0], start[1] or 1) > (end[0], end[1] or 12) else None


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
    read = next((entry for section in (parsed or {}).get("sections", []) if section["type"] == "personal"
                 for entry in section.get("entries", [])), {})
    earned = possible = 0
    for field, label, weight in CONTACT_FIELDS:
        expected = (personal or {}).get(field, "").strip()
        if not expected:
            continue  # Only what you filled in can be read back.
        got = read.get(field, "").strip()
        if field == "phone":
            ok = bool(got) and re.sub(r"\D", "", got) == re.sub(r"\D", "", expected)
        elif field == "website":
            ok = _link(expected) in {_link(part) for part in got.split("|")}
        else:
            ok = _norm(got) == _norm(expected)
        possible += weight
        earned += weight * ok
        cause = f"Your {label.lower()} reads back from this PDF as “{got}”" if got else f"We couldn't read your {label.lower()} from this PDF"
        rows.append(_row("contact", label, expected, got or None, ok, cause, personal["id"], field))
    missed = [row["label"].lower() for row in rows if row["group"] == "contact" and not row["ok"]]
    summary = ("No contact details to read" if not possible else "All contact details read" if not missed
               else f"{', '.join(missed).capitalize()} not read from your PDF")
    return _component("contact", "Contact", 15 * earned / possible if possible else 0, 15, summary)


def _sections(resume: dict, text: str, rows: list) -> dict:
    lines = {_heading_key(line) for line in text.splitlines()}
    sections = [section for section in resume["sections"] if section["type"] != "personal" and not section.get("hidden")
                and any(not entry.get("hidden") for entry in section.get("entries", []))]
    ok_count = 0
    for section in sections:
        title = section.get("title", "").strip()
        key = _heading_key(title)
        read, standard = bool(key) and key in lines, heading_kind(title) is not None
        ok = read and standard
        ok_count += ok
        cause = ("This section has no heading, so a parser can't tell what it holds" if not key
                 else "This heading wasn't read as its own line in the PDF" if not read
                 else f"Parsers may not recognize “{title}” as a standard section; headings such as Experience, Education or Skills read reliably")
        rows.append(_row("section", f"{title or 'Untitled'} heading", title or None, title if read else None, ok, cause, section["id"], "title"))
    summary = ("No section headings to read" if not sections else f"All {len(sections)} headings recognized" if ok_count == len(sections)
               else f"{len(sections) - ok_count} of {len(sections)} headings not recognized")
    return _component("sections", "Section headings", 15 * ok_count / len(sections) if sections else 0, 15, summary)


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
    written = [entry for section in resume["sections"] for entry in section.get("entries", [])
               if entry.get("type") in {"education", "experience"} and entry["id"] in visible]
    matched = _pair_entries(written, read_entries)
    checked = passed = dates_missed = others_missed = 0
    for index, entry in enumerate(written):
        kind = entry["type"]
        org = entry.get("organization", "").strip()
        got = matched.get(index, {})
        name = org or ("Untitled school" if kind == "education" else "Untitled role")
        second = "degree" if kind == "education" else "role"
        for field, label in (("organization", "school" if kind == "education" else "organization"), (second, second), ("date", "dates")):
            expected = entry.get(field, "").strip()
            if not expected:
                continue
            value = (got.get(field) or (got.get("role") or got.get("degree") if field == second else "") or "").strip()
            shown = display_entry_date(entry, fmt) if field == "date" else expected
            ok = bool(value) and _norm(value) == _norm(shown)
            noun = "date" if field == "date" else label
            cause = f"We couldn't read this {noun} from the PDF" if not value else f"This {noun} reads back from the PDF as “{value}”"
            if ok and field == "date":
                problem = date_problem(value, today)
                ok = problem is None
                cause = ("This date range ends before it starts, so parsers can't order it" if problem == "reversed"
                         else f"Parsers may not read “{value}” as a date; Month YYYY, MM/YYYY or a range ending in Present read reliably")
            checked += 1
            passed += ok
            if not ok:
                dates_missed += field == "date"
                others_missed += field != "date"
            rows.append(_row("entry", f"{name} — {label}", expected, value or None, ok, cause, entry["id"], field))
    if not checked:
        summary = "No roles or schools to read"
    elif passed == checked:
        summary = "All roles, schools and dates read"
    else:
        summary = ", ".join(filter(None, (f"{others_missed} name{'s' if others_missed != 1 else ''} or title{'s' if others_missed != 1 else ''} not read" if others_missed else "",
                                          f"{dates_missed} date{'s' if dates_missed != 1 else ''} not readable" if dates_missed else "")))
    return _component("entries", "Roles, schools and dates", 25 * passed / checked if checked else 0, 25, summary)


def _text(resume: dict, text: str, rows: list) -> dict:
    fmt = resolve_design(_presentation(resume))["format"]
    personal_titles = {section["id"] for section in resume["sections"] if section["type"] == "personal"}
    entries = {entry["id"]: entry for section in resume["sections"] for entry in section.get("entries", [])}
    words: dict[str, dict] = {}
    for fragment in text_fragments(resume):
        if fragment["nodeId"] in personal_titles:
            continue  # The personal section prints no heading.
        value = fragment["text"]
        if fragment["field"] == "date" and fragment["nodeId"] in entries:
            value = display_entry_date(entries[fragment["nodeId"]], fmt)
        for word in re.findall(r"\w+", unicodedata.normalize("NFKC", value).casefold()):
            words.setdefault(word, fragment)
    found = set(re.findall(r"\w+", unicodedata.normalize("NFKC", text).casefold()))
    missing = [word for word in words if word not in found]
    share = 1 - len(missing) / len(words) if words else 0
    glyphs = BAD_GLYPHS.findall(text)
    first = words[missing[0]] if missing else {}
    rows.append(_row("text", "Text recovered", f"{len(words)} words", f"{len(words) - len(missing)} words", not missing,
                     f"{len(missing)} word{'s' if len(missing) != 1 else ''} didn't come back from the PDF, for example “{'”, “'.join(missing[:3])}”",
                     first.get("nodeId"), first.get("field")))
    if glyphs:
        rows.append(_row("text", "Unreadable characters", None, f"{len(glyphs)} found", False,
                         f"{len(glyphs)} character{'s' if len(glyphs) != 1 else ''} in this PDF can't be turned back into text"))
    summary = ("No text to read" if not words else "All text read" if not missing and not glyphs
               else f"{round(100 * share)}% of words read" + (f", {len(glyphs)} unreadable characters" if glyphs else ""))
    return _component("text", "Readable text", 15 * share - (2 if glyphs else 0), 15, summary)


def ats_block(resume: dict, pdf: bytes | None, objective_score: int, page_fit: dict | None, as_of: str) -> dict:
    """Score how this resume's exported PDF reads back. `pdf` is None when no export exists."""
    today = date.fromisoformat(as_of)
    rows: list[dict] = []
    parsed, text, problem = None, "", ""
    if pdf is None:
        problem = (page_fit or {}).get("message") or "The resume could not be exported."
    else:
        try:
            parsed, text = _parse_pdf(pdf, "read-back.pdf", fit=False)
        except ImportUploadError as exc:
            problem = str(exc)
        except Exception as exc:  # A parser defect must not break analysis; it shows as an unread file.
            problem = "it stopped partway through the file"
    content = _component("content", "Content checks", objective_score * 0.30, 30, f"30% of the objective checks score ({objective_score})")
    if problem:
        cause = ("Text collides on a line in your resume, so there's no PDF for a parser to read"
                 if pdf is None else f"This app's parser couldn't read the exported PDF: {problem}")
        rows.append(_row("text", "Exported PDF", None, None, False, cause, (page_fit or {}).get("nodeId"), (page_fit or {}).get("field")))
        components = [_component(cid, label, 0, maximum, "Not read: no readable PDF") for cid, label, maximum in
                      (("contact", "Contact", 15), ("sections", "Section headings", 15), ("entries", "Roles, schools and dates", 25), ("text", "Readable text", 15))]
    else:
        components = [_contact(resume, parsed, rows), _sections(resume, text, rows), _entries(resume, parsed, today, rows), _text(resume, text, rows)]
    components.append(content)
    return {"score": sum(item["earned"] for item in components), "components": components, "fields": rows,
            "parser": "read-back of the exported PDF by this app's resume parser", "explanation": EXPLANATION}
