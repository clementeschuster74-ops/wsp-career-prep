"""Banker's score (in-repo source, not an upstream snapshot).

How a first-round investment banking screener reads a resume's presentation: a 30-second skim (are the school, degree
and dates there, is it the standard one-page layout, do bullets lead with actions and results) and then a closer read
for obvious errors. It scores how the page is presented, never what's on it: GPA, schools, employers and how
finance-related the roles are can't be changed by the student, so they cost nothing and appear only as tips. Deterministic and
offline: the same resume always gets the same score. It reuses the content findings `resume_core.analyze_resume`
already made (first person, weak openers, line counts, contact, page fit) and the read-back of the exported PDF from
`ats_score`; it never changes either score. Every lost point is a finding that names what to fix.
"""
from __future__ import annotations

from datetime import date
from io import BytesIO
import re

import pdfplumber

from ats_score import _date_point, _norm, date_problem
from content_checks import FLUFF, RESULT, SUMMARY_TITLE, WEAK_OPENER
from document_io import _presentation
from resume_core import MONTH_PATTERN, SOFT_SKILLS, career_years, display_entry_date, resolve_design, text_fragments, visible_bullets, visible_node_ids
from resume_import import heading_kind

COMPONENTS = (("experience", "Experience", 35), ("education", "Education", 15), ("structure", "Structure and sections", 15),
              ("polish", "Polish", 20), ("skills", "Skills and interests", 5), ("ats", "Readable by ATS", 10))
NAILED, ALMOST = 80, 60  # the bands the app shows: Nailed It, Almost There, Shaky
CRITICAL_CEILING = NAILED - 1  # a critical error (no email, dates that run backwards) is never Nailed It
HEADING_CEILING = ALMOST - 1  # two or more headings that don't match the page stop a banker at a glance
HEADING_RULES = ("casual-heading", "heading-case")
SLOPE = 2  # a bullet check loses every point once half the bullets fail it; a 'Responsible for' opener counts twice
SEVERITY = {"critical": 0, "major": 1, "minor": 2, "tip": 3}
# rule: (component, severity, points per finding, most points the rule can cost). Points of None are set per finding.
# A "tip" is about what the resume says, not how it's presented (GPA, how finance-related the roles are, honors,
# credentials, tools): the student can't change it, so it costs no points and only advises what to show or leave off.
RULES = {
    "no-finance": ("experience", "tip", 0, 0), "relevance": ("experience", "tip", 0, 0), "results": ("experience", "major", None, 9),
    "action-verbs": ("experience", "major", None, 7), "first-person": ("experience", "major", None, 2), "bullet-shape": ("experience", "minor", None, 2),
    "bullet-count": ("experience", "minor", None, 3),
    "no-experience": ("experience", "critical", 35, 35), "no-bullets": ("experience", "major", 20, 20),
    "no-education": ("education", "critical", 15, 15), "school": ("education", "major", 2, 2), "degree": ("education", "major", 2, 2),
    "graduation-date": ("education", "major", 2, 2), "gpa": ("education", "tip", 0, 0), "honors": ("education", "tip", 0, 0),
    "coursework": ("education", "minor", 1, 1), "education-first": ("education", "major", 3, 3), "high-school": ("education", "minor", 2, 2),
    "summary-section": ("structure", "major", None, 10), "references": ("structure", "major", 3, 3), "personal-details": ("structure", "major", 3, 3),
    "casual-heading": ("structure", "major", 3, 6), "heading-case": ("structure", "major", 3, 6), "nonstandard-heading": ("structure", "minor", 1, 2), "interests-section": ("structure", "minor", 2, 2),
    "coursework-section": ("structure", "minor", 2, 2), "long-coursework": ("structure", "minor", 1, 1), "section-order": ("structure", "minor", 2, 2),
    "empty-section": ("structure", "major", 2, 4), "one-page": ("structure", "major", 5, 5), "unplaced-text": ("structure", "major", 5, 5),
    "no-contact": ("polish", "critical", 8, 8), "no-name": ("polish", "critical", 6, 6), "no-email": ("polish", "critical", 6, 6),
    "bad-email": ("polish", "critical", 4, 4), "email-handle": ("polish", "major", 2, 2), "no-phone": ("polish", "major", 3, 3),
    "bad-phone": ("polish", "major", 2, 2), "no-location": ("polish", "minor", 1, 1), "street-address": ("polish", "minor", 1, 1),
    "no-linkedin": ("polish", "minor", 1, 1), "placeholder": ("polish", "critical", 5, 10), "reversed-dates": ("polish", "critical", 5, 10),
    "undated": ("polish", "major", 2, 6), "year-only": ("polish", "minor", 2, 2), "casual-date": ("polish", "minor", 1, 1),
    "date-format": ("polish", "major", 3, 3), "date-order": ("polish", "major", 3, 6), "misspelling": ("polish", "major", None, 10),
    "repeated-word": ("polish", "major", 2, 4), "bullet-punctuation": ("polish", "minor", 2, 2), "lowercase-start": ("polish", "minor", 1, 1),
    "all-caps": ("polish", "minor", 1, 1), "double-space": ("polish", "minor", 1, 1), "stray-character": ("polish", "minor", 1, 1),
    "location-format": ("polish", "minor", 1, 1), "role-location": ("polish", "minor", 1, 1), "tense": ("polish", "minor", 1, 1),
    "technical-skills": ("skills", "major", 2, 2), "finance-tools": ("skills", "tip", 0, 0), "credentials": ("skills", "tip", 0, 0), "interests": ("skills", "minor", 1, 1),
    "soft-skills": ("skills", "minor", 1, 1), "skills-stuffing": ("skills", "major", 2, 2), "unbacked-skills": ("structure", "major", 4, 4),
    "half-line": ("polish", None, None, 12), "uneven-roles": ("structure", "major", 4, 4), "page-fill": ("structure", None, None, 12), "degree-abbreviation": ("education", "major", 3, 3),
    "read-back": ("ats", "major", None, 10),
}

# Finance relevance from a role's title and employer, the line a banker reads first; bullets can name buzzwords.
FIN_TITLE = re.compile(r"invest|banking|banker|private equity|\bpe\b|venture|m&a|merger|acquisition|corporate finance|\bfinanc(?:e|ial)\b|credit|lending|loans?\b"
                       r"|underwrit|equity|asset management|wealth|portfolio|hedge|\bfunds?\b|trad(?:er|ing)|capital markets|transaction|valuation|restructuring"
                       r"|audit|accounting|accountant|\btax\b|\bcpa\b|fp&a|treasury|management consult|due diligence|strategy|advisory", re.I)
FIN_ORG = re.compile(r"capital|partners|\bbank|credit union|securities|advisors|advisory|wealth|asset|invest|equity|\bfunds?\b|\bcpas?\b|\bllp\b|consulting"
                     r"|financial|holdings|ventures|\btrust\b|lending|&\s*co\b"
                     # Banks, buy-side and advisory firms whose names say none of the words above.
                     r"|goldman|morgan stanley|j\.?\s?p\.?\s?morgan|jpmorgan|\bciti(?:group|bank)?\b|bank of america|\bbofa\b|merrill|barclays"
                     r"|credit suisse|\bubs\b|deutsche|wells fargo|\bhsbc\b|\bbnp\b|nomura|\brbc\b|mizuho|jefferies|lazard|evercore|moelis"
                     r"|centerview|\bpjt\b|perella|guggenheim|greenhill|houlihan|rothschild|qatalyst|william blair|raymond james|piper sandler"
                     r"|\bbaird\b|stifel|harris williams|lincoln international|blackstone|\bkkr\b|carlyle|\btpg\b|warburg|citadel|bridgewater"
                     r"|two sigma|millennium management|d\.\s?e\.\s?shaw|point72|blackrock|fidelity|vanguard"
                     r"|mckinsey|boston consulting|\bbcg\b|\bbain\b|deloitte|\bpwc\b|pricewaterhouse|ernst|\bkpmg\b|alvarez", re.I)
