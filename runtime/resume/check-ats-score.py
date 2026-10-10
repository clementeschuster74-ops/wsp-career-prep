"""ATS read-back score and job match: run from a staged runtime (modules plus assets), e.g.
`cd <stage>/resume && python check-ats-score.py`. Synthetic data only; no AI calls."""
from copy import deepcopy

from ats_score import ats_block, date_problem
from document_io import build_pdf
from resume_core import analyze_resume, canonical_resume, match_job, parse_job

TODAY = "2026-10-10"


def read_back(resume):
    return ats_block(resume, build_pdf(resume), 80, None, TODAY)


def section(resume, kind):
    return next(item for item in resume["sections"] if item["type"] == kind)


demo = canonical_resume()
ats = read_back(demo)
assert [c["id"] for c in ats["components"]] == ["contact", "sections", "entries", "text", "content"]
assert sum(c["max"] for c in ats["components"]) == 100 and ats["score"] == sum(c["earned"] for c in ats["components"])
assert all(row["ok"] for row in ats["fields"] if row["group"] in {"contact", "entry", "text"}), [r for r in ats["fields"] if not r["ok"]]
assert ats["components"][4]["earned"] == 24  # round(80 x 0.30)

hostile = deepcopy(demo)
section(hostile, "experience")["title"] = "Stuff I Did"
section(hostile, "experience")["entries"][0]["date"] = "August 2024 – July 2024"
worse = read_back(hostile)
misses = {row["label"]: row for row in worse["fields"] if not row["ok"]}
assert "Stuff I Did heading" in misses and misses["Stuff I Did heading"]["field"] == "title", misses
assert any(row["field"] == "date" and "ends before it starts" in row["cause"] for row in misses.values()), misses
assert worse["score"] < ats["score"]

no_pdf = ats_block(demo, None, 39, {"message": "overflow", "nodeId": "x", "field": "text"}, TODAY)
assert [c["earned"] for c in no_pdf["components"]] == [0, 0, 0, 0, 12] and no_pdf["fields"][0]["nodeId"] == "x"

today = __import__("datetime").date(2026, 10, 10)
for good in ("May 2024", "Sept. 2023", "07/2024", "2024", "Summer 2025", "Expected May 2027", "07/2024 - Present", "June 2023 – August 2023", "2022 to 2024"):
    assert date_problem(good, today) is None, good
assert date_problem("a while ago", today) == "not-a-date" and date_problem("Jul ’24", today) == "not-a-date"
assert date_problem("August 2024 – July 2024", today) == "reversed" and date_problem("July 2030 – Present", today) == "reversed"

# Line-ending typography is reviewed, never deducted.
bullet = next(b for e in section(demo, "experience")["entries"] for b in e.get("bullets", []) if b.get("type") == "bullet")
layout = {"measurable": True, "lines": 1, "rightEdgeGapPt": 40.0, "lastLineGapPt": 40.0, "availableWidthPt": 500.0, "lastLineAdvancePt": 460.0,
          "horizontalOverflow": False, "forcedWordBreak": False}
edge = [i for i in analyze_resume(demo, bullet_lines={bullet["id"]: 1}, bullet_layouts={bullet["id"]: layout}, as_of=TODAY)["issues"] if i["rule"] == "bullet-right-edge"]
assert edge and all(i["pointEffect"] == 0 and i["status"] == "needs-review" for i in edge)

# Job match: synonyms, GPA, parentheses, prose, skills-only evidence, weighting.
resume = deepcopy(demo)
experience = section(resume, "experience")["entries"][0]
experience["bullets"] = [{"id": "bullet-check-1", "type": "bullet", "level": 0, "hidden": False,
                          "text": "Built a discounted cash flow model for a $200 million sell-side process"}]
jd = """Investment Banking Summer Analyst - Example Group
What you'll do: support live M&A processes
Requirements:
- Experience with DCF
- Minimum 3.5 GPA
- Strong financial modeling (DCF, LBO, comparable companies)
- Strong written and verbal communication skills
- Advanced Excel and PowerPoint
- Proficiency in LBO modeling
Preferred:
- Bachelor's degree in finance, economics or accounting and Excel or Python
- Minimum 3.9 GPA"""
items = parse_job(jd)
texts = [item["text"] for item in items]
assert not any("Summer Analyst" in text for text in texts), texts  # the title line names the role
assert "Strong financial modeling (DCF, LBO, comparable companies)" in texts and "Strong written and verbal communication skills" in texts, texts
assert not any(text.lower().startswith("what you") for text in texts), texts
result = match_job(resume, jd)
rows = {item["text"]: item for item in result["requirements"]}
assert rows["DCF"]["status"] == "matched" and rows["DCF"]["matchedAs"] == "discounted cash flow" and rows["DCF"]["evidenceLocation"] == "experience"
assert rows["support live M&A processes"]["importance"] == "other" and rows["support live M&A processes"]["matchedAs"] == "sell-side"
assert rows["Minimum 3.5 GPA"]["status"] == "matched" and rows["Minimum 3.9 GPA"]["status"] == "missing"
assert rows["Minimum 3.5 GPA"]["kind"] == "credential" and rows["Strong written and verbal communication skills"]["kind"] == "soft"
assert rows["Advanced Excel"]["status"] == "matched" and rows["Advanced Excel"]["evidenceLocation"] == "skills"  # tools: Skills is evidence
assert rows["LBO modeling"]["status"] == "partial" and rows["LBO modeling"]["reason"].startswith("Listed in Skills only")
assert result["summary"]["required"]["total"] == sum(item["importance"] == "required" and not item["excluded"] for item in result["requirements"])
weights = {"required": 3, "preferred": 1, "other": 1}
earned = sum(weights[i["importance"]] * {"matched": 1, "partial": .5}.get(i["status"], 0) for i in result["requirements"] if not i["excluded"])
assert result["score"] == round(100 * earned / sum(weights[i["importance"]] for i in result["requirements"] if not i["excluded"]))
assert match_job(resume, jd.replace("\n", " "))["score"] is not None  # one-line prose never raises
print("ats score and job match checks passed")
