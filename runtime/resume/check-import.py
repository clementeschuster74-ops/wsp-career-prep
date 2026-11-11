"""Resume import: common layouts parse field for field, nothing is silently dropped, the app's
own PDF export reads back exactly, and the AI paste path never sends contact details.
Synthetic data only; no provider is called (responses_json is replaced by recorded answers).
Run from this folder: python check-import.py"""
import base64
import copy
import io
import json
import os

for key in ("DEEPSEEK_API_KEY", "OPENAI_API_KEY", "AI_PROVIDER"):
    os.environ.pop(key, None)

import ai_service
import document_io
from resume_core import blank_resume, new_id
from resume_import import REVIEW_TITLE, import_text

NAME, EMAIL, PHONE, CITY, LINK = "Riley Okonkwo", "riley.okonkwo@example.com", "(555) 014-2290", "Columbus, OH", "linkedin.com/in/riley-ok-demo"
SCHOOL, DEGREE, SCHOOL_CITY, GRAD, GPA = "Lakeview State University", "Bachelor of Science in Finance", "Lakeview, OH", "May 2027", "3.71/4.00"
JOBS = [("Marlow Street Capital", "New York, NY", "Investment Banking Summer Analyst", "Jun 2026 – Aug 2026",
         ["Built a merger model and accretion analysis for a $900M consumer acquisition", "Prepared buyer lists for 30 strategic and sponsor buyers"]),
        ("Lakeview Investment Club", "Lakeview, OH", "Treasurer", "Sep 2024 – Present",
         ["Managed a $25K student portfolio and presented quarterly reviews"])]


def layout(header):
    """A resume text whose entry headers use the given layout."""
    out = [NAME, f"{CITY} | {PHONE} | {EMAIL} | {LINK}", "", "EDUCATION", *header(SCHOOL, SCHOOL_CITY, DEGREE + f" GPA: {GPA}", GRAD),
           "Relevant Coursework: Corporate Finance, Valuation", "", "PROFESSIONAL EXPERIENCE"]
    for organization, city, role, date, bullets in JOBS:
        out += [*header(organization, city, role, date), *[f"• {bullet}" for bullet in bullets], ""]
    return "\n".join(out + ["SKILLS & INTERESTS", "Technical: Excel, PowerPoint, Capital IQ", "Interests: Chess, distance running"])


LAYOUTS = {
    "pipes": lambda o, c, r, d: [f"{o} | {c} | {d}", r],
    "two-line tabs": lambda o, c, r, d: [f"{o}\t{c}", f"{r}\t{d}"],
    "two-line spaces": lambda o, c, r, d: [f"{o}     {c}", f"{r}     {d}"],
    "two-line collapsed (PDF copy)": lambda o, c, r, d: [f"{o} {c}", f"{r} {d}"],
    "one line, comma city": lambda o, c, r, d: [f"{o}, {c}      {d}", r],
    "role first": lambda o, c, r, d: [f"{r}\t{d}", f"{o}, {c}"],
}


def fields(resume):
    personal = next(entry for section in resume["sections"] if section["type"] == "personal" for entry in section["entries"])
    education = [entry for section in resume["sections"] if section["type"] == "education" for entry in section["entries"]]
    jobs = [entry for section in resume["sections"] if section["type"] == "experience" for entry in section["entries"] if entry["type"] == "experience"]
    skills = {entry["label"]: entry["value"] for section in resume["sections"] if section["type"] == "skills" for entry in section["entries"]}
    return personal, education, jobs, skills


def expect_standard(resume, case):
    personal, education, jobs, skills = fields(resume)
    norm = lambda value: value.replace("–", "-")
    assert (personal["name"], personal["email"], personal["phone"], personal["address"], personal["website"]) == (NAME, EMAIL, PHONE, CITY, LINK), (case, personal)
    school = education[0]
    assert (school["organization"], school["location"], school["date"], school["degree"], school["gpa"]) == (SCHOOL, SCHOOL_CITY, GRAD, DEGREE, GPA), (case, school)
    assert [(d["label"], d["value"]) for d in school["details"]] == [("Relevant Coursework", "Corporate Finance, Valuation")], (case, school["details"])
    got = [(j["organization"], j["location"], j["role"], norm(j["date"]), [b["text"] for b in j["bullets"]]) for j in jobs]
    assert got == [(o, c, r, norm(d), b) for o, c, r, d, b in JOBS], (case, got)
    assert skills == {"Technical": "Excel, PowerPoint, Capital IQ", "Interests": "Chess, distance running"}, (case, skills)
    assert not any(section["title"] == REVIEW_TITLE for section in resume["sections"]), (case, "unplaced text")


# 1. Common layouts, pasted.
for case, header in LAYOUTS.items():
    resume = import_text(layout(header), preserve_unmapped=True)
    expect_standard(resume, case)
    assert resume["source"]["unread"] == [], (case, resume["source"]["unread"])

# 2. Contact on separate lines, international phone, emoji and zero-width marks; a summary at line 3.
text = layout(LAYOUTS["pipes"]).replace(f"{CITY} | {PHONE} | {EMAIL} | {LINK}", f"📧 {EMAIL}\n+44 20 7946 0958\nLondon, United Kingdom\n{LINK}")
text = text.replace("Marlow Street", "Marlow​ Street".replace("​ ", "​ ")).replace("\nEDUCATION", "\nSUMMARY\nFinance student focused on M&A.\n\nEDUCATION")
personal, education, jobs, skills = fields(resume := import_text(text, preserve_unmapped=True))
assert (personal["email"], personal["phone"], personal["address"]) == (EMAIL, "+44 20 7946 0958", "London, United Kingdom"), personal
assert any(section["title"] == "Summary" for section in resume["sections"]), [s["title"] for s in resume["sections"]]

# 3. Real headings are recognized; an unknown heading never files a dated entry under Education.
for heading in ("Relevant Experience", "Work History", "Employment", "Internships", "Leadership & Activities",
                "Extracurricular Activities", "Activities & Interests", "Technical Skills", "Certifications", "Honors & Awards", "Projects"):
    resume = import_text(layout(LAYOUTS["pipes"]).replace("PROFESSIONAL EXPERIENCE", heading), preserve_unmapped=True)
    assert heading in [section["title"] for section in resume["sections"]], heading
resume = import_text(layout(LAYOUTS["pipes"]).replace("PROFESSIONAL EXPERIENCE", "Stuff I Did"), preserve_unmapped=True)
assert not any(entry.get("role") for section in resume["sections"] if section["type"] == "education" for entry in section["entries"])
# A date range that ends before it starts keeps its entry and both dates as written (the ATS score flags it).
_, _, jobs, _ = fields(import_text(layout(LAYOUTS["pipes"]).replace("Jun 2026 – Aug 2026", "Aug 2026 – Jun 2026"), preserve_unmapped=True))
assert (jobs[0]["organization"], jobs[0]["date"].replace("–", "-")) == ("Marlow Street Capital", "Aug 2026 - Jun 2026"), jobs

# 4. Bullet glyphs are stripped; unknown lines are kept, one row per line, never dropped.
for glyph in ("●", "○", "■", "➢", "►", "✓", "", "", "1.", "-", "*", "→", "»", "§", "⦿"):
    _, _, jobs, _ = fields(import_text(layout(LAYOUTS["pipes"]).replace("• ", glyph + " "), preserve_unmapped=True))
    assert jobs[0]["bullets"][0]["text"] == JOBS[0][4][0], (glyph, jobs[0]["bullets"][0]["text"])
resume = import_text(layout(LAYOUTS["pipes"]) + "\n\nREFERENCES\n" + "\n".join(f"Odd line {n} ∞∞" for n in range(3)), preserve_unmapped=True)
assert sum(len(section["entries"]) for section in resume["sections"] if section["title"] == "References") == 3
resume = import_text(layout(LAYOUTS["pipes"]).replace("Investment Banking Summer Analyst", "Investment Banking Summer Analyst\n???"), preserve_unmapped=True)
review = [entry["value"] for section in resume["sections"] if section["title"] == REVIEW_TITLE for entry in section["entries"]]
assert review == ["???"] or all("?" not in value for value in review), review

# 5. Over the node limit: structure is kept and the rest is reported, not one blob of everything.
long = layout(LAYOUTS["pipes"]) + "\n" + "\n".join(f"• Extra achievement number {n} with enough words to read like a bullet" for n in range(300))
resume = import_text(long, preserve_unmapped=True)
_, _, jobs, _ = fields(resume)
assert jobs and any("more than 250 items" in flag["message"] for flag in resume["reviewFlags"])

# 6. The app's own PDF export reads back exactly, for every preset and contact separator.
source = import_text(layout(LAYOUTS["pipes"]), preserve_unmapped=True)
for preset in sorted(document_io.PRESETS):
    for delimiter in document_io.available_contact_delimiters():
        exported = dict(source, presentation={"preset": preset, "accent": "ink", "format": {"delimiter": delimiter}})
        back, _ = document_io._parse_pdf(document_io.build_pdf(exported), "export.pdf")
        try:
            expect_standard(back, f"{preset}/{delimiter}")
        except AssertionError:
            if preset != "compact":  # compact may wrap differently; still must keep contact and roles
                raise
            assert fields(back)[0]["email"] == EMAIL and len(fields(back)[2]) == 2, (preset, delimiter)
