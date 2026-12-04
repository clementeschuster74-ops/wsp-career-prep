"""Banker's score: run from a staged runtime (modules plus assets), e.g. `cd <stage>/resume && python check-banker-score.py`.
Synthetic edits of the demo library only; no AI calls. Prints the calibration table over the 20 demo resumes."""
from copy import deepcopy
import json
from pathlib import Path

import pdfplumber

from ats_score import ats_block, ring_score
from banker_score import ALMOST, NAILED, band, banker_block
import document_io
from document_io import audit_with_page_fit
from resume_core import DEMO_LIBRARY, analyze_resume

TODAY = "2026-10-10"
DEMOS = {resume["id"]: resume for resume in DEMO_LIBRARY["resumes"]}
GRADES = {item["id"]: item["qualityScore"] for item in json.loads((Path(__file__).parent / "assets/test-resumes/manifest.json").read_text())["resumes"]}
AVERY = DEMOS["demo-01-avery-lin"]
PERSONAL, EDU, HARROW, PELL, MERRIDEN = "personal-9ad185ea9ac2", "edu-69b95287f209", "exp-353cefdac444", "exp-4978ee6294a8", "exp-45413c14efb3"
FIRST_BULLET = "bullet-52ed7197968a"


def run(resume, layout=False):
    """What /api/analyze returns as `banker`, checked for the invariants every result keeps. The rule checks below run
    without the PDF layout rules, so each edit's finding stands alone; `layout=True` scores as /api/analyze does."""
    audit = audit_with_page_fit(resume, "", keep_pdf=True)
    pdf = audit.pop("pdf", None)
    analysis = analyze_resume(resume, page_fit=audit["pageFit"], bullet_lines=audit["bulletLines"], bullet_layouts=audit["bulletLayouts"], as_of=TODAY)
    ink = []
    run.ats = ats_block(resume, pdf, audit["pageFit"], TODAY, ink)  # the ATS read, for the ring score below
    result = banker_block(resume, analysis, run.ats, {"bullets": audit["bulletLayouts"], "ink": ink} if layout else None)
    assert [c["max"] for c in result["components"]] == [35, 15, 15, 20, 5, 10]
    for c in result["components"]:  # every lost point is one finding's
        assert c["max"] - c["earned"] == sum(f["points"] for f in result["findings"] if f["component"] == c["id"]), (c, result["findings"])
    total = sum(c["earned"] for c in result["components"])
    assert result["score"] is None or result["score"] == (total if result["ceiling"] is None else min(total, result["ceiling"])), result
    assert all({"id", "component", "severity", "problem"} <= set(f) and f["severity"] in {"critical", "major", "minor", "tip"} for f in result["findings"])
    assert all(f["points"] == 0 for f in result["findings"] if f["severity"] == "tip")
    assert "WSP" not in json.dumps(result), "visible text says Wall Street Prep in full"
    return result


def node(resume, node_id):
    stack = list(resume["sections"])
    while stack:
        item = stack.pop()
        if item["id"] == node_id:
            return item
        stack.extend(child for key in ("entries", "details", "bullets") for child in item.get(key, []))
    raise KeyError(node_id)


def edited(change, base=AVERY):
    resume = deepcopy(base)
    change(resume)
    return run(resume)


def finding(result, rule):
    hits = [f for f in result["findings"] if f["rule"] == rule]
    assert hits, (rule, [(f["rule"], f["problem"]) for f in result["findings"]])
    return hits[0]


def flags(change, rule, component, *, node_id=None, base=AVERY):
    """`change` costs points under `rule`, in `component`, pointing at `node_id` when given."""
    result = edited(change, base)
    hit = finding(result, rule)
    assert hit["component"] == component and (node_id is None or hit["nodeId"] == node_id), hit
    assert result["score"] < 100, result["score"]
    return result, hit


def tip(change, rule, component, *, node_id=None, base=AVERY):
    """`change` brings a tip under `rule`, in `component`, that costs nothing: content isn't scored, only how it's shown."""
    result = edited(change, base)
    hit = finding(result, rule)
    assert hit["severity"] == "tip" and hit["component"] == component and (node_id is None or hit["nodeId"] == node_id), hit
    assert "doesn't change your score" in hit["problem"], hit
    assert result["score"] == run(deepcopy(base))["score"], (rule, result["score"])
    return result, hit