FIN_CONCEPT = re.compile(r"\b(?:DCFs?|discounted cash flows?|LBOs?|leveraged buyouts?|M&A|mergers? (?:and|&) acquisitions|(?:trading )?comps|comparable compan(?:y|ies)"
                         r"|precedent transactions?|accretion(?:/dilution)?|merger models?|three-statement|3-statement|valuations?|financial model(?:s|ing|ling)?)\b", re.I)
# A deal-led bullet ('Sell-side, $1.1B sale of …: built the model', 'Debt financing, $650M term loan …: prepared the
# lender presentation') opens with its action after the colon; a line that is only the deal ('$2.3 billion sale of
# Larkspur Home Brands') names it and has no opener to judge.
DEAL_LEAD = re.compile(r"^\s*(?:(?:sell|buy)-side\b|[^:$]*\$\s?[\d.,]+\s*(?:billion|million|bn|mm|[bmk])\b)[^:]*:\s*", re.I)
DEAL_LINE = re.compile(r"^\s*\$\s?[\d.,]+\s*(?:billion|million|bn|mm|[bmk])\b", re.I)
GENERIC_TITLE = re.compile(r"\b(?:intern|analyst|associate|assistant|trainee|fellow|extern|consultant)\b", re.I)
SERVICE_TITLE = re.compile(r"server|waiter|waitress|cashier|barista|dishwasher|\bcook\b|busser|\bhost(?:ess)?\b|bartender|warehouse|clerk|attendant|sales associate"
                           r"|retail|\bstore\b|shift lead|\bcrew\b|lifeguard|counsel?or|tour guide|front desk|concession|nanny|babysit|driver|delivery|valet"
                           r"|landscap|\blawn|detailing|janitor|custodian|housekeep|receptionist|teller|member services|customer service|representative|ticket|usher|caddie|taproom", re.I)
SERVICE_ORG = re.compile(r"pizz|restaurant|\bcafe|coffee|roaster|grocery|\bstore\b|cinema|\blawn|detailing|salon|\bcamp\b|brewing|logistics|warehouse|diner|\bgrill", re.I)
PERSONAL_ORG = re.compile(r"^(?:personal\b|self[- ]?employed|freelance)", re.I)
# Action verbs a banker reads as your own work, in the past tense; present forms are derived. Weak openers are content_checks'.
ACTION = set("""accelerated achieved acquired advised allocated analyzed analysed assessed audited authored automated benchmarked built calculated chaired
    closed coached coded compiled completed computed conducted consolidated constructed converted coordinated created cut decreased delivered designed developed
    devised diagnosed directed drafted drove earned edited engineered established estimated evaluated exceeded executed expanded facilitated financed flagged forecast
    forecasted formulated founded co-founded generated grew guided hedged hired identified implemented improved increased initiated instructed integrated interviewed
    introduced invested launched led managed mapped marketed matched measured mentored merged migrated modeled modelled monitored negotiated optimized organized
    orchestrated oversaw owned partnered performed pitched planned prepared presented priced processed produced programmed projected promoted proposed published
    quantified raised ran rebuilt recommended reconciled recruited redesigned reduced researched resolved restructured revamped reviewed saved scheduled screened
    secured set shaped simplified sized sold solved sourced spearheaded spread standardized streamlined structured summarized supervised surveyed synthesized taught
    tested tracked trained translated tutored underwrote valued won wrote found cleaned added co-authored cross-sold fixed rewrote staffed""".split())
IRREGULAR_PRESENT = {"build": "built", "lead": "led", "run": "ran", "write": "wrote", "grow": "grew", "win": "won", "drive": "drove", "sell": "sold",
                     "teach": "taught", "oversee": "oversaw", "underwrite": "underwrote", "find": "found", "rebuild": "rebuilt", "rewrite": "rewrote",
                     "cross-sell": "cross-sold"}
PRESENT = set(IRREGULAR_PRESENT) | {stem for past in ACTION if past.endswith("ed") for stem in
                                    (past[:-1], past[:-2], past[:-3] + "y" if past.endswith("ied") else "", past[:-3] if past[-3:-2] == past[-4:-3] else "") if stem}
OFFICE = {"excel", "powerpoint", "word", "microsoft office", "office"}
TOOLS = re.compile(r"\b(?:excel|powerpoint|word|microsoft office|office|capital ?iq|capiq|factset|bloomberg|pitchbook|financial model(?:l)?ing|dcf|lbo|vba|python|sql|tableau|power bi|alteryx"
                   r"|argus|stata|quickbooks|preqin|dealogic|refinitiv|morningstar|matlab)\b", re.I)
FINANCE_TOOLS = re.compile(r"capital ?iq|capiq|factset|bloomberg|pitchbook|financial model(?:l)?ing|\bdcf\b|\blbo\b|vba|argus|preqin|dealogic|refinitiv|python|sql", re.I)
CREDENTIALS = re.compile(r"\b(?:cfa|cpa|caia|frm|series \d+|sie|bloomberg market concepts|bmc|fmva|wall street prep|certif\w*)\b", re.I)
LANGUAGES = re.compile(r"\b(?:fluent|native|conversational|bilingual|intermediate|spanish|mandarin|cantonese|french|german|japanese|korean|portuguese"
                       r"|italian|arabic|hindi|vietnamese|russian|twi|hebrew|tagalog|polish|turkish|greek)\b", re.I)
GENERIC_INTEREST = re.compile(r"(?:the )?(?:travel(?:l?ing)?|music|reading|sports|movies|video games|gaming|working out|fitness|the gym|gym|hanging out.*|friends"
                              r"|family|food|cooking|the stock market|stocks|investing|netflix|tv|social media|shopping|art|dancing|spending time.*)", re.I)
SOFT = re.compile(SOFT_SKILLS.pattern + r"|" + FLUFF.pattern + r"|\b(?:customer service|working with people|people skills|reliab\w*|punctual\w*|negotiation"
                  r"|public speaking|prospecting|social media|good communicator|driver['’]?s licen[cs]e|words per minute|typing)\b", re.I)
INTERESTS_TITLE = re.compile(r"(?:personal )?(?:interests|hobbies)(?: (?:and|&) (?:interests|hobbies))?", re.I)
COURSEWORK = re.compile(r"(?:relevant |related )?(?:coursework|courses)", re.I)
REFERENCES = re.compile(r"\breferences?\b", re.I)
CASUAL_HEADING = re.compile(r"other|misc\w*|stuff.*|things.*|what i .*|more|extras?|random", re.I)
NONSTANDARD_HEADING = re.compile(r"\bhistory\b|competenc|expertise|capabilit|proficienc|qualification|core\b|what i bring", re.I)
PERSONAL_HEADING = re.compile(r"personal (?:information|details|data|profile)|about me", re.I)
STREET = re.compile(r"\d+\s+\w+.*\b(?:st|street|rd|road|ave|avenue|blvd|boulevard|lane|ln|dr|drive|ct|court|way|pl|place|apt|suite)\b\.?|\b\d{5}(?:-\d{4})?\b", re.I)
SLANG_HANDLE = re.compile(r"(?:^|[._+-])(?:money|cash|rich|baller|boss|king|queen|princess|prince|sexy|hot|hottie|cute|babe|baby|lil|xx+|gamer|swag|dude|bro"
                          r"|party|lover|crazy|killer|ninja|thug|stud|beast|legend|savage|yolo|420|69)(?:$|[._+-]|\d)", re.I)
