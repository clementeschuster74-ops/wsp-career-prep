"""Contact details never reach an AI provider: requests and page images carry masks.

A mask keeps a value's shape (letters -> x, digits -> 0), so the rendered contact line keeps
its width. A street address (it has a number) is masked; a plain city/state location is not,
as entries share it. Presence and validity stay checked locally by resume_core; AI edits
never target the personal fields (see ai_service._apply_intake_changes).
"""
from contextlib import contextmanager
from contextvars import ContextVar
from copy import deepcopy
from functools import wraps
import re

from resume_core import iter_nodes

CONTACT_FIELDS = ("name", "address", "phone", "email", "website")
EMAIL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")
# Exactly 3-3-4 digits as one token, so year ranges ("2025 - 2026") and longer numbers never match.
PHONE = re.compile(r"(?<![\w.])(?:\+\d{1,3}[\s.-]?)?(?:\(\d{3}\)\s?|\d{3}[\s.-]?)\d{3}[\s.-]?\d{4}(?!\w)")
PROFILE = re.compile(r"(?:https?://)?(?:[\w-]+\.)*linkedin\.com/[^\s,;)]*", re.I)
NOTE = ("\nThe candidate's name, email, phone, address and links are masked for privacy (x and 0 "
        "characters) in the data and the image; the app checks them locally. Do not comment on, "
        "quote or edit contact details.")
_pairs = ContextVar("contact_pairs", default=None)  # None: no private scope entered


def _private(field: str, value: str) -> bool:
    # A city/state location is shared with entry locations and is not a street address.
    return field != "address" or any(c.isdigit() for c in value)


def mask(value: str) -> str:
    return "".join("0" if c.isdigit() else ("X" if c.isupper() else "x") if c.isalpha() else c for c in value)


def _contact_pairs(resume) -> tuple:
    """(value, mask) for every contact value, longest first; the title loses name words too."""
    found, names = {}, set()
    if not isinstance(resume, dict):
        return ()
    for node, _ in iter_nodes(resume):
        if node.get("type") != "personal":
            continue
        for field in CONTACT_FIELDS:
            value = node.get(field)
            if isinstance(value, str) and value.strip() and _private(field, value):
                value = value.strip()
                found[value] = mask(value)
                if field == "website":
                    bare = re.sub(r"^https?://(?:www\.)?", "", value, flags=re.I).rstrip("/")
                    found[bare] = mask(bare)
                if field == "name":
                    names.update(word for word in re.findall(r"[^\W\d_]{2,}", value))
    title = resume.get("title")
    if isinstance(title, str) and names:
        masked = re.sub(r"\b(?:" + "|".join(map(re.escape, names)) + r")\b", lambda m: mask(m[0]), title, flags=re.I)
        if masked != title:
            found[title] = masked
    return tuple(sorted(((value, masked) for value, masked in found.items() if len(value) >= 2),
                        key=lambda pair: -len(pair[0])))


def _scrub_text(text: str) -> str:
    for value, masked in _pairs.get() or ():
        text = re.sub(re.escape(value), masked, text, flags=re.I)
    for pattern in (EMAIL, PROFILE, PHONE):
        text = pattern.sub(lambda m: mask(m[0]), text)
    return text


def scrub(value):
    """Mask contact details in every string of an AI request (keys are schema names)."""
    if isinstance(value, str):
        return _scrub_text(value)
    if isinstance(value, dict):
        return {key: scrub(item) for key, item in value.items()}
    if isinstance(value, list):
        return [scrub(item) for item in value]
    return value


def active() -> bool:
    return _pairs.get() is not None


def redact(resume: dict) -> dict:
    """A copy whose personal fields and title show masks: the only resume a page image is rendered from."""
    copy = deepcopy(resume)
    token = _pairs.set(_contact_pairs(resume))
    try:
        for node, _ in iter_nodes(copy):
            if node.get("type") == "personal":
                for field in CONTACT_FIELDS:
                    if isinstance(node.get(field), str) and _private(field, node[field]):
                        node[field] = mask(node[field])
        if isinstance(copy.get("title"), str):
            copy["title"] = _scrub_text(copy["title"])
    finally:
        _pairs.reset(token)
    return copy


@contextmanager
def scope(resume):
    """Mask this resume's contact values in every AI request made inside the block."""
    token = _pairs.set(_contact_pairs(resume))
    try:
        yield
    finally:
        _pairs.reset(token)


def private(function):
    """Scope an AI entry point that takes the request data (with its resume) first."""
    @wraps(function)
    def wrapper(data, *args, **kwargs):
        with scope(data.get("resume") if isinstance(data, dict) else None):
            return function(data, *args, **kwargs)
    return wrapper


def capture_resume(resume: dict) -> dict:
    """The page image an AI sees is always rendered from the redacted copy."""
    import resume_vision
    return resume_vision.capture_resume(redact(resume))