def skills_section(title, value, section_id="sec-extra"):
    return {"id": section_id, "type": "skills", "title": title, "hidden": False,
            "entries": [{"id": section_id + "-row", "type": "labeled", "label": "", "value": value, "hidden": False}]}


def set_field(node_id, field, value):
    return lambda resume: node(resume, node_id).__setitem__(field, value)


# A strong banking-internship resume loses nothing.
clean = run(deepcopy(AVERY))
# Avery's text is clean except one thing a recruiter flagged: 4 bullets at Harrowgate beside 2 at Pell Ridge.
assert clean["score"] == 96 and [f["rule"] for f in clean["findings"]] == ["uneven-roles"] and clean["ceiling"] is None, clean["findings"]
assert [c["id"] for c in clean["components"]] == ["experience", "education", "structure", "polish", "skills", "ats"]
assert "deterministic" in clean["explanation"] and "guarantee" in clean["explanation"]

# Layout a banker sees at once, measured on the PDF: Avery's bullets stop partway along their second line, Harrowgate has
# 4 bullets beside Pell Ridge's 2, and the bottom of the page is empty. A recruiter called that an 8, not a 10.
laid_out = run(deepcopy(AVERY), layout=True)
assert {f["rule"]: f["points"] for f in laid_out["findings"]} == {"half-line": 12, "uneven-roles": 4, "page-fill": 6}, laid_out["findings"]
assert laid_out["score"] == 78 and "Harrowgate" in finding(laid_out, "uneven-roles")["problem"]
# /api/analyze reads the exported PDF once, the slowest step of the check: page-fill measures from the ATS read
# (the bullets' own layouts were measured, and remembered, by the run above).
opens, pdf_open = [], pdfplumber.open
pdfplumber.open = lambda *args, **kwargs: opens.append(1) or pdf_open(*args, **kwargs)
assert run(deepcopy(AVERY), layout=True) == laid_out
pdfplumber.open = pdf_open
assert len(opens) == 1, len(opens)
# A page whose text the reader can't rebuild is still measured: the ATS check reports the read, page-fill stays.
rebuild, read, document_io._pdf_page_text = document_io._pdf_page_text, run.ats, lambda page: 1 / 0
assert finding(run(deepcopy(AVERY), layout=True), "page-fill")["points"] == 6 and run.ats["checks"][0]["status"] == "fail"
document_io._pdf_page_text, run.ats = rebuild, read
# The same page full, with full-line bullets, reaches the 90s; the layout rules keep that rare.
assert ring_score(run.ats, clean)["score"] >= 90 and 78 <= ring_score(run.ats, laid_out)["score"] <= 85

# Experience: relevance, results, action verbs, first person, bullet shape and count.
tip(set_field(MERRIDEN, "role", "Server"), "relevance", "experience", node_id=MERRIDEN)  # what the job was isn't scored
# A group name is not the job: 'Analyst, Consumer & Retail' is banking work.
assert "relevance" not in {f["rule"] for f in edited(set_field(MERRIDEN, "role", "Investment Banking Analyst, Consumer & Retail"))["findings"]}
one_bare = edited(set_field(FIRST_BULLET, "text", "Built the model for the sell-side process"))
assert finding(one_bare, "results")["nodeId"] == FIRST_BULLET
three_bare = edited(lambda r: [node(r, b["id"]).__setitem__("text", "Built the model for the sell-side process") for b in node(r, HARROW)["bullets"][:3]])
assert finding(three_bare, "results")["points"] > finding(one_bare, "results")["points"]
duty = finding(edited(set_field(FIRST_BULLET, "text", "Responsible for the DCF model for a $340 million sale")), "action-verbs")
noun = finding(edited(set_field(FIRST_BULLET, "text", "DCF model for a $340 million sale")), "action-verbs")
# A deal-led bullet opens with its action after the colon; a line that only names the deal has no opener to judge.
# Any deal type leads the same way, and an opener the list knows (Rewrote, Co-authored) is an action.
for deal in ("Sell-side, $1.1B sale of a practice management platform (closed March 2026): built the merger model",
             "Debt financing, $650M term loan refinancing for a behavioral health provider: prepared the lender presentation",
             "IPO, $300M listing of a software company: drafted the roadshow deck for 12 investor meetings",
             "Rewrote the $340 million merger model in two cases: base and downside",
             "Co-authored the 42-page memorandum for a $340 million sale",
             "$2.3 billion sale of Larkspur Home Brands to a strategic acquirer (closed March 2026)"):
    assert "action-verbs" not in {f["rule"] for f in edited(set_field(FIRST_BULLET, "text", deal))["findings"]}, deal
