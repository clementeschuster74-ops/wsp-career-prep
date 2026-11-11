"""Contact details never reach an AI provider: requests and page images carry masks.

One scrubber masks every AI text payload and the resume copy a page image is rendered from:
the resume's own contact values (and each capitalized name word) anywhere in the text, plus
emails, phone numbers, profile links and street addresses written in any field or message.
A mask keeps a value's shape (letters -> x, digits -> 0), so positions and the rendered contact
line keep their width. A plain city/state location is not masked, as entries share it.
Presence and validity stay checked locally by resume_core; AI edits never target the personal
fields (see ai_service._apply_intake_changes).
"""
from contextlib import contextmanager
from contextvars import ContextVar
from functools import wraps
import re

from resume_core import iter_nodes

CONTACT_FIELDS = ("name", "address", "phone", "email", "website")
EMAIL = re.compile(r"[\w.+-]+(?:@|\s*[\[(]\s*at\s*[\])]\s*)[\w-]+(?:(?:\.|\s*[\[(]\s*dot\s*[\])]\s*)[\w-]+)+", re.I)
# North American 3-3-4 numbers, or any number written with a +country code; never year ranges
# ("2025 - 2026"), dollar amounts or longer digit runs.
PHONE = re.compile(r"(?<![\w.$/])(?:\+\d{1,3}(?:[\s.-]?\(?\d{2,4}\)?){2,4}"
                   r"|(?:1[\s.-]?)?(?:\(\d{3}\)\s*|\d{3}\s*[.-]?\s*)\d{3}\s*[.-]?\s*\d{4})(?![\w/])")
# Links: any URL, a bare domain with a common personal TLD ("avery.dev", "github.com/x"), "LinkedIn: in/x".
PROFILE = re.compile(r"(?:https?://|www\.)[^\s,;)|]+|\b[\w-]+(?:\.[\w-]+)*\.(?:com|org|net|io|dev|me|co|ai|app|info|site|page|tech)\b(?:/[^\s,;)|]*)?"
                     r"|\b(?:linkedin|github)\s*:\s*[^\s,;|]+", re.I)
STREET = re.compile(r"\b\d{1,6}[A-Za-z]?\s+(?:[A-Z0-9][\w'.-]*\s+){1,4}(?:St|Street|Ave|Avenue|Rd|Road|Blvd|Boulevard|Ln|Lane|"
                    r"Dr|Drive|Ct|Court|Way|Pl|Place|Ter|Terrace|Pkwy|Parkway|Hwy|Highway|Cir|Circle|Sq|Square)\b\.?"
                    r"(?:,?\s*(?:Apt|Apartment|Suite|Ste|Unit|Fl|Floor|#)\.?\s*#?[\w-]+)?")
ZIP = re.compile(r"\b[A-Z]{2}\s+\d{5}(?:-\d{4})?\b")
ADDRESS_LINE = re.compile(r"\b(?:home |mailing |street )?address\s*:[^\n|]*", re.I)
PATTERNS = (EMAIL, PROFILE, ADDRESS_LINE, STREET, ZIP, PHONE)
NOTE = ("\nThe candidate's name, email, phone, address and links are masked for privacy (x and 0 "
        "characters) in the data and the image; the app checks them locally. Do not comment on, "
        "quote or edit contact details.")
_terms = ContextVar("contact_terms", default=None)  # None: no private scope entered


def _private(field: str, value: str) -> bool:
    # A city/state location is shared with entry locations and is not a street address.
    return field != "address" or any(c.isdigit() for c in value)


def mask(value: str) -> str:
    return "".join("0" if c.isdigit() else ("X" if c.isupper() else "x") if c.isalpha() else c for c in value)


def _contact_terms(resume) -> tuple:
    """Every contact value (longest first), a pattern for the name's words, and what each mask hid."""
    found, names = set(), set()
    if not isinstance(resume, dict):
        return (), None, {}
    for node, _ in iter_nodes(resume):
        if node.get("type") != "personal":
            continue
        for field in CONTACT_FIELDS:
            value = node.get(field)
            if isinstance(value, str) and value.strip() and _private(field, value):
                found.add(value.strip())
                if field == "website":
                    found.update(part.strip() for part in value.split(" | "))
                    found.add(re.sub(r"^https?://(?:www\.)?", "", value.strip(), flags=re.I).rstrip("/"))
                if field == "name":
                    names.update(re.findall(r"[^\W\d_]{2,}", value))
    # A name word is masked whole when capitalized or inside a handle, so "park" or "grace" in prose survive.
    words = re.compile(r"(?<![^\W_])(?:" + "|".join(map(re.escape, sorted(names, key=len, reverse=True))) + r")(?![^\W_])", re.I) if names else None
    return tuple(sorted((value for value in found if len(value) >= 2), key=len, reverse=True)), words, {}


def _joined(match) -> bool:
    """A name word inside a handle or file name ("avery-lin.dev", "avery_lin_resume.pdf")."""
    before, after = match.string[match.start() - 1:match.start()], match.string[match.end():match.end() + 2]
    return before in {"-", "_"} or after[:1] in {"-", "_"} or (after[:1] == "." and after[1:].isalpha())


def _scrub_text(text: str) -> str:
    values, words, hidden = _terms.get() or ((), None, {})

    def hide(value):
        hidden.setdefault(mask(value), set()).add(value)
        return mask(value)
    for value in values:
        # Whole values only, like name words: a one-word name ("Ana") is not masked inside "Analyzed". An edge that
        # is punctuation, such as a phone number's bracket, needs no boundary.
        bounded = (r"(?<![^\W_])" if value[0].isalnum() else "") + re.escape(value) + (r"(?![^\W_])" if value[-1].isalnum() else "")
        text = re.sub(bounded, lambda m: hide(m[0]), text, flags=re.I)
    if words:
        # Node ids ("demo-07-cody-harmon") are references, not text: only capitalized words change there.
        ident = re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)+", text)
        text = words.sub(lambda m: hide(m[0]) if m[0][0].isupper() or (not ident and _joined(m)) else m[0], text)
    for pattern in PATTERNS:
        text = pattern.sub(lambda m: hide(m[0]), text)
    return text


def scrub(value):
    """Mask contact details in every string of an AI request or page copy (keys are schema names)."""
    if isinstance(value, str):
        return _scrub_text(value)
    if isinstance(value, dict):
        return {key: scrub(item) for key, item in value.items()}
    if isinstance(value, list):
        return [scrub(item) for item in value]
    return value


def restore(value):
    """Put back what a mask hid in an AI response (when one value had that mask), so a rewrite that
    keeps "Xxxxx built..." never writes the mask into the resume."""
    _, _, hidden = _terms.get() or ((), None, {})
    if isinstance(value, str):
        for masked, originals in sorted(hidden.items(), key=lambda item: -len(item[0])):
            if len(originals) == 1 and masked not in originals:
                value = re.sub(r"(?<!\w)" + re.escape(masked) + r"(?!\w)", lambda _: next(iter(originals)), value)
        return value
    if isinstance(value, dict):
        return {key: restore(item) for key, item in value.items()}
    if isinstance(value, list):
        return [restore(item) for item in value]
    return value


def active() -> bool:
    return _terms.get() is not None


@contextmanager
def scope(resume):
    """Mask this resume's contact values in every AI request made inside the block."""
    token = _terms.set(_contact_terms(resume))
    try:
        yield
    finally:
        _terms.reset(token)


def redact(resume: dict) -> dict:
    """A scrubbed copy of the whole resume: the only resume a page image is rendered from."""
    with scope(resume):
        return scrub(resume)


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
