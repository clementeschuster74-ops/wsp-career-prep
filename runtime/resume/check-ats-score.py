"""ATS read-back score and job match: run from a staged runtime (modules plus assets), e.g.
`cd <stage>/resume && python check-ats-score.py`. Synthetic data only; no AI calls."""
from copy import deepcopy
from datetime import date
import re

from ats_score import ats_block, date_problem
from document_io import _parse_pdf, audit_with_page_fit, build_pdf
from resume_core import DEMO_LIBRARY, analyze_resume, blank_resume, canonical_resume, career_years, match_job, parse_job, validate_resume

TODAY = "2026-10-10"


def read_back(resume):
    return ats_block(resume, build_pdf(resume), None, TODAY)


def section(resume, kind):
    return next(item for item in resume["sections"] if item["type"] == kind)


def earned(result, component):
    return next(c["earned"] for c in result["components"] if c["id"] == component)


def top(result, component):
    return next(c["max"] for c in result["components"] if c["id"] == component)


demo = canonical_resume()
ats = read_back(demo)
# Resume-Matcher's parts: the parse check, then the match parts that can be scored (no saved job: no skills or title).
assert [c["id"] for c in ats["components"]] == ["parse", "keywords", "sections", "dates"]
assert sum(c["max"] for c in ats["components"]) == 100 and ats["score"] == sum(c["earned"] for c in ats["components"])
assert all(row["ok"] for row in ats["fields"] if row["group"] in {"contact", "entry", "text"}), [r for r in ats["fields"] if not r["ok"]]
assert ats["score"] >= 90 and ats["checks"] == [] and earned(ats, "parse") == 40  # a clean resume: no finding, nothing to doubt
# Keywords: the field's core skills by default, a saved job's keywords when there is one, whole words only.
assert "core skills for your field found" in ats["components"][1]["summary"], ats["components"][1]
# A keyword only in a skills list counts for a quarter: a stuffed list can't buy the points the experience didn't earn.
stuffed = deepcopy(demo)
for entry in section(stuffed, "experience")["entries"]:
    entry["bullets"] = [dict(bullet, text="Served customers and restocked shelves") for bullet in entry.get("bullets", [])]
section(stuffed, "skills")["entries"][0]["value"] = "Financial modeling, valuation, DCF, LBO, M&A, comps, precedent transactions, accretion/dilution, " \
    "three-statement, accounting, due diligence, pitch books, Excel, PowerPoint, Capital IQ, FactSet, Bloomberg"
part = next(c for c in read_back(stuffed)["components"] if c["id"] == "keywords")
bare = deepcopy(stuffed)
section(bare, "skills")["entries"][0]["value"] = "Excel, PowerPoint, Capital IQ, FactSet, Bloomberg"  # tools count in full in a skills list
assert part["earned"] - earned(read_back(bare), "keywords") <= 6 and "only in a skills list" in part["summary"], part  # 8 listed concepts add little
assert re.search(r"and \d+ more only in a skills list", part["summary"]) and "Excel" not in part["summary"], part["summary"]  # tools count; named by count, never clipped
retail = deepcopy(demo)
for entry in section(retail, "experience")["entries"]:
    entry["bullets"] = [dict(bullet, text="Served customers and restocked shelves") for bullet in entry.get("bullets", [])]
for item in section(retail, "skills")["entries"]:
    item["value"] = "Customer service, cash handling"
assert earned(read_back(retail), "keywords") <= top(ats, "keywords") * 2 / 3, read_back(retail)["components"]  # titles and degree still name a few
jobbed = deepcopy(demo)
jobbed["target"] = dict(jobbed.get("target", {}), jobText="Requirements:\n- Experience with Snowflake and dbt\n- Proficiency in Tableau")
job_part = next(c for c in read_back(jobbed)["components"] if c["id"] == "keywords")
assert "your saved job" in job_part["summary"] and job_part["earned"] < job_part["max"] / 2, job_part
# A saved job adds Resume-Matcher's required-skills and job-title parts; the job's exact title on the resume earns it all.
titled = deepcopy(demo)
titled["target"] = dict(titled.get("target", {}), role=section(titled, "experience")["entries"][0]["role"],
                        jobText="Requirements:\n- Proficiency in Excel and PowerPoint\n- Proficiency in Tableau")