assert finding(edited(set_field(FIRST_BULLET, "text", "Helped on the $340 million sale: built the model")), "action-verbs")  # the duty still leads
assert finding(edited(set_field(FIRST_BULLET, "text", "Sell-side, $1.1B sale of a platform: helped with the model")), "action-verbs")
assert "Responsible for" in duty["problem"] and duty["points"] > noun["points"], (duty, noun)  # a duty opener counts twice
flags(set_field(FIRST_BULLET, "text", "I built a DCF for a $340 million sale"), "first-person", "experience", node_id=FIRST_BULLET)
flags(set_field(FIRST_BULLET, "text", "Built a DCF for a $340 million sale. Then presented it to the client team."), "bullet-shape", "experience")
many = lambda r: node(r, HARROW)["bullets"].extend({"id": f"bullet-extra-{i}", "type": "bullet", "text": f"Prepared {i + 2} buyer profiles", "level": 0, "hidden": False} for i in range(3))
assert "7 bullets" in flags(many, "bullet-count", "experience", node_id=HARROW)[1]["problem"]
bare_roles = edited(lambda r: [entry.__setitem__("bullets", []) for s in r["sections"] for entry in s["entries"] if entry["type"] == "experience"])
assert "no-bullets" in {f["rule"] for f in bare_roles["findings"]}
nothing = edited(lambda r: r.__setitem__("sections", [s for s in r["sections"] if s["type"] != "experience"]))
assert finding(nothing, "no-experience")["severity"] == "critical" and nothing["score"] <= NAILED - 1

# No finance role anywhere is a tip, never a cap: the student can't change the jobs they had.
brandon = run(DEMOS["demo-03-brandon-mills"])
assert finding(brandon, "no-finance")["severity"] == "tip" and brandon["ceiling"] is None

# Education: school, degree, graduation date, GPA, honors, coursework, order.
# The GPA's value never changes the score (a 2.0 scores as a 4.0); under 3.5 a tip suggests leaving it off.
tip(set_field(EDU, "gpa", ""), "gpa", "education", node_id=EDU)
low_gpa = tip(set_field(EDU, "gpa", "2.0/4.0"), "gpa", "education", node_id=EDU)[1]
assert "Consider leaving it off" in low_gpa["problem"], low_gpa
tip(set_field(EDU, "gpa", "3.4"), "gpa", "education", node_id=EDU)
assert edited(set_field(EDU, "gpa", "4.0"))["score"] == edited(set_field(EDU, "gpa", "2.0"))["score"]
assert "gpa" not in {f["rule"] for f in edited(set_field(EDU, "gpa", "3.6"))["findings"]}
detail_gpa = edited(lambda r: (node(r, EDU).__setitem__("gpa", ""), node(r, EDU)["details"].append({"id": "detail-gpa", "type": "detail", "label": "GPA", "value": "3.9/4.0", "hidden": False})))
assert "gpa" not in {f["rule"] for f in detail_gpa["findings"]}, detail_gpa["findings"]
# After full-time finance work (associate level or above, or 3+ years out) a banker no longer asks for the GPA; a club
# title such as Avery's "Vice President" of a student society doesn't count.
vp = edited(lambda r: (node(r, EDU).__setitem__("gpa", ""), node(r, MERRIDEN).__setitem__("role", "Vice President, Credit")))
assert "gpa" not in {f["rule"] for f in vp["findings"]}, vp["findings"]
flags(set_field(EDU, "degree", "Business (undecided)"), "degree", "education", node_id=EDU)
for short in ("BBA in Accounting, Minor in Economics", "B.S. in Finance", "BA, Economics"):
    flags(set_field(EDU, "degree", short), "degree-abbreviation", "education", node_id=EDU)