# A full-time post-graduation title; a summer associate or intern is still a student.
FULL_TIME_TITLE = re.compile(r"\b(?:associate|vice president|vp|director|principal|partner)\b", re.I)
NOT_FULL_TIME = re.compile(r"\b(?:summer|intern|internship|student|club|society|association|fund)\b", re.I)
MBA = re.compile(r"\bm\.?b\.?a\b|master of business administration", re.I)
HIGH_SCHOOL = re.compile(r"high school|secondary school|\bdiploma\b|\bged\b|\bprep(?:aratory)? school", re.I)
VAGUE_DEGREE = re.compile(r"undecided|undeclared|some college|currently attending|general studies", re.I)
DEGREE_NAMES = {"BBA": "Bachelor of Business Administration", "BS": "Bachelor of Science", "BSBA": "Bachelor of Science in Business Administration",
                "BA": "Bachelor of Arts", "BCOM": "Bachelor of Commerce", "BCOMM": "Bachelor of Commerce"}
# One name per finance concept, so "DCF" in Skills is backed by a bullet about a "discounted cash flow" model.
CONCEPT_KEYS = (("dcf", r"dcf|discounted"), ("lbo", r"lbo|leveraged"), ("m&a", r"m&a|acquisitions"), ("comps", r"comps|comparable"),
                ("precedents", r"precedent"), ("merger model", r"accretion|merger model"), ("three-statement", r"three|3-"),
                ("valuation", r"valuation"), ("financial modeling", r"financial model"))
DEGREE_SHORT = re.compile(r"\b(?:B\.?B\.?A|B\.?S\.?B\.?A|B\.?S|B\.?A|B\.?Com{1,2})\b\.?(?=\s|,|$)")
HONORS = re.compile(r"honou?rs|dean['’]?s list|scholar|cum laude|award|fellow|merit|prize|valedictorian|phi beta kappa", re.I)
GPA = re.compile(r"(?<![\d.])([0-4]\.\d{1,3})(?:\s*/\s*(\d(?:\.\d+)?))?")
PRESENT_WORD = re.compile(r"present|current|now|today|ongoing")
CUT = re.compile(r"\s*(?:-|\bto\b|\buntil\b|\bthrough\b)\s*")
DATE_PREFIX = re.compile(r"^(?:graduated|graduation|anticipated|class of|expected)\s*:?\s*", re.I)
MONTH_STYLE = re.compile(r"\b(jan|feb|mar|apr|jun|jul|aug|sep|sept|oct|nov|dec)(uary|ruary|ch|il|e|y|ust|tember|ober|ember)?\b\.?|\b(\d{1,2})[/.]\d{4}\b"
                         r"|\b(spring|summer|fall|autumn|winter)\b", re.I)
SEPARATOR = re.compile(r"\S(\s*)(–|—|-|\bto\b)(\s*)\S")
STRAY = re.compile(r"\s[,;:.!?](?:\s|$)|[,;]\s*$|(?<!\.)\.\.(?!\.)|,,|;;|\(\s*\)|[•●▪■◆►✓✔➢➤→*]")
PARAGRAPH = re.compile(r"[a-z0-9)%][.!?]\s+[A-Z]")
# Common misspellings of resume and finance words (a fixed list, so the check is offline and never guesses).
MISSPELLED = dict(pair.split(":") for pair in """recieve:receive recieved:received acheive:achieve acheived:achieved acheivement:achievement managment:management
    mangement:management managament:management finacial:financial fiancial:financial finanical:financial financal:financial buisness:business bussiness:business
    busness:business accomodate:accommodate accomodated:accommodated responsable:responsible responsiblities:responsibilities responsibilites:responsibilities
    experiance:experience expirience:experience proffesional:professional profesional:professional sucessful:successful succesful:successful
    sucessfully:successfully succesfully:successfully analyis:analysis anaylsis:analysis analysys:analysis anaylst:analyst analsyt:analyst analist:analyst
    anaylze:analyze anaylzed:analyzed analize:analyze analized:analyzed accouting:accounting acounting:accounting accountting:accounting acountant:accountant
    invesment:investment investmant:investment investmnet:investment equty:equity equtiy:equity valuaton:valuation valution:valuation devloped:developed
    developped:developed maintainance:maintenance maintenence:maintenance liason:liaison seperate:separate seperately:separately occured:occurred
    comittee:committee commitee:committee committe:committee leadersip:leadership leadeship:leadership intership:internship internhip:internship
    inernship:internship univeristy:university universtiy:university univercity:university gradaute:graduate relevent:relevant revelant:relevant
    relavant:relevant definately:definitely excell:Excel microsft:Microsoft mircosoft:Microsoft calender:calendar begining:beginning enviroment:environment
    goverment:government independant:independent knowlege:knowledge oppurtunity:opportunity oportunity:opportunity prefered:preferred reccomend:recommend
    recomend:recommend recomended:recommended reccomended:recommended untill:until writting:writing assisstant:assistant asistant:assistant
    assitant:assistant communciation:communication comunication:communication negociated:negotiated organzied:organized orginized:organized
    presidant:president reasearch:research reserach:research resaerch:research statistcs:statistics strategey:strategy summmer:summer portfoilo:portfolio
    porfolio:portfolio acquistion:acquisition aquisition:acquisition acqusition:acquisition dilligence:diligence diligance:diligence excecuted:executed
    exectued:executed forcast:forecast forcasting:forecasting forcasted:forecasted recievable:receivable receiveable:receivable ammortization:amortization
    depreciaton:depreciation liabilty:liability captial:capital securties:securities tresury:treasury assests:assets budjet:budget bugdet:budget
    procurment:procurement quaterly:quarterly quartely:quarterly annualy:annually montly:monthly prepaired:prepared perfomed:performed preformed:performed
    implimented:implemented sucess:success attened:attended""".split())
EXPLANATION = ("A deterministic estimate of a banker's first read: the 30-second skim, then a closer look for obvious errors. It scores how the "
               "resume is presented, not what's on it: GPA, schools, employers and how finance-related your roles are never change it, though "
               "tips may suggest what to show or leave off. Experience (35 points) weighs action verbs, results and bullet length; Education "
               "(15) whether the school, degree and graduation date are shown and in order; Structure (15) the standard one-page layout of Education, Experience, Leadership and Skills & Interests with no "
               "extra sections; Polish (20) contact details, consistent dates and obvious errors; Skills and interests (5); and how cleanly the "
               "exported PDF reads back (10). Any critical error, such as a missing email or dates that run backwards, holds the score below "
               "Nailed It until it's fixed. The same resume always gets the same score. It estimates a first read; it doesn't guarantee an interview.")


def band(score: int | None) -> str | None:
    return None if score is None else "Nailed It" if score >= NAILED else "Almost There" if score >= ALMOST else "Shaky"


def _plural(count: int, noun: str) -> str:
    return f"{count} {noun}{'' if count == 1 else 's'}"


def _point(text: str):
    return _date_point(DATE_PREFIX.sub("", text))


def _span(text: str, today: date):
    """(start, end) as (year, month) keys, months defaulting to the widest reading, or None when the text isn't a date."""
    text = _norm(text)
    whole = _point(text)
    if whole:
        return (whole[0], whole[1] or 1), (whole[0], whole[1] or 12)
    for cut in CUT.finditer(text):
        start, rest = _point(text[:cut.start()]), text[cut.end():]
        end = (today.year, today.month) if PRESENT_WORD.fullmatch(rest) else _point(rest)
        if start and end:
            return (start[0], start[1] or 1), (end[0], end[1] or 12)
    return None


