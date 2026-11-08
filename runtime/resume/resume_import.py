"""Rule-based resume text parser (an in-repo source, not an upstream snapshot).

Reads a resume the way a typical applicant tracking system does: section headings by
vocabulary or capitals, entries by dates and line shape (tabs, wide gaps, pipes, one- or
two-line headers), contact details by pattern anywhere in the header band. Every source
line is either placed in a field or kept, one row per line, under "Text to review".
"""

from __future__ import annotations

import re
import unicodedata
from difflib import SequenceMatcher
from pathlib import Path

from resume_core import MAX_RESUME_NODES, MONTH_PATTERN, US_STATE_ABBREVIATIONS, blank_resume, iter_nodes, new_id, utc_now, validate_resume

REVIEW_TITLE = "Text to review"
_SIDE_BY_SIDE = "This text looks like two columns pasted side by side. Paste one column at a time, or upload the PDF."
_FILE_COLUMNS = "This file has two columns, so some lines may have been read out of order. Check the lines flagged for review."
_INVISIBLE = re.compile("[\u200b-\u200d\u2060\ufeff\ufe0f\u2600-\u26ff\u2709\U0001f000-\U0001faff]")
_BULLET = re.compile(r"^(?:[•●◦○▪■□▫➢➤►▸▹✓✔✦❖◆◇⁃∙·*→»›‣§⦿\uf0a7\uf0a8\uf0b7\uf076\uf0d8\uf0fc]|[-–—](?=\s)|[on](?=\s)|\d{1,2}[.)](?=\s))\s*")
_SUB_BULLETS = "o◦○□▫\uf0a7"
_COLUMNS = re.compile(r"\t+|\s{2,}|\s*\|\s*|\s+[·•◇◆❖♦⋄]\s+|\s+[–—]\s+")
_SEASON = "Spring|Summer|Fall|Autumn|Winter"
_POINT = (rf"(?:(?:{MONTH_PATTERN}\.?(?:\s+\d{{1,2}}(?:st|nd|rd|th)?\b)?|{_SEASON})\s*[,/]?\s*(?:19|20)\d{{2}}|{MONTH_PATTERN}\.?\s*['’]\d{{2}}"
          r"|\d{1,2}/\d{1,2}/(?:19|20)?\d{2}|\d{1,2}/(?:19|20)?\d{2}|(?:\d{1,2}\.)?\d{1,2}\.(?:19|20)\d{2}|(?:19|20)\d{2}-(?:0[1-9]|1[0-2])(?!\d)|(?:19|20)\d{2})")
_RANGE = r"\s*(?:-|–|—|to|until|through)\s*"
_ESTIMATE = r"expected|anticipated|projected|estimated|est\."  # '10/09/27 (expected)'
# A range from a month or season to a dated end ('Jan–Apr ’26'); a year to a two-digit year ('2024–26', not '2024 - 15 deals');
# an open end ('2024 -' at the end of its column).
_DATE = re.compile(rf"\(?(?<![\w/$.-])(?:(?:Expected|Anticipated|Graduat\w*|Since|Closed|Signed)\s*:?\s+)?"
                   rf"(?:(?:{MONTH_PATTERN}\.?|{_SEASON}){_RANGE}{_POINT}|{_POINT}(?:{_RANGE}(?:{_POINT}|Present|Current|Now|Today|Ongoing|['’]?\d{{2}}(?![\d/.,:]|\s+[a-z]))"
                   rf"|\s*[-–—](?=\s*(?:$|\t|\s\s|\|)))?)(?:\s*\((?:[^()]*\d[^()]*|{_ESTIMATE})\))?\)?(?![\w/%])", re.I)
_DURATION = re.compile(r"\(([^()]*\b(?:years?|months?|summers?|semesters?|weekends?)\b[^()]*)\)\s*$", re.I)  # '(3 years)' in place of dates
_DETAIL = re.compile(r"^([A-Z][\w&/'’().+ -]{0,38}?)\s*:\s*(\S.*)$")
_GPA = re.compile(r"(?:(?:Cumulative|Overall|Major|Cum\.?)\s+)?GPA\s*(?:of\s*)?:?\s*(\d\.\d{1,2}(?:\s*/\s*\d(?:\.\d{1,2})?)?)|(\d\.\d{1,2}(?:\s*/\s*\d(?:\.\d{1,2})?)?)\s+GPA", re.I)
_EMAIL = re.compile(r"[\w.+'-]+@[\w-]+(?:\.[\w-]+)+")
_URL = re.compile(r"(?:https?://|www\.)[^\s|,;·•]+|\b(?:[\w-]+\.)+(?:com|org|net|io|me|dev|co|ai|app|edu|us|uk|ca|info)\b(?:/[^\s|,;·•]*)?", re.I)
_PHONE = re.compile(r"(?<![\w/.])(?:\+\d{1,3}[\s.-]?)?(?:\(\d{1,4}\)[\s.-]?)?\d{2,5}(?:[\s.-]\d{2,6}){1,4}(?![\w/])")
_CONTACT_SEPARATORS = re.compile(r"\t+|\s{2,}|\s*[|•·◇◆❖♦⋄✦]\s*|\s+[–—-]\s+")
_LABELLED = re.compile(r"(?i)^(name|address|location|e-?mail|phone|tel|telephone|mobile|cell|linkedin|website)\s*:\s*(\S.*)$")
_CONTACT_LABEL = re.compile(r"(?i)(?:e-?mail|phone|tel|mobile|cell|linkedin|website|portfolio|github|address|location)\s*:?")
_SCHOOL = re.compile(r"\b(?:University|College|Institute|School|Academy|Polytechnic|Conservatory|Universit[éeàä]t?|Universidad|Gymnasium|Lyc[ée]e|Liceo|Colegio|\w*schule)\b", re.I)
_QUALIFICATION = (r"A[- ]?Levels?|AS[- ]Levels?|I?GCSEs?|(?:International )?Baccalaureate|IB Diploma|Abitur|Leaving Certificate|High School Diploma"
                  r"|Matura|Maturit[àéä]t?|Baccalaur[ée]at|Bachillerato|Laurea|Diplom|Staatsexamen")
_DEGREE = re.compile(rf"\b(?:{_QUALIFICATION}|Bachelor|Master|Doctor|Associate(?:'s)? (?:of|in|degree)|B\.\s?[AS]\.?|BA|BS|BSc|B\.?B\.?A\.?|BSBA|M\.\s?[AS]\.?|MSc|[BM]\.\s?Sc|A\.A\.S|AAS|M\.?B\.?A\.?|Ph\.?D\.?|J\.?D\.?|Minor|Major|Concentration|Diploma|Certificate|Candidate|Exchange|Study Abroad)\b", re.I)
TRANSACTION_HEADING = re.compile(r"^(?:selected |representative |notable )?(?:transaction|deal)s?(?: experience)?:?$", re.I)
_PAGE_MARK = re.compile(r"(?i)^(?:page\s+)?\d+\s*(?:of|/)\s*\d+$|^page(?:\s+\d+)?$")
# Our own word lists (no third-party code): what a section heading, a job title and an organization usually contain.
_HEADING_WORDS = set("""education educational academic academics background history record experience experiences
    professional work employment career internship internships relevant related additional other selected leadership
    activities activity extracurricular extracurriculars extra-curricular involvement volunteer volunteering community
    service campus affiliations memberships organizations skills skill technical computer certifications certificates
    licenses languages language interests hobbies awards honors honours achievements accomplishments publications
    presentations qualifications competencies proficiencies core key summary profile objective about me statement
    overview contact information details projects project research coursework courses training tools technologies
    personal finance financial investment banking industry military teaching positions responsibility transaction transactions
    deal deals top and of the my""".split())
_HEADING_KINDS = (
    ("contact", r"\bcontact\b|^personal (?:information|details)$"),
    ("education", r"\beducation|\bacademic (?:background|history|record)\b|^academics$"),
    ("summary", r"\b(?:summary|profile|objective|about|overview|statement)\b"),
    ("leadership", r"\b(?:leadership|positions of responsibility|activit|extracurricular|extra-curricular|involvement|volunteer|community|service|affiliations|memberships|organizations)"),
    ("experience", r"\b(?:experiences?|employment|work history|internships?|(?:career|professional|work|employment) (?:history|background)|projects?|research)\b"),
    ("list", r"."),
)
_TITLE_WORDS = set("""analyst analysts associate intern interns internship manager director president vp vice officer treasurer
    secretary chair chairman chairwoman chairperson founder co-founder cofounder engineer developer consultant assistant
    coordinator specialist representative researcher fellow member lead leader captain head trader advisor adviser tutor
    teacher instructor volunteer mentor executive ambassador editor writer apprentice trainee clerk supervisor administrator
    accountant auditor scientist designer strategist banker extern delegate organizer recruiter chief ceo cfo coo cto
    owner principal cashier server dishwasher attendant counselor bookkeeper commissioner player""".split())