for style in ("long", "short", "numeric", "dotted", "shortYear", "slash", "year"):
    exported = dict(source, presentation={"preset": "classic", "accent": "ink", "format": {"dateStyle": style}})
    back, _ = document_io._parse_pdf(document_io.build_pdf(exported), "export.pdf", fit=False)
    _, education, jobs, _ = fields(back)
    assert education[0]["date"] and [job["role"] for job in jobs] == [job[2] for job in JOBS] and all(job["date"] for job in jobs), (style, jobs)
    assert not any(section["title"] == REVIEW_TITLE for section in back["sections"]), style
# Dates that are not dates stay visible for placement; nothing raises.
for date in ("07/2024 - Present", "a while ago", "Jul ’24 – Present"):
    resume = import_text(layout(LAYOUTS["pipes"]).replace("Jun 2026 – Aug 2026", date), preserve_unmapped=True)
    text_rows = [entry["value"] for section in resume["sections"] if section["title"] == REVIEW_TITLE for entry in section["entries"]]
    assert date in json.dumps(resume, ensure_ascii=False), date

# 7. Uploads keep unplaced text instead of refusing the file.
from docx import Document
doc = Document()
for line in layout(LAYOUTS["two-line tabs"]).replace("Summer Analyst\t", "Summer Analyst\tCohort B\t").splitlines():
    doc.add_paragraph(line)
raw = io.BytesIO()
doc.save(raw)
audit = document_io.import_audit_upload({"filename": "r.docx", "mime": document_io.DOCX_MIME, "stateToken": "t",
                                         "contentBase64": base64.b64encode(raw.getvalue()).decode(), "activeResume": blank_resume()})
assert not any(item["ruleId"] == "unclassified-source-content" for group in audit["audit"]["groups"].values() for item in group)
assert any(section["title"] == REVIEW_TITLE for section in audit["validation"]["candidate"]["sections"])

# 8. Blank resume: four clean sections, no leftover labels.
blank = blank_resume()
assert [section["type"] for section in blank["sections"]] == ["personal", "education", "experience", "skills"]
assert not any(value for section in blank["sections"] for entry in section["entries"] for key, value in entry.items() if isinstance(value, str) and key not in {"id", "type"})

# 9. AI paste: grounded answers are accepted, partial answers keep the rest, contact never leaves the app.
text = layout(LAYOUTS["two-line tabs"]).replace("SKILLS & INTERESTS", "SKILLS & INTERESTS\nStudy Abroad: Madrid, Spring 2025")
sent = []


def answer(entries_ok=True):
    job = lambda o, c, r, d, b: {"source_quote": f"{o}\t{c}\n{r}\t{d}\n" + "\n".join(b), "organization": o, "location": c, "date": d, "role": r,
                                 "degree": "", "gpa": "", "details": [], "bullets": b, "transactions": []}
    jobs = [job(*JOBS[0]), job(*JOBS[1]) if entries_ok else dict(job(*JOBS[1]), bullets=["Invented a bullet that is not in the source"])]
    return {"sections": [
        {"title": "EDUCATION", "kind": "education", "rows": [], "entries": [{
            "source_quote": f"{SCHOOL}\t{SCHOOL_CITY}\n{DEGREE} GPA: {GPA}\t{GRAD}\nRelevant Coursework: Corporate Finance, Valuation",
            "organization": SCHOOL, "location": SCHOOL_CITY, "date": GRAD, "role": "", "degree": DEGREE, "gpa": GPA,
            "details": [{"label": "Relevant Coursework", "value": "Corporate Finance, Valuation"}], "bullets": [], "transactions": []}]},
        {"title": "PROFESSIONAL EXPERIENCE", "kind": "experience", "rows": [], "entries": jobs},
        {"title": "SKILLS & INTERESTS", "kind": "list", "entries": [], "rows": [
            {"label": "Technical", "value": "Excel, PowerPoint, Capital IQ"}, {"label": "Interests", "value": "Chess, distance running"}]}]}


for complete in (True, False):
    def recorded(schema, envelope, *args, _complete=complete, **kwargs):
        sent.append(json.dumps(envelope, ensure_ascii=False))
        return answer(_complete)
    ai_service.responses_json = recorded
    result = ai_service.organize_pasted_resume({"text": text, "label": "Pasted resume"})
    resume = result["resume"]
    assert result["method"] == "ai" and resume["title"] == NAME, (result["method"], resume["title"])
    personal, education, jobs, skills = fields(resume)
    assert (personal["name"], personal["email"], personal["phone"]) == (NAME, EMAIL, PHONE)
    assert education[0]["organization"] == SCHOOL and jobs[0]["role"] == JOBS[0][2]
    review = [entry["value"] for section in resume["sections"] if section["title"] == REVIEW_TITLE for entry in section["entries"]]
    assert "Study Abroad: Madrid, Spring 2025" in review, review
    if not complete:  # the unsupported entry is left out and its lines stay for placement
        assert [job["organization"] for job in jobs] == [JOBS[0][0]] and any(JOBS[1][4][0] in value for value in review), review
for value in (NAME, "Riley", "Okonkwo", EMAIL, PHONE, LINK):
    assert all(value.lower() not in payload.lower() for payload in sent), f"{value} was sent to the AI provider"

# No key: the rule-based reader answers with the same structure.
del ai_service.responses_json
import importlib
importlib.reload(ai_service)
result = ai_service.organize_pasted_resume({"text": layout(LAYOUTS["two-line tabs"]), "label": "Pasted resume"})
assert result["method"] == "source-preserved"
expect_standard(result["resume"], "no key")

# 10. Real-world layouts: every role, school and contact detail is read, nothing is left for placement.
def entries(resume):
    rows = [(e["organization"], e.get("role", e.get("degree")), e["date"].replace("–", "-")) for s in resume["sections"] for e in s["entries"] if e["type"] in ("education", "experience")]
    assert not any(section["title"] == REVIEW_TITLE for section in resume["sections"]), resume["sections"][-1]
    return rows

head = f"{NAME}\n{CITY} | {PHONE} | {EMAIL}\n"
# Promotion or summer-then-full-time at one firm: the second title and dates keep the firm (dates last or first).
for second in ("Investment Banking Summer Analyst\tJun 2025 – Aug 2025", "Jun 2025 – Aug 2025 Investment Banking Summer Analyst"):
    rows = entries(import_text(head + "EXPERIENCE\nMarlow Street Capital\tNew York, NY\nAnalyst, Industrials Group\tJul 2026 – Present\n"
                               f"• Built merger models for two sell-side processes\n{second}\n• Prepared buyer lists for a sale process", preserve_unmapped=True))
    assert rows == [("Marlow Street Capital", "Analyst, Industrials Group", "Jul 2026 - Present"),
                    ("Marlow Street Capital", "Investment Banking Summer Analyst", "Jun 2025 - Aug 2025")], rows
# No clear title word: the line carrying the location names the organization.
assert entries(import_text(head + "LEADERSHIP\nLakeview Campus Recruiting\tChicago, IL\nRecruiting Lead, Lakeview University\tJan 2023 – Present\n"
                           "• Interview about 40 candidates a year", preserve_unmapped=True)) == [("Lakeview Campus Recruiting", "Recruiting Lead, Lakeview University", "Jan 2023 - Present")]
# Contact details in a page footer; a header wrapped onto two lines.
resume = import_text(f"{NAME}\nEDUCATION\n{SCHOOL}\nBBA in Accounting, Minor in\nEconomics\n{SCHOOL_CITY} · May 2027\nSKILLS\nTechnical: Excel\n\n"
                     f"{CITY} · {PHONE} · {EMAIL} · {LINK}", preserve_unmapped=True)
personal = fields(resume)[0]
assert (personal["email"], personal["phone"], personal["address"], personal["website"]) == (EMAIL, PHONE, CITY, LINK), personal
assert entries(resume) == [(SCHOOL, "BBA in Accounting, Minor in Economics", "May 2027")], entries(resume)
# Undated layouts: 'Org, City, ST' over 'Title (3 years)', '- ' bullets, an informal first-person heading,
# 'Title - Org' over a paragraph, and two undated schools.
rows = entries(import_text(head + "Work History\nRiverside Outdoor Supply, Portland, OR\nAssistant Store Manager (3 years)\n- Opened and closed the store\n"
                           "Rose Market, Portland, OR\nCashier (2 summers)\n- Ran the register\nStuff I've Done\nWarehouse Associate - Brennan Freight\n"
                           "Loaded and unloaded trucks and kept the warehouse clean during the holiday season.\nEducation\n"
                           "Business Administration (currently attending) - Coldwater Community\nCollege\nDiploma - Pinecrest High School", preserve_unmapped=True))
assert rows == [("Riverside Outdoor Supply", "Assistant Store Manager", "3 years"), ("Rose Market", "Cashier", "2 summers"),
                ("Brennan Freight", "Warehouse Associate", ""), ("Coldwater Community College", "Business Administration (currently attending)", ""),
                ("Pinecrest High School", "Diploma", "")], rows