def _first_word(text: str) -> str:
    word = re.search(r"[A-Za-z][A-Za-z-]*", text)
    return word[0].lower() if word else ""


def _gpa(entry: dict) -> float | None:
    """The GPA field, else a GPA written into the degree or a detail row, on a 4.0 scale."""
    rows = [entry.get("degree", "")] + [f"{d.get('label', '')} {d.get('value', '')}" for d in entry.get("details", []) if not d.get("hidden")]
    for text in [entry.get("gpa", "")] + [row for row in rows if re.search(r"\bgpa\b", row, re.I)]:
        if match := GPA.search(text):
            scale = float(match[2]) if match[2] and float(match[2]) > 0 else 4.0
            return round(float(match[1]) * 4 / scale, 2)
    return None


def _empty_bottom(pdf: bytes | None, page: dict) -> float | None:
    """Share of a one-page PDF's text area left empty below its last line; None when there's no page to measure."""
    if not pdf:
        return None
    try:
        with pdfplumber.open(BytesIO(pdf)) as document:
            if len(document.pages) != 1 or not document.pages[0].chars:
                return None
            sheet = document.pages[0]
            top, bottom = page["marginTopIn"] * 72, sheet.height - page["marginBottomIn"] * 72
            return max(0.0, (bottom - max(char["bottom"] for char in sheet.chars)) / (bottom - top))
    except Exception:  # an unreadable export is the ATS check's to report
        return None