_ORG_WORDS = set("""inc llc llp lp ltd plc corp corporation company co group partners capital bank securities advisors
    advisory holdings management ventures equity fund funds associates consulting university college institute school
    academy club society association foundation council committee organization network firm labs laboratory
    technologies solutions services financial investments trust hospital center centre agency department government
    museum church team league chapter fraternity sorority union exchange markets research ag gmbh sgr srl sarl kgaa banca banco banque""".split())
_CITY_PREFIXES = {"New", "San", "Los", "Las", "St.", "Saint", "Fort", "Salt", "Santa", "El", "Palo", "Kansas", "Oklahoma", "Jersey", "Hong", "Tel", "Mexico", "Rio", "Sao", "São"}
_TABLE_LABELS = {"school", "degree", "dates", "date", "gpa", "company", "employer", "organization", "title", "role", "position", "location", "institution"}
_COUNTRIES = {"usa", "us", "u.s.", "united states", "canada", "united kingdom", "uk", "england", "scotland", "ireland", "india",
              "china", "hong kong", "singapore", "japan", "korea", "south korea", "germany", "france", "switzerland", "netherlands",
              "spain", "italy", "australia", "new zealand", "brazil", "mexico", "uae", "united arab emirates", "israel", "nigeria",
              "south africa", "sweden", "norway", "denmark", "belgium", "luxembourg", "austria", "poland", "taiwan", "philippines"}


def _split_columns(text: str) -> list[str]:
    """Columns of a header line; a gap or dash inside parentheses ('(Associate 2021 – 2023)') splits nothing."""
    parts, start = [], 0
    for gap in _COLUMNS.finditer(text):
        if text[:gap.start()].count("(") <= text[:gap.start()].count(")"):
            parts.append(text[start:gap.start()])
            start = gap.end()
    return parts + [text[start:]]