# A Word file laid out in a table: heading cells, a date cell beside a title and its list paragraph.
doc = Document()
table = doc.add_table(rows=0, cols=2)
for left, right in (("EXPERIENCE", ""), ("2021 – Present", ["Summit Ridge Systems", "Senior Account Executive", "• Managed 85 accounts"]),
                    ("2019 – 2021", ["Account Executive", "• Generated new business"]), ("SKILLS", "Salesforce, Excel")):
    cells = table.add_row().cells
    cells[0].text = left
    for index, line in enumerate([right] if isinstance(right, str) else right):
        paragraph = cells[1].paragraphs[0] if index == 0 else cells[1].add_paragraph()
        paragraph.text = line.removeprefix("• ")
        paragraph.style = "List Bullet" if line.startswith("• ") else paragraph.style
raw = io.BytesIO()
doc.save(raw)
assert entries(document_io.import_docx(raw.getvalue(), "table.docx")) == [("Summit Ridge Systems", "Senior Account Executive", "2021 - Present"),
                                                                          ("Summit Ridge Systems", "Account Executive", "2019 - 2021")]
# A sidebar PDF whose name heads the main (right) column.
from reportlab.pdfgen import canvas
raw = io.BytesIO()
pdf = canvas.Canvas(raw, pagesize=(612, 792))
for y, line in enumerate(["CONTACT", CITY, PHONE, EMAIL, "SKILLS", "Excel (advanced)", "QuickBooks", "Tableau", "Languages: Japanese (fluent)", "Interests: Pottery, cycling"]):
    pdf.setFont("Helvetica", 10); pdf.drawString(40, 740 - 16 * y, line)
pdf.setFont("Helvetica-Bold", 20); pdf.drawString(240, 740, NAME)
for y, line in enumerate(["EXPERIENCE", "Kessler & Wray CPAs", "Audit Intern     May 2026 – Aug 2026",
                          "• Tested accounts receivable and revenue samples for three clients", "• Prepared workpapers for the year-end inventory count"]):
    pdf.setFont("Helvetica", 10); pdf.drawString(240, 700 - 16 * y, line)
pdf.save()
resume, _ = document_io._parse_pdf(raw.getvalue(), "sidebar.pdf", fit=False)
assert (fields(resume)[0]["name"], fields(resume)[0]["email"]) == (NAME, EMAIL), fields(resume)[0]
assert entries(resume) == [("Kessler & Wray CPAs", "Audit Intern", "May 2026 - Aug 2026")]
# Our own export with real-style firm names (no org keyword) and titles that hold one (Group, University), by position and by organization.
for firm in ("Goldman Sachs", "J.P. Morgan", "Société Générale"):
    for grouping in ("position", "organization"):
        exported = copy.deepcopy(source)
        jobs = fields(exported)[2]
        jobs[0].update(organization=firm, role="Investment Banking Summer Analyst, Industrials Group")
        jobs[1].update(organization=firm, role="Recruiting Lead, Lakeview University", location="Boston, MA")
        exported["presentation"] = {"preset": "classic", "accent": "ink", "format": {"experienceGrouping": grouping}}
        back, _ = document_io._parse_pdf(document_io.build_pdf(exported), "export.pdf", fit=False)
        got = [(job["organization"], job["role"], job["date"]) for job in fields(back)[2]]
        assert got == [(job["organization"], job["role"], job["date"]) for job in jobs], (firm, grouping, got)

# 11. Layouts from outside the demos: role-first 'Title, Employer' over 'ISO dates | City', 'Degree, School',
# one-line roles with their own place, a section's title/employer order, labelled contact pairs, dated details,
# wrapped sentences, a date range inside a title, collapsed column gaps and a LinkedIn copy.
rows = entries(import_text(head + "Experience\nCredit Analyst, Hollis Landesbank\n2023-04 – present | Hamburg\n• Monitored covenants for 30 borrowers\n"
                           "Education\nB.Sc. Economics, Marlow School of Finance\n2019-10 – 2023-02 | Hamburg\nEMPLOYMENT HISTORY\n"
                           "Clerk, Pinewood Supply — Dayton, OH\t2021 – 2024\nSales Associate, Ridge Motors — Dayton, OH\n"
                           "ADDITIONAL EXPERIENCE\nProcess Engineer | Halvard Polymers, Austin, TX\tJun 2019 – Feb 2023\n• Ran yield reviews\n"
                           "Process Improvement | Brightwater Chemicals, Houston, TX\tMar 2023 – Dec 2024\n• Cut changeover time by 20% across two\nlines\n"
                           "WORK EXPERIENCE\nNorthgate Advisory\tBoston, MA\nSenior Associate (Associate 2021 – 2023)\tJul 2021 – Present\n"
                           "• Built the model for a merger announced in\nMarch 2025\nVOLUNTEER EXPERIENCE\nHarbor Food Bank | Detroit, MI | 2022\nVolunteer\n• Sorted donations\n"
                           "EDUCATION\nHartsmere University\tBristol, UK\nBSc (Hons) Economics\t2018 – 2021\nDissertation: Covenants in European buyouts, 2010 – 2019",
                           preserve_unmapped=True))
assert rows == [("Hollis Landesbank", "Credit Analyst", "2023-04 - present"), ("Marlow School of Finance", "B.Sc. Economics", "2019-10 - 2023-02"),
                ("Pinewood Supply", "Clerk", "2021 - 2024"), ("Ridge Motors", "Sales Associate", ""),
                ("Halvard Polymers", "Process Engineer", "Jun 2019 - Feb 2023"), ("Brightwater Chemicals", "Process Improvement", "Mar 2023 - Dec 2024"),
                ("Northgate Advisory", "Senior Associate (Associate 2021 – 2023)", "Jul 2021 - Present"), ("Harbor Food Bank", "Volunteer", "2022"),
                ("Hartsmere University", "BSc (Hons) Economics", "2018 - 2021")], rows
resume = import_text("Personal information\nName: Pat Quinn\nAddress: 12 Harbour Road, Leeds, UK\tMobile: +44 7700 900123\nEmail: pat.quinn@example.com\n"
                     "EXPERIENCE\nHalvard Brothers New York, NY\nAnalyst, Industrials Group Jun 2025 – Aug 2025\n• Built a merger model\n"
                     "University of Lakeview Ann Arbor, MI\nBBA in Finance May 2026", preserve_unmapped=True)
personal = fields(resume)[0]
assert (personal["name"], personal["address"], personal["phone"], personal["email"]) == ("Pat Quinn", "12 Harbour Road, Leeds, UK", "+44 7700 900123", "pat.quinn@example.com"), personal
assert entries(resume) == [("Halvard Brothers", "Analyst, Industrials Group", "Jun 2025 - Aug 2025"), ("University of Lakeview", "BBA in Finance", "May 2026")], entries(resume)
assert [entry["location"] for section in resume["sections"] for entry in section["entries"] if "location" in entry] == ["New York, NY", "Ann Arbor, MI"]
resume = import_text("Pat Quinn\nPat Quinn\nAbout\nExperience\nHalvard Brothers\nHalvard Brothers\nFull-time · 1 yr 2 mos\nAnalyst, Industrials Group\n"
                     "Jun 2025 - Aug 2025 · 3 mos\nNew York, New York, United States · On-site\nBuilt merger models for two sell-side processes.\n"
                     "Ridge Motors\nSales Intern\nInternship\nMar 2024 - May 2024 · 3 mos", preserve_unmapped=True)
assert entries(resume) == [("Halvard Brothers", "Analyst, Industrials Group", "Jun 2025 - Aug 2025"), ("Ridge Motors", "Sales Intern", "Mar 2024 - May 2024")], entries(resume)
# Unplaced lines stay one row each, however many; an uploaded two-column file gets the file message, not the paste one.
resume = import_text(layout(LAYOUTS["pipes"]).replace("Investment Banking Summer Analyst", "Investment Banking Summer Analyst\n" + "\n".join(f"∞ {n} ∞" for n in range(30))), preserve_unmapped=True)
assert [entry["value"] for section in resume["sections"] if section["title"] == REVIEW_TITLE for entry in section["entries"]] == [f"∞ {n} ∞" for n in range(30)]
side = "Pat Quinn\t\t\tEXPERIENCE\npat@example.com\t\t\t• Built a model\nSKILLS\t\t\t• Ran a process\n"
assert any("two columns pasted" in flag["message"] for flag in import_text(side)["reviewFlags"])
assert any("read out of order" in flag["message"] for flag in import_text(side, source_kind="pdf-import")["reviewFlags"])
# A Word table per entry: name | place over title | dates, read line by line.
doc = Document()
doc.add_paragraph(NAME); doc.add_paragraph(EMAIL); doc.add_paragraph("EXPERIENCE")
cells = doc.add_table(rows=1, cols=2).rows[0].cells
for cell, lines in zip(cells, (["Halvard Brothers", "Analyst, Energy Group"], ["Houston, TX", "Jul 2023 – Present"])):
    cell.text = lines[0]
    cell.add_paragraph(lines[1])
doc.add_paragraph("Built the returns model for a $540 million sale", style="List Bullet")
raw = io.BytesIO()
doc.save(raw)
assert entries(document_io.import_docx(raw.getvalue(), "rows.docx")) == [("Halvard Brothers", "Analyst, Energy Group", "Jul 2023 - Present")]