parts = {c["id"]: c for c in read_back(titled)["components"]}
assert list(parts) == ["parse", "keywords", "skills", "title", "sections", "dates"] and sum(c["max"] for c in parts.values()) == 100, parts
assert parts["title"]["earned"] == parts["title"]["max"] and 0 < parts["skills"]["earned"] < parts["skills"]["max"], parts
titled["target"]["role"] = "2027 " + titled["target"]["role"].split(",")[0] + " – Healthcare"  # class year and group aren't searched
assert earned(read_back(titled), "title") == top(read_back(titled), "title"), read_back(titled)["components"]
titled["target"]["role"] = "Equity Research Associate"
assert earned(read_back(titled), "title") < top(read_back(titled), "title") / 2
# Dates in two formats lose part of the date-format points.
mixed = deepcopy(demo)
section(mixed, "experience")["entries"][0]["date"] = "2024-06 – 2024-08"
assert earned(read_back(mixed), "dates") < top(read_back(mixed), "dates"), read_back(mixed)["components"]
# Soft skills in a saved job are not ATS keywords: a resume with every hard skill earns full points.
soft = deepcopy(demo)
soft["target"] = dict(soft.get("target", {}), jobText="Requirements:\n- Excellent communication skills\n- Team player\n- Attention to detail\n- Proficiency in Excel and PowerPoint")
assert earned(read_back(soft), "keywords") == top(read_back(soft), "keywords"), read_back(soft)["components"]
# A role with no dates is charged once on its date, like a missing contact detail.
undated = deepcopy(demo)
section(undated, "experience")["entries"][0]["date"] = ""
rows = [r for r in read_back(undated)["fields"] if r["field"] == "date" and not r["ok"]]
assert len(rows) == 1 and "has no dates" in rows[0]["cause"] and earned(read_back(undated), "parse") < 40, rows

hostile = deepcopy(demo)
section(hostile, "experience")["title"] = "Stuff I Did"
assert read_back(hostile)["checks"][0]["status"] == "fail"  # Experience itself unrecognized fails, whatever it's called
assert next(c["summary"] for c in read_back(hostile)["components"] if c["id"] == "sections") == "No Experience section"
section(hostile, "experience")["entries"][0]["date"] = "August 2024 – July 2024"
worse = read_back(hostile)
misses = {row["label"]: row for row in worse["fields"] if not row["ok"]}
assert "Stuff I Did heading" in misses and misses["Stuff I Did heading"]["field"] == "title", misses
assert any(row["field"] == "date" and "ends before it starts" in row["cause"] for row in misses.values()), misses
assert worse["score"] < ats["score"]
# Read-back entries pair by organization and title text, never by position: every later entry still reads.
later = [entry["organization"] for s in hostile["sections"] for entry in s["entries"] if entry.get("type") == "experience"][1:]
assert all(f"{org} — organization" not in misses for org in later), misses

def failed(resume):
    result = read_back(resume)
    return result, [row for row in result["fields"] if not row["ok"]]


# A character the font lacks costs its own field once, never the whole read-back.
glyph = deepcopy(demo)
star = next(b for e in section(glyph, "experience")["entries"] for b in e.get("bullets", []) if b.get("type") == "bullet")
star["text"] = "★ " + star["text"] + " 中​ ✓"
result, rows = failed(glyph)
assert [(r["nodeId"], r["field"]) for r in rows] == [(star["id"], "text")] and "★中✓" in rows[0]["cause"], rows
assert 0 < ats["score"] - result["score"] <= 3
# Arial presets (Liberation Sans on Linux) read back as cleanly as Garamond, bullets and dot separators included.
for preset in ("modern", "workday"):
    rows = [r for r in failed(dict(demo, presentation={"preset": preset, "accent": "ink", "format": {"delimiter": "dot"}}))[1] if r["group"] in {"contact", "entry", "text"}]
    assert not rows, (preset, rows)
