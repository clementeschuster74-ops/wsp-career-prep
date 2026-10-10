"""ATS read-back score and job match: run from a staged runtime (modules plus assets), e.g.
`cd <stage>/resume && python check-ats-score.py`. Synthetic data only; no AI calls."""
from copy import deepcopy
import re

from ats_score import ats_block, date_problem
from document_io import audit_with_page_fit, build_pdf
from resume_core import DEMO_LIBRARY, analyze_resume, canonical_resume, match_job, parse_job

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
# Read-back entries pair by organization and title text, never by position: every later entry still reads.
later = [entry["organization"] for s in hostile["sections"] for entry in s["entries"] if entry.get("type") == "experience"][1:]
assert all(f"{org} — organization" not in misses for org in later), misses

no_pdf = ats_block(demo, None, 39, {"message": "overflow", "nodeId": "x", "field": "text"}, TODAY)
assert [c["earned"] for c in no_pdf["components"]] == [0, 0, 0, 0, 12] and no_pdf["fields"][0]["nodeId"] == "x"

# An overflowing draft is still read back from a natural multi-page build; the page-fit item stays its own finding.
riley = next(item for item in DEMO_LIBRARY["resumes"] if item["id"] == "demo-14-riley-novak")
audit = audit_with_page_fit(riley, keep_pdf=True)
assert audit["pageFit"]["status"] == "overflow" and audit["pdf"]
long = ats_block(riley, audit["pdf"], 39, audit["pageFit"], TODAY)
assert all(c["earned"] > 0 for c in long["components"]) and not any(row["label"] == "Exported PDF" for row in long["fields"]), long["components"]
assert any(i["rule"] == "page-overflow" for i in analyze_resume(riley, page_fit=audit["pageFit"], as_of=TODAY)["issues"])

# Content checks cost points, explain themselves, and never ask for numbers.
def content(resume_id):
    resume = next(item for item in DEMO_LIBRARY["resumes"] if item["id"] == resume_id)
    return {issue["rule"]: issue for issue in reversed(analyze_resume(resume, as_of=TODAY)["issues"])}


strong = content("demo-01-avery-lin")
assert not {"weak-opener", "summary-fluff", "skills-stuffing", "references-line", "first-person"} & set(strong), strong.keys()
brianna = content("demo-05-brianna-cole")  # "Responsible for ..." bullets and "Motivated ..." objective
assert brianna["weak-opener"]["penalty"] == 3 and "Responsible for" in brianna["weak-opener"]["message"]
assert brianna["summary-fluff"]["penalty"] > 0 and "weak-phrase" not in brianna  # one finding per weak opener
kayla, ashley = content("demo-16-kayla-simmons"), content("demo-19-ashley-nguyen")  # 30-item skills; "References: Available upon request"
assert "names 30 items" in kayla["skills-stuffing"]["message"] and ashley["references-line"]["penalty"] == 4
riley_openers = [i for i in analyze_resume(riley, as_of=TODAY)["issues"] if i["rule"] == "weak-opener"]
assert len(riley_openers) > 4 and sum(i["penalty"] for i in riley_openers) == 12  # capped
assert not any(re.search(r"\b(number|metric|quantif)", i["suggestion"], re.I) for i in brianna.values() if i["rule"] in {"weak-opener", "summary-fluff"})
# One first-person, duty-worded, vague bullet costs a visible, proportionate amount; a keyword list under any heading is stuffing;
# 'Now' as an end date is a 0-point note.
avery = deepcopy(next(item for item in DEMO_LIBRARY["resumes"] if item["id"] == "demo-01-avery-lin"))
job = next(e for s in avery["sections"] if s["type"] == "experience" for e in s["entries"] if e["type"] == "experience")
job["bullets"].append({"id": "bullet-vague", "type": "bullet", "level": 0, "hidden": False, "text": "I was responsible for helping with various tasks as needed"})
job["date"] = "Jun 2026 – Now"
summary = {"id": "sec-terms", "type": "skills", "title": "Summary", "hidden": False, "entries": [{"id": "skill-terms", "type": "labeled", "hidden": False, "label": "",
           "value": ", ".join(f"Tool {n}" for n in range(23))}]}
avery["sections"].append(summary)
result = analyze_resume(avery, as_of=TODAY)
found = {(i["rule"], i["nodeId"]): i["penalty"] for i in result["issues"]}
assert {("weak-opener", "bullet-vague"), ("vague-wording", "bullet-vague"), ("first-person", "bullet-vague")} <= set(found), found
assert 5 <= found[("weak-opener", "bullet-vague")] + found[("vague-wording", "bullet-vague")] + found[("first-person", "bullet-vague")] <= 8
assert found[("skills-stuffing", "skill-terms")] == 6 and found[("informal-present", job["id"])] == 0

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
section(resume, "education")["entries"][0]["details"] = []  # no "Mergers and Acquisitions" coursework: M&A must match by synonym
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
modeling = rows["Strong financial modeling (DCF, LBO, comparable companies)"]  # "financial modeling" appears in Skills only
assert modeling["status"] == "partial" and modeling["reason"].startswith("Listed in Skills only"), modeling
assert rows["LBO modeling"]["status"] == "matched" and rows["LBO modeling"]["evidenceLocation"] == "experience"
assert result["summary"]["required"]["total"] == sum(item["importance"] == "required" and not item["excluded"] for item in result["requirements"])
weights = {"required": 3, "preferred": 1, "other": 1}
earned = sum(weights[i["importance"]] * {"matched": 1, "partial": .5}.get(i["status"], 0) for i in result["requirements"] if not i["excluded"])
assert result["score"] == round(100 * earned / sum(weights[i["importance"]] for i in result["requirements"] if not i["excluded"]))
assert match_job(resume, jd.replace("\n", " "))["score"] is not None  # one-line prose never raises
print("ats score and job match checks passed")