for written in ("Bachelor of Science in Finance (BS)", "Bachelor of Arts in Economics, BA"):  # already spelled out
    assert "degree-abbreviation" not in {f["rule"] for f in edited(set_field(EDU, "degree", written))["findings"]}, written
assert finding(edited(set_field(EDU, "date", "2027")), "graduation-date")["points"] == 1
assert finding(edited(set_field(EDU, "date", "")), "graduation-date")["points"] == 2
tip(lambda r: node(r, EDU)["details"].pop(0), "honors", "education")
flags(lambda r: node(r, EDU)["details"].pop(1), "coursework", "education")
move_education = lambda r: r["sections"].insert(3, r["sections"].pop(1))
flags(move_education, "education-first", "education")
jonah = run(DEMOS["demo-11-jonah-whitfield"])  # an analyst two years out leads with experience, as a banker expects
assert "education-first" not in {f["rule"] for f in jonah["findings"]} and jonah["score"] >= NAILED
high_school = {"id": "edu-hs", "type": "education", "organization": "Lincoln High School", "location": "Boston, MA", "date": "May 2023", "degree": "High school diploma", "gpa": "", "hidden": False, "details": []}
flags(lambda r: r["sections"][1]["entries"].append(high_school), "high-school", "education", node_id="edu-hs")
assert finding(edited(lambda r: r.__setitem__("sections", [s for s in r["sections"] if s["type"] != "education"])), "no-education")["severity"] == "critical"

# Structure and sections: no weird sections.
objective = lambda r: r["sections"].insert(1, skills_section("Objective", "Seeking an investment banking summer analyst position."))
assert flags(objective, "summary-section", "structure", node_id="sec-extra")[1]["points"] == 10  # a student's objective
analyst_summary = finding(edited(objective, DEMOS["demo-11-jonah-whitfield"]), "summary-section")
assert analyst_summary["points"] == 4 and analyst_summary["severity"] == "minor"  # lighter for an experienced analyst
flags(lambda r: r["sections"].append(skills_section("References", "Available upon request")), "references", "structure")
flags(lambda r: r["sections"].append(skills_section("Personal Details", "Date of birth: 1 May 2005")), "personal-details", "structure")
flags(set_field("sec-professional", "title", "Stuff I've Done"), "casual-heading", "structure", node_id="sec-professional")
flags(set_field("sec-skills", "title", "Other"), "casual-heading", "structure", node_id="sec-skills")
assert finding(edited(set_field("sec-professional", "title", "Work History")), "nonstandard-heading")["severity"] == "minor"
hobbies = lambda r: r["sections"].append(skills_section("Interests", node(r, "sec-skills")["entries"].pop()["value"]))
flags(hobbies, "interests-section", "structure", node_id="sec-extra")
flags(lambda r: r["sections"].append(skills_section("Relevant Coursework", "Corporate Finance, Valuation")), "coursework-section", "structure")
flags(set_field("detail-560f22062361", "value", "Corporate Finance, Valuation, Econometrics, Statistics, Calculus, Marketing, Law, History"),
      "long-coursework", "structure")
flags(lambda r: r["sections"].insert(2, r["sections"].pop(4)), "section-order", "structure", node_id="sec-skills")
flags(lambda r: r["sections"].append({"id": "sec-awards", "type": "skills", "title": "Awards", "hidden": False, "entries": []}), "empty-section", "structure", node_id="sec-awards")
long_page = lambda r: node(r, "sec-professional")["entries"].extend(
    dict(deepcopy(node(r, PELL)), id=f"exp-copy-{i}", bullets=[dict(b, id=f"b-copy-{i}-{j}") for j, b in enumerate(node(r, PELL)["bullets"] * 2)]) for i in range(6))