# Missing contact details cost points; an empty resume scores low.
bare_contact = deepcopy(demo)
section(bare_contact, "personal")["entries"][0].update(email="", phone="")
result, rows = failed(bare_contact)
assert {r["field"] for r in rows} == {"email", "phone"}, rows
assert result["checks"] == [{"severity": "high", "status": "fail", "problem": "No email on your resume"}] and earned(result, "parse") == 28, result["checks"]
assert next(c["summary"] for c in result["components"] if c["id"] == "sections") == "No email"  # agrees with the parse check
phone_only = deepcopy(demo)
section(phone_only, "personal")["entries"][0]["email"] = ""
assert next(c["summary"] for c in read_back(phone_only)["components"] if c["id"] == "sections") == "No email"  # a phone alone isn't contact
# A full street address flows the contact line onto a second line; the export exists and every detail reads back.
addressed = deepcopy(demo)
section(addressed, "personal")["entries"][0].update(address="Hohenzollernstrasse 117, 80796 Munich, Germany",
                                                     email="lukas.maximilian.brenner@example.com", phone="+49 89 5550 1734", website="linkedin.com/in/example-lukas-maximilian-brenner")
fit = audit_with_page_fit(addressed, keep_pdf=True)
assert fit["pageFit"]["status"] == "verified" and fit["pdf"], fit["pageFit"]
assert not any("Munich" in line and "lukas-maximilian" in line for line in _parse_pdf(fit["pdf"], "x.pdf", fit=False)[1].splitlines())  # it wrapped
result = ats_block(addressed, fit["pdf"], fit["pageFit"], TODAY)
assert earned(result, "parse") == 40 and not [r for r in result["fields"] if r["group"] == "contact" and not r["ok"]], result["fields"][:6]
nameless = deepcopy(demo)
section(nameless, "personal")["entries"][0]["name"] = ""
assert read_back(nameless)["checks"] == [{"severity": "high", "status": "fail", "problem": "No name on your resume"}]
empty = blank_resume()
assert ats_block(empty, build_pdf(empty), None, TODAY)["score"] <= 20
# A date parsers can't read is blamed, and charged, once on the date; References isn't charged as a heading.
for written in ("Jun–Aug 2026", "Q3 2026", "7 years"):
    dated = deepcopy(demo)
    section(dated, "experience")["entries"][0]["date"] = written
    result, rows = failed(dated)
    assert {r["field"] for r in rows} == {"date"} and f"“{written}” is not a date" in rows[-1]["cause"], rows
    assert [c["problem"] for c in result["checks"]] == ["1 role, school or date not read as written"], result["checks"]
refs = deepcopy(demo)
refs["sections"].append({"id": "sec-refs", "type": "skills", "title": "References", "hidden": False,
                         "entries": [{"id": "refs-1", "type": "labeled", "hidden": False, "label": "", "value": "Available upon request"}]})
assert read_back(refs)["score"] == ats["score"]

no_pdf = ats_block(demo, None, {"message": "overflow", "nodeId": "x", "field": "text"}, TODAY)
assert earned(no_pdf, "parse") == 0 and earned(no_pdf, "keywords") == 0 and no_pdf["fields"][0]["nodeId"] == "x"

# An overflowing draft is still read back from a natural multi-page build; the page-fit item stays its own finding.
riley = next(item for item in DEMO_LIBRARY["resumes"] if item["id"] == "demo-14-riley-novak")
audit = audit_with_page_fit(riley, keep_pdf=True)
assert audit["pageFit"]["status"] == "overflow" and audit["pdf"]
long = ats_block(riley, audit["pdf"], audit["pageFit"], TODAY)
assert all(c["earned"] > 0 for c in long["components"] if c["id"] != "keywords") and not any(row["label"] == "Exported PDF" for row in long["fields"]), long["components"]
# A second page is a length finding, not a broken layout: early in a career (Riley's dates are durations, so his career
# length is unknown) it costs 10 without the 39 cap; with five or more years it is a 0-point note. Colliding lines stay critical.
def page_findings(resume, page_fit):
    analysis = analyze_resume(resume, page_fit=page_fit, as_of=TODAY)
    return analysis, {i["rule"]: i for i in analysis["issues"] if i["rule"] in {"two-page-resume", "page-overflow", "readiness-ceiling"}}


analysis, pages = page_findings(riley, audit["pageFit"])
assert set(pages) == {"two-page-resume"} and pages["two-page-resume"]["penalty"] == 10 and "should fit one page" in pages["two-page-resume"]["message"], pages
assert analysis["readiness"] != "needs-repair" and career_years(riley, date(2026, 10, 10)) is None
senior = deepcopy(riley)
for entry, written in zip((e for s in senior["sections"] for e in s["entries"] if e.get("type") in {"experience", "education"}), ("Jan 2019 – Present", "2015 – 2018")):
    entry["date"] = written
