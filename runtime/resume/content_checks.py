"""Resume-writing content checks that cost points (in-repo source, not an upstream snapshot).

General resume-writing rules, deterministic and explained in plain words: weak bullet openers, vague wording, bullets that
show no scale or result and roles that show no finance work (each charged by their share), generic self-descriptions, a
keyword-stuffed list under any heading, a references line, personal details a US finance resume leaves out, and 'Now' as
an end date (a 0-point note). A qualitative result counts as a result; nothing here asks for a number in every bullet.
First person in bullets is the existing `first-person` rule in resume_core.
"""
from __future__ import annotations

import re

WEAK_OPENER = re.compile(r"(?:(?:I|we)\s+(?:(?:was|were|am|are|have been|had been)\s+)?)?(responsible for|(?:my\s+)?(?:duties|tasks|responsibilities)(?:\s+included|(?=\s*:))"
                         r"|(?:support|assistance|preparation|participation|involvement|handling|booking|maintenance|coordination) (?:of|with|in)|helped|assisted|worked on|worked (?:closely )?with|tasked with|involved in|in charge of|participated in)\b", re.I)
FLUFF = re.compile(r"\b(hard[- ]?working|team player|detail[- ](?:oriented|driven)|go-getter|passionate|passion for|results[- ](?:driven|oriented)"
                   r"|self[- ]starter|(?:highly )?motivated|dynamic|ambitious|dependable|(?:fast|quick) learner|people person|strategic thinker"
                   r"|proven (?:track record|expertise)|strong work ethic|(?:good|strong|excellent) communicator|(?:strong|excellent) (?:communication|analytical) skills"
                   r"|fast[- ]paced environment|make an impact|eager to (?:learn|grow)|love for|synergy|add value)\b", re.I)
# A bullet shows scale or a result when it has a number (digits or a number word) or names an outcome.
RESULT = re.compile(r"\d|%|\b(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|dozens?|hundreds?|thousands?|millions?|billions?|half|double|doubled|twice"
                    r"|used (?:by|in|for|to)|adopted|approved|result(?:ing|ed) in|le(?:d|ading) to|so that|reduc(?:ed|ing)|cut(?:ting)?|improv(?:ed|ing)"
                    r"|increas(?:ed|ing)|sav(?:ed|ing)|won|renegotiat\w*|accelerat(?:ed|ing)|raised|grew)\b", re.I)
NO_RESULT_POINTS = 15  # charged in proportion to the share of experience bullets without one
# Finance work this app's roles (banking, PE, restructuring, research, FP&A, trading) screen for. A role whose title,
# organization and bullets name none of it is charged by its share, as much as results weigh: relevance and impact weigh most.
FINANCE = re.compile(r"\b(?:financ\w*|invest\w*|bank\w*|capital|equity|credit|loans?|lend\w*|underwrit\w*|valuation|dcf|lbo|m&a|merger\w*|accretion"
                     r"|diligence|deals?|transactions?|accounting|accountants?|audit\w*|tax|treasur\w*|portfolios?|funds?|fundrais\w*|stocks?"
                     r"|securities|bonds?|fixed income|trad(?:er|ers|ing)|hedge|asset management|wealth|bookkeep\w*|reconcil\w*|cfo|fp&a|restructuring)\b", re.I)
SUMMARY_TITLE = re.compile(r"(?:professional |career )?(?:summary|objective|profile)|about me", re.I)
SKILLS_TITLE = re.compile(r"skill|competenc|technical|tools|expertise|proficienc|keyword|capabilit", re.I)
NOT_SKILLS = re.compile(r"interests?|languages?|hobbies|references?", re.I)
VAGUE = re.compile(r"\b(various|as needed|etc|and more|other duties|a lot of|stuff)\b", re.I)
REFERENCES = re.compile(r"\breferences?\b.*\bavailable\b|\bavailable (?:up)?on request\b", re.I)
# Labelled personal details (English, German, French, Spanish); prose such as 'a US national bank' has no label.
PERSONAL_LABEL = (r"date of birth|birth ?date|d\.?o\.?b\.?|age|nationality|citizenship|marital status|civil status|gender|sex|religion"
                  r"|geburtsdatum|staatsangeh(?:ö|oe)rigkeit|nationalität|familienstand|date de naissance|nationalité|situation familiale|état civil"
                  r"|fecha de nacimiento|nacionalidad|estado civil")