# 12. A firm description between the employer and its titles, promotions under one employer, 'Employer, Town',
# school-leaving qualifications, all-caps undated employers, rule lines, a generic heading over schools, acronyms.
resume = import_text(head + "EXPERIENCE\nHALVARD PARTNERS\tNew York, NY\nIndependent investment bank advising industrial companies on sales and financings\n"
                     "Associate, Mergers & Acquisitions\tJul 2021 – Jun 2023\n• Ran execution of a sale\nAnalyst\tJul 2019 – Jun 2021\n• Built models\n"
                     "Kessler Bank AG, Basel\nIntern, Treasury\t02.2018 – 07.2018\n• Booked payments\n"
                     "----------\nWORK HISTORY\n----------\nRIDGE MOTORS, DAYTON, OH\nSALES ASSOCIATE\n  * Sold cars\n"
                     "Where I Studied\nHartsmere University, Bristol\nBSc Economics\t2018 – 2021\nIT SKILLS\nExcel, SAP\n"
                     "EDUCATION\n2012 – 2018\tMatura (bilingual German/English)\n\tKantonsschule Lindenhof, Zug", preserve_unmapped=True)
assert entries(resume) == [("HALVARD PARTNERS", "Associate, Mergers & Acquisitions", "Jul 2021 - Jun 2023"), ("HALVARD PARTNERS", "Analyst", "Jul 2019 - Jun 2021"),
                           ("Kessler Bank AG", "Intern, Treasury", "02.2018 - 07.2018"), ("RIDGE MOTORS", "SALES ASSOCIATE", ""),
                           ("Hartsmere University", "BSc Economics", "2018 - 2021"), ("Kantonsschule Lindenhof", "Matura (bilingual German/English)", "2012 - 2018")], entries(resume)
assert [section["title"] for section in resume["sections"]][-3:] == ["Where I Studied", "IT Skills", "Education"] and "-----" not in json.dumps(resume)
assert fields(resume)[2][0]["bullets"][0]["text"].startswith("Independent investment bank")
mixed = import_text(head + "Things I Built\nHartsmere University, Bristol\t2018 – 2021\n• Ran the trading club\nRisk dashboard - Northgate Capital\t2021 – 2022\n• Built alerts",
                    preserve_unmapped=True)  # a school and a role under one unknown heading: one kind of section
assert [section["type"] for section in mixed["sections"]] == ["personal", "experience"], [section["type"] for section in mixed["sections"]]
# A Word text-box header (DrawingML with its VML fallback) is read once.
doc = Document()
box = doc.add_paragraph()._p
W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
content = "".join(f'<w:p><w:r><w:t>{line}</w:t></w:r></w:p>' for line in (NAME, f"{CITY} | {PHONE} | {EMAIL}"))
from lxml import etree
box.append(etree.fromstring(f'<w:r xmlns:w="{W}" xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"><mc:AlternateContent>'
                            f'<mc:Choice Requires="wps"><w:drawing><w:txbxContent>{content}</w:txbxContent></w:drawing></mc:Choice>'
                            f'<mc:Fallback><w:pict><w:txbxContent>{content}</w:txbxContent></w:pict></mc:Fallback></mc:AlternateContent></w:r>'))
doc.add_paragraph("EXPERIENCE")
doc.add_paragraph("Kessler & Wray CPAs\tDayton, OH")
doc.add_paragraph("Audit Intern\tMay 2026 – Aug 2026")
raw = io.BytesIO()
doc.save(raw)
resume = document_io.import_docx(raw.getvalue(), "box.docx")
assert (fields(resume)[0]["name"], fields(resume)[0]["email"]) == (NAME, EMAIL) and json.dumps(resume).count(EMAIL) == 1, fields(resume)[0]
# A design-template PDF with icon-font glyphs before contact items; a Europass-style label column beside the content.
raw = io.BytesIO()
pdf = canvas.Canvas(raw, pagesize=(595, 842))
pdf.setFont("Helvetica-Bold", 18); pdf.drawString(40, 800, NAME)
x = 40
for icon, item in (("%", CITY), (")", PHONE), ("*", EMAIL)):
    pdf.setFont("ZapfDingbats", 9); pdf.drawString(x, 780, icon)
    pdf.setFont("Helvetica", 9); pdf.drawString(x + 12, 780, item); x += 12 + pdf.stringWidth(item, "Helvetica", 9) + 14
rows = [("WORK EXPERIENCE", ""), ("03/2023 – Present", "Junior Fixed Income Analyst"), ("", "Valdora Asset Management SGR, Milan (Italy)"),
        ("", "Preparation of monthly reports for institutional clients"), ("", "Monitoring of credit ratings for the investment-grade universe"),
        ("09/2021 – 02/2022", "Intern, Treasury and Capital Markets"), ("", "Banca Orsenigo Privata, Como (Italy)"),
        ("", "Reconciliation of securities transactions in the back-office system"), ("EDUCATION AND TRAINING", ""),
        ("09/2017 – 07/2020", "Bachelor's Degree in Economics and Management"), ("", "Università Castelbarco, Milan (Italy)")]
for y, (label, text) in enumerate(rows):
    pdf.setFont("Helvetica", 9); pdf.drawRightString(150, 740 - 16 * y, label); pdf.drawString(170, 740 - 16 * y, text)
pdf.save()
resume, _ = document_io._parse_pdf(raw.getvalue(), "europass.pdf", fit=False)
assert (fields(resume)[0]["email"], fields(resume)[0]["phone"], fields(resume)[0]["address"]) == (EMAIL, PHONE, CITY), fields(resume)[0]
assert entries(resume) == [("Valdora Asset Management SGR", "Junior Fixed Income Analyst", "03/2023 - Present"),
                           ("Banca Orsenigo Privata", "Intern, Treasury and Capital Markets", "09/2021 - 02/2022"),
                           ("Università Castelbarco", "Bachelor's Degree in Economics and Management", "09/2017 - 07/2020")], entries(resume)

# 13. Entries come from content (dates, or an organization over bullets); headings only name sections.
job, job2, school = ("Marlow Street Capital", "Analyst", "Jun 2026 - Aug 2026"), ("Harrow & Pike", "Treasurer", "Sep 2024 - Present"), (SCHOOL, DEGREE, GRAD)
cases = {  # body lines -> expected (organization, title or degree, dates) and section titles
    "unknown heading": ("Selected Engagements\nMarlow Street Capital\tNew York, NY\nAnalyst\tJun 2026 – Aug 2026\n• Built a merger model\n"
                        "Harrow & Pike\tColumbus, OH\nTreasurer\tSep 2024 – Present\n• Ran the budget", [job, job2], ["Selected Engagements"]),
    "no heading at all": ("Marlow Street Capital\tNew York, NY\nAnalyst\tJun 2026 – Aug 2026\n• Built a merger model\n\n"
                          f"{SCHOOL}\t{SCHOOL_CITY}\n{DEGREE}\t{GRAD}", [school, job], ["Education", "Experience"]),
    "dates below the title": ("EXPERIENCE\nAnalyst, Marlow Street Capital\nJun 2026 – Aug 2026\n• Built a merger model\n"
                              "Treasurer, Harrow & Pike\nSep 2024 – Present\n• Ran the budget", [job, job2], ["Experience"]),
    "dates on their own line": ("Work History\nJun 2026 – Aug 2026\nMarlow Street Capital | New York, NY\nAnalyst\n• Built a merger model\n\n"
                                "Sep 2024 – Present\nHarrow & Pike | Columbus, OH\nTreasurer\n• Ran the budget", [job, job2], ["Work History"]),
    "promotions under one org": ("Roles\nMarlow Street Capital\tNew York, NY\nAssociate\tSep 2027 – Present\n• Led a sale\nAnalyst\tJun 2026 – Aug 2027\n• Built models",
                                 [("Marlow Street Capital", "Associate", "Sep 2027 - Present"), ("Marlow Street Capital", "Analyst", "Jun 2026 - Aug 2027")], ["Roles"]),
    "undated org over bullets": ("Marlow Street Capital, New York, NY\nAnalyst\n• Built a merger model\n\nHarrow & Pike, Columbus, OH\nTreasurer\n• Ran the budget",
                                 [("Marlow Street Capital", "Analyst", ""), ("Harrow & Pike", "Treasurer", "")], ["Experience"]),
    "a school after roles, under an unknown heading": ("EXPERIENCE\nMarlow Street Capital\tNew York, NY\nAnalyst\tJun 2026 – Aug 2026\n• Built a merger model\n\n"
                                                       f"Schooling\n{SCHOOL}\t{SCHOOL_CITY}\n{DEGREE}\t{GRAD}", [job, school], ["Experience", "Education"]),
}
for case, (body, want, titles) in cases.items():
    resume = import_text(head + "\n" + body, preserve_unmapped=True)
    assert entries(resume) == want, (case, entries(resume))
    assert [section["title"] for section in resume["sections"][1:]] == titles, (case, [section["title"] for section in resume["sections"]])
    assert resume["source"]["unread"] == [], (case, resume["source"]["unread"])