assert career_years(senior, date(2026, 10, 10)) >= 5
analysis, pages = page_findings(senior, audit["pageFit"])
assert set(pages) == {"two-page-resume"} and pages["two-page-resume"]["penalty"] == 0 and "Two pages are normal" in pages["two-page-resume"]["message"]
analysis, pages = page_findings(demo, {"status": "overflow", "blocking": True, "message": "x role and date collide on one line.", "nodeId": "x", "field": "role"})
assert pages["page-overflow"]["penalty"] == 20 and analysis["readiness"] == "needs-repair"
student = deepcopy(demo)
section(student, "education")["entries"][0]["date"] = "May 2027"
assert career_years(student, date(2026, 10, 10)) == 0

# Content checks cost points and explain themselves; only the no-result rule mentions numbers, and never asks to invent one.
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
assert kayla["date-order"]["penalty"] == 3 and content("demo-15-carlos-rivera")["year-only-date"]["penalty"] == 3  # "Aug 2025 – Jan 2025"; "2023"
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
# Unplaced import text costs its share of the resume: one stray line a little, half the resume the full 40 and the 39 cap.
def unplaced(resume, lines):
    resume = deepcopy(resume)
    resume["sections"].append({"id": "sec-review", "type": "skills", "title": "Text to review", "hidden": False,
                               "entries": [{"id": "review-1", "type": "labeled", "hidden": False, "label": "", "value": "\n".join(lines)}]})
    result = analyze_resume(resume, as_of=TODAY)
    return result["score"], next(i for i in result["issues"] if i["rule"] == "unplaced-import-content")


clean = analyze_resume(avery, as_of=TODAY)["score"]
stray_score, stray = unplaced(avery, ["and presented the findings to the deal team"])
half_score, half = unplaced(avery, [t["text"] for t in __import__("resume_core").text_fragments(avery)])
assert stray["penalty"] == 3 and stray_score == clean - 3 and stray["message"].startswith("1 line in Text to review needs a section"), (stray_score, stray)
assert half["penalty"] == 40 and half_score <= 39, (half_score, half)
# Labelled personal details cost 4 once, wherever they sit; work authorization, prose and an Interests line don't.
def personal_rows(*values, bullet=None):
    resume = deepcopy(avery)
    resume["sections"].append({"id": "sec-details", "type": "skills", "title": "Additional Information", "hidden": False, "entries": [
        {"id": f"detail-{n}", "type": "labeled", "hidden": False, "label": label, "value": value} for n, (label, value) in enumerate(values)]})
    if bullet:
        next(e for s in resume["sections"] for e in s["entries"] if e.get("type") == "experience")["bullets"][0]["text"] = bullet
    return [i for i in analyze_resume(resume, as_of=TODAY)["issues"] if i["rule"] == "personal-details"]


details = personal_rows(("", "Date of birth: 14 March 1999 | Nationality: Swiss"), ("Marital status", "Single"))
assert [i["penalty"] for i in details] == [4] and "date of birth" in details[0]["message"] and "marital status" in details[0]["message"], details
assert [i["penalty"] for i in personal_rows(("", "Geburtsdatum: 14.03.1999"))] == [4]
assert not personal_rows(("Work authorization", "Authorized to work in the US; no visa sponsorship required"), ("Interests", "Chess, hiking, jazz"),
                         bullet="Built a funding model for a US national bank and its citizenship and immigration practice clients")
# Skills count under a skills heading or as a skills-labelled row under any heading; Interests alone are not skills.
def skills_finding(title, rows):
    resume = deepcopy(avery)
    resume["sections"] = [s for s in resume["sections"] if s["type"] != "skills"] + [{"id": "sec-extra", "type": "skills", "title": title, "hidden": False,
        "entries": [{"id": f"row-{n}", "type": "labeled", "hidden": False, "label": label, "value": value} for n, (label, value) in enumerate(rows)]}]
    return any(i["rule"] == "missing-skills" for i in analyze_resume(resume, as_of=TODAY)["issues"])