PERSONAL = re.compile(rf"(?:^|[|•·;\n]\s*)(?:({PERSONAL_LABEL})\s*:|(born|geboren)\s+(?:on\s+|in\s+|am\s+)?\d)", re.I)
MAX_SKILLS = 20
# rule: (points per finding, most points the rule can cost)
POINTS = {"no-result": (NO_RESULT_POINTS, NO_RESULT_POINTS), "no-finance-work": (NO_RESULT_POINTS, NO_RESULT_POINTS), "weak-opener": (3, 12), "vague-wording": (2, 6), "summary-fluff": (4, 10), "skills-stuffing": (6, 6), "references-line": (4, 4), "personal-details": (4, 4),
          "informal-present": (0, 0)}


def _terms(text: str) -> list[str]:
    return [item.strip().lower() for item in re.split(r"[,;|]", re.sub(r"\([^)]*\)", "", text)) if item.strip()]


def _keyword_list(text: str) -> bool:
    """A run of eight or more short comma, semicolon or pipe separated terms, under any heading."""
    terms = _terms(text)
    return len(terms) >= 8 and all(len(term.split()) <= 4 for term in terms)


def _strings(node: dict):
    """Every visible text field under a node, with its node and field name."""
    for key, value in node.items():
        if isinstance(value, str) and key not in {"id", "type"}:
            yield node, key, value
        elif isinstance(value, list):
            for child in value:
                if isinstance(child, dict) and not child.get("hidden"):
                    yield from _strings(child)