flags(long_page, "one-page", "structure")
flags(lambda r: r["sections"].append(skills_section("Text to review", "Stray imported line one\nStray imported line two")), "unplaced-text", "structure")

# Polish: contact and the obvious errors. A critical one holds the score below Nailed It.
no_email = flags(set_field(PERSONAL, "email", ""), "no-email", "polish", node_id=PERSONAL)[0]
assert no_email["ceiling"] == NAILED - 1 and no_email["score"] == NAILED - 1 and band(no_email["score"]) == "Almost There"
flags(set_field(PERSONAL, "email", "avery.lin@example"), "bad-email", "polish")
flags(set_field(PERSONAL, "email", "avery.money420@example.com"), "email-handle", "polish")
flags(set_field(PERSONAL, "email", "averylin20481@example.com"), "email-handle", "polish")
for own in ("al2187@columbia.edu", "avery.lin2028@example.com"):  # a school's own ID, a class year
    assert "email-handle" not in {f["rule"] for f in edited(set_field(PERSONAL, "email", own))["findings"]}, own
flags(set_field(PERSONAL, "phone", ""), "no-phone", "polish")
flags(set_field(PERSONAL, "address", "12 Main St, New York, NY 10001"), "street-address", "polish")
flags(set_field(PERSONAL, "website", ""), "no-linkedin", "polish")
reversed_dates = flags(set_field(HARROW, "date", "Aug 2026 – Jun 2026"), "reversed-dates", "polish", node_id=HARROW)[0]
assert reversed_dates["score"] <= NAILED - 1
flags(set_field(MERRIDEN, "date", ""), "undated", "polish", node_id=MERRIDEN)
flags(set_field(MERRIDEN, "date", "Summers"), "undated", "polish", node_id=MERRIDEN)
flags(set_field(PELL, "date", "2026"), "year-only", "polish")
flags(set_field("exp-4d4056f91019", "date", "Sep 2024 – Now"), "casual-date", "polish")
flags(set_field(HARROW, "date", "06/2026 – 08/2026"), "date-format", "polish")
flags(set_field(HARROW, "date", "Jun 2026 - Aug 2026"), "date-format", "polish")  # a hyphen beside en dashes
flags(lambda r: node(r, "sec-professional")["entries"].reverse(), "date-order", "polish")
assert "“financial”" in flags(set_field(FIRST_BULLET, "text", "Built a finacial model for a $340 million sale"), "misspelling", "polish")[1]["problem"]
flags(set_field(FIRST_BULLET, "text", "Built a a DCF for a $340 million sale"), "repeated-word", "polish", node_id=FIRST_BULLET)
flags(lambda r: node(r, FIRST_BULLET).__setitem__("text", node(r, FIRST_BULLET)["text"] + "."), "bullet-punctuation", "polish")
flags(set_field(FIRST_BULLET, "text", "built a DCF for a $340 million sale"), "lowercase-start", "polish", node_id=FIRST_BULLET)
flags(set_field(FIRST_BULLET, "text", "BUILT A DCF FOR A $340 MILLION SALE PROCESS"), "all-caps", "polish", node_id=FIRST_BULLET)
flags(set_field(FIRST_BULLET, "text", "Built a DCF  for a $340 million sale"), "double-space", "polish", node_id=FIRST_BULLET)
flags(set_field(FIRST_BULLET, "text", "Built a DCF for a $340 million sale ,,"), "stray-character", "polish", node_id=FIRST_BULLET)
flags(set_field(MERRIDEN, "location", ""), "role-location", "polish", node_id=MERRIDEN)
flags(set_field("bullet-946e5a771eaf", "text", "Write the credit memo for a $12 million revolving line renewal"), "tense", "polish", node_id=MERRIDEN)
assert "tense" not in {f["rule"] for f in run(DEMOS["demo-04-ethan-park"])["findings"]}  # a current role may mix ongoing and finished work
flags(set_field(FIRST_BULLET, "text", "TBD"), "placeholder", "polish")