assert not skills_finding("Additional Information", [("Technical Skills", "Excel, PowerPoint, Capital IQ"), ("Interests", "Chess")])
assert not skills_finding("Skills, Activities & Interests", [("Activities", "Finance Club treasurer"), ("Interests", "Chess")])
assert skills_finding("Interests", [("", "Chess, hiking, jazz")])
# Common duty openers are weak openers, colon and noun forms ("Preparation of ...") included.
for opener in ("Responsible for", "Duties included", "Involved in", "Tasks:", "Responsibilities included", "Support of the team in", "Preparation of"):
    duty = deepcopy(avery)
    next(e for s in duty["sections"] for e in s["entries"] if e.get("type") == "experience")["bullets"][0]["text"] = f"{opener} preparing client pitch materials"
    assert any(i["rule"] == "weak-opener" and i["penalty"] == 3 for i in analyze_resume(duty, as_of=TODAY)["issues"]), opener
# One inconsistency costs once, however many entries it touches.
mixed = deepcopy(avery)
for entry, written in zip((e for s in mixed["sections"] for e in s["entries"] if e.get("type") == "experience"), ("June 2024 – August 2024", "Jan 2023 – Mar 2023", "Sept 2022 – Dec 2022")):
    entry["date"] = written
assert sum(i["penalty"] for i in analyze_resume(mixed, as_of=TODAY)["issues"] if i["rule"] == "mixed-month-style") == 2
# Near-duplicate checks stay fast on a very long draft (they were quadratic in full string comparisons).
long_job = deepcopy(avery)
next(e for s in long_job["sections"] for e in s["entries"] if e.get("type") == "experience")["bullets"] = [
    {"id": f"bullet-many-{n}", "type": "bullet", "level": 0, "hidden": False, "text": f"Built model {n} covering revenue, margins and working capital for client {n * 7}"} for n in range(200)]
started = __import__("time").perf_counter()
analyze_resume(long_job, as_of=TODAY)
assert __import__("time").perf_counter() - started < 10

today = __import__("datetime").date(2026, 10, 10)
for good in ("May 2024", "Sept. 2023", "07/2024", "2024", "Summer 2025", "Expected May 2027", "07/2024 - Present", "June 2023 – August 2023", "2022 to 2024", "2022-09 – present", "Jul ’24", "01.10.2021 – 30.09.2024"):  # what the importer reads, and only that
    assert date_problem(good, today) is None, good
assert date_problem("a while ago", today) == "not-a-date" and date_problem("Q3 2026", today) == "not-a-date"
assert date_problem("August 2024 – July 2024", today) == "reversed" and date_problem("July 2030 – Present", today) == "reversed"
assert date_problem("2022-09 – 2021-03", today) == "reversed" and date_problem("01.03.2025 – 28.02.2025", today) == "reversed"
# Full US dates and a day with an ordinal are dates too, and are ordered.
assert date_problem("11/04/2023 – 02/17/2024", today) is None and date_problem("Nov. 4th, 2023 – Feb 2024", today) is None
assert date_problem("02/17/2024 – 11/04/2023", today) == "reversed" and date_problem("Feb 17, 2024 – Nov. 2nd, 2023", today) == "reversed"
# Short ranges the importer reads are dates too: a year to a two-digit year, an open end, DD/MM/YY ('Jun–Aug 2026' is not, above).
for good in ("2023–25", "Fall 2023 -", "03/09/21 – 30/06/24", "03/09/26 – 30/06/27 (expected)"):
    assert date_problem(good, today) is None, good
# Every Design date style reads back; two-digit years cost 3 once as a content finding that names where the fix is.
for style in ("long", "short", "numeric", "dotted", "shortYear", "slash", "year"):
    styled = deepcopy(demo)
    styled.setdefault("presentation", {}).setdefault("format", {})["dateStyle"] = style
    assert not [r for r in failed(styled)[1] if r["field"] == "date"], style
    two_digit = [i for i in analyze_resume(styled, as_of=TODAY)["issues"] if i["rule"] == "two-digit-year"]
    assert [(i["penalty"], i["suggestion"]) for i in two_digit] == ([(3, "Choose a date style with four-digit years in Design.")] if style == "shortYear" else []), (style, two_digit)
typed = deepcopy(demo)
for entry in section(typed, "experience")["entries"][:2]:
    entry["date"] = "Jun ’25 – Aug ’25"
assert [(i["penalty"], i["suggestion"]) for i in analyze_resume(typed, as_of=TODAY)["issues"] if i["rule"] == "two-digit-year"] == [(3, "Write the full year, such as Jun 2026.")]
for entry in section(typed, "experience")["entries"][:2]:
    entry["date"] = "06/09/2025 – 08/15/2025"  # a full US date has a four-digit year