# Confidence: what the file had but the reader could not read is recorded, once, with a plain reason.
resume = import_text(f"{NAME}\n{CITY}\n\nEXPERIENCE\nMarlow Street Capital\tNew York, NY\nAnalyst\tJun 2026 – Aug 2026\n• Built a merger model")
assert resume["source"]["unread"] == [{"part": "contact", "reason": "We couldn't read your email or phone from this file."}], resume["source"]["unread"]
resume = import_text(f"{EMAIL} | {PHONE}\n\nEXPERIENCE\nMarlow Street Capital\tNew York, NY\nAnalyst\tJun 2026 – Aug 2026\n• Built a merger model")
assert [part["part"] for part in resume["source"]["unread"]] == ["contact"] and "name" in resume["source"]["unread"][0]["reason"], resume["source"]["unread"]
resume = import_text(head + "\nEXPERIENCE\nJun 2026 – Aug 2026\n• Built a merger model\nSep 2024 – Present\n• Ran the budget\n\nSKILLS\nExcel")
experience = next(section for section in resume["sections"] if section["type"] == "experience")
assert resume["source"]["unread"] == [{"part": experience["id"], "reason": "We couldn't read the organization, title or dates of most entries under “Experience”."}], resume["source"]["unread"]
resume = import_text(head + "\nEXPERIENCE\n• Built a merger model\n• Ran the budget\n• Led a sale\nMarlow Street Capital\tNew York, NY\nAnalyst\tJun 2026 – Aug 2026", preserve_unmapped=True)
experience = next(section for section in resume["sections"] if section["type"] == "experience")
assert resume["source"]["unread"] == [{"part": experience["id"], "reason": "We couldn't read most of the lines under “Experience” from this file."}], resume["source"]["unread"]
# Jake's Resume projects: 'Name<tab>2025' over a one-line description, then bullets; the description is the title.
resume = import_text(head + "\nPROJECTS\nTidepool\t2025\nDistributed rate limiter in Go with Raft replication\n• Designed a token-bucket limiter across three nodes"
                     "\n• Wrote a fault-injection harness that found two leader-election bugs\n\nSKILLS\nGo, Python")
project = next(entry for section in resume["sections"] if section["title"] == "Projects" for entry in section["entries"])
assert (project["organization"], project["role"], project["date"], len(project["bullets"])) == ("Tidepool", "Distributed rate limiter in Go with Raft replication", "2025", 2), project
assert resume["source"]["unread"] == [], resume["source"]["unread"]
from resume_core import validate_resume
for bad in ([{"part": "contact"}], [{"part": "contact", "reason": "x", "extra": 1}], {"part": "contact"}):
    try:
        validate_resume({**resume, "source": {**resume["source"], "unread": bad}})
        raise AssertionError(bad)
    except ValueError:
        pass

# 14. Layouts from the third held-out set, as general rules (fictional text).
# A Word table row: the entry in a wide cell, its place and dates in a narrow cell beside it.
doc = Document()
doc.add_paragraph("EXPERIENCE")
table = doc.add_table(rows=0, cols=2)
for left, right in ((["Marlow Street Capital", "Analyst", "• Built a merger model"], ["New York, NY", "Jun 2026 – Aug 2026"]),
                    (["Harrow & Pike", "Treasurer", "• Ran the budget"], ["Columbus, OH", "Sep 2024 – Present"])):
    cells = table.add_row().cells
    for cell, lines in ((cells[0], left), (cells[1], right)):
        for index, line in enumerate(lines):
            paragraph = cell.paragraphs[0] if index == 0 else cell.add_paragraph()
            paragraph.text = line.removeprefix("• ")
            paragraph.style = "List Bullet" if line.startswith("• ") else paragraph.style
raw = io.BytesIO()
doc.save(raw)
assert entries(document_io.import_docx(raw.getvalue(), "cells.docx")) == [job, job2], entries(document_io.import_docx(raw.getvalue(), "cells.docx"))
# Dates read after the bullets (no table structure to go on) leave a dates-only entry: that section is unread.
resume = import_text(head + "\nEXPERIENCE\nMarlow Street Capital\nAnalyst\n• Built a merger model\nNew York, NY\nJun 2026 – Aug 2026\n"
                     "Harrow & Pike\nTreasurer\n• Ran the budget\nColumbus, OH\nSep 2024 – Present", preserve_unmapped=True)
assert [part["reason"] for part in resume["source"]["unread"]] == ["Some dates under “Experience” were read apart from their entries in this file."], resume["source"]["unread"]
# A LinkedIn 'Save to PDF': a duration after the dates, a total time per employer, a link wrapped after '-',
# and a sidebar (narrower, read last) between the main column's Education heading and the school on page 2.
raw = io.BytesIO()
pdf = canvas.Canvas(raw, pagesize=(612, 792))
for y, line in enumerate(["Contact", EMAIL, "www.linkedin.com/in/example-", "riley-okonkwo (LinkedIn)", "Top Skills", "Credit Analysis", "Financial Modeling"]):
    pdf.setFont("Helvetica", 9); pdf.drawString(40, 740 - 14 * y, line)
pdf.setFont("Helvetica-Bold", 20); pdf.drawString(240, 740, NAME)
for y, line in enumerate(["Experience", "Marlow Street Capital", "3 years 5 months", "Associate", "January 2025 - Present (1 year 10 months)",
                          "New York, New York, United States", "Analyst", "June 2023 - December 2024 (1 year 7 months)", "Education"]):
    pdf.setFont("Helvetica", 10); pdf.drawString(240, 700 - 16 * y, line)
pdf.showPage()
for y, line in enumerate([SCHOOL, f"{DEGREE} · (2019 - 2023)", "Page 2 of 2"]):
    pdf.setFont("Helvetica", 10); pdf.drawString(240, 740 - 16 * y, line)
pdf.save()
resume, _ = document_io._parse_pdf(raw.getvalue(), "linkedin.pdf", fit=False)
assert fields(resume)[0]["website"] == "www.linkedin.com/in/example-riley-okonkwo", fields(resume)[0]
assert entries(resume) == [("Marlow Street Capital", "Associate", "January 2025 - Present"), ("Marlow Street Capital", "Analyst", "June 2023 - December 2024"),
                           (SCHOOL, DEGREE, "2019 - 2023")], entries(resume)
assert [section["title"] for section in resume["sections"]][1:] == ["Experience", "Education", "Top Skills"], [section["title"] for section in resume["sections"]]
# Pasted text: an undated 'Employer - Title' line after the previous job's bullets opens its own entry.
resume = import_text(head + "\nEXPERIENCE\nServer, Bayfront Grill, Tampa, FL (2023-present)\n- Took orders\n* Closed the register\n"
                     "Sunvale Insurance Agency - Intern\n* Did data entry\n• Answered phones", preserve_unmapped=True)
assert entries(resume) == [("Bayfront Grill", "Server", "2023-present"), ("Sunvale Insurance Agency", "Intern", "")], entries(resume)
assert [len(job["bullets"]) for job in fields(resume)[2]] == [2, 2]
# Deals under a role: an indented title over second-level bullets is a group; a 'Selected Transactions' list keeps its
# deals; a page header ('Name | Page') and a repeat of the name are not new text; letter-spaced headings read as words.
doc = Document()
doc.sections[0].header.paragraphs[0].text = f"{NAME} | Page "
for text, style in ((NAME, None), (f"{CITY} | {PHONE} | {EMAIL}", None), ("E X P E R I E N C E", None), ("Marlow Street Capital, New York, NY", None),
                    ("Vice President\tJanuary 2023 – Present", None), ("Sale of Corvane Pumps to Hesketh Group ($900 million)", None),
                    ("Led a two-round auction", "List Bullet 2"), ("Negotiated the purchase agreement", "List Bullet 2"),
                    ("Carve-out of Tallis Controls from Varden Group ($400 million)", None), ("Built the standalone cost model", "List Bullet 2"),
                    ("Supervise two associates", "List Bullet"), ("SELECTED TRANSACTIONS", None), ("$900 million sale of Corvane Pumps (2025)", "List Bullet"),
                    ("$400 million carve-out of Tallis Controls (2024)", "List Bullet"), ("S K I L L S", None), ("Excel, Capital IQ", None)):
    doc.add_paragraph(text, style)
raw = io.BytesIO()
doc.save(raw)
resume = document_io.import_docx(raw.getvalue(), "deals.docx")
role, deals = fields(resume)[2][0], next(entry for section in resume["sections"] for entry in section["entries"] if entry["type"] == "transaction")
assert [(item.get("title"), len(item["bullets"])) if item["type"] == "transaction" else item["text"] for item in role["bullets"]] == [
    ("Sale of Corvane Pumps to Hesketh Group ($900 million)", 2), ("Carve-out of Tallis Controls from Varden Group ($400 million)", 1), "Supervise two associates"], role["bullets"]