def content_issues(issues: list[dict], sections: list[dict], bullets: list[dict], make_issue) -> list[dict]:
    """`issues` plus the content findings; `make_issue` is resume_core._issue."""
    found = []
    for bullet in bullets:
        match = WEAK_OPENER.match(bullet["text"].strip())
        if match:
            found.append(make_issue("weak-opener", "major", bullet["id"], "text", "Open with what you did",
                                    f"“{match[1]}” describes a duty, not your action, so a reader can't see what you contributed.",
                                    "Start with an accurate verb for your own work, such as built, analyzed or prepared, then say what it was for. Keep only facts you can support.", 0))
        vague = VAGUE.search(bullet["text"])
        if vague:
            found.append(make_issue("vague-wording", "major", bullet["id"], "text", "Say what the work was",
                                    f"“{vague[1]}” leaves the work unnamed, so a reader can't judge what you did.",
                                    "Name the specific task or output instead. Keep only facts you can support.", 0))
    roles = [entry for section in sections for entry in section.get("entries", []) if entry.get("type") == "experience" and not entry.get("hidden")]
    off = [entry for entry in roles if not FINANCE.search(" ".join(value for _, _, value in _strings(entry)))]
    if off:
        issue = make_issue("no-finance-work", "major", off[0]["id"], "role", "Show your finance experience",
                           f"{len(off)} of {len(roles)} roles name no finance work, such as deals, valuation, investing, credit or accounting, "
                           "so a finance recruiter can't see experience relevant to the role.",
                           "Lead with the finance roles, clubs, projects or coursework you have and keep unrelated jobs brief. Never invent experience.", 0)
        issue["penalty"] = max(1, round(NO_RESULT_POINTS * len(off) / len(roles)))
        found.append(issue)
    # A number in a role with no finance work is not evidence of relevant impact ('grew Instagram followers 300%').
    unrelated = {node["id"] for entry in off for node, _, _ in _strings(entry)}
    bare = [bullet for bullet in bullets if bullet["id"] in unrelated or not RESULT.search(bullet["text"])]
    charged = len(bare) - len(bullets) // 10  # one bullet in ten may describe a task; the rest are charged by their share
    if charged > 0:
        issue = make_issue("no-result", "major", bare[0]["id"], "text", "Show the scale or result of your work",
                           f"{len(bare)} of {len(bullets)} experience bullets name no number, scale or result of finance work, so a reader can't tell what the work achieved.",
                           "Add what you can support: a size, a count, the time saved or what the work was used for. Never invent a number.", 0)
        issue["penalty"] = max(1, round(NO_RESULT_POINTS * charged / len(bullets)))
        found.append(issue)
    # Generic self-descriptions in a summary, objective or skills line say nothing a reader can check.
    for section in sections:
        summary, skills = bool(SUMMARY_TITLE.fullmatch(section.get("title", "").strip())), section["type"] == "skills"
        if not (summary or skills) or NOT_SKILLS.fullmatch(section.get("title", "").strip()):
            continue
        for entry in section.get("entries", []):
            terms = list(dict.fromkeys(term.lower() for term in FLUFF.findall(entry.get("value", "")))) if not entry.get("hidden") else []
            if terms:
                fluff = make_issue("summary-fluff", "major", entry["id"], "value", "Replace generic self-descriptions",
                                   f"“{'”, “'.join(terms)}” {'is a claim' if len(terms) == 1 else 'are claims'} any candidate can make; employers look for evidence instead.",
                                   "Cut these words, or show the quality through a specific role, project or result you already list.", 0)
                fluff["penalty"] = 2 + 2 * len(terms)  # the more stock phrases, the less the summary says
                found.append(fluff)
    # Keyword lists: rows under a skills heading, and a list-shaped row or bullet under any other heading.
    lists = [(entry, "value", entry.get("value", "")) for section in sections if not NOT_SKILLS.fullmatch(section.get("title", "").strip())
             for entry in section.get("entries", []) if entry.get("type") == "labeled" and not entry.get("hidden")
             and not NOT_SKILLS.fullmatch(entry.get("label", "").strip())
             and (section["type"] == "skills" and SKILLS_TITLE.search(section.get("title", "")) or _keyword_list(entry.get("value", "")))]
    lists += [(bullet, "text", bullet["text"]) for bullet in bullets if _keyword_list(bullet["text"])]
    items = [item for _, _, text in lists for item in _terms(text)]
    repeated = sorted({item for item in items if items.count(item) > 1})
    if len(items) > MAX_SKILLS or repeated:
        entry, field, _ = max(lists, key=lambda item: len(item[2]))
        found.append(make_issue("skills-stuffing", "major", entry["id"], field, "Trim the skills list",
                                f"Your skills list {'names ' + str(len(items)) + ' items' if len(items) > MAX_SKILLS else 'repeats “' + '”, “'.join(repeated) + '”'}; "
                                "a long or repeated keyword list reads as stuffing rather than evidence.",
                                f"Keep the tools and skills your experience shows, at most about {MAX_SKILLS}, each once.", 0))
    for section in sections:  # 'Now' or 'Today' for a current role: parsers read 'Present' most reliably
        for entry in section.get("entries", []):
            if entry.get("type") == "experience" and not entry.get("hidden") and re.search(r"\b(?:now|today)\W*$", entry.get("date", ""), re.I):
                found.append(make_issue("informal-present", "minor", entry["id"], "date", "Write “Present” for a current role",
                                        "“Present” is the end date parsers read most reliably as a current role; other words may not be read that way.",
                                        "Replace the end of the date with “Present”.", 0))
    for section in sections:
        lines = [(entry["id"], "value") for entry in section.get("entries", []) if not entry.get("hidden") and REFERENCES.search(entry.get("value", "") or entry.get("text", ""))]
        if re.fullmatch(r"references?", section.get("title", "").strip(), re.I) or lines:
            node_id, field = (lines or [(section["id"], "title")])[0]
            found.append(make_issue("references-line", "minor", node_id, field, "Remove the references line",
                                    "Employers ask for references when they need them, so this line takes space without adding evidence.",
                                    "Delete the references line or section.", 0))
            break
    # Date of birth, nationality, marital status and the like, wherever the import put them: once per resume.
    personal = [(node, field, (match[1] or match[2]) if (match := PERSONAL.search(value)) else value.strip(" :"))
                for section in sections if not section.get("hidden") for node, field, value in _strings(section)
                if PERSONAL.search(value) or field == "label" and re.fullmatch(PERSONAL_LABEL, value.strip(" :"), re.I)]
    if personal:
        labels = list(dict.fromkeys(label.lower() for _, _, label in personal))
        found.append(make_issue("personal-details", "minor", personal[0][0]["id"], personal[0][1], "Leave out personal details",
                                f"US finance resumes leave out “{'”, “'.join(labels)}”: employers don't need {'it' if len(labels) == 1 else 'them'}, and {'it invites' if len(labels) == 1 else 'they invite'} bias.",
                                "Remove date of birth, age, nationality, marital status and similar details. Work authorization can stay.", 0))
    spent: dict[str, int] = {}
    for issue in found:
        per, cap = POINTS[issue["rule"]]
        issue["penalty"] = min(issue["penalty"] or per, cap - spent.get(issue["rule"], 0))
        spent[issue["rule"]] = spent.get(issue["rule"], 0) + issue["penalty"]
    # A weak opener already says what the responsibility-wording review would.
    openers = {issue["nodeId"] for issue in found if issue["rule"] == "weak-opener"}
    return [issue for issue in issues if not (issue["rule"] in {"weak-phrase", "weak-opening"} and issue["nodeId"] in openers)] + found