assert not [i for i in analyze_resume(typed, as_of=TODAY)["issues"] if i["rule"] == "two-digit-year"]
# Our own export reads back what the import read: a date remark inside a title, a school-leaving qualification as the degree,
# and a heading over an entry that names its own organization (recognized or not).
own = deepcopy(demo)
first_job = section(own, "experience")["entries"][0]
first_job["role"] = "Senior Associate, Coverage (Associate 2021 – 2023)"
first_job["date"] = "2022-09 – Present"
school = section(own, "education")["entries"][0]
school["degree"] = "A Levels: Mathematics (A*), Economics (A*), Physics (A)"
leadership = next(s for s in own["sections"] if s["title"].lower().startswith("leadership"))
for title, recognized in (("Positions of Responsibility", True), ("Things I Have Led", False)):
    leadership["title"] = title
    result, rows = failed(own)
    assert [r["field"] for r in rows] == ([] if recognized else ["title"]), (title, rows)
    assert not [c for c in result["checks"] if "school" in c["problem"]], (title, result["checks"])

# A part the importer couldn't read is never charged as missing. Unread contact or a core section withholds both
# scores with the reason; an unread Skills section still scores; clearing source.unread scores normally again.
def unread_case(resume, part):
    resume["source"]["unread"] = [{"part": part, "reason": "We couldn't read this from your file."}] if part else []
    analysis = analyze_resume(resume, as_of=TODAY)
    return analysis, ats_block(resume, build_pdf(resume), None, TODAY)


UNREAD = "Couldn't read from your file"
contactless = deepcopy(demo)
section(contactless, "personal")["entries"][0].update(email="", phone="", address="", website="")
analysis, result = unread_case(contactless, "contact")
assert analysis["score"] is None is result["score"] and analysis["notScored"] == result["notScored"] == "We couldn't read this from your file."
assert not [i for i in analysis["issues"] if i["rule"].startswith("missing-")], analysis["issues"]
contact_rows = [r for r in result["fields"] if r["group"] == "contact"]
assert len(contact_rows) == 5 and all(r["cause"] == UNREAD for r in contact_rows) and result["components"][0]["summary"].startswith(UNREAD)
assert all(r["ok"] is None for r in contact_rows) and contact_rows[0]["expected"] == section(contactless, "personal")["entries"][0]["name"]  # not checked, not blanked
assert not analysis["coverage"]["objectiveComplete"] and next(c for c in analysis["checks"] if c["id"] == "missing-email")["status"] == "not-checked"
jobless = deepcopy(demo)
section(jobless, "experience")["entries"] = []
analysis, result = unread_case(jobless, section(jobless, "experience")["id"])
assert analysis["score"] is None is result["score"] and not any(i["rule"] == "missing-experience-section" for i in analysis["issues"])
assert [(r["cause"], r["expected"], r["ok"]) for r in result["fields"] if r["nodeId"] == section(jobless, "experience")["id"]] == [(UNREAD, section(jobless, "experience")["title"], None)]
skillless = deepcopy(demo)
section(skillless, "skills")["entries"] = []
charged, charged_ats = unread_case(deepcopy(skillless), None)
analysis, result = unread_case(skillless, section(skillless, "skills")["id"])
assert any(i["rule"] == "missing-skills" for i in charged["issues"]) and not any(i["rule"] == "missing-skills" for i in analysis["issues"])
assert analysis["score"] == charged["score"] + 5 and result["score"] > charged_ats["score"] and analysis["notScored"] is None
assert earned(result, "sections") == top(result, "sections") and [r["cause"] for r in result["fields"] if r["nodeId"] == section(skillless, "skills")["id"]] == [UNREAD]
kept = deepcopy(demo)  # an Experience heading whose lines were kept as rows is still core
kept["sections"].append({"id": "sec-kept", "type": "skills", "title": "Experience", "hidden": False,
                         "entries": [{"id": "row-kept", "type": "labeled", "hidden": False, "label": "", "value": "Northwind Advisory 2024 analyst work"}]})