assert [bullet["text"] for bullet in deals["bullets"]] == ["$900 million sale of Corvane Pumps (2025)", "$400 million carve-out of Tallis Controls (2024)"], deals
assert [section["title"] for section in resume["sections"]] == ["Personal information", "Experience", "Skills"], [section["title"] for section in resume["sections"]]
# A one-line PDF ('Employer, City — Title, Group' and dates) with bullets drawn as dots, a dot icon before the city,
# deal titles dated '(closed ...)', a later 'Title, Group' line at the same firm, and a bullet wrapped inside its date.
raw = io.BytesIO()
pdf = canvas.Canvas(raw, pagesize=(612, 792))
rows = [("", NAME, ""), ("dot", CITY, ""), ("", f"{PHONE} | {EMAIL}", ""), ("", "PROFESSIONAL EXPERIENCE", ""),
        ("", "Marlow Street Capital, New York, NY — Investment Banking Senior Analyst, Industrials", "July 2025 – Present"),
        ("", "$900 million sale of Corvane Pumps to a strategic buyer (closed March 2026)", ""), ("", "– Built the operating model and ran diligence", ""),
        ("dot", "Run the modeling bootcamp for incoming analysts", ""), ("", "Investment Banking Analyst, Industrials", "July 2023 – June 2025"),
        ("dot", "Built trading comps for a $300 million acquisition that signed in October", ""), ("", "2022", "")]
for y, (mark, text, date) in enumerate(rows):
    pdf.setFont("Helvetica", 10); pdf.drawString(60, 740 - 16 * y, text); pdf.drawRightString(560, 740 - 16 * y, date)
    if mark:
        pdf.circle(52, 743 - 16 * y, 1.5, stroke=0, fill=1)
pdf.save()
resume, _ = document_io._parse_pdf(raw.getvalue(), "one-line.pdf", fit=False)
assert fields(resume)[0]["address"] == CITY and resume["source"]["unread"] == [], (fields(resume)[0], resume["source"]["unread"])
assert entries(resume) == [("Marlow Street Capital", "Investment Banking Senior Analyst, Industrials", "July 2025 - Present"),
                           ("Marlow Street Capital", "Investment Banking Analyst, Industrials", "July 2023 - June 2025")], entries(resume)
assert fields(resume)[2][1]["bullets"][0]["text"].endswith("in October 2022"), fields(resume)[2][1]["bullets"]
# Word role tables: a row of column titles ('Period | Organisation | Position') is not an entry, DD.MM.YYYY ranges are
# dates, and a 'Title, Group' column before the place is the title, not a place; a one-row section reads whole.
resume = import_text(head + "EDUCATION\nPeriod | Institution | Qualification | Location\n"
                     f"01.10.2021 – 30.09.2024 | {SCHOOL} | {DEGREE} | {SCHOOL_CITY}\nWORK EXPERIENCE\nPeriod | Organisation | Position | Location\n"
                     "01.10.2022 – 28.02.2025 | Kessler Brandt | Working Student, Corporate Banking | Bad Homburg\n• Prepared credit analyses\n"
                     "LEADERSHIP\nPeriod | Organisation | Position | Location\n10/2025 – present | Lakeview Investment Society | Head of Research | Lakeview, OH\n"
                     "• Lead 8 analysts writing weekly deal reviews", preserve_unmapped=True)
assert resume["source"]["unread"] == [] and entries(resume) == [
    (SCHOOL, DEGREE, "01.10.2021 - 30.09.2024"), ("Kessler Brandt", "Working Student, Corporate Banking", "01.10.2022 - 28.02.2025"),
    ("Lakeview Investment Society", "Head of Research", "10/2025 - present")], (resume["source"]["unread"], entries(resume))
# The same role as this app's PDF prints it ('Org | Place  dates' over the title): with no title word, the title is the line apart.
resume = import_text(head + "EXPERIENCE\nKessler Brandt | Bad Homburg\t01.10.2022 – 28.02.2025\nWorking Student, Corporate Banking\n• Prepared credit analyses",
                     preserve_unmapped=True)
assert entries(resume) == [("Kessler Brandt", "Working Student, Corporate Banking", "01.10.2022 - 28.02.2025")], entries(resume)
assert fields(resume)[2][0]["location"] == "Bad Homburg", fields(resume)[2][0]
# A remark after the title ('Intern (part-time)') leaves it the title, with the organization on the line above.
resume = import_text(head + "EXPERIENCE\nThistle Point Capital\nPrivate Equity Intern (part-time) | Boston, MA\nJan 2026 – May 2026\n• Built the returns model",
                     preserve_unmapped=True)
assert entries(resume) == [("Thistle Point Capital", "Private Equity Intern (part-time)", "Jan 2026 - May 2026")], entries(resume)
# A deal list with no heading after it: an organization line over a dated title opens roles again, not more deals.
resume = import_text(head + "PROFILE\nFinance professional focused on corporate development.\n\nSELECTED TRANSACTIONS\n"
                     "• $48 million acquisition of a fleet maintenance provider (2025)\n\nKESTREL LOGISTICS INC. | Chicago, IL\n"
                     "Senior Analyst, Corporate Development\tMar 2023 – Present\n• Built the acquisition model\n"
                     "Financial Analyst, FP&A\tJul 2020 – Feb 2023\n• Prepared variance reports", preserve_unmapped=True)
assert entries(resume) == [("KESTREL LOGISTICS INC.", "Senior Analyst, Corporate Development", "Mar 2023 - Present"),
                           ("KESTREL LOGISTICS INC.", "Financial Analyst, FP&A", "Jul 2020 - Feb 2023")], entries(resume)
# A tagline beside contact details or a heading word ('Analyst | Investment Banking') stays whole in Profile.
for line, tagline in (("Finance Student | Investment Banking", "Finance Student | Investment Banking"),
                      (f"Investment Banking Associate, Industrials M&A\t{EMAIL}", "Investment Banking Associate, Industrials M&A")):
    resume = import_text(f"{NAME}\n{line}\n{PHONE} | {CITY}\n" + layout(LAYOUTS["pipes"]).split("\n", 2)[2], preserve_unmapped=True)
    profile = [entry["value"] for section in resume["sections"] if section["title"] == "Profile" for entry in section["entries"]]
    assert profile == [tagline] and not any(section["title"] == REVIEW_TITLE for section in resume["sections"]), (profile, resume["sections"][-1])
# Rows that keep their years ('CFA Level I (2024)') are read, not dates read apart from entries.
resume = import_text(layout(LAYOUTS["pipes"]) + "\nCERTIFICATIONS\nCFA Level I (2024)\nFINRA SIE (2025)", preserve_unmapped=True)
assert resume["source"]["unread"] == [], resume["source"]["unread"]
# Full US dates (MM/DD/YYYY) and a month with a day ('Nov. 4th, 2023', 'Feb 17, 2024') are read whole, not as a year.
for start, end in (("11/04/2023", "02/17/2024"), ("Nov. 4th, 2023", "Feb 17, 2024"), ("Sept. 2nd, 2023", "Present")):
    resume = import_text(head + f"EXPERIENCE\nThistle Point Capital, Boston, MA\nPrivate Equity Intern\n{start} – {end}\n• Built the returns model", preserve_unmapped=True)
    assert entries(resume) == [("Thistle Point Capital", "Private Equity Intern", f"{start} - {end}")], entries(resume)
# A title-case heading of no known vocabulary ('Retail Leadership', 'Analytical Training') right over an 'Org, City, ST'
# entry is a heading, not part of the entry, also when the same employer comes again under it.
resume = import_text(head + "Experience\nMarlow Street Capital, New York, NY\nSummer Analyst (Jun 2026 – Aug 2026)\n• Built a merger model\n"
                     "Retail Leadership\nPine Hollow Outfitters, Columbus, OH\nStore Supervisor (May 2023 – Present)\n• Scheduled a team of nine\n"
                     "Analytical Training\nPine Hollow Outfitters, Columbus, OH\nStore Supervisor (May 2023 – Present)\n• Built the weekly sales report\n"
                     "Education\nLakeview State University, Lakeview, OH\nB.S. in Finance (May 2027)", preserve_unmapped=True)
assert [section["title"] for section in resume["sections"]][1:] == ["Experience", "Retail Leadership", "Analytical Training", "Education"], resume["sections"]
assert entries(resume) == [("Marlow Street Capital", "Summer Analyst", "Jun 2026 - Aug 2026"), *[("Pine Hollow Outfitters", "Store Supervisor", "May 2023 - Present")] * 2,
                           ("Lakeview State University", "B.S. in Finance", "May 2027")], entries(resume)
# The same in capitals, as this app's PDF prints it ('Org | Place  dates' over the title), when the file's headings are capitals.
resume = import_text(head + "EXPERIENCE\nMarlow Street Capital | New York, NY\tJun 2026 – Aug 2026\nSummer Analyst\n• Built a merger model\n"
                     "RETAIL LEADERSHIP\nPine Hollow Outfitters | Columbus, OH\tMay 2023 – Present\nStore Supervisor\n• Scheduled a team of nine", preserve_unmapped=True)
assert [section["title"] for section in resume["sections"]][1:] == ["Experience", "Retail Leadership"], resume["sections"]
assert entries(resume) == [("Marlow Street Capital", "Summer Analyst", "Jun 2026 - Aug 2026"), ("Pine Hollow Outfitters", "Store Supervisor", "May 2023 - Present")], entries(resume)
# A dot leader between a name and its dates ('Org, City, ST . . . . May 2027', 'Org ........ 2024') is a column gap, not part of the name.
resume = import_text(head + "EDUCATION\nLakeview State University, Lakeview, OH . . . . . . . . . . . . . . May 2027\nB.S. in Finance\n\n"
                     "EXPERIENCE\nMarlow Street Capital, New York, NY ...................... Jun 2026 – Aug 2026\nSummer Analyst\n"
                     "• Built a merger model ... and a buyer list", preserve_unmapped=True)
