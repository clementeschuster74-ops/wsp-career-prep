"""Keyword gaps list job terms a resume never says, and those its base resume said. Run in the assembled engine."""
from copy import deepcopy

from keyword_gaps import keyword_gaps
from resume_core import DEMO_LIBRARY, match_job

JOB = """Investment Banking Analyst
Requirements:
- Proficiency in Excel and PowerPoint
- Capital IQ or FactSet
Preferred:
- Python or SQL
Responsibilities:
- Build merger models"""

tailored = DEMO_LIBRARY["resumes"][0]
base = deepcopy(tailored)
skills = next(section for section in base["sections"] if section["type"] == "skills")
skills["entries"].append({**skills["entries"][0], "id": "detail-check-gaps", "label": "Tools", "value": "Python, SQL"})

result = keyword_gaps(match_job(tailored, JOB), tailored, base)
assert result["missingKeywords"] == ["Python", "SQL"], result["missingKeywords"]  # Duties and present terms are not gaps.
assert result["baseKeywords"] == ["Python", "SQL"], result["baseKeywords"]
assert result == keyword_gaps(match_job(tailored, JOB), tailored, base), "Same lists on every run"
assert "baseKeywords" not in keyword_gaps(match_job(tailored, JOB), tailored), "A base resume has no base to compare"
assert keyword_gaps(match_job(base, JOB), base)["missingKeywords"] == [], "One present alternative meets Python or SQL"
print("keyword gaps ok")