analysis, result = unread_case(kept, "sec-kept")
assert analysis["score"] is None is result["score"] and result["notScored"] == "We couldn't read this from your file."
analysis, result = unread_case(contactless, None)  # edited: the user cleared the unread part
assert analysis["score"] is not None and result["score"] is not None and any(i["rule"] == "missing-email" for i in analysis["issues"])
# A deleted section's entry, or a repeat, is dropped and never blocks a save; malformed shapes are rejected.
stale = deepcopy(demo)
stale["source"]["unread"] = [{"part": "sec-deleted", "reason": "x"}, {"part": "contact", "reason": "x"}, {"part": "contact", "reason": "y"}]
assert validate_resume(stale)["source"]["unread"] == [{"part": "contact", "reason": "x"}]
for bad in ([{"part": "contact", "reason": "x" * 201}], [{"part": "contact", "reason": "x", "extra": 1}], [{"part": "contact", "reason": 3}],
            [{"part": ["contact"], "reason": "x"}], [{"part": "contact", "reason": "x"}] * 21, "contact"):
    broken = deepcopy(demo)
    broken["source"]["unread"] = bad
    try:
        analyze_resume(broken, as_of=TODAY)
        raise AssertionError(bad)
    except ValueError as error:
        assert "unread" in str(error).lower(), error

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
assert rows["support live M&A processes"]["importance"] == "other" and rows["support live M&A processes"]["matchedAs"] == "sell-side process"
assert rows["Minimum 3.5 GPA"]["status"] == "matched" and rows["Minimum 3.9 GPA"]["status"] == "missing"
assert rows["Minimum 3.5 GPA"]["kind"] == "credential" and rows["Strong written and verbal communication skills"]["kind"] == "soft"
assert rows["Advanced Excel"]["status"] == "matched" and rows["Advanced Excel"]["evidenceLocation"] == "skills"  # tools: Skills is evidence
modeling = rows["Strong financial modeling (DCF, LBO, comparable companies)"]  # a DCF model built is financial modeling in use
assert modeling["status"] == "matched" and modeling["evidenceLocation"] == "experience", modeling
assert rows["LBO modeling"]["status"] == "matched" and rows["LBO modeling"]["evidenceLocation"] == "experience"
assert result["summary"]["required"]["total"] == sum(item["importance"] == "required" and not item["excluded"] for item in result["requirements"])
weights = {"required": 3, "preferred": 1, "other": 1}
earned = sum(weights[i["importance"]] * {"matched": 1, "partial": .5}.get(i["status"], 0) for i in result["requirements"] if not i["excluded"])
assert result["score"] == round(100 * earned / sum(weights[i["importance"]] for i in result["requirements"] if not i["excluded"]))
assert match_job(resume, jd.replace("\n", " "))["score"] is not None  # one-line prose never raises
prose = ("The ideal candidate will have strong financial modeling skills (DCF, LBO, comps), excellent written and verbal communication skills, "
         "and proficiency in Excel and PowerPoint.")
assert [i["text"] for i in parse_job(prose)] == ["strong financial modeling skills (DCF, LBO, comps)", "excellent written and verbal communication skills", "Excel", "PowerPoint"]


def match_one(bullet, requirement, extra=None):
    """Match against a resume whose only evidence is one bullet, Skills, and an optional extra section."""
    bare = deepcopy(demo)
    for item in (e for s in bare["sections"] if s["type"] in {"experience", "education"} for e in s["entries"]):
        item.update({key: [] for key in ("bullets", "details") if key in item})
    section(bare, "experience")["entries"][0]["bullets"] = [{"id": "bullet-one", "type": "bullet", "level": 0, "hidden": False, "text": bullet}]
    bare["sections"] += [extra] if extra else []
    return match_job(bare, requirement)["requirements"][0]


assert match_one("Covered buy-side equity research clients and wrote earnings previews", "M&A")["status"] == "missing"
assert match_one("Reviewed legal precedents and drafted onboarding procedures", "Precedent transactions")["status"] == "missing"
assert match_one("Drafted pitchbook pages for two industrial clients", "Pitch books")["status"] == "matched"
assert match_one("Modeled sponsor leveraged buyout returns for a consumer target", "Financial modeling")["status"] == "matched"
assert match_one("Organized campus events", "Financial modeling")["reason"].startswith("Listed in Skills only")  # Skills: "Excel (financial modeling)"
# A keyword list counts like Skills wherever it sits; a bullet that uses the terms counts fully.
terms = {"id": "sec-list", "type": "skills", "title": "Summary", "hidden": False, "entries": [{"id": "list-1", "type": "labeled", "hidden": False, "label": "",
         "value": "DCF, LBO, M&A, financial modeling, teamwork, Capital IQ, Bloomberg"}]}