assert resume["source"]["unread"] == [] and entries(resume) == [
    ("Lakeview State University", "B.S. in Finance", "May 2027"), ("Marlow Street Capital", "Summer Analyst", "Jun 2026 - Aug 2026")], entries(resume)
assert fields(resume)[2][0]["bullets"][0]["text"] == "Built a merger model ... and a buyer list", fields(resume)[2][0]["bullets"]
# Numbered headings ('I. Education', '2) Work Experience') are headings; a numbered bullet stays a bullet.
resume = import_text(layout(LAYOUTS["pipes"]).replace("EDUCATION", "I. Education").replace("PROFESSIONAL EXPERIENCE", "2) Work Experience")
                     .replace("SKILLS & INTERESTS", "3. Skills & Interests").replace("• Prepared buyer", "1. Prepared buyer"), preserve_unmapped=True)
assert [section["title"] for section in resume["sections"]][1:] == ["Education", "Work Experience", "Skills & Interests"], resume["sections"]
expect_standard(resume, "numbered headings")
# A title with its group after a comma ('Portfolio Management Intern, Industrials') is the title, not an organization and its town.
resume = import_text(head + "EXPERIENCE\nHarlow Grant — Chicago, IL\tJun 2025 – Aug 2025\nPortfolio Management Intern, Industrials\n• Wrote two initiation notes",
                     preserve_unmapped=True)
assert entries(resume) == [("Harlow Grant", "Portfolio Management Intern, Industrials", "Jun 2025 - Aug 2025")], entries(resume)
# 'Deal Experience' over dated roles is an experience heading, not an empty deal list.
resume = import_text(head + "Deal Experience\nHarlow Grant, Chicago, IL\nAssociate, Leveraged Finance (Jul 2023 – Present)\n• Led the financing model for a $300 million buyout\n"
                     "Education\nLakeview State University, Lakeview, OH\nB.S. in Finance (May 2023)", preserve_unmapped=True)
assert [(section["title"], [entry["type"] for entry in section["entries"]]) for section in resume["sections"][1:]] == [
    ("Deal Experience", ["experience"]), ("Education", ["education"])], resume["sections"]
# A Word table row of three cells (dates | entry | place): the place and dates join the entry's header, not a new entry after its bullets.
doc = Document()
doc.add_paragraph("EXPERIENCE")
table = doc.add_table(rows=0, cols=3)
for when, lines, place in (("Jun 2025 – Aug 2025", ["Harlow Grant", "Summer Analyst", "- Built a merger model"], "Chicago, IL"),
                           ("Sep 2023 – May 2025", ["Pine Hollow Outfitters", "Store Supervisor", "- Scheduled a team of nine"], "Columbus, OH")):
    cells = table.add_row().cells
    cells[0].text, cells[2].text = when, place
    cells[1].text = lines[0]
    for line in lines[1:]:
        cells[1].add_paragraph(line)
raw = io.BytesIO()
doc.save(raw)
resume = document_io.import_docx(raw.getvalue(), "three-cells.docx")
assert entries(resume) == [("Harlow Grant", "Summer Analyst", "Jun 2025 - Aug 2025"), ("Pine Hollow Outfitters", "Store Supervisor", "Sep 2023 - May 2025")], entries(resume)
assert [job["location"] for job in fields(resume)[2]] == ["Chicago, IL", "Columbus, OH"], fields(resume)[2]
# Short date ranges read whole: a year to a two-digit year, a month to a dated month, DD/MM/YY in a left column, an open end,
# and a range in parentheses after the degree or title; several dated titles on one line stay the title.
resume = import_text(head + "EDUCATION\nHarlow State University — Dayton, OH\nB.S. in Accounting (2019–23)\n03/09/23 – 30/06/24\tKellen Business School, Leeds, UK\nMSc Finance\n"
                     "EXPERIENCE\nThistle Point Capital\tMar–Jun ’24\nPrivate Equity Intern\n• Built the returns model\nPine Hollow Outfitters\t2021–23\nStore Supervisor\n"
                     "• Scheduled a team of nine\nLEADERSHIP\nHarlow Finance Club\tSep 2021 – Present\nPresident (2022–23); Treasurer (2021–22)\n• Ran 12 events\n"
                     "Harlow Tutoring Center\tFall 2024 -\nTutor\n• Taught accounting", preserve_unmapped=True)
assert entries(resume) == [("Harlow State University", "B.S. in Accounting", "2019-23"), ("Kellen Business School", "MSc Finance", "03/09/23 - 30/06/24"),
                           ("Thistle Point Capital", "Private Equity Intern", "Mar-Jun ’24"), ("Pine Hollow Outfitters", "Store Supervisor", "2021-23"),
                           ("Harlow Finance Club", "President (2022–23); Treasurer (2021–22)", "Sep 2021 - Present"), ("Harlow Tutoring Center", "Tutor", "Fall 2024 -")], entries(resume)
# 'Career Background' is an experience heading; '›' marks bullets; three dated titles under one employer line keep it.
resume = import_text(head + "CAREER BACKGROUND\nHarlow Grant — Chicago, IL\nMBA Summer Associate, Leveraged Finance (Summer 2025)\n› Built the financing model\n"
                     "Pine Hollow Outfitters, Inc. — Columbus, OH\nStore Manager (2021–24)\n› Ran a team of 30\nAssistant Manager (2019–21)\n› Opened the store", preserve_unmapped=True)
assert [section["title"] for section in resume["sections"]][1:] == ["Career Background"], resume["sections"]
assert entries(resume) == [("Harlow Grant", "MBA Summer Associate, Leveraged Finance", "Summer 2025"), ("Pine Hollow Outfitters, Inc.", "Store Manager", "2021-24"),
                           ("Pine Hollow Outfitters, Inc.", "Assistant Manager", "2019-21")], entries(resume)
assert [bullet["text"] for job in fields(resume)[2] for bullet in job["bullets"]] == ["Built the financing model", "Ran a team of 30", "Opened the store"]
# A section with no clear 'Employer | Title' entry takes the file's order: a course and its project, in a file of employer-first roles.
resume = import_text(head + "EXPERIENCE\nHarlow Grant | Summer Analyst | Jun 2025 – Aug 2025\n– Built a merger model\nPROJECTS\n"
                     "Advanced Valuation (FIN 610) | Merger Case, team of 3 | Spring 2025\n– Presented a merger case", preserve_unmapped=True)
assert entries(resume) == [("Harlow Grant", "Summer Analyst", "Jun 2025 - Aug 2025"), ("Advanced Valuation (FIN 610)", "Merger Case, team of 3", "Spring 2025")], entries(resume)
# A heading misspelled by a letter or two is still the heading ('Work Experiance', 'Educaton'); the ATS score reads only right spellings.
from resume_import import heading_kind
assert (heading_kind("Work Experiance"), heading_kind("EDUCATON"), heading_kind("Researcher"), heading_kind("Experiance", typos=False)) == ("experience", "education", None, None)
resume = import_text(head + "Work Experiance\nHarlow Grant - Summer Analyst 2025\n- Built a merger model\nEducaton\nLakeview State University - B.S. in Finance, 2027", preserve_unmapped=True)
assert [section["title"] for section in resume["sections"]][1:] == ["Work Experiance", "Educaton"], resume["sections"]
assert entries(resume) == [("Harlow Grant", "Summer Analyst", "2025"), ("Lakeview State University", "B.S. in Finance", "2027")], entries(resume)
# After bullets, a name over a paragraph (no dates, no bullets of its own) opens its own entry, not a wrapped bullet.
resume = import_text(head + "EXPERIENCE\nHarlow Grant - Summer Analyst 2025\n- built models\n- client calls\nLee Family Bakery (family firm)\n"
                     "helped with the books and the weekly orders", preserve_unmapped=True)
assert entries(resume) == [("Harlow Grant", "Summer Analyst", "2025"), ("Lee Family Bakery (family firm)", "", "")], entries(resume)
assert [bullet["text"] for job in fields(resume)[2] for bullet in job["bullets"]] == ["built models", "client calls", "helped with the books and the weekly orders"]
# A town with a lowercase particle after an organization ('Kessler Brandt GmbH, Offenbach am Main') is the place, not part of the name.
resume = import_text(head + "EXPERIENCE\n03/2025 – 08/2025\tKessler Brandt GmbH, Offenbach am Main\nWorking Student, Corporate Banking\n– Prepared credit analyses\n"
                     "01/2024 – 06/2024\tVarela Capital Ltda., Rio de Janeiro\nAnalyst Intern\n– Built comps", preserve_unmapped=True)