def _collapse(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def clean_line(line: str) -> str:
    """Compatibility form of a source line: NFKC, no emoji or zero-width marks, unmapped PDF
    glyphs (cid:N) read as bullets; tabs kept."""
    return re.sub(r"\(cid:\d+\)", "•", _INVISIBLE.sub("", unicodedata.normalize("NFKC", line))).strip()


def _unspaced(line: str) -> str:
    """A letter-spaced line ('W O R K  E X P E R I E N C E') as words; with no wider gap between words, they are
    found from the heading and title vocabulary ('WORKEXPERIENCE' -> 'WORK EXPERIENCE')."""
    if len(line.split()) < 4 or any(len(token) > 1 for token in line.split()):
        return line
    words = [part.replace(" ", "") for part in re.split(r"\s{2,}", line)]
    if len(words) > 1:
        return " ".join(words)
    word, vocabulary = words[0], _HEADING_WORDS | _TITLE_WORDS
    splits = {0: []}  # end position -> the words before it
    for end in range(1, len(word) + 1):
        start = next((start for start in splits if word[start:end].lower() in vocabulary), None)
        if start is not None:
            splits[end] = splits[start] + [word[start:end]]
    return " ".join(splits.get(len(word), [word]))


def _heading_word(word: str) -> str:
    """A heading word, also misspelled by a letter or two ('experiance', 'educaton'); other words as they are."""
    if word in _HEADING_WORDS or len(word) < 5:
        return word
    return next((known for known in _HEADING_WORDS if known[0] == word[0] and abs(len(known) - len(word)) <= 1
                 and SequenceMatcher(None, word, known).ratio() >= 0.85), word)


def heading_kind(text: str, typos: bool = True) -> str | None:
    """The kind of a real section heading ('education', 'experience', ...), or None; typos=False reads only words spelled right."""
    key = _collapse(re.sub(r"[&/,+]", " and ", text.strip().rstrip(":").lower()))
    key = " ".join(map(_heading_word, key.split())) if typos else key
    words = key.split()
    if not 1 <= len(words) <= 6 or len(text) > 60 or not set(words) <= _HEADING_WORDS or set(words) <= {"and", "of", "the", "my"}:
        return None
    return next(kind for kind, pattern in _HEADING_KINDS if re.search(pattern, key))


def _caps_heading(text: str) -> bool:
    return (len(text) <= 40 and 1 <= len(text.split()) <= 5 and bool(re.fullmatch(r"[A-Z][A-Z&/,' -]*", text))
            and not _keyword_score(text, _TITLE_WORDS) and not _keyword_score(text, _ORG_WORDS)
            and not _trailing_location(text)[1])  # 'ALLEGHENY SLICE PIZZA, PITTSBURGH, PA' is an employer


def _title_case(text: str) -> bool:
    """A name or title, however long: 'Investment Banking Summer Analyst, Real Estate and Lodging'."""
    return ";" not in text and all(word[0].isupper() or not word[0].isalpha() or word in {"and", "of", "the", "in", "for", "&", "at", "on", "to"} for word in text.split())


def _prose(text: str) -> bool:
    """A short sentence, not a name or title: 'Helped draft the management presentation',
    'Preparation of monthly reports for clients'."""
    words = text.split()
    opener = re.fullmatch(r"[A-Z][a-z]+ed", words[0]) or len(words) >= 5 and words[1] in {"of", "in", "to", "for", "with", "on", "at", "from"}
    return len(words) >= 4 and bool(opener) and sum(word[0].isupper() for word in words[1:]) <= 1 and not re.search(r"[|\t]", text)


def _informal_heading(text: str) -> bool:
    """A short title-case line in the first person ('Stuff I've Done', 'Things I'm Good At'); names never read 'I'."""
    words = text.split()
    return (len(words) <= 5 and not re.search(r"[.,:;!?|\d]", text) and all(word[0].isupper() for word in words)
            and any(re.fullmatch(r"I(?:['’](?:ve|m|d))?", word) for word in words))


def heading_title(text: str) -> str:
    text = _collapse(text.rstrip(":"))
    if not text.isupper():
        return text
    small = {"and", "of", "the", "in", "for", "&"}
    acronyms = {"IT", "ECM", "DCM", "CFA", "CPA", "ESG", "MBA", "GPA", "IB", "PE", "VC", "AI", "SQL", "ERP", "SAP", "US", "UK", "EU", "CV"}
    return " ".join(word if word in acronyms or "&" in word.strip("&") else word.lower() if index and word.lower() in small else word.capitalize()
                    for index, word in enumerate(text.split()))


def line_date(text: str):
    """The date span of a header line: at either end, or set off as its own column; a whole column first,
    so 'Senior Associate (Associate 2021 – 2023)<tab>Jul 2021 – Present' reads the second."""
    found, matches = [], list(_DATE.finditer(text))
    for match in matches:
        before, after = text[:match.start()], text[match.end():]
        if before.rfind("(") > before.rfind(")") or match.group().startswith("(") and len(matches) > 1:
            # inside a remark: 'Senior Associate (Associate 2021 – 2023)' is a title, not the dates;
            # so is each of several: 'President (2025–26); Analyst (2024–25)'
            continue
        opens = not before.strip() or re.search(r"(?:\t|\s{2}|[|·•])\s*$", before)
        closes = not after.strip(" .;,)") or re.match(r"\s*(?:\t|\s{2}|[|·•])", after)
        if re.match(r"\(?(?:closed|signed)\b", match.group(), re.I) and not (opens and closes):
            continue  # a deal's date in its title ('$850 million take-private (signed August 2026)'), not an entry's
        if opens or closes or re.search(r"(?:[,(–—-])\s*$", before):
            found.append((not (opens and closes), match))
    return min(found, key=lambda pair: pair[0])[1] if found else None


def _date_column(line: str) -> bool:
    """Dates in a column of their own: 'Habitat for Humanity | Detroit, MI | 2022'."""
    return any(_DATE.fullmatch(part.strip()) for part in re.split(r"\t+|\s{2,}|\|", line))


def _date_value(match) -> str:
    """The dates as written, without enclosing parentheses or a trailing duration ('Jan 2025 - Present (1 year 10 months)')."""
    value = _collapse(match.group())
    value = _DURATION.sub("", value).strip() or value
    return value[1:-1] if value.startswith("(") and value.endswith(")") and value.count("(") == 1 else value


def _is_phone(value: str) -> bool:
    digits = re.sub(r"\D", "", value)
    return 7 <= len(digits) <= 15 and not re.fullmatch(r"(?:19|20)\d{2}\D+(?:19|20)\d{2}", value.strip())


def is_location(text: str, *, strict: bool = False) -> bool:
    """City, State / City, Country (optionally a street and ZIP), or Remote; several joined by ';'."""
    text = text.strip()
    if ";" in text:  # 'New York, NY; Boston, MA': one organization's offices
        return all(is_location(part, strict=strict) for part in text.split(";"))
    if re.fullmatch(r"(?i)remote|hybrid", text):
        return True
    parts = [part.strip() for part in text.split(",")]
    if not 2 <= len(parts) <= 4 or not all(re.fullmatch(r"[A-Z0-9][\w.'’#-]*(?: [\w.'’#-]+){0,3}", part) for part in parts):
        return False
    last = re.sub(r"\s+\d{5}(?:-\d{4})?$", "", parts[-1]).lower().rstrip(".")
    if (_SCHOOL.search(parts[0]) or _keyword_score(parts[0], _ORG_WORDS | _TITLE_WORDS)
            or len(parts) > 2 and not re.search(r"\d", parts[0]) and (parts[-2].lower() not in US_STATE_ABBREVIATIONS and last not in _COUNTRIES
                                                                 or last in US_STATE_ABBREVIATIONS)):
        return False  # an organization before the place ('Org, City, ST'; a street has a number, a region a country after it)
    city = [word for word in parts[0].split() if word[0].isupper()]
    if not re.search(r"\d", parts[0]) and len(city) > 2 + (city[0] in _CITY_PREFIXES):
        return False  # 'Goldman Sachs New York, NY': a name run into the city (a collapsed column gap)
    if last in US_STATE_ABBREVIATIONS or last in _COUNTRIES:
        return True
    return (not strict and not re.search(r"\d", text) and all(len(part.split()) <= 3 and part.istitle() for part in parts)
            and not _keyword_score(text, _TITLE_WORDS | _ORG_WORDS | _HEADING_WORDS) and not _DEGREE.search(text))


def _trailing_location(text: str) -> tuple[str, str]:
    """Split 'Organization, City, ST', 'Organization City, ST' (a collapsed column gap) or 'Organization (City, ST)'."""
    enclosed = re.fullmatch(r"(.+?)\s*\(([^()]+)\)", text)
    if enclosed and is_location(enclosed[2], strict=True):
        return enclosed[1].strip(), enclosed[2].strip()
    parts = text.split(",")
    for size in (2, 1):
        if len(parts) > size and "," in ",".join(parts[-size:]) and is_location(",".join(parts[-size:]), strict=True):
            return ",".join(parts[:-size]).strip(), ",".join(parts[-size:]).strip()
    named, town = parts[0].strip(), parts[-1].strip()
    country = re.search(r"\(([^()]+)\)$", town)
    if (len(parts) == 2 and (_keyword_score(named, _ORG_WORDS) > _keyword_score(named, _TITLE_WORDS) or _SCHOOL.search(named) or country and country[1].lower() in _COUNTRIES) and re.fullmatch(r"[A-Z][\w'’.-]+(?: (?:(?:am|an|der|de|del|la|le|du|sur|upon|on) )?[A-Z][\w'’.-]+)?(?: \([A-Z][\w .'’-]+\))?", town)
            and not is_location("City, " + town, strict=True)  # 'Org City, ST' is handled below
            and not _keyword_score(town, _ORG_WORDS | _TITLE_WORDS) and not _SCHOOL.search(town) and not _DEGREE.search(town)):
        return named, town  # 'Alpenmatt Bank AG, Zurich' or ', Frankfurt am Main': an organization and its town; not 'Research Intern, Software', a title and its group
    if len(parts) == 2 and is_location("City," + parts[1], strict=True):
        words = parts[0].split()
        marks = [position for position, word in enumerate(words[:-1]) if _keyword_score(word, _ORG_WORDS | _TITLE_WORDS) or _SCHOOL.search(word)]
        start = marks[-1] + 1 if marks else len(words) - 1 - (len(words) > 2 and words[-2] in _CITY_PREFIXES)
        start += 2 * (start < len(words) - 2 and words[start] in {"of", "the", "for", "and", "&"})  # 'University of Michigan | Ann Arbor'

        if 0 < start < len(words) and not _keyword_score(" ".join(words[start:]), _ORG_WORDS | _TITLE_WORDS):  # not 'Certified Public | Accountant, Illinois'
            return " ".join(words[:start]), " ".join(words[start:]) + "," + parts[1]
    return text, ""


def _keyword_score(text: str, words: set[str]) -> int:
    tokens = re.findall(r"[a-z][a-z-]*", text.lower())
    last = re.findall(r"[a-z][a-z-]*", re.sub(r"\s*\([^()]*\)$", "", text.strip()).lower())[-1:]  # 'Intern (part-time)' ends in its title
    return 2 * (last[0] in words if last else False) + any(token in words for token in tokens)


def _is_contact(text: str) -> bool:
    return bool(_EMAIL.search(text) or _URL.search(text) or any(_is_phone(m.group()) for m in _PHONE.finditer(text)))


def take_contact(text: str, personal: dict) -> tuple[list[str], list[str]]:
    """Move email, links, phone and one location from a line into personal. Returns (placed, other pieces)."""
    placed = []
    for pattern, field, valid in ((_EMAIL, "email", None), (_URL, "website", None), (_PHONE, "phone", _is_phone)):
        for match in list(pattern.finditer(text)):
            value = match.group().rstrip(".")
            if valid and not valid(value):
                continue
            if field == "website":
                if value not in (personal.get(field) or "").split(" | "):
                    personal[field] = " | ".join(filter(None, [personal.get(field), value]))
            elif personal.get(field):
                continue
            else:
                personal[field] = value
            placed.append(value)
            text = text.replace(value, "\t", 1)
    pieces = []
    for piece in _CONTACT_SEPARATORS.split(text):
        piece = piece.strip(" ,;:|·•-–—/()")  # '(LinkedIn)' after a link is its label
        if not piece:
            continue
        labelled = _LABELLED.match(piece)  # 'Address: London, UK', 'Name: Pat Lee'
        field = labelled and {"location": "address"}.get(labelled[1].lower(), labelled[1].lower())
        if _CONTACT_LABEL.fullmatch(piece):
            placed.append(piece)
        elif field in {"name", "address"} and not personal.get(field):
            personal[field] = labelled[2]
            placed.append(piece)
        elif not personal.get("address") and is_location(piece):
            personal["address"] = piece
            placed.append(piece)
        else:
            pieces.append(piece)
    return placed, pieces


def parse_contact(text: str, personal: dict) -> None:
    take_contact(text, personal)


class _Source:
    """Source lines plus a record of which text from each line was placed."""

    def __init__(self, lines: list[str]):
        self.lines = lines
        self.used: dict[int, list[str]] = {}
        self.whole: set[int] = set()
        self.wraps: dict[int, list[int]] = {}  # first line of a wrapped header -> all its lines

    def use(self, index: int, *values: str) -> None:
        self.used.setdefault(index, []).extend(value for value in values if value)

    def unplaced(self) -> list[int]:
        missing = []
        first = {line: start for start, lines in self.wraps.items() for line in lines}
        for index, line in enumerate(self.lines):
            if not line or index in self.whole:
                continue
            # A wrapped header is checked as one text: its values were read from the joined lines.
            rest = " ".join(_collapse(self.lines[part]) for part in self.wraps.get(first.get(index), [index]))
            rest = _BULLET.sub("", rest)
            for value in sorted(self.used.get(first.get(index, index), []), key=len, reverse=True):  # a whole line before its parts
                rest = rest.replace(_collapse(value), " ", 1)
            rest = re.sub(r"(?i)\b(?:(?:cumulative|overall|major|cum\.?)\s+)?gpa\b", " ", rest)
            if re.search(r"[^\W_]", rest):
                missing.append(index)
        return missing


def _node(kind: str, **fields) -> dict:
    prefix = {"education": "edu", "experience": "exp", "transaction": "tx", "labeled": "skill"}.get(kind, kind)
    return {"id": new_id(prefix), "type": kind, **fields, "hidden": False}


def _items(source: _Source, indexes: list[int]) -> list[dict]:
    """Classify each line, then fold wrapped continuation lines into the line above."""
    items = []
    for index in indexes:
        line = source.lines[index]
        if not line:
            items.append({"kind": "blank"})
            continue
        if re.fullmatch(r"[_`]+", line):
            items.append({"kind": "guide", "idx": [index]})
            continue
        if re.fullmatch(r"(?i)(?:\d+\s+(?:years?|yrs?|months?|mos?)\s*){1,2}", line):
            source.whole.add(index)  # a total time at one employer ('3 years 5 months'), shown by the dates below
            continue
        bullet = _BULLET.match(line)
        if bullet and line[bullet.end():].strip():
            items.append({"kind": "bullet", "idx": [index], "text": _collapse(line[bullet.end():]), "level": int(line[0] in _SUB_BULLETS)})
            continue
        columns = [part.strip() for part in _COLUMNS.split(line) if part.strip()]
        known = sum(part.lower() in _TABLE_LABELS for part in columns)
        # A table's column titles: known ones, beside other one-word titles that name nothing ('Period | Organisation | Position').
        if len(columns) > 1 and 2 * known >= len(columns) and all(part.lower() in _TABLE_LABELS or re.fullmatch(r"[A-Z][a-z]+", part)
                                                                  and not _keyword_score(part, _TITLE_WORDS | _ORG_WORDS) for part in columns):
            source.whole.add(index)
            continue
        detail = _DETAIL.match(line)
        detail = detail if detail and len(detail.group(1).split()) <= 5 and not re.fullmatch(_QUALIFICATION, detail.group(1), re.I) else None
        dated = line_date(line)
        # 'Dissertation: Covenants in buyouts, 2010 – 2019' is a detail; a date in its own column makes a header.
        dated = dated and (not detail or _date_column(line))
        kind = ("tx" if TRANSACTION_HEADING.match(line) else "date" if dated
                else "detail" if detail
                else "desc" if len(columns) == 1 and (len(line.split()) >= 5 and re.search(r"[a-z]{3}\.$", line) or len(line.split()) >= 8 and not _trailing_location(_DURATION.sub("", line).strip())[1]
                                                      and not _title_case(line) or _prose(line))
                else "head")
        items.append({"kind": kind, "idx": [index], "text": line, "level": 0})

    def date_ahead(position):
        for item in items[position + 1:position + 3]:
            if item["kind"] in {"bullet", "desc", "blank"}:
                return False
            if item["kind"] == "date":
                return True
        return False

    def single(text):
        return len([part for part in _COLUMNS.split(text) if part.strip()]) == 1

    folded = []
    for position, item in enumerate(items):
        previous = folded[-1] if folded else None
        if previous and item["kind"] in {"head", "desc", "date"} and previous["kind"] in {"bullet", "desc", "detail", "head"} and single(item["text"]):
            ending = previous["text"].rstrip()
            continued = ending.endswith((",", "&", "/", "-", " and", " of", " to", " the", " with", " for", " in")) or ending.count("(") > ending.count(")")
            if item["kind"] == "date":  # a sentence wrapped before or inside its date: '... announced in' / 'March 2025', '... in October' / '2022'
                wrapped = previous["kind"] in {"bullet", "desc"} and (continued or bool(re.search(rf"\b{MONTH_PATTERN}\.?$", ending)
                                                                                    and re.fullmatch(r"(?:19|20)\d{2}", item["text"])))
            elif previous["kind"] == "head":  # a header wrapped onto the next line: 'BBA in Accounting, Minor in' / 'Economics'
                wrapped = item["kind"] == "head" and single(ending) and (continued or item["text"][:1].islower() or (  # or a name's last word: '... Coldwater Community' / 'College'
                    len(item["text"].split()) == 1 and (_SCHOOL.search(item["text"]) or _keyword_score(item["text"], _ORG_WORDS))))
            else:  # a wrapped bullet or list ('Coursework: Intermediate' / 'Accounting I and II,'); a short line followed by another header line opens the next entry instead
                listed = len(names := item["text"].split(",")) >= 3 and all(name.strip()[:1].isupper() and len(name.split()) <= 3 for name in names)
                # 'Sunvale Insurance Agency - Intern': a title-case name and title (or place) set apart is a new header, not a wrap.
                # So is a title-case line over sub-bullets (a deal under a role), or over a paragraph ('Ruscoe Landscaping (family business)').
                header = previous["kind"] == "bullet" and _title_case(re.sub(r"\s*\([^()]*\)$", "", item["text"])) and (
                    re.search(r"\s[-–—|]\s|\t|,\s", item["text"]) and (_keyword_score(item["text"], _TITLE_WORDS) or _org_like(item["text"]))
                    or any(after["kind"] == "bullet" and after["level"] or after["kind"] == "desc" for after in items[position + 1:position + 2]))
                # A line with no capital letter ('75bp') is never a header: it ends the sentence above.
                wrapped = (item["text"][:1].islower() or continued or item["text"].endswith(",") or not re.search(r"[A-Z]", item["text"])
                           or (previous["kind"] != "detail" and item["kind"] == "head" and not listed and not header and not ending.endswith((".", "!", "?", ";", ":"))
                               and not date_ahead(position) and [after["kind"] for after in items[position + 1:position + 2]] != ["head"]))
            if wrapped:
                previous["text"] = f"{ending} {_collapse(item['text'])}"
                previous["idx"] += item["idx"]
                if previous["kind"] == "head" and item["text"][:1].islower() and len(previous["text"].split()) >= 8 and not _title_case(previous["text"]):
                    previous["kind"] = "desc"  # a sentence wrapped onto a lowercase line: 'Responsible for ... banks' / 'under coverage'
                elif previous["kind"] == "head":
                    source.wraps[previous["idx"][0]] = previous["idx"]
                continue
        folded.append(item)

    def main_bullet(run):  # the first main-level bullet before a blank or a dated header line
        return next((after["kind"] == "bullet" for after in run if after["kind"] in {"blank", "date"} or after["kind"] == "bullet" and not after["level"]), False)

    for position, item in enumerate(folded):
        # A line over sub-bullets, among main bullets of the same entry, titles a group (a deal under a role).
        if (item["kind"] in {"head", "desc"} and folded[position + 1:position + 2] and folded[position + 1]["kind"] == "bullet" and folded[position + 1]["level"]
                and (main_bullet(folded[position + 1:]) or main_bullet(folded[position - 1::-1] if position else []))):
            item["kind"] = "group"
    return folded


def _segments(items: list[dict]) -> list[dict]:
    """Group header lines with the bullets/details that follow them."""
    segments, current, transactions = [], None, False
    for item in items:
        kind = item["kind"]
        if kind == "blank":
            if current:
                current["open"] = False
        elif kind == "tx":
            transactions = True
            current = {"tx": item, "head": [], "body": [], "open": False}
            segments.append(current)
        elif kind in {"head", "date"}:
            if current is None or current["body"] or not current["open"] or "tx" in current:
                current = {"head": [], "body": [], "open": True, "transactions": transactions}
                segments.append(current)
            current["head"].append(item)
        else:
            if current is None:
                current = {"head": [], "body": [], "open": True, "transactions": transactions}
                segments.append(current)
            current["body"].append(item)
    return segments


def _split_by_dates(head: list[dict], education: bool = False) -> list[list[dict]]:
    """Several dated headers in one run are several entries (dates on their first or last line);
    undated schools each start their own entry."""
    dated = [position for position, item in enumerate(head) if item["kind"] == "date"]
    # A remark's date in parentheses below a header dated in its own column stays in that entry: 'Org  05/2022' over
    # 'Finance Society treasurer (2020–21)'; titles dated only in parentheses each start one ('Analyst (2020–21)').
    column = [position for position in dated if not line_date(head[position]["text"]).group().startswith("(")]
    dated = [position for position in dated if position in column or not column or position < column[0]]
    if len(dated) < 2 and not education:  # one-line headers each with their own place: 'Clerk, Org — Atlanta, GA'
        placed = [position for position, item in enumerate(head)
                  if any(is_location(part.strip()) or _trailing_location(part.strip())[1] for part in _COLUMNS.split(item["text"]))]
        dated = placed if len(placed) > 1 else dated
    if not dated and education:
        dated = [position for position, item in enumerate(head) if re.search(r"\b(?:University|College|Institute|School|Academy)\b", item["text"])]
        if dated[:1] == [0] and len(dated) > 1:
            return [head[start:end] for start, end in zip(dated, dated[1:] + [len(head)])]
    if len(dated) < 2:
        return [head]
    if dated[0] == 0:
        bounds = dated + [len(head)]
        return [head[start:end] for start, end in zip(bounds, bounds[1:])]
    bounds = [0] + [position + 1 for position in dated[:-1]] + [len(head)]
    return [head[start:end] for start, end in zip(bounds, bounds[1:])]


def _header_fields(source: _Source, head: list[dict], education: bool) -> dict:
    texts, fields = [], {"date": "", "location": "", "gpa": "", "where": None, "when": None}
    for item in head:
        index, text = item["idx"][0], item["text"]
        match = line_date(text) or (None if education else _DURATION.search(text))
        if match and not fields["date"]:
            fields["date"], fields["when"] = _date_value(match), index
            source.use(index, match.group())
            text = text[:match.start()] + "\t" + text[match.end():]
        gpa = _GPA.search(text)
        if gpa and not fields["gpa"]:
            fields["gpa"] = gpa.group(1) or gpa.group(2)
            source.use(index, fields["gpa"])
            text = text.replace(gpa.group(), "\t", 1)
        for part in _split_columns(text):
            part = part.strip(" ,;:|·•–—-")
            if not part:
                continue
            if education and not fields["gpa"] and re.fullmatch(r"[0-4]\.\d{1,2}(?:\s*/\s*\d(?:\.\d{1,2})?)?", part):
                fields["gpa"] = part
            elif fields["date"] and re.fullmatch(rf"(?i)\((?:{_ESTIMATE})\)", part):
                fields["date"] += " " + part  # the date column's second line: '21/09/26 – 10/09/27' over '(expected)'
            elif not fields["location"] and is_location(part):
                fields["location"], fields["where"] = part, index
            else:
                part, location = _trailing_location(part)
                if location and not fields["location"]:
                    fields["location"], fields["where"] = location, index
                    source.use(index, location)
                texts.append((index, part))
                continue
            source.use(index, part)
    return {"texts": texts, **fields}


def _education(source: _Source, fields: dict) -> dict:
    texts = []
    for index, text in fields["texts"]:  # 'Diploma - Pinecrest High School', 'B.Sc. Finance, Taunus School': a degree and a school on one line
        school_only = lambda part: bool(_SCHOOL.search(part) and not _DEGREE.search(part))
        splits = [(text[:cut.start()].strip(), text[cut.end():].strip(), "-" in cut.group()) for cut in re.finditer(r",\s+|\s+-\s+", text)]
        splits = [parts[:2] for parts in splits if sorted(map(school_only, parts[:2])) == [False, True]
                  and (parts[2] or any(_DEGREE.search(part) for part in parts[:2] if not school_only(part)))]
        parts = min(splits, key=lambda parts: len(next(part for part in parts if school_only(part))), default=None)
        texts += [(index, part) for part in parts] if parts else [(index, text)]
    school = next((text for text in texts if _SCHOOL.search(text[1]) and not _DEGREE.search(text[1])), None) \
        or next((text for text in texts if _SCHOOL.search(text[1])), None)
    degree = next((text for text in texts if text is not school and _DEGREE.search(text[1])), None)
    rest = [text for text in texts if text is not school and text is not degree]
    school = school or (rest.pop(0) if rest else None)
    degree = degree or (rest.pop(0) if rest else None)
    for index, text in filter(None, [school, degree, *rest]):
        source.use(index, text)
    return _node("education", organization=school[1] if school else "", location=fields["location"], date=fields["date"],
                 degree=degree[1] if degree else "", gpa=fields["gpa"],
                 details=[_node("detail", label="", value=text) for _, text in rest])


def _experience(source: _Source, fields: dict, employer: dict | None = None) -> dict:
    """employer: the entry above, when its header named the organization on a line of its own."""
    texts = fields["texts"]
    if employer and len(texts) == 1 and _keyword_score(texts[0][1], _TITLE_WORDS):
        # A title and dates alone under a role with its own organization line: another role at that organization.
        source.use(*texts[0])
        return _node("experience", organization=employer["organization"], location=fields["location"] or employer["location"],
                     date=fields["date"], role=texts[0][1], bullets=[])
    def split(text):  # 'Analyst, Org', 'Analyst at Org', 'Org - Analyst'
        parts = re.split(r"\s+at\s+|,\s+|\s+-\s+", text, maxsplit=1)
        return [part.strip() for part in parts] if len(parts) == 2 and any(
            _keyword_score(part, _TITLE_WORDS) > _keyword_score(part, _ORG_WORDS) for part in parts) else None
    beside = [text for text in texts if text[0] == fields["when"]]
    if len(texts) == 2 and len(beside) == 1 and not fields["location"] and split(next(text for text in texts if text is not beside[0])[1]):
        # 'Analyst, Org' over 'Dates | Frankfurt am Main': a short plain name beside the dates is the place.
        place = beside[0][1]
        if len(place.split()) <= 3 and not re.search(r"\d", place) and not _keyword_score(place, _TITLE_WORDS | _ORG_WORDS) and not _SCHOOL.search(place):
            source.use(*beside[0])
            fields = {**fields, "location": place}
            texts = [text for text in texts if text is not beside[0]]
    if len(texts) == 1 and split(texts[0][1]):
        index, text = texts[0]
        texts = [(index, part) for part in split(text)]
    score = lambda text: _keyword_score(text, _TITLE_WORDS) - _keyword_score(text, _ORG_WORDS)
    lean = lambda text: max(score(text[1].split(",")[0]), 0) or score(text[1])  # 'Analyst, Industrials Group' leads with its title
    role = max(texts, key=lean, default=None)
    role = role if role and lean(role) > 0 else None
    rest = [text for text in texts if text is not role]
    organization = min(rest, key=lean, default=None)
    # No clear title: the organization is the line that carries the location ('Org  City, ST' / 'Title  Dates').
    at_place = [text for text in rest if text[0] == fields["where"]] if role is None and len({index for index, _ in texts}) > 1 else []
    organization = at_place[0] if at_place else organization if organization and lean(organization) < 0 else (rest[0] if rest else None)
    rest = [text for text in rest if text is not organization]
    # No clear title: a line of its own, before a second column on the organization's line ('Org | Place' / 'Title').
    role = role or next((text for text in rest if organization and text[0] != organization[0]), rest[0] if rest else None)
    rest = [text for text in rest if text is not role]
    # A second column on the organization's own line is its location.
    place = next((text for text in rest if organization and text[0] == organization[0]), None) if not fields["location"] else None
    rest = [text for text in rest if text is not place]
    location = place[1] if place else fields["location"]
    for index, text in filter(None, [organization, role, place]):
        source.use(index, text)
    node = _node("experience", organization=organization[1] if organization else "", location=location,
                 date=fields["date"], role=role[1] if role else "", bullets=[])
    if role and organization:  # on one line or two: which comes first, and how sure (a title word, a name ending in an organization word, or the place)
        node["_order"] = (role[0] == organization[0], (texts.index(role), role[0]) < (texts.index(organization), organization[0]) if role[0] == organization[0] else role[0] < organization[0],
                          lean(role) > 0 or lean(organization) < -1 or bool(at_place))
    return node


def _place(source: _Source, item: dict) -> None:
    for index in item["idx"]:
        source.use(index, _BULLET.sub("", _collapse(source.lines[index])))


def _bullet(source: _Source, item: dict) -> dict:
    _place(source, item)
    return _node("bullet", text=item["text"], level=item.get("level", 0))


def _org_like(text: str) -> bool:
    """A line that can open an entry without dates: a name beside a place, or a short name ending in an
    organization word ('Quarry Hill Advisors') or holding a school word."""
    return bool(_trailing_location(text)[1] or any(is_location(part.strip()) for part in _COLUMNS.split(text))
                or len(text.split()) <= 6 and (_keyword_score(text, _ORG_WORDS) >= 2 or _SCHOOL.search(text)))


def _schooling(texts: list[str]) -> bool:
    """A school and a degree, neither beside a job title: an education entry under any heading."""
    plain = [text for text in texts if not _keyword_score(text, _TITLE_WORDS)]
    return any(_SCHOOL.search(text) for text in plain) and any(_DEGREE.search(text) for text in plain)


def _anchored(segment: dict) -> bool:
    """An entry found from content alone: a header with dates or an organization line over bullets,
    or a school and a degree with one date."""
    head = segment["head"]
    dated = sum(item["kind"] == "date" for item in head)
    return bool(head) and (any(item["kind"] == "bullet" for item in segment["body"]) and (dated or any(_org_like(item["text"]) for item in head))
                           or len(head) > 1 and dated == 1 and _schooling([item["text"] for item in head]))


def _entries(source: _Source, indexes: list[int], mode: str) -> tuple[list[dict], list[dict], list[dict]]:
    """Entries of a section. Returns (education, experience, list rows). Under a list or summary heading only
    anchored entries count and the other lines are rows; elsewhere a section with any dates or bullets is all entries."""
    segments = _segments(_items(source, indexes))
    if mode in {"list", "summary"}:
        loose = [segment for segment in segments if "tx" in segment or not _anchored(segment)]
        for segment in loose:
            for item in segment["head"]:
                source.wraps.pop(item["idx"][0], None)
        segments = [segment for segment in segments if segment not in loose]
        taken = {index for segment in segments for item in segment["head"] + segment["body"] for index in item["idx"]}
        rows = _rows(source, [index for index in indexes if index not in taken], paragraphs=mode == "summary")
        education, experience, _ = _entries_of(source, segments, "auto")
        return education, experience, rows
    return _entries_of(source, segments, mode)


def _entries_of(source: _Source, segments: list[dict], mode: str) -> tuple[list[dict], list[dict], list[dict]]:
    for segment, following in zip(segments[::-1][1:], segments[::-1]):
        # 'Employer | City' over a one-line description of the firm, then dated titles: the description belongs to them.
        if (len(segment["head"]) == 1 and segment["head"][0]["kind"] == "head" and segment["body"]
                and all(item["kind"] == "desc" for item in segment["body"]) and "tx" not in following
                and following["head"] and following["head"][0]["kind"] == "date"):
            following["head"][:0], following["body"][:0] = segment["head"], segment["body"]
            segment["head"], segment["body"] = [], []
    segments = [segment for segment in segments if segment["head"] or segment["body"] or "tx" in segment]
    # Entries need dates or bullets; under a section heading, a header line over a paragraph is one too.
    if mode != "education" and not any(segment["head"] and (any(item["kind"] == "date" for item in segment["head"])
                                                            or any(item["kind"] == "bullet" or mode in {"experience", "generic"} and item["kind"] == "desc" for item in segment["body"]))
                                       for segment in segments):
        return [], [], []
    education, experience, rows, owner, employer, roles = [], [], [], None, None, False
    for segment in segments:
        # An organization line over a dated line ends a deal list: roles that follow with no heading of their own.
        roles = "tx" not in segment and (roles or len(segment["head"]) > 1 and any(item["kind"] == "date" for item in segment["head"])
                                         and any(item["kind"] == "head" and _org_like(item["text"]) for item in segment["head"]))
        if "tx" in segment:
            source.whole.update(segment["tx"]["idx"])
            owner = _node("transaction", title=segment["tx"]["text"], bullets=[])  # its own bullets are the deals
            experience.append(owner)
            heads = []
        elif segment["transactions"] and not roles:
            for item in segment["head"]:
                source.use(item["idx"][0], item["text"])
                owner = _node("transaction", title=_collapse(item["text"]), bullets=[])
                experience.append(owner)
            heads = []
        elif mode == "auto" and owner and not segment["body"] and not any(item["kind"] == "date" for item in segment["head"]):
            for item in segment["head"]:  # a closing line with no heading, dates or bullets ('Excel, PowerPoint, FactSet') is a row
                rows.append(_node("labeled", label="", value=_collapse(item["text"])))
                _place(source, item)
            continue
        else:
            heads = _split_by_dates(segment["head"], mode == "education") if segment["head"] else []
        for head in heads:
            fields = _header_fields(source, head, mode == "education")
            is_school = mode == "education" or (mode == "auto" and any(_SCHOOL.search(text) or _DEGREE.search(text) for _, text in fields["texts"])
                                                or mode == "generic" and any(_SCHOOL.search(text) for _, text in fields["texts"])
                                                or mode == "experience" and _schooling([text for _, text in fields["texts"]]))
            owner = _education(source, fields) if is_school else _experience(source, fields, employer)
            (education if is_school else experience).append(owner)
            separate = not is_school and len(fields["texts"]) > 1 and owner["organization"]
            if separate or not (employer and owner.get("organization") == employer["organization"]):
                employer = owner if separate else None
        if owner is None:
            continue  # body lines before any header stay in Text to review
        bulleted, group, main_glyph = False, None, None
        glyph = lambda item: source.lines[item["idx"][0]][:1]
        for item in segment["body"]:
            text = item.get("text", "")
            if item["kind"] == "guide":
                last = (owner.get("bullets") or [None])[-1]
                if last and last["type"] == "bullet":
                    if last.get("targetLines", 0) >= 6:
                        raise ValueError("A bullet line guide cannot exceed 6 lines.")
                    last["targetLines"] = last.get("targetLines", 0) + 1
                    source.whole.update(item["idx"])
                continue
            if owner["type"] == "education":
                detail = _DETAIL.match(text)
                label, value = detail.groups() if detail else ("", text)
                if re.fullmatch(r"(?i)(?:cumulative |overall |major )?gpa", label.strip()) and not owner["gpa"]:
                    # 'GPA: 3.52; Finance Society treasurer (2020–21)': the number is the GPA, the rest a detail
                    number = re.match(r"(\d\.\d{1,2}(?:\s*/\s*\d(?:\.\d{1,2})?)?)\s*[;,|]\s*(?=\S)", value.strip())
                    owner["gpa"] = number.group(1) if number else value.strip()
                    if number:
                        owner["details"].append(_node("detail", label="", value=_collapse(value.strip()[number.end():])))
                elif not owner["degree"] and not detail and _DEGREE.search(text):
                    gpa = _GPA.search(text)
                    if gpa and not owner["gpa"]:
                        owner["gpa"], text = gpa.group(1) or gpa.group(2), text.replace(gpa.group(), " ")
                    owner["degree"] = _collapse(text).strip(" ,;|")
                else:
                    owner["details"].append(_node("detail", label=label.strip(), value=_collapse(value)))
                _place(source, item)
                continue
            if mode == "auto" and item["kind"] == "detail" and bulleted:
                rows.append(_node("labeled", label=item["text"].split(":", 1)[0].strip(), value=_collapse(item["text"].split(":", 1)[1])))
                _place(source, item)
                continue
            bulleted = bulleted or item["kind"] == "bullet"
            following = segment["body"][segment["body"].index(item) + 1:][:1]
            if (owner["type"] == "experience" and not owner["role"] and not owner["bullets"] and item["kind"] == "desc"
                    and len(text.split()) <= 12 and [after["kind"] for after in following] == ["bullet"]):
                # 'Tidepool  2025' over 'Distributed rate limiter in Go', then bullets: a project's line under its name is its title.
                owner["role"] = _collapse(text)
                _place(source, item)
                continue
            if owner["type"] == "experience" and (item["kind"] == "group" or item["kind"] != "bullet" and owner["bullets"] and [after["kind"] for after in following] == ["bullet"]
                                                  and glyph(following[0]) != main_glyph):
                # A line inside the body over bullets with their own marker is a group, such as a deal under a role.
                group = (_node("transaction", title=_collapse(text), bullets=[]), glyph(following[0]))
                _place(source, item)
                owner["bullets"].append(group[0])
            elif item["kind"] == "bullet" and group and owner["bullets"][-1] is group[0] and glyph(item) == group[1]:
                group[0]["bullets"].append(_bullet(source, item))
            else:
                main_glyph = glyph(item) if item["kind"] == "bullet" else main_glyph
                owner["bullets"].append(_bullet(source, item))
    return education, experience, rows


def _keep_order(sections: list[dict]) -> None:
    """'Title | Employer' or 'Employer | Title' (on one line, or on two): a section keeps one order for each layout, read from
    its clear entries, or else the file's ('Corporate Finance II | LBO Case Study, team of 4' under Projects, in a file of
    'Employer | Title' roles)."""
    groups = [[(entry, entry.pop("_order")) for entry in section["entries"] if "_order" in entry] for section in sections if section["type"] == "experience"]
    sure = lambda orders, one_line: [first for _, (line, first, clear) in orders if clear and line == one_line]
    for orders in groups:
        for entry, (one_line, title_first, clear) in orders:
            votes = sure(orders, one_line) or sure([pair for every in groups for pair in every], one_line)
            if not clear and votes and 2 * votes.count(not title_first) > len(votes):
                entry["organization"], entry["role"] = entry["role"], entry["organization"]


def _rows(source: _Source, indexes: list[int], *, paragraphs: bool = False) -> list[dict]:
    """Labeled rows ('Label: value', 'Label<tab>value' or plain lines); wrapped lines join the row above."""
    rows, previous = [], None
    for index in indexes:
        line = source.lines[index]
        if not line or re.fullmatch(r"[_`]+", line):
            previous = None
            source.whole.add(index)
            continue
        bullet = _BULLET.match(line)
        text = line[bullet.end():].strip() if bullet and line[bullet.end():].strip() else line
        source.use(index, _collapse(text))
        if previous and not bullet and (paragraphs or text[:1].islower() or previous["value"].endswith((",", "&", "/", "-", ";", " and"))):
            previous["value"] += " " + _collapse(text)
            continue
        detail = _DETAIL.match(text)
        columns = re.split(r"\t+|\s{2,}", text, maxsplit=1)
        if detail and len(detail.group(1).split()) <= 5:
            label, value = detail.groups()
        elif len(columns) == 2 and len(columns[0].split()) <= 3 and not re.search(r"\d", columns[0]):
            label, value = columns
        else:
            label, value = "", text
        previous = _node("labeled", label=_collapse(label), value=_collapse(value))
        rows.append(previous)
    return rows


def _blocks(source: _Source) -> tuple[list[int], list[tuple]]:
    """Split into the header band and (heading index, kind, title, line indexes) blocks."""
    lines = source.lines
    nonblank = [index for index, line in enumerate(lines) if line]

    def own_organization(index):
        """A dated line that names its own organization: 'Hartsmere University Investment Society | Bristol, UK  2019'."""
        first = _COLUMNS.split(lines[index])[0]
        return bool(_keyword_score(first, _ORG_WORDS)) and not _keyword_score(first, _TITLE_WORDS)

    def opens_entry(position):
        """A line below the name that starts an entry: dated, or the top of a header run (no blank, heading or
        contact between) that reaches a date within two lines or, from an organization line, bullets."""
        index, line = nonblank[position], lines[nonblank[position]]
        if _is_contact(line) or line_date(line) or not position:
            return not _is_contact(line) and bool(line_date(line))
        for later in lines[index + 1:index + 3]:
            if not later or _is_contact(later) or heading_kind(later) or _caps_heading(later):
                return False
            if _BULLET.match(later):
                return _org_like(line) and not is_location(line)
            if line_date(later):
                return True
        return False

    def bare(index):
        """A short line after a blank that names nothing ('Selected Engagements'): over an entry, a heading of no known kind."""
        line = lines[index]
        return (not lines[index - 1] and len(line.split()) <= 4 and _title_case(line) and bool(re.fullmatch(r"[A-Z][\w'’&/ -]*", line))
                and not _org_like(line) and not _keyword_score(line, _TITLE_WORDS | _ORG_WORDS) and not _DEGREE.search(line))

    cases = {line.isupper() for line in lines if line and heading_kind(line)}

    def peer(index):
        """A short title-case line holding a section word ('Sales Leadership', 'Customer & Operations Experience') right
        over an entry that opens with its organization and place, in a file whose known headings share its case:
        a heading of no known kind, not part of that entry."""
        line, after = lines[index], lines[index + 1] if index + 1 < len(lines) else ""
        words = set(re.findall(r"[a-z]+", line.lower()))
        return bool(line.isupper() in cases and after and len(line.split()) <= 4 and _title_case(line) and re.fullmatch(r"[A-Z][\w'’&/ -]*", line)
                    and words & _HEADING_WORDS - {"and", "of", "the", "my"} and _keyword_score(line, _TITLE_WORDS | _ORG_WORDS) < 2
                    and not _DEGREE.search(line) and _org_like(after) and not _keyword_score(_COLUMNS.split(after)[0].split(",")[0], _TITLE_WORDS)
                    and any(line_date(later) for later in lines[index + 1:index + 4]))

    band, blocks, position, opener = [], [], 0, None
    while position < len(nonblank):
        line = lines[nonblank[position]]
        if heading_kind(line) or TRANSACTION_HEADING.match(line) or _BULLET.match(line) and not _is_contact(line) and not is_location(_BULLET.sub("", line)):
            break
        if opens_entry(position):
            first = nonblank[position]
            if (bare(first) and nonblank[position + 1:position + 2] == [first + 1] and opens_entry(position + 1)
                    and (_org_like(lines[first + 1]) or _keyword_score(lines[first + 1], _ORG_WORDS))):
                opener = first  # 'Roles' over 'Analyst, Quarry Hill Advisors' and its dates
            elif position > 1 and nonblank[position - 1] == first - 1 and bare(first - 1):
                position, opener = position - 1, first - 1
                band.pop()
            break
        band.append(nonblank[position])
        position += 1
    current = (None, "auto", "", [])
    for index in range(nonblank[position] if position < len(nonblank) else len(lines), len(lines)):
        line = lines[index]
        bulleted = _BULLET.match(line) and not re.fullmatch(r"[-–—*o]+", line)
        later = [later for later in nonblank if later > index][:1]
        kind = None if bulleted or not line else heading_kind(line)
        if kind and len(line.split()) == 1 and not line.isupper() and index and _date_column(lines[index - 1]):
            kind = None  # 'Volunteer' right under 'Habitat for Humanity | Detroit, MI | 2022' is the title
        if index == opener or not kind and line and not bulleted and ((_caps_heading(line) or _informal_heading(line)) and not (later and line_date(lines[later[0]]) and not own_organization(later[0])) or peer(index)):
            kind = "generic"
        if TRANSACTION_HEADING.match(line):  # over dated roles ('Transaction Experience'), it names a section; over deals, it opens a deal list
            kind = "experience" if later and not _BULLET.match(lines[later[0]]) and _org_like(lines[later[0]]) and any(map(line_date, lines[later[0]:later[0] + 3])) else None
        if kind:
            if current[0] is not None or current[3]:
                blocks.append(current)
            source.whole.add(index)
            current = (index, kind, heading_title(line), [])
        else:
            current[3].append(index)
    if current[0] is not None or current[3]:
        blocks.append(current)
    return band, blocks


def _unread(source: _Source, personal: dict, top: list[int], spans: list[tuple[str, list[dict], list[int]]]) -> list[dict]:
    """What the file had but the parser could not read: the contact block (no name, or no email or phone, though
    the top of the file has text or contact details sit elsewhere), and each section whose lines mostly landed in Text to review, or whose header
    lines carry dates while most of its entries lack a readable organization and title or degree, fewer than half of
    those dates reached an entry, (under an experience or education heading) no entry was found, or an entry is
    only dates."""
    unread = []
    missing = [part for part, absent in (("name", not personal["name"]), ("email or phone", not (personal["email"] or personal["phone"]))) if absent]
    if missing and (top or any(_is_contact(line) for line in source.lines)):  # contact text at the top, or anywhere
        unread.append({"part": "contact", "reason": f"We couldn't read your {' and '.join(missing)} from this file."})
    missed = set(source.unplaced())
    for kind, made, indexes in spans:
        if not made or not indexes:
            continue
        entries = [entry for section in made for entry in section["entries"] if entry["type"] in {"experience", "education"}]
        main = next((section for section in made if section["type"] in {"experience", "education"}), made[0])
        # A missing name or title, or one that reads as a heading, a 'Label: value' row or a sentence, was not read.
        lacking = sum(not all(text and not heading_kind(text) and not _DETAIL.match(text) and len(text.split()) <= 12
                              for text in (entry["organization"], entry.get("role") or entry.get("degree"))) for entry in entries)
        dates = [_date_value(match) for index in indexes if not _BULLET.match(source.lines[index]) and (match := line_date(source.lines[index]))]
        held = " | ".join(entry.get("date") or entry.get("title") or entry.get("value") or "" for section in made for entry in section["entries"])  # a deal title or a row keeps its date
        if 2 * len(missed.intersection(indexes)) > len(indexes):
            unread.append({"part": main["id"], "reason": f"We couldn't read most of the lines under “{main['title']}” from this file."})
        elif dates and (2 * lacking > len(entries) if entries else kind in {"experience", "education"}) or len(dates) >= 2 and 2 * sum(date in held for date in dates) < len(dates):
            unread.append({"part": main["id"], "reason": f"We couldn't read the organization, title or dates of most entries under “{main['title']}”."})
        elif any(entry["date"] and not entry["organization"] and not (entry.get("role") or entry.get("degree")) for entry in entries):
            # Dates with no name or title of their own came apart from their entries (read after the bullets).
            unread.append({"part": main["id"], "reason": f"Some dates under “{main['title']}” were read apart from their entries in this file."})
    return unread


def _structure(lines: list[str]) -> tuple[_Source, dict, list[dict], list[str], list[dict]]:
    source = _Source(lines)
    personal = _node("personal", name="", address="", phone="", email="", website="")
    sections, notes, profile, spans = [], [], [], []
    band, blocks = _blocks(source)
    top = list(band)

    def section(kind, title, entries):
        sections.append({"id": new_id("section"), "type": kind, "title": title, "hidden": False, "entries": entries})

    def entry_sections(title, education, experience):
        """Roles under the heading's title; schools found among them get an Education section of their own (first, with no heading)."""
        pairs = [("experience", title or "Experience", experience), ("education", title if title and not experience else "Education", education)]
        for kind, name, entries in pairs if title else pairs[::-1]:
            if entries:
                section(kind, name, entries)

    def contact_lines(indexes):
        for index in indexes:
            line = source.lines[index]
            if re.match(r"(?i)^(?:resume|curriculum vitae|cv)$", line) or _PAGE_MARK.match(line):
                source.whole.add(index)
                continue
            placed, pieces = take_contact(line, personal)
            # 'PERSONAL INFORMATION<tab>Name', a page header ('Name | Page 2') and a repeat of the name are not new text.
            known = [piece for piece in pieces if heading_kind(piece) or _PAGE_MARK.match(piece) or piece in personal.values()]
            source.use(index, *placed, *known)
            pieces = [piece for piece in pieces if piece not in known]
            if pieces and not personal["name"] and len(pieces[0].split()) <= 6 and not re.search(r"\d", pieces[0]):
                personal["name"] = pieces.pop(0)
                source.use(index, personal["name"])
            if pieces:
                profile.append(index)

    contact_lines(band)
    for heading, kind, title, indexes in blocks:
        if kind == "contact":
            contact_lines(indexes)
            top += indexes
            continue
        # A repeated page header (the name again, page numbers) is not content; a line of only
        # contact details (often a page footer) belongs to the contact block wherever it sits.
        footer = set()
        for index in indexes:
            line = source.lines[index]
            if line and (_PAGE_MARK.match(line) or (personal["name"] and re.match(re.escape(personal["name"]) + r"(?:\s*[-–|,]\s*page\s*\d+|\s+continued)?$", line, re.I))):
                source.whole.add(index)
            elif (line and not _BULLET.match(line) and "reference" not in title.lower() and (_EMAIL.search(line) or any(_is_phone(match.group()) for match in _PHONE.finditer(line)))
                  and not take_contact(line, {})[1]):
                footer.add(index)
                placed, pieces = take_contact(line, personal)
                source.use(index, *placed, *(piece for piece in pieces if piece in personal.values()))  # a repeat is not new text
        indexes = [index for index in indexes if index not in source.whole and index not in footer]
        spans.append((kind, len(sections), [index for index in indexes if source.lines[index]]))
        if kind in {"summary", "list"}:  # rows, unless content anchors an entry ('Org | City  2023' over bullets)
            education, experience, rows = _entries(source, indexes, kind)
            if rows or not (education or experience):
                section("skills", title, rows)
            entry_sections("" if rows else title, education, experience)  # the heading names the rows, or else the entries
            continue
        # Under a heading of no known kind ('Where I Learned'), schools still read as schools.
        mode = "education" if kind == "education" else "auto" if heading is None else "generic" if kind == "generic" else "experience"
        education, experience, rows = _entries(source, indexes, mode)
        if mode == "generic" and education and experience:  # one kind per section: roles, unless every entry is a school
            education, experience, rows = _entries(source, indexes, "experience")
        if heading is None or education or experience:  # no heading: title is '' and closing lines are rows
            entry_sections(title, education, experience)
            if rows:
                section("skills", "Skills", rows)
            continue
        section("skills", title, _rows(source, indexes))
        if kind == "experience":
            notes.append(f"No dated roles were recognized under “{title}”. Its lines are kept as text rows; check them.")
    _keep_order(sections)
    ends = [start for _, start, _ in spans[1:]] + [len(sections)]
    spans = [(kind, sections[start:end], indexes) for (kind, start, indexes), end in zip(spans, ends)]  # each block's sections and lines
    if profile:
        rows = _rows(source, profile)
        for row in rows:  # without its contact details: 'Associate, Industrials M&A<tab>pat@example.com' keeps the title
            value = _PHONE.sub(lambda match: "|" if _is_phone(match.group()) else match.group(), _URL.sub("|", _EMAIL.sub("|", row["value"])))
            row["value"] = " | ".join(filter(None, (part.strip(" ,;:-–—/()") for part in _CONTACT_SEPARATORS.split(value) if not _CONTACT_LABEL.fullmatch(part.strip()))))
        sections.insert(0, {"id": new_id("section"), "type": "skills", "title": "Profile", "hidden": False, "entries": rows})
    interleaved = sum(len([part for part in re.split(r"\t+|\s{3,}", line) if part.strip()]) > 1
                      and any(heading_kind(part) or _BULLET.match(part.strip()) for part in re.split(r"\t+|\s{3,}", line)[1:])
                      for line in lines if line)
    if interleaved >= 2:
        notes.append(_SIDE_BY_SIDE)
    return source, personal, sections, notes, _unread(source, personal, top, spans)


_LI_SPAN = re.compile(r"\s*·\s*(?:\d+\s+yrs?(?:\s+\d+\s+mos?)?|\d+\s+mos?|less than a year)$")
_LI_TYPES = "Full-time|Part-time|Internship|Contract|Self-employed|Freelance|Seasonal|Apprenticeship|Temporary"
_LI_CHROME = re.compile(rf"(?i)^(?:·\s*(?:1st|2nd|3rd\+?)|\d[\d,]*\+? (?:connections|followers)|Show all \d+ .*|Endorsed by .*|{_LI_TYPES})$")


def _linkedin(lines: list[str]) -> tuple[list[str], int]:
    """A LinkedIn profile copied from the browser: drop its repeated lines, durations ('Jun 2025 - Aug 2025 · 3 mos'),
    employment types ('Goldman Sachs · Internship') and page labels. Returns (lines, lines left out)."""
    if sum(bool(_LI_SPAN.search(line)) for line in lines) < 2:
        return lines, 0
    kept = []
    for line in lines:
        text = re.sub(rf"\s*·\s*(?:{_LI_TYPES}|On-site|Remote|Hybrid)$", "", _LI_SPAN.sub("", line))
        text = re.sub(r"\s+Contact info$", "", text)
        if line and (not text or _LI_CHROME.match(text) or kept and text == kept[-1]):
            continue
        kept.append(text)
    return kept, len(lines) - len(kept)


def _node_count(sections: list[dict]) -> int:
    return sum(1 for _ in iter_nodes({"sections": sections}))


def import_text(text: str, label: str = "Pasted resume", *, source_kind: str = "pasted-text", preserve_unmapped: bool = False) -> dict:
    """Parse resume text. preserve_unmapped keeps unplaced lines in Text to review (one row each)."""
    if not isinstance(text, str) or not text.strip():
        raise ValueError("Pasted resume text is empty.")
    if len(text) > 100_000:
        raise ValueError("Pasted resume text is too long.")
    lines, linkedin = _linkedin([_unspaced(clean_line(line)) for line in text.splitlines()])
    lines = ["" if re.fullmatch(r"[-=~*─━═]{3,}", line) else line for line in lines]  # a rule line ('-----') separates, like a blank
    lines = [re.sub(r"\s+(?:\.\s*){4,}|\.{4,}\s*", "\t", line).strip() for line in lines]  # a dot leader ('Org . . . . May 2027') is a column gap
    numbered = re.compile(r"(?:\d{1,2}|[IVX]{1,4})[.)]\s+(.+)")  # a numbered heading ('2. Experience', 'IV) Skills') is the heading
    lines = [heading.group(1) if (heading := numbered.fullmatch(line)) and heading_kind(heading.group(1)) else line for line in lines]
    for index in range(len(lines) - 1, 0, -1):  # a link wrapped after '-' or '/', or a long link line wrapped mid-word, runs on into the next line
        if (re.search(r"(?:https?://|www\.|\.com/)\S*[-/]$", lines[index - 1]) and re.match(r"[a-z0-9][\w-]*/?(?:\s|$)", lines[index])
                or re.fullmatch(r"\S*(?:https?://|www\.|\.com/)\S{12,}", lines[index - 1]) and re.fullmatch(r"[a-z0-9][a-z0-9-]{0,19}/?", lines[index])):
            lines[index - 1] += lines.pop(index)
    trailing_markers = sum(len(match.group()) for line in lines if not re.fullmatch(r"[_`]+", line) and (match := re.search(r"[_`]+$", line)))
    lines = [line if re.fullmatch(r"[_`]+", line) else re.sub(r"[_`]+$", "", line).rstrip() for line in lines]
    if not any(line and not re.fullmatch(r"[_`]+", line) for line in lines):
        raise ValueError("No usable resume text was found.")

    # Keep the whole structure within the node limit: parse the longest prefix that fits
    # and carry the rest, unparsed, into Text to review.
    budget = MAX_RESUME_NODES - 12
    source, personal, sections, notes, unread = _structure(lines)
    cut = len(lines)
    if _node_count(sections) + len(source.unplaced()) > budget:
        low, high = 0, len(lines)
        while low < high:
            middle = (low + high + 1) // 2
            trial = _structure(lines[:middle])
            fits = _node_count(trial[2]) + len(trial[0].unplaced()) <= budget
            low, high = (middle, high) if fits else (low, middle - 1)
        cut = low
        source, personal, sections, notes, unread = _structure(lines[:cut])
        notes.append(f"This resume has more than {MAX_RESUME_NODES} items, the most one resume can hold. "
                     f"Everything after line {cut} is kept unsorted in {REVIEW_TITLE}.")

    resume = blank_resume()
    name = personal["name"]
    resume.update(
        id=new_id("resume"),
        title=heading_title(name) if name and label in {"", "Pasted resume"} else f"Imported — {Path(label).stem}" if label else "Imported resume",
        createdAt=utc_now(), updatedAt=utc_now(),
        source={"kind": source_kind, "label": label, "needsReview": True, "unread": unread[:20]},
        reviewFlags=[{"id": new_id("review"), "severity": "major", "message": "Check that the imported names, dates and details match your original file."}],
    )
    personal_section = next(section for section in resume["sections"] if section["type"] == "personal")
    personal_section["entries"] = [personal]
    resume["sections"] = [personal_section, *sections]
    flag = lambda severity, message: resume["reviewFlags"].append({"id": new_id("review"), "severity": severity, "message": message})
    for note in notes:
        flag("major", _FILE_COLUMNS if note == _SIDE_BY_SIDE and source_kind in {"pdf-import", "docx-import"} else note)
    if linkedin:
        flag("minor", f"Read as a LinkedIn profile copy: left out {linkedin} repeated line(s), durations and page labels.")
    if trailing_markers:
        flag("minor", f"Removed {trailing_markers} trailing underscore/backtick layout marker(s) during import.")
    guides = sum(bullet.get("targetLines", 0) for bullet, _ in iter_nodes(resume) if bullet.get("type") == "bullet")
    if guides:
        flag("minor", f"Preserved {guides} of {sum(bool(re.fullmatch(r'[_`]+', line)) for line in lines)} underscore/backtick guide line(s) as bullet length targets; review each target.")
    if not name:
        flag("major", "No name was found at the top. Add it under Personal information.")

    unplaced = [_collapse(source.lines[index]) for index in source.unplaced()]
    overflow = [_collapse(line) for line in lines[cut:] if line]
    if preserve_unmapped and (unplaced or overflow):
        # One row per line; past the item limit the rest shares the last row.
        spare = max(budget - _node_count(sections) - len(unplaced), 1)
        rows = unplaced + (overflow[:spare - 1] + ["\n".join(overflow[spare - 1:])] if overflow else [])
        resume["sections"].append({"id": new_id("section"), "type": "skills", "title": REVIEW_TITLE, "hidden": False,
                                   "entries": [_node("labeled", label="", value=row[start:start + 10_000])
                                               for row in rows for start in range(0, len(row), 10_000)]})
        flag("major", f"{len(unplaced) + len(overflow)} line(s) need placement. They are kept in {REVIEW_TITLE}; move each to the right section before exporting.")
    elif unplaced or overflow:
        flag("minor", f"{len(unplaced) + len(overflow)} imported line(s) could not be mapped confidently.")
    return validate_resume(resume)