def banker_block(resume: dict, analysis: dict, ats: dict, layout: dict | None = None) -> dict:
    """Score `resume` as a banker's first read. `analysis` is resume_core.analyze_resume's result and `ats` is
    ats_score.ats_block's, both for this resume; neither is changed. `layout` is what the exported PDF measured:
    {"bullets": audit bulletLayouts, "pdf": the one-page PDF}; without it the layout rules are skipped."""
    today = date.fromisoformat(analysis["asOfDate"])
    fmt = resolve_design(_presentation(resume))["format"]
    visible = visible_node_ids(resume)
    issues: dict[str, list[dict]] = {}
    for issue in analysis["issues"]:
        issues.setdefault(issue["rule"], []).append(issue)
    found: list[dict] = []
    fragments = text_fragments(resume)

    def add(rule: str, problem: str, node_id: str | None = None, field: str | None = None, points: float | None = None, severity: str | None = None):
        component, default, per, cap = RULES[rule]
        if per is None and severity is None and default != "critical":
            severity = "major" if points >= min(3, 0.75 * cap) else "minor"
        found.append({"id": ":".join(filter(None, (rule, node_id, field))), "rule": rule, "component": component, "severity": severity or default,
                      "problem": problem, "nodeId": node_id or None, "field": field or None, "points": per if points is None else points})

    sections = [s for s in resume["sections"] if s["id"] in visible and s["type"] != "personal"]
    entries = lambda kinds, within=None: [e for s in (within or sections) for e in s.get("entries", []) if e["id"] in visible and e.get("type") in kinds]
    title = lambda s: " ".join(s.get("title", "").split())
    is_summary = lambda s: bool(SUMMARY_TITLE.fullmatch(title(s)))
    years = career_years(resume, today)
    roles = entries({"experience"})
    work = [e for s in sections if s["type"] == "experience" and heading_kind(title(s)) != "leadership" for e in entries({"experience"}, [s])] or roles
    # Full-time finance work after school: a finance job (not an internship or club role) held 3+ years out, or at associate
    # level or above (an MBA candidate counts).
    jobs = [e for e in work if (FIN_TITLE.search(e.get("role", "")) or GENERIC_TITLE.search(e.get("role", "")) and FIN_ORG.search(e.get("organization", "")))
            and not NOT_FULL_TIME.search(f"{e.get('role', '')} {e.get('organization', '')}")]
    full_time = bool(jobs) and ((years or 0) >= 3 or any(FULL_TIME_TITLE.search(e.get("role", "")) for e in jobs))
    student = years is None or years < 1

    # Experience (35): what the roles are, then how each bullet reads.
    bullets = [(entry, b) for entry in roles for b in visible_bullets(entry) if b["id"] in visible and b.get("text", "").strip()]
    if not roles:
        add("no-experience", "There's no experience on this resume. Add your internships, jobs and leadership roles, each with its organization, title and dates.")
    else:
        def tier(entry):
            role, org = entry.get("role", ""), entry.get("organization", "")
            if SERVICE_TITLE.search(role.split(",")[0]):  # the title, not its group ('Analyst, Consumer & Retail')
                return 0.45 if FIN_ORG.search(org) else 0.1
            if PERSONAL_ORG.search(org.strip()):
                return 0.45
            if FIN_TITLE.search(role) or GENERIC_TITLE.search(role) and FIN_ORG.search(org):
                return 1.0
            if re.search(r"\b(?:owner|founder|co-founder)\b", role, re.I) and SERVICE_ORG.search(org) or re.fullmatch(r"\s*(?:general )?member\s*", role, re.I):
                return 0.1
            return 0.45
        tiers = [tier(entry) for entry in work]
        off = [entry for entry, value in zip(work, tiers) if value < 1]
        if max(map(tier, roles)) < 1:
            add("no-finance", ("Your role isn't finance work" if len(roles) == 1 else f"None of your {len(roles)} roles is finance work") + ". If you have any finance internship, club role or project (banking, private equity, credit, accounting, consulting or "
                "corporate finance), add it, and keep unrelated jobs to a line or two. This doesn't change your score.", off[0]["id"], "role")
        elif off and 0.6 * max(tiers) + 0.4 * sum(tiers) / len(tiers) <= 0.96:
            add("relevance", f"{len(off)} of {_plural(len(work), 'role')} {_verb(len(off), 'is', 'are')} outside finance, starting with {_label(off[0])}. "
                "Keep unrelated jobs short so your finance work gets the space. This doesn't change your score.", off[0]["id"], "role")
        if not bullets:
            add("no-bullets", "Your roles have no bullets. Under each role, add two to five lines that start with what you did and show its scale or result.",
                roles[0]["id"], "role")
        else:
            total = len(bullets)
            bare = [b for _, b in bullets if not RESULT.search(b["text"])]
            if bare:
                add("results", f"{len(bare)} of {_plural(total, 'bullet')} {_verb(len(bare), 'shows', 'show')} no number, scale or result. Add the deal size, a count, "
                    "the time saved or what your work led to, using only facts you can support.", bare[0]["id"], "text", 9 * min(1, SLOPE * len(bare) / total))
            first_person = {i["nodeId"] for i in issues.get("first-person", [])}
            # What a bullet opens with: its own first words, or what follows the deal it leads with.
            opening = lambda b: (b["text"].strip() if _first_word(b["text"]) in ACTION | PRESENT or WEAK_OPENER.match(b["text"].strip())
                                 else DEAL_LEAD.sub("", b["text"].strip()))
            weak = [b for _, b in bullets if not (DEAL_LINE.match(b["text"]) and not DEAL_LEAD.match(b["text"]))
                    and (WEAK_OPENER.match(opening(b)) or _first_word(opening(b)) not in ACTION | PRESENT)]
            duty = sum(bool(WEAK_OPENER.match(opening(b))) for b in weak)
            if weak:
                opener = WEAK_OPENER.match(opening(weak[0]))
                quoted = opener[1] if opener else _first_word(opening(weak[0])) or weak[0]["text"].split()[0]
                add("action-verbs", f"{len(weak)} of {_plural(total, 'bullet')} {_verb(len(weak), 'doesn’t', 'don’t')} open with a strong action verb, for example "
                    f"“{quoted.capitalize()}”. Start each bullet with what you did, such as built, analyzed, prepared or led.", weak[0]["id"], "text",
                    7 * min(1, SLOPE * (len(weak) + duty) / total))
            pronouns = [b for _, b in bullets if b["id"] in first_person]
            if pronouns:
                add("first-person", f"{len(pronouns)} of {_plural(total, 'bullet')} {_verb(len(pronouns), 'uses', 'use')} “I”, “my”, “we” or “our”. Resume bullets drop "
                    "the pronoun and start with the verb.", pronouns[0]["id"], "text", min(2, max(1, 4 * len(pronouns) / total)))
            long = {i["nodeId"] for i in issues.get("long-bullet", [])}
            shaped = [b for _, b in bullets if b["id"] in long or PARAGRAPH.search(b["text"])]
            if shaped:
                paragraph = PARAGRAPH.search(shaped[0]["text"])
                add("bullet-shape", f"{len(shaped)} of {_plural(total, 'bullet')} {_verb(len(shaped), 'is a paragraph or runs', 'are paragraphs or run')} past two lines. "
                    "Keep one point per bullet, one or two lines long." if paragraph or len(shaped) > 1 else
                    "This bullet runs past two lines. Cut it to one or two lines without losing the action or the result.",
                    shaped[0]["id"], "text", max(1, 2 * min(1, SLOPE * len(shaped) / total)))
        credits, worst = [], None
        for entry in roles:
            count = sum(1 for b in entry.get("bullets", []) if not b.get("hidden") and b.get("type") == "bullet" and b.get("text", "").strip()) or \
                sum(1 for b in entry.get("bullets", []) if not b.get("hidden") and b.get("type") == "transaction")
            if count == 0 and bullets:
                credits.append(0)
                worst = worst or (entry, f"{_label(entry)} has no bullets. Add one or two lines on what you did there, or remove it.", "major")
            elif count > 5:
                credits.append(0)
                worst = worst or (entry, f"{_label(entry)} has {count} bullets. Keep your strongest five.", "major")
            elif count == 1 and entry is work[0]:
                credits.append(0.5)
                worst = worst or (entry, f"Your most recent role, {_label(entry)}, has one bullet. Add a second that shows the scale or result of your work.", "minor")
            else:
                credits.append(1 if count or not bullets else 0)
        if worst and bullets:
            add("bullet-count", worst[1], worst[0]["id"], "role", 3 * (1 - sum(credits) / len(credits)), worst[2])

    # Education (15): school, degree, graduation date and GPA, the lines a banker checks first.
    schools = entries({"education"})
    college = [e for e in schools if not HIGH_SCHOOL.search(f"{e.get('organization', '')} {e.get('degree', '')}")]
    # An MBA is the line a banker reads; the undergraduate degree under it isn't judged.
    main = next((e for e in college if MBA.search(e.get("degree", ""))), None) or (college or schools or [None])[0]
    if main is None:
        add("no-education", "There's no education on this resume. Add your school, degree, graduation month and year, and GPA.")
    else:
        if not main.get("organization", "").strip():
            add("school", "Your education entry has no school name. Add it.", main["id"], "organization")
        degree = main.get("degree", "").strip()
        if not degree:
            add("degree", "Add your degree and major, such as Bachelor of Science in Finance.", main["id"], "degree")
        elif VAGUE_DEGREE.search(degree):
            add("degree", f"“{degree}” doesn't name a degree and major. Write the degree you're working toward, such as Bachelor of Science in Finance.",
                main["id"], "degree", 1, "minor")
        elif not re.search(r"bachelor|master", degree, re.I) and (short := DEGREE_SHORT.search(degree)):
            add("degree-abbreviation", f"Spell out “{short.group(0)}”: write {DEGREE_NAMES[short.group(0).replace('.', '').upper()]}, as banks' resume books do.",
                main["id"], "degree")
        shown = display_entry_date(main, fmt) if main.get("date", "").strip() else ""
        span = _span(shown, today) if shown else None
        if not shown:
            add("graduation-date", "Add your graduation month and year, such as May 2027.", main["id"], "date")
        elif not span or not re.search(rf"\b{MONTH_PATTERN}\b|\b\d{{1,2}}/\d{{4}}|\b(?:spring|summer|fall|autumn|winter)\b", re.split(r"–|—|-|\bto\b", shown)[-1], re.I):
            add("graduation-date", f"“{shown}” doesn't show a graduation month. Write the month and year you graduate, such as May 2027.",
                main["id"], "date", 1, "minor")
        gpa = _gpa(main)
        if gpa is None:
            if not full_time:  # after full-time work a banker no longer asks for it
                add("gpa", "If your GPA is 3.5 or higher, add it, such as 3.7/4.0; if it's lower, leaving it off is fine. This doesn't change your score.",
                    main["id"], "gpa")
        elif gpa < 3.5:
            add("gpa", f"Your GPA of {gpa:.2f} is under the 3.5 many banks look for. Consider leaving it off, or show your major GPA instead "
                "if it's higher. This doesn't change your score.", main["id"], "gpa")
        rows = [d for d in main.get("details", []) if d["id"] in visible]
        texts = " ".join(f"{d.get('label', '')} {d.get('value', '')}" for d in rows)
        if student and not HONORS.search(texts + " " + degree):
            add("honors", "If you have honors, scholarships or Dean's List, add them under your school. This doesn't change your score.", main["id"], "degree")
        if student and not COURSEWORK.search(texts) and not any(COURSEWORK.fullmatch(title(s)) for s in sections):
            add("coursework", "Add a short Relevant Coursework line under your school, such as Corporate Finance, Accounting and Valuation.", main["id"], "degree")
        first = next((s for s in sections if not is_summary(s)), None)
        home = next(s for s in sections if main in s.get("entries", []))
        if student and first is not None and first is not home:
            add("education-first", "Move Education to the top. While you're a student or recent graduate, a banker reads your school and GPA first.",
                home["id"], "title")
        if college and len(college) < len(schools):
            school = next(e for e in schools if e not in college)
            add("high-school", f"Remove “{school.get('organization') or 'your high school'}”: once you're in college, a banker doesn't look at high school.",
                school["id"], "organization")

    # Structure and sections (15): the standard layout and nothing a banker would call a weird section.
    kinds = []
    for s in sections:
        heading = title(s)
        kind = heading_kind(heading, typos=False)
        if is_summary(s):
            fluff = any(i["nodeId"] in {e["id"] for e in s.get("entries", [])} for i in issues.get("summary-fluff", []))
            add("summary-section", (f"Remove the {heading} section: a banker skips it, and it takes the space your experience needs."
                                    if student else f"Cut the {heading} section{' and its stock phrases' if fluff else ''}: a banker skips it and reads your experience, which already says it."),
                s["id"], "title", 10 if student else 6 if fluff else 4, "major" if student or fluff else "minor")
            kinds.append("summary")
        elif REFERENCES.fullmatch(heading):
            kinds.append("references")
        elif PERSONAL_HEADING.fullmatch(heading) or kind == "contact":
            add("personal-details", f"Remove the “{heading}” section: contact details belong in the header, and personal details stay off a finance resume.", s["id"], "title")
            kinds.append("other")
        elif INTERESTS_TITLE.fullmatch(heading):
            add("interests-section", f"Fold “{heading}” into one Skills & Interests section at the end instead of a separate section.", s["id"], "title")
            kinds.append("skills")
        elif COURSEWORK.fullmatch(heading):
            add("coursework-section", "Move coursework into one Relevant Coursework line under your school instead of its own section.", s["id"], "title")
            kinds.append("skills")
        elif kind is None or CASUAL_HEADING.fullmatch(heading):
            add("casual-heading", f"Rename “{heading}” to a standard heading such as {'Experience' if s['type'] == 'experience' else 'Skills & Interests' if s['type'] == 'skills' else 'Education'}. "
                "A banker expects Education, Experience, Leadership and Skills & Interests.", s["id"], "title")
            kinds.append({"experience": "work", "skills": "skills"}.get(s["type"], s["type"]))
        else:
            if NONSTANDARD_HEADING.search(heading):
                better = "Experience" if kind == "experience" else "Skills & Interests"
                add("nonstandard-heading", f"Rename “{heading}” to {better}, the heading a banker scans for.", s["id"], "title")
            kinds.append("education" if s["type"] == "education" else "leadership" if s["type"] == "experience" and kind == "leadership"
                         else "work" if s["type"] == "experience" else "skills")
        if not any(f["nodeId"] in {n["id"] for n in _subtree(s)} for f in fragments if f["nodeId"] != s["id"]):
            add("empty-section", f"The “{heading or 'untitled'}” section is empty. Fill it or remove it.", s["id"], "title")
    # A heading in capitals beside headings that aren't stands out at a glance; so does a capitalized deal-list label.
    # When every section title is in capitals (typed, or a template that prints them so) capitals match the page.
    caps = lambda text: len(re.findall(r"[A-Za-z]", text)) >= 8 and not re.search(r"[a-z]", text)
    mixed = fmt["headingCase"] != "upper" and any(re.search(r"[a-z]", title(s)) for s in sections)  # "upper" prints every section title in capitals
    groups = [n for s in sections for n in _subtree(s) if n.get("type") == "transaction" and n["id"] in visible]
    for heading_node in (sections + groups if mixed else []):
        if caps(heading := title(heading_node)) and _title_case(heading) != heading:  # all acronyms: nothing to rewrite
            add("heading-case", f"“{heading}” is in capitals. Write it as “{_title_case(heading)}” so it matches your other headings.",
                heading_node["id"], "title")
    lines = issues.get("references-line", [])
    if lines or "references" in kinds:
        node = lines[0] if lines else {"nodeId": next(s["id"] for s, k in zip(sections, kinds) if k == "references"), "field": "title"}
        add("references", "Remove the references line. Bankers ask for references when they need them; on the page it reads as filler.", node["nodeId"], node["field"])
    for issue in issues.get("personal-details", [])[:1]:
        add("personal-details", "Remove personal details such as date of birth, nationality or marital status; US finance resumes leave them out.", issue["nodeId"], issue["field"])
    for entry in schools:
        for row in entry.get("details", []):
            courses = [c for c in re.split(r"[,;]", row.get("value", "")) if c.strip()]
            if row["id"] in visible and COURSEWORK.search(row.get("label", "")) and len(courses) > 6:
                add("long-coursework", f"Your coursework line lists {len(courses)} courses. Keep the four to six most relevant to finance.", row["id"], "value")
    order = [k for k in kinds if k in {"education", "work", "leadership", "skills"}]
    if "skills" in order and any(k != "skills" for k in order[order.index("skills"):]):
        s = sections[kinds.index("skills")]
        add("section-order", f"Move “{title(s)}” to the end. A banker expects Education and Experience first, then Leadership, then Skills & Interests.", s["id"], "title")
    elif "leadership" in order and "work" in order[order.index("leadership"):]:
        s = sections[kinds.index("leadership")]
        add("section-order", f"Move “{title(s)}” below your Experience: a banker reads your work first, then leadership.", s["id"], "title")
    for issue in (issues.get("two-page-resume", []) + issues.get("page-overflow", []))[:1]:
        if issue["severity"] != "minor":
            add("one-page", "Fit your resume on one page. A banker expects one page from students and analysts; cut older or less relevant lines instead of shrinking the font.",
                issue["nodeId"], issue["field"])
    for issue in issues.get("unplaced-import-content", [])[:1]:
        add("unplaced-text", "Some imported text still sits in Text to review. Move each line into its section or delete it.", issue["nodeId"], issue["field"])

    # Polish (20): contact details, dates and the obvious errors a banker stops reading at.
    personal = next((e for s in resume["sections"] if s["type"] == "personal" and s["id"] in visible for e in s.get("entries", []) if e["id"] in visible), None)
    contact = {"missing-personal": ("no-contact", "Add a header with your name, email, phone and city."), "missing-name": ("no-name", "Add your name at the top."),
               "missing-email": ("no-email", "Add your email address. Without it a banker can't reach you."),
               "invalid-email": ("bad-email", "Your email address isn't valid. Use a standard address such as first.last@school.edu."),
               "missing-phone": ("no-phone", "Add your phone number."), "invalid-phone": ("bad-phone", "Your phone number looks incomplete. Write all ten digits."),
               "missing-location": ("no-location", "Add your city and state, such as New York, NY."),
               "missing-linkedin": ("no-linkedin", "Add your LinkedIn profile link to the header.")}
    for rule, (mine, problem) in contact.items():
        for issue in issues.get(rule, [])[:1]:
            add(mine, problem, issue["nodeId"] or None, issue["field"] if issue["nodeId"] else None)
    if personal:
        email = personal.get("email", "").strip()
        handle = email.split("@")[0]
        # A run of digits reads as a casual address, but not a school's own ID (mq2187@columbia.edu) or a class year.
        digits = "".join(re.findall(r"\d", handle))
        own = re.search(r"\.edu$|\.ac\.[a-z]{2}$", email, re.I) or re.fullmatch(r"(?:19|20)\d\d", digits)
        if email and "@" in email and (SLANG_HANDLE.search(handle) or len(digits) >= 4 and not own):
            add("email-handle", f"Use a professional email such as first.last@school.edu; “{email}” reads as casual.", personal["id"], "email")
        if STREET.search(personal.get("address", "")):
            add("street-address", "Show only your city and state, such as Cleveland, OH. A street address and ZIP code take space and aren't needed.",
                personal["id"], "address")
    for issue in issues.get("placeholder-content", []):
        add("placeholder", "Replace this placeholder with your real detail, or delete it.", issue["nodeId"], issue["field"])
    dated = [(s, e) for s in sections for e in s.get("entries", []) if e["id"] in visible and e.get("type") in {"education", "experience"}]
    spans, styles, separators = {}, set(), set()
    for s, entry in dated:
        shown = display_entry_date(entry, fmt).strip() if entry.get("date", "").strip() else ""
        if not shown:
            if entry["type"] == "experience":
                add("undated", f"{_label(entry)} has no dates. Add the start and end month, such as Jun 2026 – Aug 2026.", entry["id"], "date")
            continue
        problem = date_problem(shown, today)
        if problem == "reversed":
            add("reversed-dates", f"“{shown}” ends before it starts. Check the dates and put the start first.", entry["id"], "date")
        elif problem == "not-a-date":
            add("undated", f"“{shown}” isn't a date. Write the start and end month and year, such as Jun 2026 – Aug 2026.", entry["id"], "date")
        elif (span := _span(shown, today)) is not None:
            spans[entry["id"]] = span
        for match in MONTH_STYLE.finditer(shown):
            styles.add("numeric" if match[3] else "season" if match[4] else "full" if match[2] and match[1].lower() != "may" else "short")
        separators.update((sep, bool(left or right)) for left, sep, right in SEPARATOR.findall(shown) if not re.fullmatch(r"\d{4}-\d{2}", shown))
    for issue in issues.get("year-only-date", [])[:1]:
        add("year-only", "Add months to your dates, such as Jun 2025 – Aug 2025; a year alone hides how long you were there.", issue["nodeId"], "date")
    for issue in (issues.get("informal-present", []) + issues.get("two-digit-year", []))[:1]:
        add("casual-date", "Write “Present” for a current role and four-digit years, such as Sep 2025 – Present.", issue["nodeId"], "date")
    if len(styles) > 1 or len(separators) > 1:
        first = next(e for _, e in dated if e.get("date", "").strip())
        add("date-format", "Use one date format everywhere, such as Jun 2026 – Aug 2026: your dates mix month styles or separators.", first["id"], "date")
    for s in sections:
        run = [(e, spans[e["id"]]) for e in s.get("entries", []) if e["id"] in spans]
        late = next(((a, b) for (a, sa), (b, sb) in zip(run, run[1:]) if sb[0] > sa[0] and sb[1] > sa[1]), None)
        if late:
            add("date-order", f"List “{title(s)}” newest first: {_label(late[1])} is more recent than the entry above it.",
                late[1]["id"], "date")
    words = {}
    for fragment in fragments:
        for word in re.findall(r"[A-Za-z]+", fragment["text"]):
            if word.lower() in MISSPELLED and word.lower() not in words:
                words[word.lower()] = fragment
    by_line = {}  # one finding per line, naming each of its misspelled words
    for word, fragment in words.items():
        by_line.setdefault((fragment["nodeId"], fragment["field"]), []).append(f"“{word}” is misspelled: write “{MISSPELLED[word]}”.")
    for (node_id, field), problems in by_line.items():  # a banker stops at a typo: 5 points each, 10 at most
        add("misspelling", " ".join(problems), node_id, field, 5 * len(problems))
    repeats = [(f, m) for f in fragments if (m := re.search(r"\b([A-Za-z]+)\s+\1\b", f["text"], re.I))]
    for fragment, match in repeats[:2]:
        add("repeated-word", f"“{match[0]}” repeats a word. Delete the extra “{match[1]}”.", fragment["nodeId"], fragment["field"])
    for issue in issues.get("mixed-bullet-terminal-punctuation", [])[:1]:
        add("bullet-punctuation", "End every bullet the same way: either all with a period or none.", issue["nodeId"], issue["field"])
    checks = (("lowercase-start", lambda f: f["field"] in {"text", "role", "organization", "degree"} and re.match(r"[a-z](?![A-Z])", f["text"]),
               "Start this line with a capital letter."),
              ("all-caps", lambda f: f["field"] == "text" and sum(c.isalpha() for c in f["text"]) >= 15 and sum(c.isupper() for c in f["text"]) > .8 * sum(c.isalpha() for c in f["text"]),
               "Write this bullet in sentence case, not all capitals."),
              ("double-space", lambda f: re.search(r"\S {2,}\S", f["text"]), "Remove the double space in this line."),
              ("stray-character", lambda f: f["field"] in {"text", "value", "role", "organization", "degree"} and STRAY.search(f["text"]),
               "Remove the stray punctuation or symbol in this line."))
    for rule, test, problem in checks:
        hit = next((f for f in fragments if test(f)), None)
        if hit:
            add(rule, problem, hit["nodeId"], hit["field"])
    for issue in issues.get("location-format", [])[:1]:
        add("location-format", "Write every location the same way, such as Boston, MA.", issue["nodeId"], issue["field"])
    unplaced = next((e for e in roles if e.get("organization", "").strip() and not e.get("location", "").strip()), None)
    if unplaced:
        add("role-location", f"Add the city and state for “{unplaced.get('organization')}”; every role shows its location on the same line as the employer.",
            unplaced["id"], "location")
    for entry in roles:
        span = spans.get(entry["id"])
        openers = [_first_word(b["text"]) for b in visible_bullets(entry) if b["id"] in visible and b.get("text", "").strip()]
        present = [w for w in openers if w in PRESENT and w not in ACTION]
        year_end = re.search(r"(?:^|[-–—]|\bto\b)\s*\d{4}\W*$", display_entry_date(entry, fmt).strip())
        ended = span and (span[1] < (today.year, today.month) or year_end and span[1][0] == today.year and any(w in ACTION and w not in PRESENT for w in openers))
        if ended and present:
            add("tense", f"Write {_label(entry)} in the past tense: it has ended, and “{present[0].capitalize()}” reads as present.", entry["id"], "role")
            break

    # Skills and interests (5): the tools a banker expects, credentials, languages and specific interests.
    rows = [(s, e) for s in sections if s["type"] == "skills" and not is_summary(s) and not REFERENCES.fullmatch(title(s)) and not COURSEWORK.fullmatch(title(s))
            for e in s.get("entries", []) if e["id"] in visible]
    interests = [(s, e) for s, e in rows if INTERESTS_TITLE.fullmatch(title(s)) or re.match(r"interests?|hobbies", e.get("label", "").strip(), re.I)]
    skills = [(s, e) for s, e in rows if (s, e) not in interests]
    text = " ".join(f"{e.get('label', '')} {e.get('value', '')}" for _, e in skills)
    tools = set(m.lower() for m in TOOLS.findall(text))
    target = skills[0][1] if skills else None
    if not tools:
        add("technical-skills", "Add a Technical line with the tools you use, such as Excel, PowerPoint and Capital IQ.", target and target["id"], target and "value")
    elif not (FINANCE_TOOLS.search(text) or len(tools - OFFICE) >= 2):
        add("finance-tools", "If you use finance tools beyond Office, such as Capital IQ, FactSet, Bloomberg or financial modeling, name them. "
            "This doesn't change your score.", target["id"], "value")
    if student and not CREDENTIALS.search(text) and not LANGUAGES.search(text):
        add("credentials", "Add any certifications (such as Bloomberg Market Concepts) or languages you speak, with your level. "
            "This doesn't change your score.", target and target["id"], target and "value")
    items = [item.strip(" .") for _, e in interests for item in re.split(r"[,;]", e.get("value", "")) if item.strip(" .")]
    if not items:
        add("interests", "Add an Interests line with two or three specific interests. Bankers use it to start a conversation.", target and target["id"], target and "value", 1, "minor")
    elif sum(not GENERIC_INTEREST.fullmatch(item) for item in items) < 2:
        add("interests", f"Make your interests specific: “{', '.join(items[:3])}” could be anyone's. Name what you do, such as two marathons or restoring film cameras.",
            interests[0][1]["id"], "value", 1, "minor")
    soft = next(((e, m) for _, e in skills if (m := SOFT.search(f"{e.get('label', '')} {e.get('value', '')}"))), None)
    if soft:
        add("soft-skills", f"Cut soft skills such as “{soft[1][0]}” from Skills: a banker looks for tools and languages there and judges the rest from your experience.",
            soft[0]["id"], "value")
    # Finance concepts belong in the experience that used them; listed alone (say under "Deal Skills") they read as padding.
    concept = lambda found: next(key for key, pattern in CONCEPT_KEYS if re.search(pattern, found, re.I))
    shown = " ".join(b.get("text", "") for b in [b for _, b in bullets] + [b for n in groups for b in visible_bullets(n) if b["id"] in visible])
    backed = {concept(m.group(0)) for m in FIN_CONCEPT.finditer(shown)} | ({"financial modeling"} if re.search(r"\bmodel", shown, re.I) else set())
    listed = {}  # each concept the skills list names that no bullet shows, as first written
    for m in FIN_CONCEPT.finditer(text):
        if concept(m.group(0)) not in backed:
            listed.setdefault(concept(m.group(0)), m.group(0))
    if listed:
        add("unbacked-skills", f"Your skills list names {', '.join(list(listed.values())[:3])}, but no experience bullet shows that work. Put each "
            "in the bullet about the deal, model or project where you did it, or cut it.", skills[0][1]["id"], "value")
    for issue in issues.get("skills-stuffing", [])[:1]:
        add("skills-stuffing", "Trim the skills list to the tools your experience shows, each once; a long keyword list reads as padding.", issue["nodeId"], issue["field"])

    # Readable by ATS (10): the fields the ATS parse check couldn't read back from the exported PDF.
    fields = ats["fields"]
    checked = [row for row in fields if row["ok"] is not None and row["expected"]]
    unread = any(row["label"] == "Exported PDF" for row in fields) or not checked
    share = 0 if unread else sum(row["ok"] for row in checked) / len(checked)
    if share < 1:
        miss = next((row for row in fields if row["ok"] is False and (row["expected"] or unread)), None)
        add("read-back", f"Part of your resume doesn't read back from the exported PDF{': ' + miss['cause'] if miss and miss.get('cause') else ''}. "
            "Fix what the ATS check lists so a parser reads every line.", miss and miss.get("nodeId"), miss and miss.get("field"), max(1, 10 * (1 - share)),
            "major" if share < .9 else "minor")

    # Layout a banker sees at a glance, measured on the exported PDF: bullets that stop partway along a second line,
    # roles of uneven length, and an empty band at the bottom of the page.
    layout = layout or {}
    measured = [(b, (layout.get("bullets") or {}).get(b["id"])) for _, b in bullets]
    ragged = [b for b, m in measured if m and m.get("measurable") and m.get("lines", 0) >= 2
              and m["lastLineAdvancePt"] < 0.6 * m["availableWidthPt"]]
    if ragged:
        add("half-line", f"{len(ragged)} of {_plural(len(measured), 'bullet')} {_verb(len(ragged), 'stops', 'stop')} partway along the second line, "
            "so it reads as a sentence and a half. Tighten each to one full line, or fill the second line with a real detail.",
            ragged[0]["id"], "text", 1.5 * len(ragged))
    counts = [(entry, sum(1 for b in visible_bullets(entry) if b["id"] in visible and b.get("text", "").strip())) for entry in work]
    counts = [(entry, count) for entry, count in counts if count]
    if len(counts) >= 2:
        (longest, most), (shortest, fewest) = max(counts, key=lambda item: item[1]), min(counts, key=lambda item: item[1])
        if most - fewest >= 2:
            add("uneven-roles", f"{_label(longest)} has {most} bullets and {_label(shortest)} has {fewest}. Even them out, about three each, "
                "so no role looks padded or thin.", longest["id"], "role")
    empty = _empty_bottom(layout.get("pdf"), resolve_design(_presentation(resume))["page"])
    if empty is not None and empty >= 0.1:
        add("page-fill", f"About {round(empty * 100)}% of the page is empty at the bottom. Add a real detail, project or skills line so the "
            "page looks complete.", None, None, 3 if empty < 0.15 else 6 if empty < 0.25 else 9 if empty < 0.4 else 12)

    # One finding per id (the first), before any points are charged; then caps per rule, then per component:
    # every lost point is one finding's, and the findings add up to what's lost.
    unique: dict[str, dict] = {}
    for item in found:
        unique.setdefault(item["id"], item)
    found = list(unique.values())
    spent: dict[str, float] = {}
    for item in found:
        cap = RULES[item["rule"]][3]
        item["points"] = max(0, min(item["points"], cap - spent.get(item["rule"], 0)))
        spent[item["rule"]] = spent.get(item["rule"], 0) + item["points"]
        item["points"] = int(item["points"] + 0.5)
    # A misspelling past the rule's cap costs nothing more but is still one to fix: it stays in the list.
    found = [item for item in found if item["points"] > 0 or item["severity"] in ("critical", "tip") or item["rule"] == "misspelling"]
    held = {item["nodeId"] for item in found if item["rule"] in HEADING_RULES}
    headings = [f"“{title(n)}”" for n in sections + groups if n["id"] in held]  # the note names them, so the student knows which to fix
    found.sort(key=lambda item: (SEVERITY[item["severity"]], -item["points"], item["id"]))
    components = []
    for cid, label, maximum in COMPONENTS:
        mine = [item for item in found if item["component"] == cid]
        left = maximum
        for item in mine:
            item["points"] = min(left, item["points"])
            left -= item["points"]
        components.append({"id": cid, "label": label, "earned": left, "max": maximum, "summary": _summary(cid, mine)})
    for item in found:
        if item["nodeId"] is None:
            item.pop("nodeId")
            item.pop("field")
    total = sum(c["earned"] for c in components)
    ceiling = HEADING_CEILING if len(headings) >= 2 else CRITICAL_CEILING if any(item["severity"] == "critical" for item in found) else None
    not_scored = analysis.get("notScored")
    return {"score": None if not_scored else total if ceiling is None else min(total, ceiling), "notScored": not_scored,
            "ceiling": ceiling, "ceilingReason": f"{', '.join(headings[:-1])} and {headings[-1]} don't match the rest of the page" if len(headings) >= 2 else None,
            "components": components, "findings": found, "explanation": EXPLANATION}