# Skills and interests.
office_only = lambda r: (node(r, "skill-69807e5ebfe7").__setitem__("value", "Excel, Word"), node(r, "sec-skills")["entries"].pop(1))  # and no Bloomberg course
tip(office_only, "finance-tools", "skills")
assert finding(edited(lambda r: node(r, "sec-skills").__setitem__("entries", node(r, "sec-skills")["entries"][2:])), "technical-skills")["points"] == 2
tip(lambda r: node(r, "sec-skills").__setitem__("entries", [e for e in node(r, "sec-skills")["entries"] if e["label"] in {"Technical", "Interests"}]),
    "credentials", "skills")
flags(set_field("skill-9ccb5f0f5f68", "value", "Travel, music, reading"), "interests", "skills")
flags(set_field("skill-69807e5ebfe7", "value", "Excel, PowerPoint, Capital IQ, team player"), "soft-skills", "skills")
flags(set_field("skill-69807e5ebfe7", "value", ", ".join(f"Tool {i}" for i in range(25))), "skills-stuffing", "skills")

# Readable by ATS: a character the font can't print doesn't read back; a field the resume leaves out isn't charged twice.
glyph = flags(lambda r: node(r, FIRST_BULLET).__setitem__("text", "★ " + node(r, FIRST_BULLET)["text"]), "read-back", "ats", node_id=FIRST_BULLET)[0]
assert 0 < 10 - next(c["earned"] for c in glyph["components"] if c["id"] == "ats") <= 2
assert "read-back" not in {f["rule"] for f in edited(set_field(PERSONAL, "website", ""))["findings"]}

# An unread core part withholds the score, as the ATS score does.
unread = deepcopy(AVERY)
unread["source"]["unread"] = [{"part": "contact", "reason": "We couldn't read this from your file."}]
withheld = run(unread)
assert withheld["score"] is None and withheld["notScored"], withheld

# Deterministic: the same resume always gets the same result, and the resume isn't changed.
for resume in (AVERY, DEMOS["demo-03-brandon-mills"], DEMOS["demo-14-riley-novak"]):
    before = deepcopy(resume)
    assert json.dumps(run(resume), sort_keys=True) == json.dumps(run(resume), sort_keys=True)
    assert resume == before

# Calibration on the 20 graded demo resumes (graders' 1-10 grade, manifest.json): bands follow the grades.
rows, rings = [], {}
for resume_id, resume in DEMOS.items():
    rows.append((resume_id, GRADES[resume_id], run(resume, layout=True)))
    ring = ring_score(run.ats, rows[-1][2])
    rings[resume_id] = ring["score"]
    # The ring's parts add up to its score, unless a ceiling holds it.
    assert ring["note"] or sum(c["earned"] for c in ring["components"]) == ring["score"], (resume_id, ring["score"], ring["components"])
print(f"{'resume':26} grade score band          top findings")
for resume_id, grade, result in rows:
    print(f"{resume_id:26} {grade:>5} {result['score']:>5} {band(result['score']):13} " + " | ".join(f["rule"] for f in result["findings"][:3]))
# The graders' grades predate the layout rules (half-line bullets, uneven roles, an empty page bottom), which cost
# most resumes several points (the owner reads the top demo as an 8, not a 10), so a 9 or 10 may land high in
# Almost There. The grades also mark down content the score leaves alone (no finance role, a low GPA), so a 3 or 4
# whose page is well presented may reach the bottom of Almost There; a 1 or 2 stays Shaky and the rank correlation
# below holds the order.
for resume_id, grade, result in rows:
    allowed = {"Shaky"} if grade <= 2 else {"Almost There", "Nailed It"} if grade >= 7 else {"Shaky", "Almost There"}
    assert band(result["score"]) in allowed and (grade < 9 or result["score"] >= 75), (resume_id, grade, result["score"])
scores = {resume_id: result["score"] for resume_id, _, result in rows}
assert scores["demo-01-avery-lin"] > scores["demo-02-mei-tanaka"] > scores["demo-03-brandon-mills"]
assert scores["demo-01-avery-lin"] > scores["demo-02-mei-tanaka"] >= ALMOST > scores["demo-03-brandon-mills"]


def ranks(values):
    order = sorted(range(len(values)), key=values.__getitem__)
    out = [0.0] * len(values)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and values[order[j + 1]] == values[order[i]]:
            j += 1
        for k in range(i, j + 1):
            out[order[k]] = (i + j) / 2
        i = j + 1
    return out


