"""Keyword gaps for Check job match, after Resume-Matcher's keyword match and gap analysis
(github.com/srbhr/Resume-Matcher, Apache-2.0: calculate_keyword_match and analyze_keyword_gaps in
apps/backend/app/services/refiner.py). There an AI picks the job's keywords; here they are the job's
own requirement phrases from parse_job, so the lists are the same on every run. A keyword is missing
when the resume never says it as a whole word; for a tailored copy, the missing keywords its base
resume does say were dropped while tailoring. No score of its own: the evidence match stays the one
number. Authoritative release source (scripts/package-runtime.mjs)."""
from typing import Any

from resume_core import STOPWORDS, _job_phrase_present, flattened_text, validate_resume

LIMIT = 10  # As many as Resume-Matcher lists.


def _phrases(requirement: dict[str, Any]) -> list[str]:
    """A requirement's tools and short skill phrases: up to three words, no numbers, no filler."""
    phrases = []
    for phrase in [*requirement["tools"], *requirement["alternatives"]]:
        words = phrase.split()
        while words and words[0].casefold() in STOPWORDS:
            words.pop(0)
        while words and words[-1].casefold() in STOPWORDS:
            words.pop()
        if words and len(words) <= 3 and not any(char.isdigit() for char in phrase):
            phrases.append(" ".join(words))
    return phrases


def keyword_gaps(match: dict[str, Any], resume: dict[str, Any], base: Any = None) -> dict[str, Any]:
    """match_job's result plus missingKeywords and, given the base resume, baseKeywords."""
    text = flattened_text(resume)
    missing: dict[str, str] = {}
    for requirement in match["requirements"]:
        # Duties and seniority are not keywords; one present alternative meets an either/or group.
        if requirement["excluded"] or requirement["category"] not in {"must-have", "preferred", "tool"}:
            continue
        phrases = _phrases(requirement)
        if not any(_job_phrase_present(phrase, text) for phrase in phrases):
            for phrase in phrases:
                missing.setdefault(phrase.casefold(), phrase)
    result = {**match, "missingKeywords": list(missing.values())[:LIMIT]}
    if base is not None:
        base_text = flattened_text(validate_resume(base))
        result["baseKeywords"] = [phrase for phrase in missing.values() if _job_phrase_present(phrase, base_text)][:LIMIT]
    return result