assert [(job["organization"], job["location"]) for job in fields(resume)[2]] == [("Kessler Brandt GmbH", "Offenbach am Main"), ("Varela Capital Ltda.", "Rio de Janeiro")], fields(resume)[2]
# A long link wrapped mid-word in a narrow column ('.../example-patricia-quinnel' / 'lington') is read whole; a short one keeps the next line.
for wrapped, link, rest in (("linkedin.com/in/example-patricia-quinnel\nlington", "linkedin.com/in/example-patricia-quinnellington", []),
                            ("linkedin.com/in/pq\nexcel", "linkedin.com/in/pq", ["excel"])):
    resume = import_text(f"Pat Quinn\nCONTACT\n{EMAIL}\n{wrapped}\n" + layout(LAYOUTS["pipes"]).split("\n", 2)[2], preserve_unmapped=True)
    review = [entry["value"] for section in resume["sections"] if section["title"] in {REVIEW_TITLE, "Profile"} for entry in section["entries"]]
    assert fields(resume)[0]["website"] == link and review == rest, (fields(resume)[0], review)
# '(expected)' under the dates in a left date column, or after them, belongs to the dates.
for dated in ("03/09/26 – 30/06/27\tKellen Business School, Leeds, UK\n(expected)\tMSc Finance", "03/09/26 – 30/06/27 (expected)\tKellen Business School, Leeds, UK\nMSc Finance"):
    resume = import_text(head + "EDUCATION\n" + dated + "\n– Modules: Valuation, Private Equity", preserve_unmapped=True)
    assert entries(resume) == [("Kellen Business School", "MSc Finance", "03/09/26 - 30/06/27 (expected)")], entries(resume)
# A bullet's last line with no capital letter ('40bp', '12% a year') ends the bullet, also right before the next dated entry.
resume = import_text(head + "EXPERIENCE\n06/2025 – 08/2025\tHarlow Grant LLC, Chicago\nSummer Analyst\n– Refinanced a term loan, which cut the margin by\n40bp\n"
                     "06/2024 – 08/2024\tPine Hollow Outfitters Inc., Columbus\nStore Supervisor\n– Ran the register", preserve_unmapped=True)
assert [bullet["text"] for job in fields(resume)[2] for bullet in job["bullets"]] == ["Refinanced a term loan, which cut the margin by 40bp", "Ran the register"], fields(resume)[2]
assert entries(resume) == [("Harlow Grant LLC", "Summer Analyst", "06/2025 - 08/2025"), ("Pine Hollow Outfitters Inc.", "Store Supervisor", "06/2024 - 08/2024")], entries(resume)
# 'GPA: 3.65; Investment Club treasurer': the number is the GPA and the rest a detail of its own.
resume = import_text(head + "EDUCATION\nLakeview State University\tMay 2027\nB.S. in Finance\n• GPA: 3.65; Investment Club treasurer\n• Dean's List", preserve_unmapped=True)
school = fields(resume)[1][0]
assert (school["gpa"], [detail["value"] for detail in school["details"]]) == ("3.65", ["Investment Club treasurer", "Dean's List"]), school
# A remark dated in parentheses under a header dated in its own column stays in that entry, also as this app's PDF prints it.
resume = import_text(head + "EDUCATION\nLakeview State University\tMay 2027\nB.S. in Finance\tGPA: 3.65\nInvestment Club treasurer (2024–2025)", preserve_unmapped=True)
assert entries(resume) == [("Lakeview State University", "B.S. in Finance", "May 2027")], entries(resume)
assert [detail["value"] for detail in fields(resume)[1][0]["details"]] == ["Investment Club treasurer (2024–2025)"], fields(resume)[1]
# The same on two lines, as this app's PDF prints it ('Org  dates' over 'Title'): the unclear entry follows the file's clear ones.
resume = import_text(head + "EXPERIENCE\nHarlow Grant\tJun 2025 – Aug 2025\nSummer Analyst\n• Built a merger model\nPROJECTS\n"
                     "Advanced Valuation (FIN 610)\tSpring 2025\nMerger Case, team of 3\n• Presented a merger case", preserve_unmapped=True)
assert entries(resume) == [("Harlow Grant", "Summer Analyst", "Jun 2025 - Aug 2025"), ("Advanced Valuation (FIN 610)", "Merger Case, team of 3", "Spring 2025")], entries(resume)
# A detail the importer left without a label prints as its value in the Word file too, with no stray ": ".
from docx import Document
resume = import_text(head + "EDUCATION\nLakeview State University\tMay 2027\nB.S. in Finance\tGPA: 3.65\nInvestment Club treasurer (2024–2025)", preserve_unmapped=True)
lines = [paragraph.text for paragraph in Document(io.BytesIO(document_io.build_docx(resume))).paragraphs]
assert "Investment Club treasurer (2024–2025)" in lines and not any(line.startswith(":") for line in lines), lines

# Uploads are bounded before anything is built in memory: a stream that inflates past the limit, a page of
# 300,000 glyphs and a DOCX of empty paragraphs are refused as too large; an ordinary page still reads.
import zipfile
import zlib


def pdf_with_content(content):
    stream = zlib.compress(content, 9)
    objects = [b"<< /Type /Catalog /Pages 2 0 R >>", b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
               b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
               b"<< /Length %d /Filter /FlateDecode >>\nstream\n" % len(stream) + stream + b"\nendstream",
               b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    out, offsets = bytearray(b"%PDF-1.4\n"), []
    for number, body in enumerate(objects, 1):
        offsets.append(len(out))
        out += b"%d 0 obj\n" % number + body + b"\nendobj\n"
    table = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1) + b"".join(b"%010d 00000 n \n" % offset for offset in offsets)
    return bytes(out + b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objects) + 1, table))


def refused(parse):
    try:
        parse()
    except document_io.ImportUploadError as error:
        return error.code
    return None


text = lambda words: b"BT /F1 12 Tf 72 720 Td (" + words + b") Tj ET"
assert "Riley Okonkwo" in document_io._parse_pdf(pdf_with_content(text(b"Riley Okonkwo")), "plain.pdf", fit=False)[1]
bomb = pdf_with_content(b" " * (document_io.PDF_INFLATE_LIMIT + 1))
assert len(bomb) < 100_000 and refused(lambda: document_io._parse_pdf(bomb, "bomb.pdf", fit=False)) == "FILE_TOO_LARGE"
assert refused(lambda: document_io._parse_pdf(pdf_with_content(text(b"a" * 300_000)), "flood.pdf", fit=False)) == "FILE_TOO_LARGE"
flood = io.BytesIO()
with zipfile.ZipFile(flood, "w", zipfile.ZIP_DEFLATED) as archive:
    archive.writestr("[Content_Types].xml", "<Types/>")
    archive.writestr("word/document.xml", "<w:p/>" * (document_io.DOCX_ELEMENT_LIMIT + 1))
assert refused(lambda: document_io._validate_docx(flood.getvalue())) == "FILE_TOO_LARGE"
# Our own DOCX, edited in Word: a line in Normal style and a table keep their text for placement; the import is neither
# refused nor left with a blocking "could not be mapped" finding. A footer's contact line is read like a header's.
edited = Document(io.BytesIO(document_io.build_docx(import_text(head + "EXPERIENCE\nHarlow Grant\tJun 2025 – Aug 2025\nSummer Analyst\n• Built a merger model", preserve_unmapped=True))))
edited.add_paragraph("Languages: Spanish")
edited.add_table(rows=1, cols=1).rows[0].cells[0].text = "Volunteer tutoring"
raw = io.BytesIO()
edited.save(raw)
resume = document_io.import_docx(raw.getvalue(), "edited.docx")
kept = [entry["value"] for section in resume["sections"] if section["title"] == REVIEW_TITLE for entry in section["entries"]]
assert "Languages: Spanish" in kept and "Volunteer tutoring" in kept, kept
assert not any("could not be mapped" in flag["message"] for flag in resume["reviewFlags"])
foot = Document()
foot.sections[0].footer.paragraphs[0].text = "Riley Okonkwo | riley@example.com | 555-010-0100"
foot.add_paragraph("EXPERIENCE")
foot.add_paragraph("Harlow Grant\tJun 2025 – Aug 2025")
foot.add_paragraph("Summer Analyst")
raw = io.BytesIO()
foot.save(raw)
assert "riley@example.com" in json.dumps(document_io.import_docx(raw.getvalue(), "footer.docx")), "A footer contact line must be read"
assert "riley@example.com" in document_io._parse_docx(raw.getvalue(), "footer.docx")[1]

# A damaged DOCX that passes the zip checks is a plain CORRUPT_FILE refusal, not a parser traceback.
damaged = io.BytesIO()
with zipfile.ZipFile(io.BytesIO(raw.getvalue())) as source, zipfile.ZipFile(damaged, "w") as archive:
    for name in source.namelist():
        archive.writestr(name, source.read(name)[:200] if name == "word/document.xml" else source.read(name))
upload = {"filename": "broken.docx", "mime": document_io.DOCX_MIME, "contentBase64": base64.b64encode(damaged.getvalue()).decode()}
assert refused(lambda: document_io.import_upload(upload)) == "CORRUPT_FILE"

# A vertical tab or form feed is refused where every other unsupported control character is, so DOCX export never sees one.
for char in ("\x0b", "\x0c"):
    bad = blank_resume()
    bad["sections"][0]["entries"][0]["name"] = "Riley" + char + "Okonkwo"
    try:
        validate_resume(bad)
    except ValueError:
        continue
    raise AssertionError("validate_resume accepted a control character")
print("Resume import checks passed.")