grade_ranks, score_ranks = ranks([g for _, g, _ in rows]), ranks([r["score"] for _, _, r in rows])
mean = (len(rows) - 1) / 2
rho = sum((a - mean) * (b - mean) for a, b in zip(grade_ranks, score_ranks)) / (
    sum((a - mean) ** 2 for a in grade_ranks) * sum((b - mean) ** 2 for b in score_ranks)) ** 0.5
assert rho >= 0.93, rho
print(f"Spearman rank correlation with the graders' grades: {rho:.3f}")
# The ring's number (a fifth ATS read, four fifths this read) ranks the same way: no weak resume scores high on keywords
# alone, and the owner's reads hold: Avery about an 80, Kayla's half page and Riley clearly low.
ring_ranks = ranks([rings[resume_id] for resume_id, _, _ in rows])
ring_rho = sum((a - mean) * (b - mean) for a, b in zip(grade_ranks, ring_ranks)) / (
    sum((a - mean) ** 2 for a in grade_ranks) * sum((b - mean) ** 2 for b in ring_ranks)) ** 0.5
assert ring_rho >= 0.95 and all(rings[resume_id] < 60 for resume_id, grade, _ in rows if grade <= 2), (ring_rho, rings)
assert 78 <= rings["demo-01-avery-lin"] <= 85 and rings["demo-16-kayla-simmons"] < ALMOST and rings["demo-14-riley-novak"] < 50, rings  # their errors keep them Shaky
print(f"Ring score Spearman with the graders' grades: {ring_rho:.3f}")
print("banker score checks passed")

# A bank's name is finance even when it says none of the generic words; a software consultant isn't.
def first_role(role, org):
    def change(resume):
        entry = next(e for s in resume["sections"] if s["type"] == "experience" for e in s["entries"] if e.get("type") == "experience")
        entry["role"], entry["organization"] = role, org
    return change
for bank in ("Goldman Sachs", "Lazard", "Evercore", "JPMorgan Chase", "Moelis & Company", "Blackstone"):
    banked = edited(first_role("Summer Analyst", bank), DEMOS["demo-03-brandon-mills"])
    assert "no-finance" not in {f["rule"] for f in banked["findings"]}, bank
assert finding(edited(first_role("Software Consultant", "Brightline Software"), DEMOS["demo-03-brandon-mills"]), "no-finance")

# Two misspellings in one bullet are one finding that names both, charged once.
def misspelled(resume):
    node(resume, FIRST_BULLET)["text"] = "Built a finacial model and a buisness plan for a $340 million sale"
spelled = [f for f in edited(misspelled)["findings"] if f["rule"] == "misspelling"]
assert len(spelled) == 1 and "“finacial”" in spelled[0]["problem"] and "“buisness”" in spelled[0]["problem"] and spelled[0]["points"] == 10, spelled

# Misspellings past the rule's 10 points cost nothing more, but every one stays listed.
def four_typos(resume):
    for bullet, word in zip(node(resume, HARROW)["bullets"], ("managment", "buisness", "recieved", "acheived")):
        bullet["text"] += f" for {word}"
spelled = [f for f in edited(four_typos)["findings"] if f["rule"] == "misspelling"]
assert len(spelled) == 4 and sum(f["points"] for f in spelled) == 10, spelled

# Finance concepts listed under their own heading with no bullet behind them read as padding; shown in a bullet, they don't.
deal_skills = lambda resume: resume["sections"].append(skills_section("Deal Skills", "DCF, LBO, M&A"))
assert "LBO" in finding(edited(deal_skills, DEMOS["demo-03-brandon-mills"]), "unbacked-skills")["problem"]
backed_skills = lambda resume: resume["sections"].append(skills_section("Deal Skills", "DCF, LBO"))
assert "unbacked-skills" not in {f["rule"] for f in edited(backed_skills)["findings"]}  # Avery's bullets show her DCF and LBO
assert "M&A" in finding(edited(deal_skills), "unbacked-skills")["problem"]  # but no M&A work
# Each listed concept needs its own bullet: one "valuation" bullet doesn't back DCF and LBO.
first_bullet = lambda r: next(b for s in r["sections"] if s["type"] == "experience" for e in s["entries"] for b in e.get("bullets", []))
valued = lambda r: (r["sections"].append(skills_section("Deal Skills", "Valuation, DCF, LBO")),
                    first_bullet(r).update(text="Supported valuation work for two sell-side clients"))