listed = match_one("Organized campus events", "DCF", terms)
assert listed["status"] == "partial" and listed["reason"].startswith("Only in a list of terms"), listed
assert match_one("Built DCF, LBO, and comps models for three clients", "DCF", terms)["status"] == "matched"

# A labelled Activities row in 'Skills, Activities & Interests' is not a leadership section; 'Leadership & Activities' rows still are.
def leadership_finding(title):
    resume = deepcopy(avery)
    resume["sections"] = [s for s in resume["sections"] if not re.search(r"leadership|activities", s["title"], re.I)] + [{"id": "sec-acts", "type": "skills", "title": title, "hidden": False,
        "entries": [{"id": "row-acts", "type": "labeled", "hidden": False, "label": "Activities", "value": "Finance Club treasurer; varsity rowing"}]}]
    return [i["penalty"] for i in analyze_resume(resume, as_of=TODAY)["issues"] if i["rule"] == "leadership-structure"]


assert leadership_finding("Skills, Activities & Interests") == [] and leadership_finding("Leadership & Activities") == [6]
# Experience bullets with no number, scale or result cost up to 15 by their share (one in ten is free); a qualitative outcome counts.
def no_result(texts):
    resume = deepcopy(avery)
    jobs = [e for s in resume["sections"] for e in s["entries"] if e.get("type") == "experience"]
    for entry in jobs:
        entry["bullets"] = []
    jobs[0]["bullets"] = [{"id": f"b-{n}", "type": "bullet", "level": 0, "hidden": False, "text": text} for n, text in enumerate(texts)]
    return [(i["penalty"], i["message"]) for i in analyze_resume(resume, as_of=TODAY)["issues"] if i["rule"] == "no-result"]


task, done = "Prepared meeting materials and portfolio reports", "Built a pricing model the desk used to quote new clients"
assert no_result([task] * 5) == [(15, "5 of 5 experience bullets name no number, scale or result of finance work, so a reader can't tell what the work achieved.")]
assert no_result([task, task] + [done] * 2)[0][0] == 8 and no_result([task] + [done] * 9) == []
assert no_result(["Cut month-end close from eight days to five", "Reconciled 40 accounts weekly"]) == []
# Roles that name no finance work cost up to 15 by their share, and their numbers are not evidence of relevant results.
def off_target(texts):
    resume = deepcopy(avery)
    jobs = [e for s in resume["sections"] for e in s["entries"] if e.get("type") == "experience"]
    jobs[0].update(role="Social Media Intern", organization="Pollen Studio", bullets=[{"id": f"m-{n}", "type": "bullet", "level": 0, "hidden": False, "text": text} for n, text in enumerate(texts)])
    return {i["rule"]: (i["penalty"], i["message"]) for i in analyze_resume(resume, as_of=TODAY)["issues"] if i["rule"] in {"no-finance-work", "no-result"}}, len(jobs)


found, roles = off_target(["Grew the account's followers from 800 to 2,100 in one term", "Ran 9 A/B tests on email flows"])
assert found["no-finance-work"] == (round(15 / roles), f"1 of {roles} roles name no finance work, such as deals, valuation, investing, credit or accounting, so a finance recruiter can't see experience relevant to the role."), found
assert found["no-result"][1].startswith("2 of "), found
assert off_target(["Built a DCF for a $40 million acquisition of a regional brand"])[0] == {}  # one finance bullet makes the role relevant
# A summary of stock phrases costs more the more of them it strings together.
def fluff(text):
    resume = deepcopy(avery)
    resume["sections"].append({"id": "sec-profile", "type": "skills", "title": "Profile", "hidden": False,
                               "entries": [{"id": "row-profile", "type": "labeled", "hidden": False, "label": "", "value": text}]})
    return [i["penalty"] for i in analyze_resume(resume, as_of=TODAY)["issues"] if i["rule"] == "summary-fluff"]


assert fluff("Passionate finance graduate") == [4] and fluff("Detail-oriented, passionate graduate eager to grow in a fast-paced environment") == [10]
print("ats score and job match checks passed")