def _label(entry: dict) -> str:
    """The entry as its line reads: “Member, Easton Hill Marketing Club”."""
    return "“" + (", ".join(filter(None, (entry.get("role", "").strip(), entry.get("organization", "").strip()))) or entry.get("degree", "").strip() or "This entry") + "”"


SMALL_WORDS = {"a", "an", "and", "as", "at", "by", "for", "in", "of", "on", "or", "the", "to", "with"}
ACRONYMS = {"EBITDA", "SPAC", "SPACS", "WACC", "CAPM", "GAAP", "IFRS", "FP&A", "CIMS", "REIT", "REITS"}


def _title_case(text: str) -> str:
    """“SELECTED MODELING AND EXECUTION” as “Selected Modeling and Execution”; short words such as M&A or LBO stay as written."""
    def word(i: int, w: str) -> str:
        if i and w.lower() in SMALL_WORDS:
            return w.lower()
        if len(re.findall(r"[A-Za-z]", w)) <= 3 or re.sub(r"[^A-Za-z&]", "", w) in ACRONYMS:
            return w
        first = re.search(r"[A-Za-z]", w).start()  # “(SELECTED)” keeps its bracket and its capital
        return w[:first + 1] + w[first + 1:].lower()
    return " ".join(word(i, w) for i, w in enumerate(text.split()))


def _verb(count: int, one: str, many: str) -> str:
    return one if count == 1 else many


def _subtree(node: dict) -> list[dict]:
    return [node] + [n for key in ("entries", "details", "bullets") for child in node.get(key, []) if not child.get("hidden") for n in _subtree(child)]


def _summary(cid: str, findings: list[dict]) -> str:
    if not findings:
        return {"experience": "Roles with action verbs and results", "education": "School, degree and graduation date shown",
                "structure": "Standard sections in the expected order on one page", "polish": "No obvious errors found",
                "skills": "A Technical line and specific interests", "ats": "Every line reads back from the exported PDF"}[cid]
    worst = findings[0]["problem"].split(". ")[0].rstrip(".")
    more = len(findings) - 1
    return worst + (f"; {more} more {_verb(more, 'fix', 'fixes')}" if more else "")
