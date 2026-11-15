from __future__ import annotations

from copy import deepcopy
from datetime import date, datetime, timezone
from difflib import SequenceMatcher
import hashlib
import json
import math
from pathlib import Path
import re
import unicodedata
from typing import Any, Iterable
from uuid import uuid4
from urllib.parse import urlsplit

from content_checks import content_issues


SCHEMA_VERSION = 1
LIMITS = {
    "maxResumes": 50, "maxBackupBytes": 5_000_000, "maxFieldChars": 10_000,
    "maxJobTextChars": 30_000, "maxResumeNodes": 250, "maxTargetCharacters": 500,
    "maxImportSourceBytes": 5 * 1024 * 1024, "maxRevisions": 20,
    "maxNotesPerResume": 200, "maxNoteChars": 2000,
}
# Base64 source plus an escaped current library and request metadata; storage limits remain separate.
LIMITS["maxRequestBytes"] = 4 * ((LIMITS["maxImportSourceBytes"] + 2) // 3) + 4 * LIMITS["maxBackupBytes"]
MAX_RESUME_NODES = LIMITS["maxResumeNodes"]
MAX_FIELD_CHARS = LIMITS["maxFieldChars"]

# Authoritative visual and trust-boundary configuration. The browser and both
# export renderers consume this object through /api/bootstrap.
TEMPLATE_SPEC = {
    "id": "canonical-finance-letter-v1",
    "page": {
        "widthIn": 8.5,
        "heightIn": 11,
        "marginTopIn": 0.5,
        "marginRightIn": 0.5625,
        "marginBottomIn": 0.5,
        "marginLeftIn": 0.5625,
    },
    "typography": {
        "family": "Garamond",
        "browserFamily": "Resume Garamond",
        "fallback": "Georgia, 'Times New Roman', serif",
        "roles": {
            "name": {"sizePt": 20, "lineHeightPt": 20, "bold": True},
            "contact": {"sizePt": 11, "lineHeightPt": 12.375},
            "sectionHeading": {"sizePt": 11, "lineHeightPt": 11, "bold": True},
            "organization": {"sizePt": 11, "lineHeightPt": 12.375, "bold": True},
            "role": {"sizePt": 11, "lineHeightPt": 12.375, "italic": True},
            "detail": {"sizePt": 11, "lineHeightPt": 12.375},
            "bullet": {"sizePt": 11, "lineHeightPt": 12.375},
            "labeledRow": {"sizePt": 11, "lineHeightPt": 12.375},
        },
    },
    "spacing": {
        "sectionBeforePt": 6.2,
        "sectionAfterPt": 1.5,
        "entryBeforePt": 6.2,
        "roleToBulletsPt": 0,
        "bulletToBulletPt": 0,
        "contactBeforePt": 8,
        "transactionBeforePt": 2.5,
        "bulletInsetPt": 10.5,
        "subBulletInsetPt": 18,
    },
    "presets": {
        "modern": {
            "format": {"font": "arial", "fontSize": 10, "contactSize": 8.5, "sectionSize": 10.5,
                       "nameSize": 24, "lineHeight": 1.1, "headerAlign": "left", "headingCase": "original",
                       "headingLine": "none", "roleStyle": "normal", "bulletStyle": "disc",
                       "bulletAlign": "left", "sectionGap": 8, "entryGap": 7, "contactGap": 5},
        },
        "workday": {
            "format": {"font": "arial", "fontSize": 9.5, "contactSize": 8.5, "sectionSize": 9.5,
                       "nameSize": 16, "lineHeight": 1.1, "headerAlign": "left", "headingCase": "upper",
                       "headingLine": "none", "roleStyle": "bold", "bulletStyle": "disc",
                       "bulletAlign": "left", "sectionGap": 6, "entryGap": 5, "contactGap": 4},
        },
        "compact": {
            "roles": {"name": {"sizePt": 18, "lineHeightPt": 18}},
            "spacing": {"sectionBeforePt": 4.5, "entryBeforePt": 4.5, "contactBeforePt": 5},
        },
    },
    "limits": {
        "maxUploadBytes": LIMITS["maxImportSourceBytes"],
        "maxJobChars": LIMITS["maxJobTextChars"],
        "maxEvidenceChars": 8_000,
        "maxProposalChars": 500,
        "maxResumeNodes": MAX_RESUME_NODES,
    },
}


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def new_id(prefix: str) -> str:
    return f"{prefix}-{uuid4().hex[:12]}"


DEMO_LIBRARY = json.loads((Path(__file__).resolve().parent / "assets/test-resumes/demo-library.json").read_text())
CANONICAL_SEED = next(resume for resume in DEMO_LIBRARY["resumes"] if resume["id"] == DEMO_LIBRARY["activeResumeId"])


CHILD_KEYS = ("sections", "entries", "details", "bullets")
EDITABLE_FIELDS = {
    "section": ("title",),
    "personal": ("name", "address", "phone", "email", "website", "workPreferences"),
    "education": ("organization", "location", "date", "degree", "gpa"),
    "experience": ("organization", "location", "date", "role"),
    "transaction": ("title",),
    "detail": ("label", "value"),
    "labeled": ("label", "value"),
    "bullet": ("text",),
}


def canonical_resume() -> dict[str, Any]:
    resume = deepcopy(CANONICAL_SEED)
    resume["updatedAt"] = utc_now()
    return resume


def blank_resume() -> dict[str, Any]:
    """An empty resume: personal information, one empty education entry, experience and skills."""
    resume = canonical_resume()
    section = lambda section_id, kind, title, entries: {"id": section_id, "type": kind, "title": title, "hidden": False, "entries": entries}
    resume.update(
        id=new_id("resume"),
        title="Untitled Resume",
        createdAt=utc_now(),
        updatedAt=utc_now(),
        source={"kind": "blank", "label": "Blank resume", "needsReview": False},
        reviewFlags=[],
        sections=[
            section("sec-personal", "personal", "Personal information", [{"id": new_id("personal"), "type": "personal", "name": "", "address": "", "phone": "", "email": "", "website": "", "hidden": False}]),
            section("sec-education", "education", "Education", [{"id": new_id("edu"), "type": "education", "organization": "", "location": "", "date": "", "degree": "", "gpa": "", "hidden": False, "details": []}]),
            section("sec-professional", "experience", "Experience", []),
            section("sec-skills", "skills", "Skills", []),
        ],
    )
    return resume


def iter_nodes(resume: dict[str, Any]) -> Iterable[tuple[dict[str, Any], dict[str, Any] | None]]:
    stack = [(section, None) for section in reversed(resume.get("sections", []))]
    while stack:
        node, parent = stack.pop()
        yield node, parent
        for key in CHILD_KEYS[1:]:
            children = node.get(key, [])
            if isinstance(children, list):
                stack.extend((child, node) for child in reversed(children) if isinstance(child, dict))


def visible_bullets(entry: dict[str, Any]) -> Iterable[dict[str, Any]]:
    """Yield evidence bullets, retaining the activity as their audit owner."""
    for node in entry.get("bullets", []):
        if node.get("hidden"):
            continue
        if node.get("type") == "transaction":
            yield from visible_bullets(node)
        elif node.get("type") == "bullet":
            yield node


def visible_node_ids(resume: dict[str, Any]) -> set[str]:
    visible: set[str] = set()
    for node, parent in iter_nodes(resume):
        if not node.get("hidden") and (parent is None or parent["id"] in visible):
            visible.add(node["id"])
    return visible


def activity_owner(resume: dict[str, Any], node_id: str) -> dict[str, Any]:
    """Resolve a nested bullet's employer without treating a group title as one."""
    node, parent = find_node(resume, node_id)
    while parent and not (node.get("type") in {"experience", "education"} and "entries" not in node):
        if "entries" in parent:
            break
        node, parent = find_node(resume, parent["id"])
    return node


def find_node(resume: dict[str, Any], node_id: str) -> tuple[dict[str, Any], dict[str, Any] | None]:
    for node, parent in iter_nodes(resume):
        if node.get("id") == node_id:
            return node, parent
    raise ValueError(f"Unknown resume node: {node_id}")


def parent_collection(resume: dict[str, Any], node_id: str) -> tuple[list[dict[str, Any]], int, dict[str, Any] | None]:
    for index, section in enumerate(resume.get("sections", [])):
        if section.get("id") == node_id:
            return resume["sections"], index, None
    for parent, _ in iter_nodes(resume):
        for key in CHILD_KEYS[1:]:
            children = parent.get(key)
            if isinstance(children, list):
                for index, child in enumerate(children):
                    if child.get("id") == node_id:
                        return children, index, parent
    raise ValueError(f"Unknown resume node: {node_id}")


def _validate_text(value: Any, label: str, *, required: bool = False, limit: int = MAX_FIELD_CHARS) -> None:
    if not isinstance(value, str):
        raise ValueError(f"{label} must be text.")
    if required and not value.strip():
        raise ValueError(f"{label} is required.")
    if len(value) > limit:
        raise ValueError(f"{label} is too long.")
    if any(ord(char) < 9 or 13 < ord(char) < 32 or 0xD800 <= ord(char) <= 0xDFFF for char in value):
        raise ValueError(f"{label} contains unsupported control characters.")


DESIGN_FIELDS = json.loads((Path(__file__).parent / "design.json").read_text())


def validate_formatting(value):
    if not isinstance(value, dict):
        raise ValueError("Resume formatting must be an object.")
    for key, item in value.items():
        rule = DESIGN_FIELDS.get(key)
        valid = False
        if rule:
            if rule.get("color"):
                valid = isinstance(item, str) and bool(re.fullmatch(r"#[0-9a-fA-F]{6}", item))
            elif "options" in rule:
                valid = isinstance(item, str) and item in rule["options"]
            else:
                valid = not isinstance(item, bool) and isinstance(item, (int, float)) and math.isfinite(item) and rule["min"] <= item <= rule["max"]
                if valid and rule.get("binary"):
                    valid = item in (0, 1)
        if not valid:
            raise ValueError(f"Invalid resume design setting: {key}.")
    return value


def resolve_design(presentation):
    roles = deepcopy(TEMPLATE_SPEC["typography"]["roles"])
    spacing = dict(TEMPLATE_SPEC["spacing"])
    page = dict(TEMPLATE_SPEC["page"])
    preset = TEMPLATE_SPEC.get("presets", {}).get(presentation.get("preset"), {})
    for name, values in preset.get("roles", {}).items():
        roles[name].update(values)
    spacing.update(preset.get("spacing", {}))
    raw = validate_formatting(presentation.get("format", {}))
    fmt = {key: rule["default"] for key, rule in DESIGN_FIELDS.items()}
    fmt.update(nameSize=roles["name"]["sizePt"], sectionGap=spacing["sectionBeforePt"], entryGap=spacing["entryBeforePt"], contactGap=spacing["contactBeforePt"])
    fmt["accentColor"] = {"ink": "#303030", "primary-blue": "#0B8ECC", "program-blue": "#203766", "corporate-slate": "#22384E", "orange": "#FF501A"}.get(presentation.get("accent"), "#303030")
    fmt.update(preset.get("format", {}))
    fmt.update(raw)
    for name, role in roles.items():
        role["font"] = fmt["font"]
        if name != "name":
            size_key = "contactSize" if name == "contact" else "sectionSize" if name == "sectionHeading" else "fontSize"
            role["sizePt"] = fmt[size_key]
            if "lineHeight" in raw or size_key in raw or "lineHeight" in preset.get("format", {}) or size_key in preset.get("format", {}):
                role["lineHeightPt"] = role["sizePt"] * fmt["lineHeight"]
    roles["name"].update(sizePt=fmt["nameSize"], lineHeightPt=fmt["nameSize"])
    overrides = {**preset.get("format", {}), **raw}
    for mark in ("bold", "italic", "underline", "strike"):
        key = "role" + mark.title()
        fmt[key] = int(bool(overrides[key])) if key in overrides else int(fmt["roleStyle"] == mark)
        roles["role"][mark] = bool(fmt[key])
    if fmt["paper"] == "a4":
        page.update(widthIn=210/25.4, heightIn=297/25.4)
    page.update(marginLeftIn=fmt["marginX"], marginRightIn=fmt["marginX"], marginTopIn=fmt["marginY"], marginBottomIn=fmt["marginY"])
    spacing.update(sectionBeforePt=fmt["sectionGap"], sectionAfterPt=fmt["sectionAfter"], entryBeforePt=fmt["entryGap"], contactBeforePt=fmt["contactGap"], roleToBulletsPt=fmt["roleGap"], bulletToBulletPt=fmt["bulletGap"], detailGapPt=fmt["detailGap"], bulletInsetPt=fmt["bulletIndent"], subBulletInsetPt=fmt["subBulletIndent"])
    if fmt["bulletStyle"] == "none":
        spacing["bulletInsetPt"] = 0
    if fmt["headerAlign"] == "auto":
        fmt["headerAlign"] = "left" if presentation.get("preset") == "wsp" else "center"
    return {"roles": roles, "spacing": spacing, "page": page, "format": fmt}


def display_date(text, style):
    if not style or style == "original":
        return text
    months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    def formatted(month, year, original):
        if not 1 <= month <= 12:
            return original
        return {"numeric": f"{month:02d}/{year}", "dotted": f"{month:02d}.{year}",
                "shortYear": f"{months[month-1][:3]} ’{year[-2:]}", "slash": f"{months[month-1][:3]}/{year}",
                "year": year, "short": f"{months[month-1][:3]} {year}"}.get(style, f"{months[month-1]} {year}")
    def replace(match):
        month, year = match.groups()
        index = next((i for i, value in enumerate(months) if month.lower() in {value.lower(), value[:3].lower()}), -1)
        return formatted(index + 1, year, match.group(0))
    text = re.sub(r"\b([A-Za-z]+)\.?\s+(\d{4})\b", replace, text)
    # Do not reinterpret ambiguous full dates such as 09/10/2026 or 2026-09-10.
    text = re.sub(r"(?<![\d/-])(\d{1,2})/(\d{4})(?![\d/-])", lambda m: formatted(int(m[1]), m[2], m[0]), text)
    return re.sub(r"(?<![\d/-])(\d{4})-(\d{2})(?![\d/-])", lambda m: formatted(int(m[2]), m[1], m[0]), text)


def display_entry_date(entry, fmt):
    text = entry.get("date", "")
    if entry.get("type") == "education" and fmt.get("educationCurrentDate") == "on":
        now = datetime.now()
        current = display_date(f"{now.month:02d}/{now.year}", "short" if fmt["dateStyle"] == "original" else fmt["dateStyle"])
        text = re.sub(r"\bPresent\b", current, text, flags=re.IGNORECASE)
    return display_date(text, fmt["dateStyle"])


def display_entries(entries, fmt):
    """Group a render-only view; canonical entry order and values remain untouched."""
    visible = [entry for entry in entries if not entry.get("hidden")]
    if fmt.get("experienceGrouping") != "organization":
        return visible
    result, groups = [], {}
    for entry in visible:
        organization = entry.get("organization", "").strip()
        if entry.get("type") != "experience" or not organization:
            result.append(entry)
            continue
        key = organization.lower()
        if key not in groups:
            groups[key] = {"type": "experience-group", "id": entry["id"], "organization": organization, "location": "", "entries": []}
            result.append(groups[key])
        groups[key]["entries"].append(entry)
    for group in groups.values():
        group["location"] = "; ".join(dict.fromkeys(entry.get("location", "").strip() for entry in group["entries"] if entry.get("location", "").strip()))
    return result


def bullet_marker(style, level, index=0):
    if style == "number":
        return f"{index+1}."
    if style == "none":
        return ""
    if level == 1:
        return "o"
    return {"square": "▪", "disc": "•", "circle": "○", "dash": "–"}.get(style, "▪")


def contact_delimiter(style):
    return {"bar": " | ", "dot": " • ", "dash": " – ", "diamond": " ◇ ", "floral": " ❖ ", "none": "   "}.get(style, " | ")


def display_name(text, style):
    if style == "upper":
        return text.upper()
    if style == "lower":
        return text.lower()
    if style == "capitalize":
        # Like CSS capitalize, retain internal capitals and apostrophes in names.
        result, initial = [], True
        for char in text:
            result.append(char.upper() if initial and char.isalpha() else char)
            if char.isalnum() or char == "_":
                initial = False
            elif char not in "'’" and not unicodedata.category(char).startswith("M"):
                initial = True
        return "".join(result)
    return text


def safe_inline_href(value):
    if not isinstance(value, str) or len(value) > 2048 or re.search(r"[\s\x00-\x1f\x7f]", value):
        return False
    if re.match(r"^https?://", value, re.I):
        try:
            return bool(urlsplit(value).hostname)
        except ValueError:
            return False
    return bool(re.fullmatch(r"mailto:[^@?]+@[^@?]+(?:\?[^\s]*)?", value, re.I))


def normalize_bullet_formatting(text, formatting):
    """Canonical runs use Unicode code point offsets; stale runs never style new text."""
    if (not isinstance(text, str) or len(text) > MAX_FIELD_CHARS
            or not isinstance(formatting, dict) or formatting.get("text") != text
            or set(formatting) - {"text", "runs", "align"}
            or not isinstance(formatting.get("align", "left"), str)
            or formatting.get("align", "left") not in {"left", "center", "right", "justify"}
            or not isinstance(formatting.get("runs"), list) or len(formatting["runs"]) > 1000):
        return None
    marks = ("bold", "italic", "underline", "strike")
    runs, previous_end = [], 0
    for run in formatting["runs"]:
        if (not isinstance(run, dict) or set(run) - {"start", "end", "href", *marks}
                or type(run.get("start")) is not int or type(run.get("end")) is not int
                or not previous_end <= run["start"] < run["end"] <= len(text)
                or any(mark in run and not isinstance(run[mark], bool) for mark in marks)
                or ("href" in run and not safe_inline_href(run["href"]))):
            return None
        value = {"start": run["start"], "end": run["end"]}
        value.update({mark: True for mark in marks if run.get(mark)})
        if run.get("href"):
            value["href"] = run["href"]
        if len(value) > 2:
            runs.append(value)
        previous_end = run["end"]
    return {"text": text, "runs": runs, "align": formatting.get("align", "left")}


def bullet_inline_parts(bullet):
    text = bullet.get("text", "")
    formatting = normalize_bullet_formatting(text, bullet.get("formatting"))
    offset = 0
    for run in (formatting or {}).get("runs", []):
        if run["start"] > offset:
            yield text[offset:run["start"]], {}
        yield text[run["start"]:run["end"]], run
        offset = run["end"]
    if offset < len(text):
        yield text[offset:], {}


def validate_json_metadata(value: Any) -> None:
    """Reject executable object keys and non-JSON values without dropping future metadata."""
    if isinstance(value, dict):
        for key, child in value.items():
            if not isinstance(key, str) or key in {"__proto__", "prototype", "constructor"}:
                raise ValueError("Unsafe JSON metadata key.")
            validate_json_metadata(child)
    elif isinstance(value, list):
        for child in value:
            validate_json_metadata(child)
    elif isinstance(value, float) and not math.isfinite(value):
        raise ValueError("JSON metadata numbers must be finite.")
    elif value is not None and not isinstance(value, (str, int, float, bool)):
        raise ValueError("Metadata must be JSON values.")


def validate_resume(resume: Any) -> dict[str, Any]:
    if not isinstance(resume, dict):
        raise ValueError("Resume must be a JSON object.")
    validate_json_metadata(resume)
    if type(resume.get("schemaVersion")) is not int or resume.get("schemaVersion") != SCHEMA_VERSION:
        raise ValueError(f"Unsupported resume schema version. Expected {SCHEMA_VERSION}.")
    _validate_text(resume.get("id"), "Resume id", required=True)
    _validate_text(resume.get("title"), "Resume title", required=True)
    if not isinstance(resume.get("sections"), list):
        raise ValueError("Resume sections must be a list.")
    if not isinstance(resume.get("target", {}), dict):
        raise ValueError("Resume target must be an object.")

    for key in ("kind", "createdAt", "updatedAt"):
        _validate_text(resume.get(key), key, required=True)
    if resume.get("baseResumeId") is not None:
        _validate_text(resume["baseResumeId"], "baseResumeId", required=True)
    if type(resume.get("revision")) is not int or resume["revision"] < 0:
        raise ValueError("Resume revision must be a nonnegative integer.")
    for key in ("role", "company", "jobText"):
        _validate_text(resume.get("target", {}).get(key, ""), key, limit=LIMITS["maxJobTextChars"] if key == "jobText" else MAX_FIELD_CHARS)
    if resume.get("target", {}).get("field", "finance") not in {"finance", "marketing", "design", "software"}:
        raise ValueError("Resume field must be finance, marketing, design or software.")
    source = resume.get("source")
    if not isinstance(source, dict) or not isinstance(source.get("needsReview"), bool):
        raise ValueError("Resume source is malformed.")
    _validate_text(source.get("kind"), "Source kind", required=True)
    _validate_text(source.get("label"), "Source label")
    if "sha256" in source or "sizeBytes" in source:
        if not isinstance(source.get("sha256"), str) or not re.fullmatch(r"[0-9a-fA-F]{64}", source["sha256"]) or type(source.get("sizeBytes")) is not int or not 1 <= source["sizeBytes"] <= LIMITS["maxImportSourceBytes"]:
            raise ValueError("Resume source provenance is malformed.")
    # Parts the importer couldn't read: contact or a section, with a short plain reason. A malformed list is
    # rejected; an entry for a deleted section, or a repeat, is dropped so it can never block a save.
    unread = source.get("unread", [])
    if not isinstance(unread, list) or len(unread) > 20 or any(not isinstance(item, dict) or set(item) != {"part", "reason"} or not isinstance(item["part"], str) for item in unread):
        raise ValueError("Resume source unread parts are malformed.")
    for item in unread:
        _validate_text(item["reason"], "Unread reason", required=True, limit=200)
    if unread:
        parts = {"contact", *(section.get("id") for section in resume["sections"] if isinstance(section, dict) and isinstance(section.get("id"), str))}
        source["unread"] = [item for index, item in enumerate(unread) if item["part"] in parts and item["part"] not in {seen["part"] for seen in unread[:index]}]
    flags = resume.get("reviewFlags", [])
    if not isinstance(flags, list):
        raise ValueError("Resume review flags must be a list.")
    for flag in flags:
        if not isinstance(flag, dict):
            raise ValueError("Resume review flag is malformed.")
        for key in ("id", "severity", "message"):
            _validate_text(flag.get(key), "Review flag " + key, required=True)

    presentation = resume.get("presentation", {})
    if not isinstance(presentation, dict):
        raise ValueError("Resume presentation must be an object.")
    for key, choices in (("preset", {"classic", "wsp", "compact", "modern", "workday"}), ("accent", {"ink", "primary-blue", "program-blue", "corporate-slate", "orange"})):
        if key in presentation and (not isinstance(presentation[key], str) or presentation[key] not in choices):
            raise ValueError("Resume presentation " + key + " is invalid.")
    validate_formatting(presentation.get("format", {}))

    seen: set[str] = set()
    if any(not isinstance(section, dict) for section in resume["sections"]):
        raise ValueError("Resume sections must contain objects.")
    for count, (node, parent) in enumerate(iter_nodes(resume), 1):
        if count > MAX_RESUME_NODES:
            raise ValueError(f"Resume has more than {MAX_RESUME_NODES} nodes.")
        node_id = node.get("id")
        _validate_text(node_id, "Node id", required=True)
        if node_id in seen:
            raise ValueError(f"Duplicate resume node id: {node_id}")
        seen.add(node_id)
        node_type = node.get("type")
        if node_type not in EDITABLE_FIELDS and parent is not None:
            raise ValueError(f"Unsupported resume node type: {node_type}")
        if parent is None and node_type not in {"personal", "education", "experience", "skills"}:
            raise ValueError(f"Unsupported section type: {node_type}")
        if not isinstance(node.get("hidden", False), bool):
            raise ValueError(f"Node {node_id} hidden state must be true or false.")
        fields = EDITABLE_FIELDS["section"] if parent is None else EDITABLE_FIELDS.get(node_type, ())
        for field in fields:
            _validate_text(node.get(field, ""), f"{node_id}.{field}")
        if node_type == "bullet" and node.get("level", 0) not in {0, 1}:
            raise ValueError(f"{node_id}.level must be 0 or 1.")
        if "formatting" in node:
            formatting = node["formatting"]
            # A candidate may retain old ranges after AI rewrites; rendering ignores them.
            if node_type != "bullet" or not isinstance(formatting, dict) or normalize_bullet_formatting(formatting.get("text"), formatting) is None:
                raise ValueError(f"{node_id}.formatting is invalid.")
        if "targetLines" in node:
            target_lines = node["targetLines"]
            if node_type != "bullet":
                raise ValueError(f"{node_id}.targetLines is only supported for bullets.")
            if isinstance(target_lines, bool) or not isinstance(target_lines, int) or not 1 <= target_lines <= 6:
                raise ValueError(f"{node_id}.targetLines must be an integer from 1 to 6.")
        if "targetCharacters" in node:
            target_characters = node["targetCharacters"]
            if node_type != "bullet":
                raise ValueError(f"{node_id}.targetCharacters is only supported for bullets.")
            if isinstance(target_characters, bool) or not isinstance(target_characters, int) or not 1 <= target_characters <= LIMITS["maxTargetCharacters"]:
                raise ValueError(f"{node_id}.targetCharacters must be an integer from 1 to 500.")
        if "fitMode" in node and (node_type != "bullet" or node["fitMode"] not in {"lines", "characters"}):
            raise ValueError(f"{node_id}.fitMode must be lines or characters on a bullet.")
        if parent is None:
            allowed_children = {"entries": {"personal": {"personal"}, "education": {"education"}, "experience": {"experience", "transaction"}, "skills": {"labeled"}}[node_type]}
        elif node_type == "experience":
            allowed_children = {"bullets": {"bullet", "transaction"}}
        elif node_type == "transaction":
            allowed_children = {"bullets": {"bullet"}}
        elif node_type == "education":
            allowed_children = {"details": {"detail"}}
        else:
            allowed_children = {}
        for key in CHILD_KEYS[1:]:
            if key not in node:
                continue
            if not isinstance(node[key], list):
                raise ValueError(f"{node_id}.{key} must be a list.")
            if key not in allowed_children or any(not isinstance(child, dict) or child.get("type") not in allowed_children[key] for child in node[key]):
                raise ValueError(f"{node_id}.{key} contains an unsupported child. Transaction groups cannot contain other groups.")
    return resume


def editable_fields(resume: dict[str, Any]) -> list[dict[str, str]]:
    fields: list[dict[str, str]] = []
    for node, parent in iter_nodes(resume):
        names = EDITABLE_FIELDS["section"] if parent is None else EDITABLE_FIELDS.get(node.get("type"), ())
        for field in names:
            fields.append(
                {
                    "nodeId": node["id"],
                    "field": field,
                    "label": field.replace("_", " ").title(),
                    "value": node.get(field, ""),
                    "nodeType": node.get("type", "section"),
                }
            )
    return fields


def text_fragments(resume: dict[str, Any], *, visible_only: bool = True) -> list[dict[str, str]]:
    fragments: list[dict[str, str]] = []
    visible = visible_node_ids(resume) if visible_only else None
    for item in editable_fields(resume):
        if visible is not None and item["nodeId"] not in visible:
            continue
        text = item["value"].strip()
        if text:
            fragments.append({"nodeId": item["nodeId"], "field": item["field"], "text": text})
    return fragments


def flattened_text(resume: dict[str, Any]) -> str:
    return "\n".join(fragment["text"] for fragment in text_fragments(resume))


def source_hash(
    resume: dict[str, Any],
    node_id: str,
    field: str,
    evidence: str = "",
    job_text: str = "",
    target_lines: int | None = None,
) -> str:
    node, _ = find_node(resume, node_id)
    payload = {
        "resumeId": resume["id"],
        "revision": resume.get("revision", 0),
        "nodeId": node_id,
        "field": field,
        "value": node.get(field, ""),
        "presentation": resume.get("presentation", {}),
        "evidence": evidence,
        "jobText": job_text,
    }
    if target_lines is not None:
        payload["targetLines"] = target_lines
    raw = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(raw).hexdigest()


def intake_source_hash(resume: dict[str, Any], source_text: str, target_ids: list[str] | None = None) -> str:
    """Bind batch intake to the complete resume, exact notes, and canonical target set."""
    validate_resume(resume)
    if not isinstance(source_text, str):
        raise ValueError("Intake source text must be text.")
    if target_ids is None:
        target_ids = []
    if not isinstance(target_ids, list) or not all(isinstance(item, str) for item in target_ids):
        raise ValueError("Intake target IDs must be a list of text IDs.")
    payload = {
        "schemaVersion": "intake-source-1",
        "resume": resume,
        "sourceText": source_text,
        "targetIds": sorted(set(target_ids)),
    }
    raw = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(raw).hexdigest()


def evidence_for_target(resume: dict[str, Any], node_id: str) -> list[dict[str, str]]:
    node, parent = find_node(resume, node_id)
    sources: list[dict[str, str]] = []
    for candidate in (node, parent, activity_owner(resume, node_id)):
        if not candidate:
            continue
        for field, value in candidate.items():
            if isinstance(value, str) and field not in {"id", "type"} and value.strip():
                sources.append({"id": f"{candidate['id']}:{field}", "text": value.strip()})
        for bullet in visible_bullets(candidate):
            if bullet.get("text", "").strip():
                sources.append({"id": f"{bullet['id']}:text", "text": bullet["text"].strip()})
    deduped: dict[str, dict[str, str]] = {source["id"]: source for source in sources}
    return list(deduped.values())


STRONG_VERBS = {
    "analyzed", "built", "created", "developed", "established", "evaluated", "executed",
    "generated", "implemented", "improved", "integrated", "led", "managed", "modeled",
    "negotiated", "optimized", "prepared", "presented", "researched", "screened", "supported",
    "translated", "worked",
}
WEAK_PHRASES = ("responsible for", "helped with", "worked on", "duties included", "tasked with", "involved in")


def _near_duplicates(nodes: list[dict], min_length: int) -> list[dict]:
    """Bullets that repeat an earlier one at 84%+ text similarity. Each later bullet stops at its first match and
    cheap upper bounds run before the full ratio, so long drafts stay fast."""
    texts = [re.sub(r"\W+", " ", node["text"].lower()).strip() for node in nodes]
    matcher, found = SequenceMatcher(None), []
    for index, right in enumerate(texts):
        if len(right) < min_length:
            continue
        matcher.set_seq2(right)
        for left in texts[:index]:
            if len(left) < min_length:
                continue
            matcher.set_seq1(left)
            if left == right or matcher.real_quick_ratio() >= 0.84 and matcher.quick_ratio() >= 0.84 and matcher.ratio() >= 0.84:
                found.append(nodes[index])
                break
    return found


def _issue(rule: str, severity: str, node_id: str, field: str, title: str, message: str, suggestion: str, penalty: int, *, safe: bool = False) -> dict[str, Any]:
    return {
        "id": f"{rule}:{node_id}:{field}",
        "rule": rule,
        "severity": severity,
        "nodeId": node_id,
        "field": field,
        "title": title,
        "message": message,
        "suggestion": suggestion,
        "penalty": penalty,
        "safeToAutoFix": safe,
    }


US_STATE_ABBREVIATIONS = {
    "alabama": "AL", "alaska": "AK", "arizona": "AZ", "arkansas": "AR", "california": "CA", "colorado": "CO",
    "connecticut": "CT", "delaware": "DE", "florida": "FL", "georgia": "GA", "hawaii": "HI", "idaho": "ID",
    "illinois": "IL", "indiana": "IN", "iowa": "IA", "kansas": "KS", "kentucky": "KY", "louisiana": "LA",
    "maine": "ME", "maryland": "MD", "massachusetts": "MA", "michigan": "MI", "minnesota": "MN", "mississippi": "MS",
    "missouri": "MO", "montana": "MT", "nebraska": "NE", "nevada": "NV", "new hampshire": "NH", "new jersey": "NJ",
    "new mexico": "NM", "new york": "NY", "north carolina": "NC", "north dakota": "ND", "ohio": "OH", "oklahoma": "OK",
    "oregon": "OR", "pennsylvania": "PA", "rhode island": "RI", "south carolina": "SC", "south dakota": "SD", "tennessee": "TN",
    "texas": "TX", "utah": "UT", "vermont": "VT", "virginia": "VA", "washington": "WA", "west virginia": "WV",
    "wisconsin": "WI", "wyoming": "WY", "district of columbia": "DC", "american samoa": "AS", "guam": "GU",
    "northern mariana islands": "MP", "puerto rico": "PR", "u.s. virgin islands": "VI", "us virgin islands": "VI", "virgin islands": "VI",
}
US_STATE_NAMES = {}
for name, abbreviation in US_STATE_ABBREVIATIONS.items():
    US_STATE_NAMES.setdefault(abbreviation, name.title())
US_STATE_ABBREVIATIONS.update({value.lower(): value for value in US_STATE_ABBREVIATIONS.values()})
HORIZONTAL_WHITESPACE_CHARS = " \t\u00a0\u1680\u2000-\u200a\u202f\u205f\u3000"
HORIZONTAL_TRIM_CHARS = " \t\u00a0\u1680" + "".join(chr(code) for code in range(0x2000, 0x200B)) + "\u202f\u205f\u3000"
HORIZONTAL_WHITESPACE = re.compile(rf"[{HORIZONTAL_WHITESPACE_CHARS}]+")
MONTH_PATTERN = r"(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)"
DATE_PART_PATTERN = rf"(?:{MONTH_PATTERN}\.?[{HORIZONTAL_WHITESPACE_CHARS}]+\d{{4}}|\d{{4}})"
DATE_RANGE = re.compile(rf"^(?P<start>{DATE_PART_PATTERN})[{HORIZONTAL_WHITESPACE_CHARS}]*(?P<separator>-|–|—|to)[{HORIZONTAL_WHITESPACE_CHARS}]*(?P<end>{DATE_PART_PATTERN}|Present)$", re.I)
MONTH_TOKEN = re.compile(rf"\b({MONTH_PATTERN})\.?\b", re.I)
ABBREVIATED_MONTHS = {"jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec"}


def _normalize_horizontal_whitespace(value: str) -> str:
    return HORIZONTAL_WHITESPACE.sub(" ", value).strip(HORIZONTAL_TRIM_CHARS)


def _normalized_location(value: str) -> str | None:
    normalized = _normalize_horizontal_whitespace(value)
    if normalized.lower() == "remote":
        return None
    match = re.fullmatch(r"(?P<city>[A-Za-z][A-Za-z .'-]*),\s*(?P<state>[A-Za-z ]+)", normalized)
    if not match:
        return None
    city = match["city"].strip()
    state = US_STATE_ABBREVIATIONS.get(match["state"].strip().lower())
    if not state:
        return None
    if city.lower() in {"new york city", "nyc"} and state == "NY":
        city = "New York"
    return f"{city}, {state}"


def _normalized_date_range(value: str) -> str | None:
    normalized = _normalize_horizontal_whitespace(value)
    match = DATE_RANGE.fullmatch(normalized)
    if not match:
        return None
    return f"{match['start']} – {match['end']}"


def _visible_editable_items(resume: dict[str, Any]) -> list[dict[str, str]]:
    items: list[dict[str, str]] = []
    stack = [(section, None, False) for section in reversed(resume.get("sections", []))]
    while stack:
        node, parent, ancestor_hidden = stack.pop()
        hidden = ancestor_hidden or node.get("hidden", False)
        if not hidden:
            fields = EDITABLE_FIELDS["section"] if parent is None else EDITABLE_FIELDS.get(node.get("type"), ())
            items.extend({"nodeId": node["id"], "field": field, "value": node.get(field, ""), "nodeType": node.get("type", "section")} for field in fields)
        for key in CHILD_KEYS[1:]:
            children = node.get(key, [])
            if isinstance(children, list):
                stack.extend((child, node, hidden) for child in reversed(children) if isinstance(child, dict))
    return items


def _consistency_finding(rule: str, item: dict[str, str], message: str, value: str | None = None) -> dict[str, Any]:
    finding = {
        "id": f"{rule}:{item['nodeId']}:{item['field']}",
        "rule": rule,
        "nodeId": item["nodeId"],
        "field": item["field"],
        "message": message,
        "safeToAutoFix": value is not None,
    }
    if value is not None:
        finding["fix"] = {"type": "replace-field", "expectedValue": item["value"], "value": value}
    return finding


def consistency_analysis(resume: dict[str, Any]) -> dict[str, Any]:
    items = _visible_editable_items(resume)
    findings: list[dict[str, Any]] = []
    date_items: list[dict[str, str]] = []
    bullet_items: list[dict[str, str]] = []
    locations = []
    for item in items:
        if item["field"] != "location":
            continue
        normalized = _normalized_location(item["value"])
        if normalized:
            state = _normalize_horizontal_whitespace(item["value"]).rsplit(",", 1)[1].strip()
            style = "abbreviated" if len(state) == 2 else "full"
            locations.append((item, normalized.rsplit(", ", 1)[1], style))
    styles = [style for _, _, style in locations]
    location_fixes = {}
    if len(set(styles)) > 1:
        # Match the visible majority; a tie follows the first visible location.
        preferred = max(dict.fromkeys(styles), key=styles.count)
        for item, abbreviation, style in locations:
            if style == preferred:
                continue
            city = _normalize_horizontal_whitespace(item["value"]).rsplit(",", 1)[0].strip()
            state = abbreviation if preferred == "abbreviated" else US_STATE_NAMES[abbreviation]
            location_fixes[item["nodeId"]] = (f"{city}, {state}", preferred)

    ranges = [DATE_RANGE.fullmatch(_normalize_horizontal_whitespace(item["value"]))
              for item in items if item["field"] == "date"]
    separators = [match["separator"] for match in ranges if match]
    preferred_separator = max(dict.fromkeys(separators), key=separators.count) if separators else None

    for item in items:
        value = item["value"]
        if item["field"] == "location":
            if item["nodeId"] in location_fixes:
                normalized, preferred = location_fixes[item["nodeId"]]
                convention = "state abbreviations" if preferred == "abbreviated" else "full state names"
                findings.append(_consistency_finding("location-format", item, f"State names mix full names and abbreviations. Match the {convention} used elsewhere.", normalized))
            else:
                normalized = _normalize_horizontal_whitespace(value)
                if normalized != value:
                    findings.append(_consistency_finding("horizontal-whitespace", item, "Use single horizontal spaces.", normalized))
            continue
        if item["field"] == "date":
            date_items.append(item)
            match = DATE_RANGE.fullmatch(_normalize_horizontal_whitespace(value))
            if match and match["separator"] != preferred_separator:
                normalized = f"{match['start']} {preferred_separator} {match['end']}"
                findings.append(_consistency_finding("date-range-separator", item, "Date ranges use different separators. Match the separator used elsewhere.", normalized))
            else:
                normalized = _normalize_horizontal_whitespace(value)
                if normalized != value:
                    findings.append(_consistency_finding("horizontal-whitespace", item, "Use single horizontal spaces.", normalized))
            continue
        if item["nodeType"] == "bullet" and item["field"] == "text":
            bullet_items.append(item)
        normalized = _normalize_horizontal_whitespace(value)
        if normalized != value:
            findings.append(_consistency_finding("horizontal-whitespace", item, "Use single horizontal spaces.", normalized))

    month_styles = {
        "abbreviated" if token.group(1).lower() in ABBREVIATED_MONTHS else "full"
        for item in date_items
        for token in MONTH_TOKEN.finditer(_normalize_horizontal_whitespace(item["value"]))
        if token.group(1).lower() != "may"
    }
    if len(month_styles) > 1:
        for item in date_items:
            if any(token.group(1).lower() in ABBREVIATED_MONTHS for token in MONTH_TOKEN.finditer(_normalize_horizontal_whitespace(item["value"]))):
                findings.append(_consistency_finding("mixed-month-style", item, "Date month styles are mixed; review and choose one style."))

    terminal_styles = [re.search(r"([.!?])$", _normalize_horizontal_whitespace(item["value"])) for item in bullet_items]
    terminal_values = [match.group(1) if match else "none" for match in terminal_styles]
    if len(set(terminal_values)) > 1:
        counts = {style: terminal_values.count(style) for style in set(terminal_values)}
        dominant = max(counts, key=lambda style: (counts[style], -terminal_values.index(style)))
        for item, style in zip(bullet_items, terminal_values):
            if style != dominant:
                findings.append(_consistency_finding("mixed-bullet-terminal-punctuation", item, "Visible bullets use mixed terminal punctuation; review and choose one style."))

    findings.sort(key=lambda finding: (finding["rule"], finding["nodeId"], finding["field"]))
    safe_count = sum(finding["safeToAutoFix"] for finding in findings)
    return {
        "rulesetVersion": "resume-consistency-2",
        "summary": f"{len(findings)} finding{'s' if len(findings) != 1 else ''}: {safe_count} safe to auto-fix, {len(findings) - safe_count} require review.",
        "findings": findings,
    }


def snapshot_hash(resume: dict[str, Any]) -> str:
    return hashlib.sha256(json.dumps(resume, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("utf-8")).hexdigest()


def limited_bullet_detail(text: str) -> bool:
    """Conservative screening for task fragments, not verification of achievements."""
    words = text.split()
    vague = any(re.search(rf"\b{re.escape(phrase)}\b", text, re.I) for phrase in WEAK_PHRASES)
    # A short, specific qualitative result is valid; numbers are not mandatory.
    context = re.search(r"\d|\b(?:one|two|three|four|five|six|seven|eight|nine|ten|to|for|by|using|through|across|reduced|improved|enabled|saved)\b", text, re.I)
    return (vague and len(words) < 12) or (len(words) < 9 and not context)


CHECKLIST_HEURISTICS = {
    "short-bullet", "weak-opening", "weak-phrase", "duplicate-bullet",
    "limited-bullet-detail", "degree-capitalization", "honors-capitalization",
    "profile-section", "redundant-modeling-section", "transaction-context",
    # Typography is a review item: parse problems cost points through the ATS read-back instead.
    "bullet-right-edge", "informal-present",
}
# This catalog accounts for the existing rules; it does not introduce a second score.
CHECKLIST_RULES = (
    ("missing-personal", "contact", "Personal information section", "always"),
    ("missing-name", "contact", "Name provided", "personal"),
    ("missing-email", "contact", "Email provided", "personal"),
    ("invalid-email", "contact", "Email format", "email"),
    ("missing-phone", "contact", "Phone provided", "personal"),
    ("invalid-phone", "contact", "Phone digit count", "phone"),
    ("invalid-name-content", "contact", "Name field contains a name", "name"),
    ("missing-location", "contact", "City or region provided", "personal"),
    ("missing-linkedin", "contact", "LinkedIn profile provided (Wall Street Prep convention)", "personal"),
    ("experience-bullet-count", "structure", "At most five main bullets per role (Wall Street Prep convention)", "experience"),
    ("leadership-structure", "structure", "Leadership has roles, dates and evidence bullets", "leadership"),
    ("empty-transaction", "structure", "Transaction entries contain evidence", "transactions"),
    ("transaction-context", "review", "Transactions are attributed to the relevant role", "transactions"),
    ("profile-section", "review", "Profile or summary earns its space", "sections"),
    ("redundant-modeling-section", "review", "Modeling details do not repeat skills or experience", "sections"),
    ("missing-section-title", "structure", "Visible sections have titles", "sections"),
    ("missing-education-section", "structure", "Education section", "always"),
    ("missing-education-organization", "structure", "Education institutions provided", "education"),
    ("missing-education-degree", "structure", "Education degrees provided", "education"),
    ("missing-education-date", "structure", "Education dates provided", "education"),
    ("missing-experience-section", "structure", "Professional experience section", "always"),
    ("missing-experience-organization", "structure", "Experience organizations provided", "experience"),
    ("missing-experience-role", "structure", "Experience roles provided", "experience"),
    ("missing-experience-date", "structure", "Experience dates provided", "experience"),
    ("informal-present", "review", "Current roles end in “Present”", "experience"),
    ("date-order", "structure", "Date ranges run forward", "experience"),
    ("year-only-date", "structure", "Role dates show months", "experience"),
    ("two-digit-year", "structure", "Dates show four-digit years", "dates"),
    ("missing-experience-bullets", "structure", "Started roles include evidence bullets", "started-experience"),
    ("missing-skills", "structure", "Skills provided", "always"),
    ("placeholder-content", "structure", "No unfinished placeholders", "text"),
    ("unplaced-import-content", "structure", "Imported text is placed", "import"),
    ("page-overflow", "presentation", "Page fit", "page"),
    ("two-page-resume", "presentation", "Length fits your experience", "page"),
    ("long-bullet", "presentation", "Rendered bullet line limits", "bullet-lines"),
    ("bullet-right-edge", "presentation", "Bullets end on a full line", "bullet-layouts"),
    ("first-person", "language", "Bullets omit first-person pronouns", "bullets"),
    ("weak-opener", "language", "Bullets open with your own action", "bullets"),
    ("vague-wording", "language", "Bullets name the work", "bullets"),
    ("no-result", "language", "Bullets show scale or results", "bullets"),
    ("no-finance-work", "language", "Roles show finance work", "experience"),
    ("summary-fluff", "language", "No generic self-descriptions", "text"),
    ("skills-stuffing", "language", "Focused skills list without repeats", "text"),
    ("references-line", "language", "No references line", "text"),
    ("personal-details", "language", "No date of birth, nationality or marital status", "text"),
    ("space-before-punctuation", "language", "Punctuation spacing", "text"),
    ("degree-capitalization", "language", "Official degree capitalization review", "education"),
    ("honors-capitalization", "language", "Official honor capitalization review", "text"),
    ("location-format", "consistency", "Consistent location convention", "locations"),
    ("date-range-separator", "consistency", "Consistent date range separators", "dates"),
    ("mixed-month-style", "consistency", "Consistent month style", "dates"),
    ("mixed-bullet-terminal-punctuation", "consistency", "Consistent bullet punctuation", "bullets"),
    ("short-bullet", "review", "Brief bullet detail review", "bullets"),
    ("weak-opening", "review", "Opening action review", "bullets"),
    ("weak-phrase", "review", "Responsibility wording review", "bullets"),
    ("duplicate-bullet", "review", "Possible repeated evidence review", "bullets"),
    ("limited-bullet-detail", "review", "Experience detail review", "experience"),
    ("readiness-ceiling", "structure", "Structural score cap", "cap"),
)


def _resume_checklist(resume: dict[str, Any], issues: list[dict], page_fit: dict | None,
                      bullet_lines: dict[str, int] | None, today: date, bullet_layouts: dict) -> list[dict[str, Any]]:
    visible_ids = visible_node_ids(resume)
    nodes = [node for node, _ in iter_nodes(resume) if node["id"] in visible_ids]
    sections = [section for section in resume["sections"] if not section.get("hidden")]
    personal = next((node for node in nodes if node.get("type") == "personal" and "name" in node), None)
    education = [node for node in nodes if node.get("type") == "education" and "organization" in node]
    experiences = [node for node in nodes if node.get("type") == "experience" and "role" in node]
    bullets = [node for node in nodes if node.get("type") == "bullet" and node.get("text", "").strip()]
    fragments = text_fragments(resume)
    fields = _visible_editable_items(resume)
    applicable = {
        "always": True, "personal": personal is not None, "sections": bool(sections),
        "email": bool(personal and personal.get("email", "").strip()),
        "phone": bool(personal and personal.get("phone", "").strip()),
        "name": bool(personal and personal.get("name", "").strip()),
        "education": bool(education), "experience": bool(experiences),
        "started-experience": any(not experience_starts_in_future(node, today) for node in experiences),
        "text": bool(fragments), "bullets": bool(bullets), "bullet-lines": bool(bullets),
        "bullet-layouts": bool(bullets),
        "leadership": any(re.search(r"leadership|extracurricular|activities", section["title"], re.I) for section in sections),
        "transactions": any(node.get("type") == "transaction" for node in nodes),
        "locations": sum(bool(item["value"].strip()) for item in fields if item["field"] == "location") > 1,
        "dates": sum(bool(item["value"].strip()) for item in fields if item["field"] == "date") > 1,
        "import": resume.get("source", {}).get("kind") in {"pdf-import", "docx-import", "pasted-text"},
        "page": True, "cap": False,
    }
    checks = []
    for rule_id, category, title, scope in CHECKLIST_RULES:
        findings = [issue for issue in issues if issue["rule"] == rule_id]
        heuristic = rule_id in CHECKLIST_HEURISTICS
        status = "needs-review" if findings and heuristic else "needs-work" if findings else "pass" if applicable[scope] else "not-applicable"
        # An absent screen signal is not a semantic pass. AI checks below assess meaning.
        if heuristic and not findings:
            status = "not-applicable"
        if not findings and scope == "page" and (not isinstance(page_fit, dict) or type(page_fit.get("blocking")) is not bool or page_fit.get("status") not in {None, "verified", "overflow"}):
            status = "not-checked"
        if not findings and scope == "bullet-lines" and bullets and (bullet_lines is None or any(node["id"] not in bullet_lines for node in bullets)):
            status = "not-checked"
        if scope == "bullet-layouts" and any(node["id"] not in bullet_layouts for node in bullets):
            status = "not-checked"
        first = findings[0] if findings else {}
        message = first.get("message") or {
            "pass": "All applicable visible fields satisfy this rule.",
            "not-applicable": "No matching review signal." if heuristic else "This check does not apply to the current visible content.",
            "not-checked": "Current rendered measurements are needed to complete this check.",
        }.get(status, "Review the cited fields.")
        if len(findings) > 1:
            message = f"{len(findings)} visible fields need attention. {message}"
        units = [{
            "id": issue["id"], "ruleId": rule_id, "nodeId": issue["nodeId"], "field": issue["field"],
            "status": issue["status"], "message": issue["message"], "suggestion": issue["suggestion"],
            "pointEffect": issue["pointEffect"], "action": issue.get("action", ""), "sectionType": issue.get("sectionType", ""),
            "evidence": [{"nodeId": issue["nodeId"], "field": issue["field"],
                          "quote": issue["evidence"]["value"] if isinstance(issue["evidence"]["value"], str) else ""}],
        } for issue in findings]
        checks.append({
            "id": rule_id, "ruleId": rule_id, "category": category, "title": title,
            "status": status, "evaluator": "heuristic" if heuristic else "rule", "scored": not heuristic,
            "severity": first.get("severity", "none"),
            "pointEffect": sum(issue["pointEffect"] for issue in findings),
            "message": message, "suggestion": first.get("suggestion", ""),
            "nodeId": first.get("nodeId", ""), "field": first.get("field", ""),
            "action": first.get("action", ""), "sectionType": first.get("sectionType", ""), "units": units,
            "evidence": [{"nodeId": issue["nodeId"], "field": issue["field"], "quote": issue["evidence"]["value"]}
                         for issue in findings if isinstance(issue["evidence"]["value"], str)],
        })
    for rule_id, title in (("ai-content", "Content completeness and relevance"), ("ai-clarity", "Specific actions and contributions"),
                           ("ai-evidence", "Supported purpose, scope or outcomes"), ("ai-presentation", "Visual readability"),
                           ("ai-role-fit", "Fit to the supplied job description")):
        applicable_ai = rule_id != "ai-role-fit" or bool(resume.get("target", {}).get("jobText", "").strip())
        checks.append({
            "id": rule_id, "ruleId": rule_id, "category": "ai", "title": title,
            "status": "not-checked" if applicable_ai else "not-applicable", "evaluator": "ai", "scored": False,
            "severity": "none",
            "pointEffect": 0, "message": "Run an AI assessment to review this check against the current resume." if applicable_ai else "Add a job description to assess fit.",
            "suggestion": "", "nodeId": "", "field": "", "evidence": [],
        })
    return checks


def unread_parts(resume: dict[str, Any]) -> dict[str, str]:
    return {item["part"]: item["reason"] for item in resume.get("source", {}).get("unread", [])}


def not_scored_reason(resume: dict[str, Any]) -> str | None:
    """Unread contact or an unread education/experience section withholds the score instead of charging it as absent.
    A section is core by its type or its heading (an Experience heading whose lines were kept as rows)."""
    from resume_import import heading_kind  # resume_import imports this module
    core = {"contact"} | {section["id"] for section in resume["sections"]
                          if {section["type"], heading_kind(section.get("title", ""))} & {"education", "experience"}}
    return next((reason for part, reason in unread_parts(resume).items() if part in core), None)


def analyze_resume(resume: dict[str, Any], *, page_fit: dict | None = None, bullet_lines: dict[str, int] | None = None, bullet_layouts: dict | None = None, as_of: date | str | None = None) -> dict[str, Any]:
    validate_resume(resume)
    today = date.fromisoformat(as_of) if isinstance(as_of, str) else as_of or date.today()
    if type(today) is not date:
        raise ValueError("The assessment date must be a date or ISO date string.")
    # Only successful current measurements can establish a layout pass or failure.
    if (not isinstance(page_fit, dict) or type(page_fit.get("blocking")) is not bool
            or (page_fit.get("status") is not None
                and page_fit.get("status") != ("overflow" if page_fit["blocking"] else "verified"))):
        page_fit = None
    bullet_lines = {node_id: lines for node_id, lines in (bullet_lines.items() if isinstance(bullet_lines, dict) else [])
                    if type(lines) in {int, float} and (type(lines) is int or math.isfinite(lines)) and lines > 0}
    # Measurements come from the PDF renderer or the server-owned HTML capture,
    # not a text-length guess. Unavailable/invalid geometry never passes.
    bullet_layouts = {node_id: layout for node_id, layout in (bullet_layouts.items() if isinstance(bullet_layouts, dict) else [])
                      if isinstance(layout, dict) and layout.get("measurable") is True
                      and all(type(layout.get(key)) in {int, float} and math.isfinite(layout[key])
                              for key in ("rightEdgeGapPt", "lastLineGapPt", "availableWidthPt", "lastLineAdvancePt"))
                      and layout["availableWidthPt"] > 0 and layout["lastLineAdvancePt"] > 0
                      and abs(layout["availableWidthPt"] - layout["lastLineAdvancePt"] - layout["lastLineGapPt"]) <= .05
                      and type(layout.get("lines")) is int and layout["lines"] > 0
                      and layout["lines"] == bullet_lines.get(node_id)
                      and all(type(layout.get(key)) is bool for key in ("horizontalOverflow", "forcedWordBreak"))}
    issues: list[dict[str, Any]] = []
    sections = [section for section in resume["sections"] if not section.get("hidden")]

    def missing_section_issue(rule: str, severity: str, kind: str, label: str, message: str, penalty: int) -> dict[str, Any]:
        existing = next((section for section in sections if section["type"] == kind), None)
        issue = _issue(rule, severity, existing["id"] if existing else "", "entries",
                       f"{label} needs content" if existing else f"{label} section is missing", message,
                       f"Add supported {label.lower()} information to this section." if existing else f"Add a {label.lower()} section.", penalty)
        issue.update({"action": "add-entry" if existing else "add-section", "sectionType": kind})
        return issue

    personal_sections = [section for section in sections if section["type"] == "personal"]
    personal_entries = [entry for section in personal_sections for entry in section.get("entries", []) if not entry.get("hidden")]
    if not personal_entries:
        issues.append(missing_section_issue("missing-personal", "critical", "personal", "Personal information", "Add a name and contact information.", 12))
    else:
        personal = personal_entries[0]
        for field, label, penalty in (("name", "name", 8), ("email", "email", 4), ("phone", "phone", 4)):
            if not personal.get(field, "").strip():
                issues.append(_issue(f"missing-{field}", "critical", personal["id"], field, f"Missing {label}", f"Recruiters need a visible {label}.", f"Add your {label}.", penalty))
        email = personal.get("email", "").strip()
        if email and not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email):
            issues.append(_issue("invalid-email", "major", personal["id"], "email", "Email format looks invalid", "The current email may not be deliverable.", "Use a standard name@example.com address.", 4))
        phone = personal.get("phone", "")
        if phone and len(re.sub(r"\D", "", phone)) < 10:
            issues.append(_issue("invalid-phone", "major", personal["id"], "phone", "Phone number looks incomplete", "Fewer than 10 digits were found.", "Add the complete phone number, including country code when relevant.", 3))
        name = personal.get("name", "").strip()
        if len(name) > 100 or "@" in name or len(name.split()) > 12:
            issues.append(_issue("invalid-name-content", "critical", personal["id"], "name", "Resume text is inside the name field", "The name field contains paragraph-length content or contact details. This is an import or structure defect, not a usable header.", "Keep only the source name here and move the remaining content into its correct fields.", 25))
        if not personal.get("address", "").strip():
            issues.append(_issue("missing-location", "major", personal["id"], "address", "Location is missing", "No city or region is listed. A full street address is not required.", "Add the city and region you want to show, using your actual information.", 3))
        website = next((item["text"] for item in text_fragments(resume) if item["nodeId"] == personal["id"] and item["field"] == "website"), "")
        try:
            link = urlsplit(website if "://" in website else "https://" + website)
            linkedin = link.scheme == "https" and link.hostname in {"linkedin.com", "www.linkedin.com"} and link.port in {None, 443} and re.fullmatch(r"/in/[^/\s]+/?", link.path) and not link.username and not link.password
        except ValueError:
            linkedin = False
        if not linkedin:
            issues.append(_issue("missing-linkedin", "major", personal["id"], "website", "Add your LinkedIn profile", "The visible contact line has no HTTPS LinkedIn /in/ profile. This is a Wall Street Prep recruiting convention, not a claim about candidate ability or profile ownership.", "Add your own current LinkedIn URL. Do not invent a profile or replace a useful portfolio without reviewing it.", 5))

    for section in sections:
        entries = [entry for entry in section.get("entries", []) if not entry.get("hidden")]
        # A combined 'Skills, Activities & Interests' section holds labelled rows by design; only a leadership section needs roles.
        if re.search(r"leadership|extracurricular|activities", section.get("title", ""), re.I) and not re.search(r"skill|interest", section.get("title", ""), re.I):
            malformed = not entries or any(entry.get("type") != "experience" for entry in entries)
            incomplete = any(not all(entry.get(field, "").strip() for field in ("organization", "role", "date"))
                             or not any(bullet.get("text", "").strip() for bullet in visible_bullets(entry))
                             and not experience_starts_in_future(entry, today) for entry in entries if entry.get("type") == "experience")
            if malformed or incomplete:
                issues.append(_issue("leadership-structure", "major", section["id"], "title", "Leadership needs dated, evidenced activities", "Individual activities need an organization, role, actual dates and contribution bullets. A paragraph or skills list cannot establish those details.", "Rebuild each activity with its organization, role, actual dates and evidence bullets. Preserve the source facts; do not guess missing dates.", 6 if malformed else 0))
        if re.fullmatch(r"profile|summary|professional summary|objective", section.get("title", "").strip(), re.I):
            issues.append(_issue("profile-section", "minor", section["id"], "title", "Review this profile or summary", "A generic profile or objective can displace relevant evidence in the Wall Street Prep finance format. The heading alone cannot establish whether the content is useful.", "Keep a summary only when it adds relevant context not already covered by the experience and skills sections.", 0))
        if re.search(r"selected modeling|modeling and execution", section.get("title", ""), re.I):
            issues.append(_issue("redundant-modeling-section", "major", section["id"], "title", "Review the separate modeling list", "This section may repeat tools and modeling already described in skills and experience. A separate list is not evidence of a separate activity.", "Combine repeated tools into Skills; retain distinct, supported contributions under the role where they happened.", 0))
        unplaced = [line for entry in section.get("entries", []) if not entry.get("hidden") for line in entry.get("value", "").splitlines() if line.strip()]
        if section.get("title", "").strip().lower() == "text to review" and unplaced:
            # Charge the share of the resume left unplaced: a stray wrapped line costs a little, half the resume or more costs 40.
            words = sum(len(fragment["text"].split()) for fragment in text_fragments(resume))
            share = sum(len(line.split()) for line in unplaced) / max(words, 1)
            penalty = min(40, max(3, round(80 * share)))
            issues.append(_issue("unplaced-import-content", "critical" if penalty == 40 else "major", section["id"], "title", "Imported content still needs placement",
                                 f"{len(unplaced)} line{'s' if len(unplaced) != 1 else ''} in Text to review need{'' if len(unplaced) != 1 else 's'} a section; until then parsers can't tell what {'they are' if len(unplaced) != 1 else 'it is'}.",
                                 "Move each line into the section it belongs to, or delete it. Text to review blocks download until it's empty.", penalty))
    # Content that runs onto a second page is a length question, not a broken layout: an experienced hire may use two
    # pages, an analyst or intern should fit one. A line whose parts collide is a layout defect at any level.
    if page_fit and page_fit.get("blocking") is True and page_fit.get("axis") == "vertical":
        years = career_years(resume, today)
        experienced = years is not None and years >= 5
        issues.append(_issue("two-page-resume", "minor" if experienced else "major", page_fit.get("nodeId") or resume["id"], page_fit.get("field") or "sections",
                             "Your resume runs onto a second page",
                             f"Two pages are normal with about {int(years)} years of experience; keep your strongest work on page one." if experienced
                             else "Analyst and intern resumes should fit one page; recruiters expect one page early in a career.",
                             "Keep the most relevant work on page one." if experienced else "Cut older or less relevant roles and bullets until everything fits one page. Don't shrink the font or margins to force it.",
                             0 if experienced else 10))
    elif page_fit and page_fit.get("blocking") is True and page_fit.get("status") in {None, "verified", "overflow"}:
        issues.append(_issue("page-overflow", "critical", page_fit.get("nodeId") or resume["id"], page_fit.get("field") or "sections", "The resume does not fit the page", page_fit.get("message", "Content overflows the printable page."), "Fix structure and spacing without hiding or deleting relevant facts.", 20))

    visible_experiences: list[dict[str, Any]] = []
    evidence_bullets: list[dict[str, Any]] = []
    for section in sections:
        if not section.get("title", "").strip():
            issues.append(_issue("missing-section-title", "major", section["id"], "title", "Section title is empty", "An unlabeled section is hard to scan.", "Name the section.", 3))
        for entry in section.get("entries", []):
            if entry.get("hidden"):
                continue
            if entry.get("type") == "education":
                for field, label in (("organization", "school"), ("degree", "degree"), ("date", "graduation date")):
                    if not entry.get(field, "").strip():
                        issues.append(_issue(f"missing-education-{field}", "major", entry["id"], field, f"Missing {label}", f"Education is missing its {label}.", f"Add the {label}.", 3))
            if entry.get("type") == "experience":
                visible_experiences.append(entry)
                for field, label in (("organization", "organization"), ("role", "role"), ("date", "date")):
                    if not entry.get(field, "").strip():
                        issues.append(_issue(f"missing-experience-{field}", "major", entry["id"], field, f"Missing {label}", f"This experience does not show its {label}.", f"Add the {label}.", 3))
                written = _normalize_horizontal_whitespace(entry.get("date", ""))
                interval = DATE_RANGE.fullmatch(written)
                points = [interval["start"], interval["end"]] if interval else [written] if re.fullmatch(DATE_PART_PATTERN, written, re.I) else []
                if interval and None not in (start := _date_index(interval["start"]), end := _date_index(interval["end"])) and end < start:
                    issues.append(_issue("date-order", "major", entry["id"], "date", "Dates run backwards", f"“{written}” ends before it starts.", "Check the dates and put the start first.", 3))
                elif any(point.lower() != "present" and not MONTH_TOKEN.search(point) for point in points):
                    # One year-only habit costs once; each such role is still listed.
                    issues.append(_issue("year-only-date", "minor", entry["id"], "date", "Add months to this date", f"“{written}” doesn't show how long the role lasted.",
                                         "Write the start and end month, such as Jun 2025 – Aug 2025.", 0 if any(i["rule"] == "year-only-date" for i in issues) else 3))
                bullets =[bullet for bullet in visible_bullets(entry) if bullet.get("text", "").strip()]
                main_bullets = [bullet for bullet in entry.get("bullets", []) if not bullet.get("hidden") and bullet.get("type") == "bullet" and bullet.get("text", "").strip()]
                if len(main_bullets) > 5:
                    issues.append(_issue("experience-bullet-count", "major", entry["id"], "role", "Too many main bullets for one role", f"This role has {len(main_bullets)} main bullets; the Wall Street Prep checklist target is at most five. Nested deal bullets are counted separately.", "Prioritize or combine overlapping contributions without losing supported facts. Do not delete useful evidence merely to meet a count.", 3))
                if not bullets and not experience_starts_in_future(entry, today):
                    issues.append(_issue("missing-experience-bullets", "major", entry["id"], "role", "Experience has no evidence bullets", "The role is listed without responsibilities, output, or impact.", "Add one or two evidence-backed bullets.", 6))
            evidence_bullets.extend(bullet for bullet in visible_bullets(entry) if bullet.get("text", "").strip())
    # Two-digit years ('Jun ’26', '06/26'; not '06/26/2025') read back as dates, but recruiters and some ATSs misread them: once per resume.
    fmt = resolve_design(resume.get("presentation") or {})["format"]
    dated = [entry for section in sections for entry in section.get("entries", [])
             if not entry.get("hidden") and entry.get("type") in {"education", "experience"} and entry.get("date", "").strip()]
    typed = next((entry for entry in dated if re.search(r"['’]\d{2}\b|\b\d{1,2}/\d{2}(?![\d/])", entry["date"])), None)
    two_digit = typed or (dated[0] if dated and fmt["dateStyle"] == "shortYear" else None)
    if two_digit:
        issues.append(_issue("two-digit-year", "minor", two_digit["id"], "date", "Write four-digit years",
                             f"“{display_entry_date(two_digit, fmt)}” has a two-digit year, which recruiters and some ATSs misread.",
                             "Write the full year, such as Jun 2026." if typed else "Choose a date style with four-digit years in Design.", 3))

    visible_ids = visible_node_ids(resume)
    for node, parent in iter_nodes(resume):
        if node["id"] not in visible_ids or node.get("type") != "transaction":
            continue
        if not any(bullet.get("text", "").strip() for bullet in visible_bullets(node)):
            issues.append(_issue("empty-transaction", "major", node["id"], "title", "Transaction heading has no evidence", "This is an empty transaction entry, not a section heading with supported deal contributions.", "Use a proper section heading or attach the supported deal bullets to their correct role. Do not invent a transaction.", 4))
        if parent is None or parent.get("type") != "experience" or "role" not in parent:
            issues.append(_issue("transaction-context", "major", node["id"], "title", "Confirm which role owns this transaction", "This transaction is not nested under a dated role. Its employer, your contribution and chronology need review; selected deals are not inherently invalid.", "Attribute the deal to its actual role and check for repeated experience bullets. Keep legitimate selected deals when they add distinct evidence.", 0))

    for bullet in evidence_bullets:
        text = " ".join(bullet["text"].split())
        length = len(text)
        first_word = re.sub(r"[^A-Za-z]", "", text.split()[0]).lower() if text.split() else ""
        if length < 65:
            issues.append(_issue("short-bullet", "minor", bullet["id"], "text", "Check whether this bullet needs more detail", f"This bullet has {length} characters, below the 65-character guideline. Length alone does not establish missing detail.", "Add scope, method, or a supported result only if it helps explain your contribution.", 1))
        lines = (bullet_lines or {}).get(bullet["id"])
        layout = bullet_layouts.get(bullet["id"])
        if layout:
            from line_refine import POLICY  # line_refine imports this module
            # The policy's window, with a small measuring tolerance; a full last line is drawn flush (edge about 0).
            tolerance, flush = POLICY["epsilonPt"], layout.get("stretched") is True
            low, high = POLICY["minGapPt"] - tolerance, POLICY["stretchGapPt" if flush else "maxGapPt"] + tolerance
            edge_fits = abs(layout["rightEdgeGapPt"]) <= tolerance if flush else low <= layout["rightEdgeGapPt"] <= POLICY["maxGapPt"] + tolerance
        if layout and (not edge_fits or not low <= layout["lastLineGapPt"] <= high or layout["horizontalOverflow"] or layout["forcedWordBreak"]):
            short = layout["rightEdgeGapPt"] > POLICY["maxGapPt"] + tolerance and not layout["horizontalOverflow"] and not layout["forcedWordBreak"]
            issues.append(_issue("bullet-right-edge", "minor", bullet["id"], "text",
                                 "End this bullet on a full line" if short else "Fit this bullet inside the margin",
                                 "Its last line stops well before the right margin, so the line looks unfinished." if short
                                 else "It breaks a word or runs to the very edge of the page.",
                                 "Tighten it to end on a full line, or add a real detail that fills the line. Never pad it with filler or invent numbers."
                                 if short else "Shorten it so every word fits on the line.", 1))
        limit = bullet.get("targetLines", 2) if bullet.get("fitMode") == "lines" else 2
        if lines is not None and lines > limit:
            issues.append(_issue("long-bullet", "major", bullet["id"], "text", f"Bullet exceeds {limit} line{'s' if limit != 1 else ''}", f"This bullet renders across {lines} lines with the current font, margins and formatting; its limit is {limit}.", f"This point takes {lines} lines. Tighten it to {limit} without losing the action, scope or result.", 2))
        if re.search(r"\b(I|me|my|we|our)\b", text, re.I):
            issues.append(_issue("first-person", "major", bullet["id"], "text", "Remove first-person wording", "Resume bullets conventionally omit personal pronouns.", "Rewrite the bullet to begin with the action.", 2, safe=True))
        if first_word and first_word not in STRONG_VERBS:
            issues.append(_issue("weak-opening", "minor", bullet["id"], "text", "Make your action clear", f"“{text.split()[0]}” is not in the checker’s action-verb list. It may still be appropriate.", "Name what you personally did. Choose an accurate verb such as analyzed, built, modeled or prepared, then name the work and its purpose.", 1))
        phrase = next((item for item in WEAK_PHRASES if re.search(rf"\b{re.escape(item)}\b", text, re.I)), "")
        if phrase:
            issues.append(_issue("weak-phrase", "major", bullet["id"], "text", "Review whether your action is specific", f"“{phrase}” can obscure the contribution; review it in context before changing it.", "If the contribution is unclear, name the specific work, its output and purpose. Keep accurate wording when the surrounding detail already explains the action.", 2))

    for right in _near_duplicates(evidence_bullets, 61):
        issues.append(_issue("duplicate-bullet", "major", right["id"], "text", "Check this repeated point", "Two bullets have at least 84% text similarity. Review whether they describe different contributions.", "If these bullets describe the same work, trim the overlap or replace one with a distinct supported contribution. Keep separate points when each adds evidence.", 3))

    for fragment in text_fragments(resume):
        text = fragment["text"]
        if re.search(r"\s+[,;:]", text):
            issues.append(_issue("space-before-punctuation", "minor", fragment["nodeId"], fragment["field"], "Remove the space before punctuation", "A space appears immediately before punctuation.", "Delete the extra space without changing the wording.", 1, safe=True))
        if fragment["field"] == "degree" and re.search(r"\bBachelor of [a-z]", text):
            issues.append(_issue("degree-capitalization", "minor", fragment["nodeId"], fragment["field"], "Verify degree capitalization", "The degree name uses a lowercase field of study.", "Confirm the official degree wording, then capitalize the field only if accurate.", 1))
        if re.search(r"\bDean[’']s list\b", text):
            issues.append(_issue("honors-capitalization", "minor", fragment["nodeId"], fragment["field"], "Verify honors capitalization", "“Dean’s list” may need title capitalization as an official honor.", "Confirm the school’s official wording before changing it.", 1))

    issues = content_issues(issues, sections, evidence_bullets, _issue)
    if not any(section["type"] == "education" and any(entry.get("type") == "education" and not entry.get("hidden") for entry in section.get("entries", [])) for section in sections):
        issues.append(missing_section_issue("missing-education-section", "critical", "education", "Education", "Early-career finance resumes normally need education.", 8))
    if not visible_experiences:
        issues.append(missing_section_issue("missing-experience-section", "critical", "experience", "Professional experience", "No visible professional experience was found.", 12))
    # Skills count under a skills heading or as a skills-labelled row under any heading ('Additional Information' / 'Technical Skills: ...').
    skill_word = r"skill|tool|technical|computer|software|programming|languages?|certific"
    if not any(not row.get("hidden") and row.get("value", "").strip() and (re.search(skill_word, section.get("title", ""), re.I) or re.match(skill_word, row.get("label", "").strip(), re.I))
               for section in sections for entry in section.get("entries", []) for row in [entry, *entry.get("details", [])]):
        issues.append(missing_section_issue("missing-skills", "major", "skills", "Skills", "Recruiter-searchable tools and languages are missing.", 5))
    # A part the importer couldn't read is not charged as absent; its absence checks show as not checked.
    unread = unread_parts(resume)
    unread_sections = [section for section in resume["sections"] if section["id"] in unread or "contact" in unread and section["type"] == "personal"]
    unread_ids = {node["id"] for node, _ in iter_nodes({"sections": unread_sections})}
    unread_kinds = {section["type"] for section in unread_sections} | {kind for kind, hit in (
        ("personal", "contact" in unread), ("skills", any(re.search(skill_word, section.get("title", ""), re.I) for section in unread_sections))) if hit}
    unread_issues = [issue for issue in issues if issue["rule"].startswith("missing-") and (issue["nodeId"] in unread_ids or issue.get("sectionType") in unread_kinds)]
    withheld = {issue["rule"] for issue in unread_issues}
    issues = [issue for issue in issues if issue not in unread_issues]

    consistency = consistency_analysis(resume)
    charged: set[str] = set()  # One inconsistency costs once, however many fields it touches.
    for finding in consistency["findings"]:
        if finding["rule"] in {"location-format", "date-range-separator", "mixed-month-style", "mixed-bullet-terminal-punctuation"}:
            issues.append(_issue(finding["rule"], "minor", finding["nodeId"], finding["field"], "Use a consistent convention", finding["message"], "Review equivalent fields and choose one consistent convention without changing facts.", 0 if finding["rule"] in charged else 2))
            charged.add(finding["rule"])
    for fragment in text_fragments(resume):
        if fragment["field"] in {"organization", "role", "degree", "date", "text", "value"} and PLACEHOLDER_VALUE.fullmatch(fragment["text"].strip()):
            issues.append(_issue("placeholder-content", "critical", fragment["nodeId"], fragment["field"], "Replace unfinished placeholder content", "This visible field is a placeholder, not usable resume evidence.", "Supply the supported detail or remove an optional unfinished field.", 5))

    experience_bullets = [bullet for entry in visible_experiences for bullet in visible_bullets(entry) if bullet.get("text", "").strip()]
    limited = [bullet for bullet in experience_bullets if limited_bullet_detail(bullet["text"])]
    writing_ceiling = 100
    if limited:
        issues.append(_issue("limited-bullet-detail", "major", limited[0]["id"], "text", "Review the detail in experience bullets", f"{len(limited)} of {len(experience_bullets)} experience bullets match a short or vague-text screen. A reviewer must determine whether useful evidence is missing; this screen does not affect the score.", "Name your own action, specific work, and supported scope, purpose or result where needed. Qualitative evidence is valid; do not invent numbers or pad the bullets.", 0))

    issues = list({issue["id"]: issue for issue in issues}.values())
    for issue in issues:
        heuristic = issue["rule"] in CHECKLIST_HEURISTICS
        issue["evaluator"] = "heuristic" if heuristic else "rule"
        issue["status"] = "needs-review" if heuristic else "needs-work"
        if heuristic:
            issue["penalty"] = 0
    malformed = any(issue["rule"] in {"invalid-name-content", "page-overflow"} or issue["rule"] == "unplaced-import-content" and issue["severity"] == "critical" for issue in issues)
    score_ceiling = min(writing_ceiling, 39 if malformed else 59 if any(issue["severity"] == "critical" for issue in issues) else 100)
    remaining_before_ceiling = max(0, 100 - sum(issue["penalty"] for issue in issues))
    if remaining_before_ceiling > score_ceiling:
        issues.append(_issue("readiness-ceiling", "critical", resume["id"], "sections", "Resolve structural findings before scoring highly", f"The objective score is capped at {score_ceiling} by the missing essentials, placeholders, malformed content or verified page overflow above.", "Resolve the cited findings, then check again.", remaining_before_ceiling - score_ceiling))
    severity_order = {"critical": 0, "major": 1, "minor": 2}
    issues.sort(key=lambda item: (severity_order[item["severity"]], -item["penalty"], item["id"]))
    remaining = 100
    visible_ids = visible_node_ids(resume)
    nodes = {node["id"]: node for node, _ in iter_nodes(resume) if node["id"] in visible_ids}
    for issue in issues:
        issue.setdefault("evaluator", "rule")
        issue.setdefault("status", "needs-work")
        issue["scored"] = issue["evaluator"] == "rule"
        issue["nominalPenalty"] = issue["penalty"]
        issue["penalty"] = min(remaining, issue["penalty"])
        remaining -= issue["penalty"]
        issue["pointEffect"] = -issue["penalty"]
        issue["ruleId"] = issue["rule"]
        issue["explanation"] = issue["message"]
        issue["evidence"] = {"nodeId": issue["nodeId"], "field": issue["field"], "value": nodes.get(issue["nodeId"], {}).get(issue["field"], "")}
    penalty = 100 - remaining
    counts = {severity: sum(issue["severity"] == severity for issue in issues) for severity in severity_order}
    checks = _resume_checklist(resume, issues, page_fit, bullet_lines, today, bullet_layouts)
    for item in checks:
        if item["id"] in withheld and item["status"] == "pass":
            item.update(status="not-checked", message="Couldn't read from your file.")
    not_scored = not_scored_reason(resume)
    objective_complete = (
        not not_scored and not any(item["evaluator"] == "rule" and item["status"] == "not-checked" for item in checks)
        and all(bullet["id"] in (bullet_lines or {}) for bullet in evidence_bullets)
    )
    return {
        "score": None if not_scored else 100 - penalty,
        "notScored": not_scored,
        "possible": 100,
        "rulesetVersion": "resume-score-10",
        "rubricVersion": "resume-score-10",
        "checklistVersion": "resume-checklist-2",
        "checks": checks,
        "scoreKind": "objective-checks",
        "coverage": {"objectiveComplete": objective_complete, "aiComplete": False, "complete": False},
        "scoreCeiling": score_ceiling,
        "writingReadiness": {"limitedBulletCount": len(limited), "bulletCount": len(experience_bullets), "scoreCeiling": writing_ceiling},
        "readiness": "needs-repair" if malformed else "incomplete" if score_ceiling < 100 else "reviewable",
        "asOfDate": today.isoformat(),
        "revision": resume["revision"],
        "snapshotHash": snapshot_hash(resume),
        "summary": f"{len(issues)} issue{'s' if len(issues) != 1 else ''}: {counts['critical']} critical, {counts['major']} major, {counts['minor']} minor.",
        "issues": issues,
        "counts": counts,
        "consistency": consistency,
        "explanation": f"Objective checks start at 100 and subtract the listed rule deductions once. Critical missing essentials or placeholders cap this score at 59; half or more of the text unplaced, malformed names or lines that collide cap it at 39. A second page costs points only early in a career. Experience bullets with no number, scale or result cost points in proportion to their share; a qualitative result counts. Wording screens, bullet line-ending fit and requests to review detail or possible repetition do not deduct points. A high objective score does not establish strong content: AI content checks remain unassessed until a current assessment is available. The ceiling deduction reconciles to the total. Checked as of {today.isoformat()}; future roles do not need accomplishments yet. GPA, prestige and seniority do not determine this score. This is not an employer ATS score.",
    }


PLACEHOLDER_VALUE = re.compile(r"^(?:[_`.-]{3,}|tbd|todo|lorem ipsum|placeholder|n/?a)$", re.I)
PASSIVE_CONSTRUCTION = re.compile(r"\b(?:am|is|are|was|were|be|been|being)\s+(?:\w+ly\s+)?\w+(?:ed|en)\b", re.I)
GENERIC_LANGUAGE = (
    "results-driven", "dynamic professional", "proven track record", "strategic thinker",
    "detail-oriented", "highly motivated", "world-class", "best-in-class", "cutting-edge",
    "unparalleled", "exceptional results", "leveraged synergies",
)
OWNERSHIP_TERMS = {"led", "owned", "managed", "executed", "directed", "oversaw", "spearheaded"}
OUTCOME_TERMS = ("result", "increas", "decreas", "reduc", "improv", "sav", "generat", "deliver", "enabl", "yield")
METHOD_TERMS = (
    "model", "analysis", "analy", "excel", "powerpoint", "bloomberg", "capital iq", "factset", "python", "sql",
    "dcf", "lbo", "comps", "valuation", "diligence", "forecast", "screen", "market", "research", "cim", "pitchbook",
)
PROTECTED_TOOLS = ("excel", "powerpoint", "bloomberg", "capital iq", "factset", "python", "sql", "tableau")
PROTECTED_SCOPE = ("global", "firmwide", "companywide", "campus-wide", "live transaction", "live mandate")
PAST_OPENERS = {"built", "created", "developed", "established", "helped", "supported", "worked", "prepared", "presented", "analyzed", "analysed"}


def _audit_item(
    category: str,
    rule_id: str,
    node_id: str,
    field: str,
    title: str,
    message: str,
    *,
    status: str = "Needs evidence",
    severity: str = "warning",
    blocking: bool = False,
    question: str = "",
) -> dict[str, Any]:
    return {
        "id": f"{rule_id}:{node_id}:{field}",
        "ruleId": rule_id,
        "category": category,
        "status": status,
        "severity": severity,
        "blocking": blocking,
        "nodeId": node_id,
        "field": field,
        "title": title,
        "message": message,
        "question": question,
    }


def _safe_replacement(field: str, value: str) -> tuple[str, str, str] | None:
    if not value:
        return None
    if PLACEHOLDER_VALUE.fullmatch(value.strip()):
        return "placeholder-artifact", "", "Removed a known placeholder artifact without adding content."
    without_artifact = re.sub(r"\s*[_`]{3,}\s*$", "", value).strip()
    if without_artifact != value:
        return "placeholder-artifact", without_artifact, "Removed a trailing underscore/backtick layout artifact."
    normalized = _normalize_horizontal_whitespace(value)
    normalized = re.sub(r"\s+([,;:])", r"\1", normalized)
    finance_normalized = re.sub(r"\b(?:dcf|lbo|ebitda|irr|moic)\b", lambda match: match.group().upper(), normalized, flags=re.I)
    finance_normalized = re.sub(r"\bm\s*&\s*a\b", "M&A", finance_normalized, flags=re.I)
    if finance_normalized != normalized:
        return "finance-capitalization", finance_normalized, "Normalized an established finance acronym without changing the claim."
    if field == "location":
        location = _normalized_location(normalized)
        if location:
            city = location.rsplit(", ", 1)[0]
            state = normalized.rsplit(",", 1)[1].strip()
            normalized = f"{city}, {state}"
    elif field == "date":
        normalized = _normalized_date_range(normalized) or normalized
    if normalized != value:
        rule = "location-format" if field == "location" and _normalized_location(value) else "date-range-separator" if field == "date" and _normalized_date_range(value) else "horizontal-whitespace"
        explanation = {
            "location-format": "Normalized location spacing and a recognized city name without changing the state-name style.",
            "date-range-separator": "Normalized a recognized date range to an en dash with single spaces.",
            "horizontal-whitespace": "Collapsed horizontal whitespace and removed spacing before punctuation.",
        }[rule]
        return rule, normalized, explanation
    return None


def standardize_resume_candidate(resume: dict[str, Any]) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Return one meaning-preserving candidate plus its complete atomic fix log."""
    validate_resume(resume)
    candidate = deepcopy(resume)
    fixes: list[dict[str, Any]] = []
    for item in editable_fields(candidate):
        replacement = _safe_replacement(item["field"], item["value"])
        if not replacement:
            continue
        rule_id, value, explanation = replacement
        node, _ = find_node(candidate, item["nodeId"])
        original = node[item["field"]]
        if original == value:
            continue
        node[item["field"]] = value
        fixes.append({
            "ruleId": rule_id,
            "nodeId": item["nodeId"],
            "field": item["field"],
            "original": original,
            "replacement": value,
            "explanation": explanation,
            "confidence": 1.0,
            "undoSafe": True,
        })
    validate_resume(candidate)
    return candidate, fixes


def _date_index(value: str) -> int | None:
    match = MONTH_TOKEN.search(value)
    year = re.search(r"\b((?:19|20)\d{2})\b", value)
    if not year:
        return None
    months = {name.lower(): index for index, names in enumerate((
        ("jan", "january"), ("feb", "february"), ("mar", "march"), ("apr", "april"), ("may",), ("jun", "june"),
        ("jul", "july"), ("aug", "august"), ("sep", "sept", "september"), ("oct", "october"), ("nov", "november"), ("dec", "december"),
    ), 1) for name in names}
    month = months.get(re.sub(r"[^a-z]", "", match.group(1).lower()), 1) if match else 1
    return int(year.group(1)) * 12 + month


def career_years(resume: dict[str, Any], today: date) -> float | None:
    """Years since the latest finished education (0 while still studying), else since the earliest dated role; None if undated."""
    now = today.year * 12 + today.month
    points = {kind: [dates for section in resume["sections"] if not section.get("hidden") for entry in section.get("entries", [])
                     if entry.get("type") == kind and not entry.get("hidden")
                     and (dates := [index for part in re.split(r"\s*(?:–|—|\bto\b|-(?!\d{2}\b))\s*", entry.get("date", "")) if (index := _date_index(part))])]
              for kind in ("education", "experience")}
    if any(dates[-1] > now for dates in points["education"]):
        return 0
    start = max((dates[-1] for dates in points["education"]), default=None) or min((dates[0] for dates in points["experience"]), default=None)
    return None if start is None else (now - start) / 12


def experience_starts_in_future(entry: dict[str, Any], today: date) -> bool:
    value = _normalize_horizontal_whitespace(entry.get("date", ""))
    interval = DATE_RANGE.fullmatch(value)
    if interval:
        start = _date_index(interval["start"])
        end = _date_index(interval["end"])
        # A future start with Present or a reversed interval is contradictory.
        if start is None or end is None or end < start:
            return False
    elif re.fullmatch(DATE_PART_PATTERN, value, re.I):
        start = _date_index(value)
    else:
        return False
    # Month/year dates cannot tell us whether a role starts later this month.
    # Only unambiguously future months (or years) waive the missing-bullets rule.
    return start is not None and start > today.year * 12 + today.month


def _audit_source_text(text: str) -> str:
    # Physical PDF/DOCX line wraps do not change the evidence phrase.
    return " ".join(unicodedata.normalize("NFKC", text).split()).lower()


def _audit_number_tokens(text: str) -> set[str]:
    # Hyphens between numbers delimit ranges; a leading minus remains meaningful.
    pattern = r"(?<!\w)(?:[~$€£]|(?<!\d)[−-])?\d+(?:[,.]\d+)*(?:\s*(?:%|million\b|billion\b|thousand\b|\+)|[kmbx](?![\w.]))?"
    text = re.sub(r"(?<=\d)\s*[-–—]\s*(?=\d)", " ", text)
    return {re.sub(r"\s+", "", token).replace("−", "-") for token in re.findall(pattern, text)}


def deterministic_resume_audit(
    resume: dict[str, Any],
    source_text: str = "",
    *,
    applied_safe_fixes: list[dict[str, Any]] | None = None,
    source_findings: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    """Audit facts and semantics without scoring, guessing, or rewriting claims."""
    validate_resume(resume)
    today = date.today()
    groups: dict[str, list[dict[str, Any]]] = {key: [] for key in ("structural", "consistency", "language", "completeness", "evidence")}

    def add(item: dict[str, Any]) -> None:
        group = groups[item["category"]]
        if not any(existing["id"] == item["id"] for existing in group):
            group.append(item)

    sections = [section for section in resume["sections"] if not section.get("hidden")]
    hidden_nodes = [node for node, _ in iter_nodes(resume) if node.get("hidden")]
    if hidden_nodes:
        first = hidden_nodes[0]
        add(_audit_item("structural", "hidden-imported-content", first["id"], "hidden", "Hidden imported content", f"{len(hidden_nodes)} imported node(s) are hidden from the resume.", status="Blocked", severity="error", blocking=True, question="Should this content be shown or removed?"))

    for section in sections:
        if not section.get("entries"):
            important = section.get("type") in {"personal", "education", "experience"}
            add(_audit_item("structural", "empty-section", section["id"], "entries", "Empty section", f"{section.get('title') or 'This section'} contains no entries.", status="Blocked" if important else "Inconsistent", severity="error" if important else "warning", blocking=important, question="Add supported content or remove the empty section."))

    personal_sections = [section for section in sections if section.get("type") == "personal"]
    if len(personal_sections) != 1 or not personal_sections[0].get("entries"):
        add(_audit_item("structural", "missing-personal", resume["id"], "sections", "Name and contact information missing", "The import did not produce one usable personal-information section.", status="Blocked", severity="error", blocking=True, question="What name and contact details belong on this resume?"))
    else:
        personal = personal_sections[0]["entries"][0]
        for field, label, blocking in (("name", "name", True), ("email", "email", False), ("phone", "phone", False), ("address", "location/address", False)):
            if not personal.get(field, "").strip():
                add(_audit_item("structural", f"missing-contact-{field}", personal["id"], field, f"Missing {label}", f"The imported contact block does not include a {label}.", status="Blocked" if blocking else "Needs evidence", severity="error" if blocking else "warning", blocking=blocking, question=f"What {label} should be shown?"))

    education = [entry for section in sections if section.get("type") == "education" for entry in section.get("entries", []) if not entry.get("hidden")]
    if not education:
        add(_audit_item("structural", "missing-education", resume["id"], "sections", "Education missing", "No education entry was classified.", status="Blocked", severity="error", blocking=True, question="What institution, degree, and graduation date should be added?"))
    for entry in education:
        for field, label, blocking in (("organization", "institution", True), ("degree", "degree", True), ("location", "location", False), ("date", "graduation date", False)):
            if not entry.get(field, "").strip():
                add(_audit_item("structural", f"missing-education-{field}", entry["id"], field, f"Missing {label}", f"This education entry has no {label}.", status="Blocked" if blocking else "Needs evidence", severity="error" if blocking else "warning", blocking=blocking, question=f"What is the supported {label}?"))

    experiences = [entry for section in sections if section.get("type") == "experience" for entry in section.get("entries", []) if not entry.get("hidden") and entry.get("type") == "experience"]
    if not experiences:
        add(_audit_item("structural", "missing-professional-experience", resume["id"], "sections", "Professional experience missing", "No professional experience was classified.", status="Blocked", severity="error", blocking=True, question="Which supported roles should be added?"))
    duplicate_entries: dict[tuple[str, ...], str] = {}
    bullets: list[tuple[dict[str, Any], dict[str, Any]]] = []
    for entry in experiences:
        for field, label in (("organization", "employer/organization"), ("role", "role"), ("location", "location"), ("date", "date")):
            if not entry.get(field, "").strip():
                add(_audit_item("structural", f"missing-experience-{field}", entry["id"], field, f"Missing {label}", f"This experience has no {label}.", status="Blocked", severity="error", blocking=True, question=f"What is the supported {label}?"))
        visible = [bullet for bullet in visible_bullets(entry) if bullet.get("text", "").strip()]
        if not visible and not experience_starts_in_future(entry, today):
            add(_audit_item("structural", "experience-without-bullets", entry["id"], "bullets", "Experience has no evidence-bearing bullets", "The role does not explain any responsibility, method, or result.", status="Blocked", severity="error", blocking=True, question="What did you do in this role?"))
        bullets.extend((bullet, entry) for bullet in visible)
        key = tuple(re.sub(r"\W+", " ", entry.get(field, "").lower()).strip() for field in ("organization", "role", "location", "date"))
        if key in duplicate_entries and any(key):
            add(_audit_item("structural", "duplicate-entry", entry["id"], "organization", "Duplicate experience", "This experience repeats another entry with the same organization, role, location, and date.", status="Blocked", severity="error", blocking=True, question="Is this a duplicate or a distinct role?"))
        else:
            duplicate_entries[key] = entry["id"]

    skills = [entry for section in sections if section.get("type") == "skills" for entry in section.get("entries", []) if not entry.get("hidden") and entry.get("value", "").strip()]
    if not skills:
        add(_audit_item("structural", "missing-skills", resume["id"], "sections", "Skills or relevant additional sections missing", "No populated skills section was classified.", question="Which tools, languages, and certifications can you defend?"))

    for item in editable_fields(resume):
        if PLACEHOLDER_VALUE.fullmatch(item["value"].strip()) or re.search(r"[_`]{3,}\s*$", item["value"]):
            add(_audit_item("structural", "placeholder-remains", item["nodeId"], item["field"], "Placeholder remains", "An underscore, backtick, or placeholder line remains in canonical content.", status="Blocked", severity="error", blocking=True))

    for finding in consistency_analysis(resume)["findings"]:
        add(_audit_item("consistency", finding["rule"], finding["nodeId"], finding["field"], "Consistency mismatch", finding["message"], status="Inconsistent", severity="warning", question="Choose one supported convention for equivalent content."))
    for fragment in text_fragments(resume):
        if fragment["field"] == "degree" and re.search(r"\bBachelor of [a-z]", fragment["text"]):
            add(_audit_item("consistency", "degree-capitalization", fragment["nodeId"], fragment["field"], "Degree capitalization needs review", "The field of study is lowercase while equivalent degree terminology is title-cased.", status="Inconsistent", question="What is the institution's official degree wording?"))
        finance_term = re.search(r"\b(?:dcf|lbo|ebitda|irr|moic)\b|\bm\s*&\s*a\b", fragment["text"], re.I)
        if finance_term and finance_term.group().replace(" ", "") != finance_term.group().replace(" ", "").upper():
            add(_audit_item("consistency", "finance-capitalization", fragment["nodeId"], fragment["field"], "Finance abbreviation capitalization is inconsistent", "A recognized finance abbreviation is not using its standard uppercase form.", status="Inconsistent"))
    for finding in source_findings or []:
        category = finding.get("category", "consistency")
        if category not in groups:
            category = "consistency"
        add(_audit_item(
            category, finding.get("ruleId", "source-formatting"), finding.get("nodeId", resume["id"]), finding.get("field", "presentation"),
            finding.get("title", "Source formatting required normalization"), finding.get("message", "Imported formatting differed across equivalent content."),
            status=finding.get("status", "Inconsistent"), severity=finding.get("severity", "warning"), blocking=bool(finding.get("blocking")), question=finding.get("question", ""),
        ))

    opener_nodes: dict[str, list[dict[str, Any]]] = {}
    sentence_styles = set()
    tense_groups: dict[str, set[str]] = {"current": set(), "former": set()}
    for bullet, entry in bullets:
        text = _normalize_horizontal_whitespace(bullet["text"])
        words = text.split()
        opener = re.sub(r"[^A-Za-z]", "", words[0]).lower() if words else ""
        opener_nodes.setdefault(opener, []).append(bullet)
        sentence_styles.add("sentence" if re.search(r"[.!?]$", text) else "fragment")
        if re.search(r"\b(?:I|me|my|we|our)\b", text, re.I):
            add(_audit_item("language", "first-person", bullet["id"], "text", "First-person wording", "Resume bullets conventionally omit first-person pronouns.", status="Needs evidence", question="Can this be restated with the same action and scope but no pronoun?"))
        if PASSIVE_CONSTRUCTION.search(text):
            add(_audit_item("language", "passive-construction", bullet["id"], "text", "Possible passive construction", "The subject performing the action is unclear.", question="Who performed this action?"))
        weak = next((phrase for phrase in WEAK_PHRASES if re.search(rf"\b{re.escape(phrase)}\b", text, re.I)), "")
        if weak:
            add(_audit_item("language", "vague-phrase", bullet["id"], "text", "Vague responsibility wording", f"“{weak}” does not identify a specific action or output.", question="What did you personally do?"))
        generic = next((phrase for phrase in GENERIC_LANGUAGE if phrase in text.lower()), "")
        if generic:
            add(_audit_item("language", "generic-language", bullet["id"], "text", "Generic or unsupported language", f"“{generic}” needs specific evidence or removal.", question="What source evidence supports this description?"))
        if len(text) < 40:
            add(_audit_item("language", "bullet-short", bullet["id"], "text", "Bullet is unusually short", f"This bullet contains {len(text)} Unicode characters.", question="Can the same facts be expressed at the requested length?"))
        if bullet.get("fitMode") == "characters" and isinstance(bullet.get("targetCharacters"), int) and len(text) > bullet["targetCharacters"]:
            add(_audit_item("language", "character-target-mismatch", bullet["id"], "text", "Character limit exceeded", f"The bullet has {len(text)} characters; its limit is {bullet['targetCharacters']}.", status="Inconsistent", question="Shorten using only supported facts to stay within the character limit."))
        group = "current" if re.search(r"\bPresent\b", entry.get("date", ""), re.I) else "former"
        if opener:
            tense_groups[group].add("past" if opener in PAST_OPENERS or opener.endswith("ed") else "present")

        if opener not in STRONG_VERBS:
            add(_audit_item("completeness", "unclear-action", bullet["id"], "text", "Action or responsibility is unclear", "The bullet does not begin with a recognized direct action.", question="What did you personally do?"))
        if not re.search(r"\d", text):
            add(_audit_item("completeness", "missing-supported-scale", bullet["id"], "text", "No measurable scale or outcome", "No verified amount, volume, duration, or outcome is stated.", question="Is there a metric or outcome you can support?"))
        lowered = text.lower()
        if not any(term in lowered for term in METHOD_TERMS):
            add(_audit_item("completeness", "missing-method", bullet["id"], "text", "Method, model, tool, or process is unclear", "The bullet does not identify how the work was performed.", question="Which supported method, model, tool, or process did you use?"))
        if not any(term in lowered for term in OUTCOME_TERMS):
            add(_audit_item("completeness", "missing-outcome", bullet["id"], "text", "Why the work mattered is unclear", "The bullet states activity without a clear supported result or purpose.", question="What supported outcome or business purpose followed?"))

    for opener, nodes in opener_nodes.items():
        if opener and len(nodes) > 1:
            for bullet in nodes[1:]:
                add(_audit_item("language", "repeated-opening-verb", bullet["id"], "text", "Repeated opening verb", f"“{opener.title()}” opens {len(nodes)} bullets.", status="Inconsistent", question="Can a different accurate verb describe this action without strengthening ownership?"))
    for right in _near_duplicates([bullet for bullet, _ in bullets], 40):
        add(_audit_item("language", "near-duplicate-bullet", right["id"], "text", "Duplicate or near-duplicate bullet", "This bullet communicates nearly the same evidence as another bullet.", status="Inconsistent", question="Is there distinct evidence for this bullet?"))
    if len(sentence_styles) > 1 and bullets:
        add(_audit_item("language", "mixed-bullet-sentence-style", bullets[0][0]["id"], "text", "Mixed fragment and sentence style", "Some bullets end with terminal punctuation while others do not.", status="Inconsistent", question="Choose one supported bullet style."))
    for group, tenses in tense_groups.items():
        if len(tenses) > 1:
            node_id = next((entry["id"] for _, entry in bullets if ("current" if re.search(r"\bPresent\b", entry.get("date", ""), re.I) else "former") == group), resume["id"])
            add(_audit_item("language", "mixed-tense", node_id, "date", f"Mixed tense in {group} roles", f"{group.title()} roles mix clearly past- and present-tense opening verbs.", status="Inconsistent", question="Which tense accurately reflects the timing of each responsibility?"))
    all_text = "\n".join(fragment["text"] for fragment in text_fragments(resume)).lower()
    if re.search(r"\binvestment banking\b", all_text) and re.search(r"\bib\b", all_text):
        add(_audit_item("language", "mixed-finance-terminology", resume["id"], "sections", "Mixed finance terminology", "Both “investment banking” and “IB” appear in equivalent content.", status="Inconsistent", question="Choose the clearest consistent term for this audience."))

    intervals = []
    for entry in experiences:
        parts = re.split(r"\s+[–—-]\s+|\s+to\s+", entry.get("date", ""), maxsplit=1, flags=re.I)
        if len(parts) == 2:
            start = _date_index(parts[0])
            end = _date_index(parts[1]) if not re.search(r"present", parts[1], re.I) else datetime.now(timezone.utc).year * 12 + datetime.now(timezone.utc).month
            if start is not None and end is not None:
                intervals.append((start, end, entry))
    intervals.sort(key=lambda interval: interval[:2])
    for previous, current in zip(intervals, intervals[1:]):
        gap = current[0] - previous[1]
        if gap > 12:
            add(_audit_item("completeness", "employment-gap-question", current[2]["id"], "date", "Unusually large employment gap", f"The recognized dates show an unexplained gap of about {gap} months; no cause is inferred.", question="Are the dates complete and accurate, and is any supported context appropriate?"))

    normalized_source = _audit_source_text(source_text)
    if normalized_source:
        source_numbers = _audit_number_tokens(normalized_source)
        source_owners = {term for term in OWNERSHIP_TERMS if re.search(rf"\b{term}\b", normalized_source)}
        for fragment in text_fragments(resume):
            lowered_value = _audit_source_text(fragment["text"])
            missing_numbers = sorted(_audit_number_tokens(lowered_value) - source_numbers)
            ownership = {term for term in OWNERSHIP_TERMS if re.search(rf"\b{term}\b", lowered_value)}
            if missing_numbers:
                add(_audit_item("evidence", "unsupported-number", fragment["nodeId"], fragment["field"], "Number lacks source evidence", f"The imported source text does not contain: {', '.join(missing_numbers)}.", status="Needs evidence", severity="error", blocking=True, question="What source supports this number?"))
            unsupported_ownership = sorted(ownership - source_owners)
            if unsupported_ownership:
                add(_audit_item("evidence", "strengthened-ownership", fragment["nodeId"], fragment["field"], "Ownership language lacks source evidence", f"The source does not support the stronger term(s): {', '.join(unsupported_ownership)}.", status="Needs evidence", severity="error", blocking=True, question="Did you actually hold this level of ownership?"))
            missing_tools = [term for term in PROTECTED_TOOLS if term in lowered_value and term not in normalized_source]
            if missing_tools:
                add(_audit_item("evidence", "unsupported-tool", fragment["nodeId"], fragment["field"], "Tool lacks source evidence", f"The source does not support the tool(s): {', '.join(missing_tools)}.", status="Needs evidence", severity="error", blocking=True, question="What source supports use of this tool?"))
            missing_scope = [term for term in PROTECTED_SCOPE if term in lowered_value and term not in normalized_source]
            if missing_scope:
                add(_audit_item("evidence", "unsupported-scope", fragment["nodeId"], fragment["field"], "Scope lacks source evidence", f"The source does not support the scope phrase(s): {', '.join(missing_scope)}.", status="Needs evidence", severity="error", blocking=True, question="What source supports this scope?"))
            missing_outcomes = [term for term in OUTCOME_TERMS if term in lowered_value and term not in normalized_source]
            if missing_outcomes:
                add(_audit_item("evidence", "unsupported-outcome", fragment["nodeId"], fragment["field"], "Outcome lacks source evidence", "The result or outcome wording is not present in the preserved source.", status="Needs evidence", severity="error", blocking=True, question="What source supports this outcome?"))
        for entry in experiences:
            organization = _audit_source_text(entry.get("organization", ""))
            if organization and organization not in normalized_source:
                add(_audit_item("evidence", "employer-not-in-source", entry["id"], "organization", "Employer lacks source evidence", "The classified employer name is not present verbatim in the parsed source.", status="Needs evidence", severity="error", blocking=True, question="Confirm the employer from the original file."))
        visible_ids = visible_node_ids(resume)
        for entry, _ in iter_nodes(resume):
            if entry.get("type") == "transaction" and entry["id"] in visible_ids:
                title = _audit_source_text(entry.get("title", ""))
                if title and title not in normalized_source:
                    add(_audit_item("evidence", "transaction-not-in-source", entry["id"], "title", "Transaction context lacks source evidence", "The classified transaction heading is not present in the parsed source.", status="Needs evidence", severity="error", blocking=True, question="Confirm the transaction context from the original file."))
    elif resume.get("source", {}).get("kind") in {"pdf-import", "docx-import", "pasted-text"}:
        add(_audit_item("evidence", "source-comparison-unavailable", resume["id"], "source", "Source comparison unavailable", "Re-run the audit with the preserved parsed text to verify protected claims.", status="Stale", severity="warning", question="Reattach the preserved import evidence."))

    for group in groups.values():
        group.sort(key=lambda item: (not item["blocking"], item["ruleId"], item["nodeId"], item["field"]))
    findings = [item for name in ("structural", "consistency", "language", "completeness", "evidence") for item in groups[name]]
    blocking_count = sum(item["blocking"] for item in findings)
    status = "blocked" if blocking_count else "ready-with-warnings" if findings else "ready"
    label = "Blocked — resolve structural or evidence errors" if blocking_count else "Ready with review findings" if findings else "Ready to open"
    return {
        "rulesetVersion": "resume-standardization-1",
        "sourceComparison": "performed" if normalized_source else "unavailable" if resume.get("source", {}).get("kind") in {"pdf-import", "docx-import", "pasted-text"} else "not-applicable",
        "asOfDate": today.isoformat(),
        "readiness": {"status": status, "label": label, "blockingCount": blocking_count, "findingCount": len(findings)},
        "groups": groups,
        "safeFixesApplied": list(applied_safe_fixes or []),
        "remainingFindings": findings,
        "pageFit": {"status": "unverified", "blocking": True, "message": "Page fit has not been verified."},
        "semanticContract": TEMPLATE_SPEC["id"],
    }


STOPWORDS = {
    "and", "or", "the", "a", "an", "to", "of", "for", "with", "in", "on", "at", "by", "from",
    "is", "are", "be", "will", "you", "your", "our", "we", "this", "that", "as", "into", "across",
    "role", "candidate", "ability", "strong", "excellent", "skills", "experience",
    # Qualifiers a resume rarely states verbatim; the skill itself is the evidence.
    "advanced", "proficiency", "proficient", "familiarity", "familiar", "knowledge", "understanding", "exposure",
    "solid", "demonstrated", "proven", "prior", "pursuing", "building", "related", "field",
    "model", "models", "modeling", "modelling", "analysis", "analyses", "including", "such",
    # Duty verbs: the resume shows the work they act on, usually in another tense.
    "build", "prepare", "support", "conduct", "perform", "assist", "create", "develop", "maintain",
}
TOOLS = (
    "Excel", "PowerPoint", "Bloomberg", "Capital IQ", "FactSet", "Python", "SQL", "Tableau",
    "DCF", "LBO", "comparable company", "precedent transaction", "financial modeling", "M&A",
)
# Reviewed investment-banking vocabulary: each term with wordings that mean the same thing. Both the
# job description and the resume are normalised with it, so "DCF" matches "discounted cash flow".
JOB_TERMS = {
    # Buy-side or sell-side alone also describes research and trading; only a deal context means M&A.
    "M&A": ("M&A", "mergers and acquisitions", "mergers & acquisitions", "merger and acquisition",
            *(f"{side} {deal}" for side in ("buy-side", "sell-side", "buyside", "sellside", "buy side", "sell side")
              for deal in ("M&A", "process", "processes", "mandate", "mandates", "transaction", "transactions", "advisory", "deal", "deals"))),
    "DCF": ("DCF", "DCFs", "discounted cash flow", "discounted cash flows"),
    "LBO": ("LBO", "LBOs", "leveraged buyout", "leveraged buyouts", "leveraged buy-out"),
    "comps": ("comps", "comparable companies", "comparable company", "trading comps", "trading comparables"),
    "precedent transactions": ("precedent transactions", "precedent transaction"),
    "Capital IQ": ("Capital IQ", "CapIQ", "Cap IQ", "S&P Capital IQ"),
    "FactSet": ("FactSet",),
    "Bloomberg": ("Bloomberg", "Bloomberg Terminal"),
    "Excel": ("Excel", "Microsoft Excel", "MS Excel"),
    "PowerPoint": ("PowerPoint", "Microsoft PowerPoint", "MS PowerPoint"),
    "financial modeling": ("financial modeling", "financial modelling", "financial model", "financial models",
                           "three-statement model", "three-statement models", "3-statement model", "3-statement models", "three statement model"),
    "valuation": ("valuation", "valuations"),
    "accretion/dilution": ("accretion/dilution", "accretion / dilution", "accretion-dilution", "accretion and dilution"),
    "pitch books": ("pitch books", "pitch book", "pitchbooks", "pitchbook"),
    "intern": ("intern", "interns", "internship", "internships"),
    "bachelor's degree": ("bachelor's degree", "bachelors degree", "bachelor's", "bachelors", "bachelor", "B.S.", "B.A.", "undergraduate degree"),
    "attention to detail": ("attention to detail", "detail-oriented", "detail oriented"),
}
NON_SKILL_TERMS = {"intern", "bachelor's degree", "attention to detail"}
# A valuation method evidences valuation work; a modeled DCF or LBO evidences financial modeling.
IMPLIED_TERMS = {"valuation": (("DCF", "comps", "precedent transactions"), None), "financial modeling": (("DCF", "LBO"), r"\bmodel")}
_TERM_LOOKUP = {" ".join(alias.lower().split()): term for term, aliases in JOB_TERMS.items() for alias in aliases}
_TERM_PATTERN = re.compile(r"(?<![\w+#&])(?:" + "|".join(re.escape(alias).replace(r"\ ", r"\s+") for alias in sorted(_TERM_LOOKUP, key=len, reverse=True)) + r")(?![\w+#&])", re.I)
_PROTECTED_PHRASES = re.compile(r"\b(?:" + "|".join(re.escape(alias) for alias in _TERM_LOOKUP if " and " in alias) + r"|financial planning and analysis)\b", re.I)
SOFTWARE_TOKENS = {"ib_excel", "ib_powerpoint", "ib_capitaliq", "ib_factset", "ib_bloomberg", "python", "sql", "tableau", "vba"}
SOFT_SKILLS = re.compile(r"\b(?:communication|teamwork|team player|collaborat\w*|interpersonal|leadership|attention to detail|detail[- ]oriented|work ethic|fast[- ]paced|problem[- ]solving|organi[sz](?:ed|ational)|multi-?task\w*|self[- ]starter|initiative|time management|analytical)\b", re.I)
CREDENTIALS = re.compile(r"\b(?:degree|bachelor|master|mba|ph\.?d|gpa|cfa|cpa|series \d+|licen[sc]\w*|certif\w*)\b|\bb\.[as]\.", re.I)
GPA_THRESHOLD = re.compile(r"\bgpa\b[^0-9.]{0,30}(\d\.\d{1,2})|(\d\.\d{1,2})\s*\+?\s*(?:/\s*4(?:\.0+)?\s*)?(?:cumulative\s+|minimum\s+)?gpa\b", re.I)
IMPORTANCE_WEIGHT = {"required": 3, "preferred": 1, "other": 1}
UNSUPPORTED_RESUME_REQUIREMENTS = ("work authorization", "authorized to work", "visa sponsorship", "background check", "equal opportunity", "salary range")
JOB_HEADING = re.compile(
    r"^(?:(?P<required>required(?: qualifications| skills)?|requirements|(?:minimum|basic) qualifications|qualifications"
    r"|what you(?:['’]ll| will)? bring|what we(?:['’]re| are) looking for|who you are|must[- ]haves?)"
    r"|(?P<preferred>preferred(?: qualifications| skills)?|nice[- ]to[- ]haves?|bonus points)"
    r"|(?P<other>(?:key )?responsibilities|duties|what you(?:['’]ll| will) do|the role|about the role|overview|job description)"
    r"|(?P<context>about (?:us|the (?:company|team|firm))|benefits|perks|what we offer|compensation))"
    r"(?:\s*:\s*|\s*$)", re.I)


def _term_token(term: str) -> str:
    return "ib_" + re.sub(r"[^a-z0-9]", "", term.lower())


def _job_terms(text: str, *, evidence: bool = False) -> tuple[str, dict[str, list[str]]]:
    """Replace each known wording with one token per term; return the wordings found for each term."""
    found: dict[str, list[str]] = {}

    def replace(match):
        if match[0] == "PitchBook":  # the data provider, not pitch books
            return match[0]
        term = _TERM_LOOKUP[" ".join(match[0].lower().split())]
        if match[0] not in found.setdefault(term, []):
            found[term].append(match[0])
        return f" {_term_token(term)} "
    original = text
    text = _TERM_PATTERN.sub(replace, text.replace("’", "'"))
    for implied, (sources, cue) in IMPLIED_TERMS.items() if evidence else ():
        source = next((term for term in sources if term in found), None)
        if implied not in found and source and (not cue or re.search(cue, original, re.I)):
            found[implied] = found[source]
            text += f" {_term_token(implied)}"
    return " ".join(text.split()), found


def _requirement_tokens(text: str) -> set[str]:
    tokens = set()
    for raw in re.findall(r"[a-z0-9+#&._-]+", text.lower().replace("'s", "")):
        token = raw.strip(".")
        if token in STOPWORDS or not re.search(r"[a-z0-9]", token):
            continue
        # Plural and singular forms are the same evidence.
        tokens.add(token[:-1] if len(token) > 3 and token.endswith("s") and not token.endswith("ss") and "_" not in token else token)
    return tokens


def _job_phrase_present(phrase: str, text: str) -> bool:
    """Match a literal skill/phrase, never SQL in NoSQL or Excel in excellent."""
    return bool(_job_phrase(phrase, text))


def _job_phrase(phrase: str, text: str):
    return re.search(r"(?<![\w+#])" + re.escape(phrase).replace(r"\ ", r"\s+") + r"(?![\w+#])", text, re.I)


def _job_requirement_text(text: str) -> str:
    text = re.sub(r"^(?:and\s+|either\s+|including\s+|such as\s+|e\.g\.,?\s+)", "", text.strip(), flags=re.I)
    text = re.sub(r"^(?:(?:proficiency|proficient|experience|exposure|familiarity|knowledge|understanding)\s+(?:in|with|of|to)\s+)", "", text, flags=re.I)
    text = re.sub(r"\s+(?:is\s+|are\s+)?(?:required|preferred|a plus|nice to have)$", "", text, flags=re.I)
    return text.strip(" .:")


def _requirement_kind(text: str, tool_hits: list[str]) -> str:
    if CREDENTIALS.search(text):
        return "credential"
    if tool_hits or set(_job_terms(text)[1]) - NON_SKILL_TERMS:
        return "hard"
    return "soft" if SOFT_SKILLS.search(text) else "other"


def parse_job(job_text: str) -> list[dict[str, Any]]:
    if not isinstance(job_text, str) or not job_text.strip():
        raise ValueError("Paste a job description before analyzing match.")
    if len(job_text) > TEMPLATE_SPEC["limits"]["maxJobChars"]:
        raise ValueError("Job description is too long.")
    _validate_text(job_text, "Job description", limit=LIMITS["maxJobTextChars"])
    # A first line that reads like a job title names the role; it is not a requirement.
    lines = [line.strip() for line in job_text.splitlines() if line.strip()]
    if (len(lines) > 1 and not JOB_HEADING.match(lines[0]) and not re.match(r"^(?:[•▪*\-–—]|\d+[.)])", lines[0])
            and len(lines[0].split()) <= 14 and not re.search(r"[.:;!?]$", lines[0])
            and not re.search(r"\b(?:required|must|preferred|experience|proficien\w*|knowledge|degree|years?|skills?|ability|abilities)\b", lines[0], re.I)):
        job_text = job_text[job_text.index(lines[0]) + len(lines[0]):]
    requirements: dict[tuple[str, ...], dict[str, Any]] = {}
    scope = "unspecified"
    for raw in re.split(r"\n+|;|,?\s+(?i:but)\s+|(?<=[.!?])\s+(?=[A-Z])|\s+[•▪]\s+|\s+[-–—]\s+(?=[A-Z])", job_text):
        text = re.sub(r"^(?:[\s•▪*\-–—]+|\d+[.)]\s*)", "", raw).strip(" .")
        text = re.sub(r"\s+", " ", text)
        if not text:
            continue
        # Headings carry importance to their list, but are not requirements themselves.
        heading = JOB_HEADING.match(text)
        if heading:
            scope = "required" if heading["required"] else "preferred" if heading["preferred"] else "context" if heading["context"] else "unspecified"
            text = text[heading.end():]
        # Company and benefits paragraphs describe the employer, not the candidate.
        if not text or scope == "context":
            continue
        leading_scope = re.match(r"^(required|preferred)\s+", text, re.I)
        if leading_scope:
            scope = leading_scope[1].lower()
            text = text[leading_scope.end():]
        item_scope = scope
        if scope == "unspecified":
            if re.search(r"\b(?:preferred|ideally|nice[- ]to[- ]have|a plus)\b", text, re.I):
                item_scope = "preferred"
            elif re.search(r"\b(?:required|requiring|requires?|must|minimum|at least)\b", text, re.I):
                item_scope = "required"
        # A hiring introduction is context. Only its explicit requirement clause is evidence.
        cue = re.search(r"\b(?:requiring|requires?)\s+", text, re.I)
        if cue:
            text = text[cue.end():]
        elif re.search(r"\b(?:seeks?|seeking|hiring|looking for)\b", text, re.I):
            continue
        text = re.sub(r"^(?:must (?:have|possess|be)|required|preferred)\s*:?\s*", "", text, flags=re.I)
        # "The ideal candidate will have ..." introduces the requirement; it is not part of it.
        text = re.sub(r"^(?:the\s+)?(?:ideal\s+|successful\s+)?(?:candidates?|applicants?|you)\s+(?:will\s+|should\s+|must\s+)?(?:have|possess|bring)\s+", "", text, flags=re.I)
        if not text:
            continue
        negated = bool(re.search(r"\b(?:no|not|never|without)\b", text, re.I))
        # Keep negated and non-resume conditions intact: splitting would reverse their meaning.
        # Explicit optional conditions are not required and do not enter the denominator.
        # A paragraph too long to split reliably is shown, but not scored.
        unsupported = negated or len(text) > 500 or bool(re.search(r"\boptional\b", text, re.I)) or any(_job_phrase_present(term, text) for term in UNSUPPORTED_RESUME_REQUIREMENTS)
        if re.search(r"\b(?:benefits|paid (?:holidays|leave|time off)|equal opportunity|salary|compensation)\b", text, re.I):
            unsupported = True
        if unsupported:
            groups = [[text]]
        else:
            # AND produces separate checks; OR remains one alternative group. Oxford-comma
            # alternatives (Excel, Python, or SQL) belong to one group, not three demands.
            text = re.sub(r"\band/or\b", "or", text, flags=re.I)
            # Finance disciplines and parenthetical examples ("(DCF, LBO, comps)") stay whole.
            split_text = _PROTECTED_PHRASES.sub(lambda match: re.sub(r"\band\b", "\x00", match[0], flags=re.I), text)
            # "written and verbal communication skills" is one skill wherever it sits in a sentence.
            split_text = re.sub(r"\b(written|verbal|oral)\s+and\s+(?=(?:written|verbal|oral)\b)", "\\1 \x00 ", split_text, flags=re.I)
            split_text = re.sub(r"\([^()]*\)", lambda match: re.sub(r"\band\b", "\x00", re.sub(r"\bor\b", "\x02", match[0].replace(",", "\x01"), flags=re.I), flags=re.I), split_text)
            parts = re.split(r",\s*(?:and\s+)?|\s+and\s+", split_text, flags=re.I)
            # "Strong written and verbal communication skills" is one skill with two adjectives.
            coordinated = (len(parts) > 1 and re.search(r"\b(?:skills|abilities|communication|skillset)$", parts[-1], re.I)
                           and all(len(re.sub(r"^(?:strong|excellent|exceptional|solid|superior|outstanding|good|great|effective)\s+", "", part, flags=re.I).split()) == 1 for part in parts[:-1]))
            if coordinated:
                groups = [[split_text]]
            elif "," in split_text and re.search(r"\bor\b", split_text, re.I) and not re.search(r"\band\b", split_text, re.I):
                groups = [re.split(r",\s*(?:or\s+)?|\s+or\s+", split_text, flags=re.I)]
            else:
                # Mixed AND/OR prose: each AND part keeps its own alternatives.
                groups = [re.split(r"\s+or\s+", group, flags=re.I) for group in parts]
            groups = [[part.replace("\x00", "and").replace("\x01", ",").replace("\x02", "or") for part in group] for group in groups]
        # Carry shared qualifications across a list: accounting alone cannot satisfy
        # "a degree in finance or accounting", nor SQL alone a duration requirement.
        qualifier = re.match(r"^(.+?\bdegree\s+in\s+|(?:at least\s+)?\d+\+?\s+years?(?:\s+of)?\s+experience\s+(?:in|with)\s+|(?:advanced|expert)\s+)", text, re.I)
        prefix = qualifier[1] if qualifier and not unsupported else ""
        for group in groups:
            group_text = " ".join(group)
            group_scope = item_scope
            if re.search(r"\b(?:required|must|minimum|at least)\b", group_text, re.I):
                group_scope = "required"
            elif re.search(r"\b(?:preferred|ideally|nice[- ]to[- ]have|a plus)\b", group_text, re.I):
                group_scope = "preferred"
            options = []
            for part in group:
                part = part.strip()
                if prefix and not part.lower().startswith(prefix.lower()):
                    part = prefix + part
                option = part if unsupported else _job_requirement_text(part)
                # A bare duty verb split from its object ("Build" in "Build and maintain models") asks for nothing.
                if option and option not in options and (unsupported or _requirement_tokens(_job_terms(option)[0])):
                    options.append(option)
            if not options:
                continue
            key = tuple(sorted(option.casefold() for option in options))
            tool_hits = [tool for tool in TOOLS if any(_job_phrase_present(tool, option) for option in options)]
            if group_scope in {"required", "preferred"}:
                category = "must-have" if group_scope == "required" else "preferred"
            elif tool_hits:
                category = "tool"
            elif re.search(r"\b\d+\+?\s+years?\b|\b(?:intern|analyst|associate|bachelor|master|mba)\b", " ".join(options), re.I):
                category = "seniority"
            else:
                category = "responsibility"
            item = {"text": " or ".join(options), "category": category, "tools": tool_hits, "scope": group_scope,
                    "importance": {"required": "required", "preferred": "preferred"}.get(group_scope, "other"),
                    "kind": _requirement_kind(" ".join(options), tool_hits),
                    "alternatives": options, "sourceText": raw.strip(), "excluded": unsupported}
            existing = requirements.get(key)
            if existing is None and len(requirements) >= 80:
                raise ValueError("More than 80 distinct requirements were found. Analyze a shorter, focused job description so every requirement can be assessed.")
            if existing is None or (existing["scope"] != "required" and group_scope == "required"):
                requirements[key] = item
    return [{"id": f"req-{index + 1}", **item} for index, item in enumerate(requirements.values())]


def _job_option(text: str) -> dict[str, Any]:
    # Parenthetical examples illustrate the requirement; the words outside them are what is assessed.
    core = re.sub(r"\([^()]*\)", " ", text)
    canon, found = _job_terms(core if _requirement_tokens(_job_terms(core)[0]) else text)
    return {"text": text, "canon": canon, "found": found, "tokens": _requirement_tokens(canon)}


def _job_evidence_score(option: dict[str, Any], fragment: dict[str, Any]) -> float:
    if not fragment["raw"]:
        return 0.0
    # Single-character languages and short skills must not become an empty token set.
    if option["canon"] and _job_phrase_present(option["canon"], fragment["canon"]):
        return 1.0
    if not option["tokens"]:
        return 0.0
    overlap = len(option["tokens"] & fragment["tokens"]) / len(option["tokens"])
    duration = re.search(r"\b(\d+)\+?\s+years?\b", option["text"], re.I)
    if duration and not re.search(rf"\b{duration[1]}\+?\s+years?\b", fragment["raw"], re.I):
        overlap = min(0.5, overlap)
    # Tools alone cannot establish proficiency, duration, methods or other qualifiers.
    return 1.0 if overlap == 1 else min(0.5, overlap)


def _matched_as(option: dict[str, Any], fragment: dict[str, Any]) -> str | None:
    """The resume's own wording for the matched requirement, so a synonym match is visible."""
    words = [word for term in option["found"] for word in fragment["found"].get(term, [])]
    if words:
        return ", ".join(dict.fromkeys(words))
    phrase = _job_phrase(re.sub(r"\([^()]*\)", " ", option["text"]).strip(), fragment["raw"])
    return phrase[0] if phrase else None


def _evidence_locations(resume: dict[str, Any]) -> dict[str, str | None]:
    locations: dict[str, str | None] = {}
    for section in resume["sections"]:
        title = section.get("title", "")
        location = (section["type"] if section["type"] in {"education", "experience"}
                    else "summary" if re.search(r"summary|profile|objective|about", title, re.I)
                    else "experience" if re.search(r"leadership|activit|extracurricular|volunteer|project", title, re.I)
                    else "skills" if section["type"] == "skills" else None)
        locations.update((node["id"], location) for node, _ in iter_nodes({"sections": [section]}))
    return locations


def _term_list(text: str) -> bool:
    """A keyword list rather than prose: no opening action verb, and short separated items or mostly known terms."""
    words = text.split()
    opener = words[0].lower().strip(",.") if words else ""
    if not opener or opener in STRONG_VERBS or opener.endswith("ed"):
        return False
    items = [item for item in re.split(r"[,|•·]", text) if item.strip()]
    tokens = _job_terms(text)[0].split()
    return (len(items) >= 3 and all(len(item.split()) <= 4 for item in items)
            or len(tokens) >= 3 and sum(token.startswith("ib_") for token in tokens) * 2 >= len(tokens))


def _resume_gpa(fragment: dict[str, str]) -> float | None:
    match = (re.match(r"(\d\.\d{1,2})\b", fragment["text"]) if fragment["field"] == "gpa"
             else re.search(r"\bgpa\b\W{0,3}(\d\.\d{1,2})", fragment["text"], re.I))
    return float(match[1]) if match else None


def match_job(resume: dict[str, Any], job_text: str) -> dict[str, Any]:
    validate_resume(resume)
    requirements = parse_job(job_text)
    nodes = {node["id"]: node for node, _ in iter_nodes(resume)}
    locations = _evidence_locations(resume)
    evidence_fields = {"bullet": {"text"}, "detail": {"value"}, "labeled": {"value"}, "education": {"degree"}, "experience": {"role"}}
    all_fragments = text_fragments(resume)
    fragments = []
    for fragment in all_fragments:
        if fragment["field"] not in evidence_fields.get(nodes[fragment["nodeId"]].get("type"), set()):
            continue
        # Negative declarations are not affirmative evidence. Separate sentences/clauses can
        # still support another skill (e.g. "No SQL experience; used Excel for reports").
        # Abbreviations (B.A.) and decimals (3.85, $1.2B) are not clause ends.
        raw = " ".join(clause for clause in re.split(r"[;!?]|(?<!\b[A-Za-z])\.(?!\d)|\bbut\b", fragment["text"], flags=re.I)
                       if not re.search(r"\b(?:no|not|never|without|lack(?:s|ing)?)\b", clause, re.I))
        canon, found = _job_terms(raw, evidence=True)
        location = locations.get(fragment["nodeId"])
        fragments.append({**fragment, "raw": raw, "canon": canon, "found": found, "tokens": _requirement_tokens(canon),
                          "location": location, "listed": location == "skills" or _term_list(raw)})
    gpas = [(gpa, fragment) for fragment in all_fragments if (gpa := _resume_gpa(fragment)) is not None]
    weighted_total = weighted_earned = 0.0
    results = []
    for requirement in requirements:
        matched_as = location = None
        if requirement["excluded"]:
            status, evidence = "unsupported", []
            reason = "This condition is optional/negated or cannot be established from resume evidence; it is excluded from the score."
        elif threshold := next((float(match[1] or match[2]) for option in requirement["alternatives"] if (match := GPA_THRESHOLD.search(option))), None):
            # A GPA requirement is a number to compare, not a phrase to find.
            best_gpa, fragment = max(gpas, key=lambda item: item[0], default=(None, None))
            evidence = [{"nodeId": fragment["nodeId"], "field": fragment["field"], "text": fragment["text"], "confidence": 1.0}] if fragment else []
            if best_gpa is not None and best_gpa >= threshold:
                status, matched_as, location = "matched", f"GPA {fragment['text'] if fragment['field'] == 'gpa' else best_gpa}", locations.get(fragment["nodeId"])
                reason = f"The resume shows a GPA of {best_gpa:.2f}, meeting the stated {threshold:.1f} minimum."
            else:
                status = "missing"
                reason = (f"The resume shows a GPA of {best_gpa:.2f}, below the stated {threshold:.1f} minimum." if best_gpa is not None
                          else "No GPA appears on the resume.")
        else:
            options = [_job_option(option) for option in requirement["alternatives"]]
            role_words = re.search(r"\b(?:intern(?:ship)?|analyst|associate|manager|director|engineer)\b", requirement["text"], re.I)
            ranked = []
            for fragment in fragments:
                if fragment["field"] == "role" and not role_words:
                    continue
                score, option = max(((_job_evidence_score(option, fragment), option) for option in options), key=lambda item: item[0])
                if score:
                    ranked.append((score, option, fragment))
            # Equal scores: wording in use beats a list, and work experience beats coursework.
            ranked.sort(key=lambda item: (item[0], not item[2]["listed"], item[2]["location"] == "experience"), reverse=True)
            best = ranked[0] if ranked else (0.0, None, None)
            outside_skills = next((item for item in ranked if not item[2]["listed"]), (0.0, None, None))
            software = all(option["tokens"] and option["tokens"] <= SOFTWARE_TOKENS for option in options)
            evidence = [{"nodeId": fragment["nodeId"], "field": fragment["field"], "text": fragment["text"], "confidence": round(score, 2)}
                        for score, _, fragment in ranked[:3] if score >= 0.25]
            decisive = best
            if outside_skills[0] == 1 or (best[0] == 1 and software):
                decisive = outside_skills if outside_skills[0] == 1 else best
                status, reason = "matched", "Explicit wording supports this requirement or one of its alternatives; this does not verify proficiency."
            elif best[0] == 1:
                status, reason = "partial", ("Listed in Skills only" if best[2]["location"] == "skills" else "Only in a list of terms") + \
                    ". A role, project or degree that shows this in use would count fully."
            elif best[0] >= 0.25:
                status, reason = "partial", "Related wording exists, but the complete requirement is not demonstrated."
            else:
                status, reason = "missing", "No evidence-backed match was found; do not add this claim unless the user supplies proof."
            if status != "missing":
                matched_as, location = _matched_as(decisive[1], decisive[2]), decisive[2]["location"]
        if not requirement["excluded"]:
            weight = IMPORTANCE_WEIGHT[requirement["importance"]]
            weighted_total += weight
            weighted_earned += weight * {"matched": 1.0, "partial": 0.5}.get(status, 0.0)
        results.append({**requirement, "status": status, "evidence": evidence, "reason": reason, "matchedAs": matched_as, "evidenceLocation": location})
    counts = {status: sum(item["status"] == status for item in results) for status in ("matched", "partial", "missing", "unsupported")}
    summary = {importance: {status: sum(item["importance"] == importance and item["status"] == status and not item["excluded"] for item in results)
                            for status in ("matched", "partial")} | {"total": sum(item["importance"] == importance and not item["excluded"] for item in results)}
               for importance in ("required", "preferred")}
    return {
        "score": round(100 * weighted_earned / weighted_total) if weighted_total else None,
        "assessable": bool(weighted_total),
        "requirements": results,
        "counts": counts,
        "summary": summary,
        "explanation": ("Match checks explicit resume wording against requirements extracted from the job description. Required items count three times, preferred and other items once; partial evidence counts half. Common investment-banking wordings count as the same skill (DCF and discounted cash flow). Alternatives need one supported option; a skill named only in Skills counts as partial unless it is a software tool; non-resume conditions are excluded. Review the extracted list for accuracy. This is not an ATS or hiring prediction."
                        if weighted_total else "No scorable requirements were found. Include specific skills, qualifications or responsibilities; non-resume conditions are not scored."),
    }
