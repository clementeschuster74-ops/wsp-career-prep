"""Resume-writing content checks that cost points (in-repo source, not an upstream snapshot).

General resume-writing rules, deterministic and explained in plain words: weak bullet openers, generic
self-descriptions, a keyword-stuffed skills list and a references line. Nothing here asks for numbers.
First person in bullets is the existing `first-person` rule in resume_core.
"""
from __future__ import annotations

import re

WEAK_OPENER = re.compile(r"(responsible for|duties included|helped|assisted|worked on|tasked with|involved in|in charge of|participated in)\b", re.I)
FLUFF = re.compile(r"\b(hard[- ]?working|team player|detail[- ](?:oriented|driven)|go-getter|passionate|passion for|results[- ](?:driven|oriented)"
                   r"|self[- ]starter|(?:highly )?motivated|dynamic|ambitious|dependable|(?:fast|quick) learner|people person|strategic thinker"
                   r"|proven (?:track record|expertise)|strong work ethic|(?:good|strong|excellent) communicator|(?:strong|excellent) communication skills)\b", re.I)
SUMMARY_TITLE = re.compile(r"(?:professional |career )?(?:summary|objective|profile)|about me", re.I)
SKILLS_TITLE = re.compile(r"skill|competenc|technical|tools|expertise|proficienc|keyword|capabilit", re.I)
NOT_SKILLS = re.compile(r"interests?|languages?|hobbies|references?", re.I)
REFERENCES = re.compile(r"\breferences?\b.*\bavailable\b|\bavailable (?:up)?on request\b", re.I)
MAX_SKILLS = 20
# rule: (points per finding, most points the rule can cost)
POINTS = {"weak-opener": (3, 12), "summary-fluff": (4, 10), "skills-stuffing": (6, 6), "references-line": (4, 4)}


def content_issues(issues: list[dict], sections: list[dict], bullets: list[dict], make_issue) -> list[dict]:
    """`issues` plus the content findings; `make_issue` is resume_core._issue."""
    found = []
    for bullet in bullets:
        match = WEAK_OPENER.match(bullet["text"].strip())
        if match:
            found.append(make_issue("weak-opener", "major", bullet["id"], "text", "Open with what you did",
                                    f"“{match[0]}” describes a duty, not your action, so a reader can't see what you contributed.",
                                    "Start with an accurate verb for your own work, such as built, analyzed or prepared, then say what it was for. Keep only facts you can support.", 0))
    # Generic self-descriptions in a summary, objective or skills line say nothing a reader can check.
    for section in sections:
        summary, skills = bool(SUMMARY_TITLE.fullmatch(section.get("title", "").strip())), section["type"] == "skills"
        if not (summary or skills) or NOT_SKILLS.fullmatch(section.get("title", "").strip()):
            continue
        for entry in section.get("entries", []):
            terms = list(dict.fromkeys(term.lower() for term in FLUFF.findall(entry.get("value", "")))) if not entry.get("hidden") else []
            if terms:
                found.append(make_issue("summary-fluff", "major", entry["id"], "value", "Replace generic self-descriptions",
                                        f"“{'”, “'.join(terms)}” {'is a claim' if len(terms) == 1 else 'are claims'} any candidate can make; employers look for evidence instead.",
                                        "Cut these words, or show the quality through a specific role, project or result you already list.", 0))
    skill_entries = [entry for section in sections if section["type"] == "skills" and SKILLS_TITLE.search(section.get("title", ""))
                     for entry in section.get("entries", []) if not entry.get("hidden") and not NOT_SKILLS.fullmatch(entry.get("label", "").strip())]
    items = [(entry, item.strip().lower()) for entry in skill_entries for item in re.split(r"[,;]", re.sub(r"\([^)]*\)", "", entry.get("value", ""))) if item.strip()]
    repeated = sorted({item for _, item in items if sum(other == item for _, other in items) > 1})
    if len(items) > MAX_SKILLS or repeated:
        entry = max(skill_entries, key=lambda item: len(item.get("value", "")))
        found.append(make_issue("skills-stuffing", "major", entry["id"], "value", "Trim the skills list",
                                f"Your skills list {'names ' + str(len(items)) + ' items' if len(items) > MAX_SKILLS else 'repeats “' + '”, “'.join(repeated) + '”'}; "
                                "a long or repeated keyword list reads as stuffing rather than evidence.",
                                f"Keep the tools and skills your experience shows, at most about {MAX_SKILLS}, each once.", 0))
    for section in sections:
        lines = [(entry["id"], "value") for entry in section.get("entries", []) if not entry.get("hidden") and REFERENCES.search(entry.get("value", "") or entry.get("text", ""))]
        if re.fullmatch(r"references?", section.get("title", "").strip(), re.I) or lines:
            node_id, field = (lines or [(section["id"], "title")])[0]
            found.append(make_issue("references-line", "minor", node_id, field, "Remove the references line",
                                    "Employers ask for references when they need them, so this line takes space without adding evidence.",
                                    "Delete the references line or section.", 0))
            break
    spent: dict[str, int] = {}
    for issue in found:
        per, cap = POINTS[issue["rule"]]
        issue["penalty"] = min(per, cap - spent.get(issue["rule"], 0))
        spent[issue["rule"]] = spent.get(issue["rule"], 0) + issue["penalty"]
    # A weak opener already says what the responsibility-wording review would.
    openers = {issue["nodeId"] for issue in found if issue["rule"] == "weak-opener"}
    return [issue for issue in issues if not (issue["rule"] in {"weak-phrase", "weak-opening"} and issue["nodeId"] in openers)] + found