hit = finding(edited(valued, DEMOS["demo-03-brandon-mills"]), "unbacked-skills")
assert "DCF" in hit["problem"] and "LBO" in hit["problem"] and "Valuation" not in hit["problem"], hit
# Plurals and deal bullets back a listed concept: "DCFs" in a bullet, or an LBO bullet under a deal, isn't padding.
deal = lambda text: {"id": "tx-deal", "type": "transaction", "title": "Sale of a regional distributor | $200 million", "hidden": False,
                     "bullets": [{"id": "tx-deal-b1", "type": "bullet", "text": text, "level": 0, "hidden": False}]}
work_section = lambda r: next(s for s in r["sections"] if s["type"] == "experience")
plural = lambda r: (r["sections"].append(skills_section("Deal Skills", "DCF")), first_bullet(r).update(text="Built DCFs for two sell-side clients"))
in_deal = lambda r: (r["sections"].append(skills_section("Deal Skills", "LBO")), work_section(r)["entries"].append(deal("Built the LBO model for the sponsor buyer")))
for change, name in ((plural, "DCF"), (in_deal, "LBO")):
    assert all(name not in f["problem"] for f in edited(change, DEMOS["demo-03-brandon-mills"])["findings"] if f["rule"] == "unbacked-skills"), name

# A heading in capitals beside headings that aren't costs its points; a capitalized deal-list label too. Two headings that
# don't match hold the score, and the ring, to 59 (below a critical problem's 79), with a note that says why.
capitals = set_field("sec-skills", "title", "SKILLS AND INTERESTS")
label = lambda r: node(r, "sec-professional")["entries"].append(dict(deal("x"), id="tx-label", title="SELECTED TRANSACTION EXPERIENCE", bullets=[]))
one, hit = flags(capitals, "heading-case", "structure", node_id="sec-skills")
assert "“Skills and Interests”" in hit["problem"] and hit["field"] == "title" and one["ceiling"] is None, (hit, one["ceiling"])
assert finding(edited(label), "heading-case")["nodeId"] == "tx-label"
assert "heading-case" not in {f["rule"] for f in edited(lambda r: [s.update(title=s["title"].upper()) for s in r["sections"]])["findings"]}  # all in capitals match
assert "heading-case" not in {f["rule"] for f in edited(lambda r: ([s.update(title=s["title"].upper()) for s in r["sections"]], label(r)))["findings"]}  # a capitalized label matches them too
assert "heading-case" not in {f["rule"] for f in edited(set_field("sec-skills", "title", "LBO / DCF / M&A"))["findings"]}  # all acronyms: nothing to rewrite
assert "“Selected SPAC and EBITDA Work”" in finding(edited(set_field("sec-skills", "title", "SELECTED SPAC AND EBITDA WORK")), "heading-case")["problem"]
two = edited(lambda r: (capitals(r), label(r)))
assert two["ceiling"] == ALMOST - 1 and two["score"] <= ALMOST - 1, two["score"]
assert ring_score(run.ats, two)["score"] == ALMOST - 1 and ring_score(run.ats, two)["note"] == "Held to 59: “SKILLS AND INTERESTS” and “SELECTED TRANSACTION EXPERIENCE” don't match the rest of the page. Fix them first."
both = edited(lambda r: (capitals(r), label(r), node(r, PERSONAL).update(email="")))
assert both["ceiling"] == ALMOST - 1 and "don't match the rest of the page" in ring_score(run.ats, both)["note"]
critical_only = edited(set_field(PERSONAL, "email", ""))
assert critical_only["ceiling"] == NAILED - 1 and "by a critical problem" in ring_score(run.ats, critical_only)["note"]
print("heading checks passed")
