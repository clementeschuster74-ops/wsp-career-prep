"""Benchmark the Resume Builder's ATS score against an independent reference ATS on 50 resumes.

Resumes: the 20 demo resumes (app/assets/test-resumes) and the 30 in benchmark/set-a and set-b. For each one:
upload the file to /api/import-audit, score the imported resume with /api/analyze (our ATS score), export it with
/api/export/pdf, and score both the original file and the Builder's PDF with the reference below.

Reference ATS (this file only; it shares no code with the app). Text comes from poppler's `pdftotext` for PDFs
(reading order, as most applicant tracking systems extract it) and from the DOCX body XML for Word files, skipping
headers, footers, text boxes and images, which many ATS parsers drop. The rubric follows the categories
resume-matching tools publish (Jobscan's match report: hard skills, searchability, recruiter tips):
  contact 15   email 5, phone 4, a name on the first line 3, City, ST 2, a link 1
  sections 10  Education 4, Experience 4, Skills 2 as their own heading lines
  entries 10   share of the written employers, schools and titles found in the text
  dates 10     the entries' dates as found in the text: Month YYYY or MM/YYYY (a range ends in one or Present) counts 1,
               a bare year or YYYY-MM counts half, seasons, "now" and ranges that end before they start count 0;
               the best dates found, one per written entry, over the number of entries
  keywords 35  concepts and tools from the O*NET financial-analyst profile (JOB below); full at 60% of them
  recruiter 20 quantified bullets 8 (full at half), action-verb openers 4, no first person 4, 250-900 words 4
The reference is a documented estimate, not any vendor's ATS. Only this repo's synthetic resumes are read; no
network calls, no AI. Needs poppler's `pdftotext` on PATH (macOS: `brew install poppler`; Debian: `apt install
poppler-utils`); without it the script exits before scoring.

  python3 resume-builder/demo-resumes/ats_benchmark.py [port] [--json out.json] [--before before.json] [--report report.md]

Exit status 1 when a gate in GATES fails.
"""
import base64
import io
import json
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.request
import zipfile
from datetime import date
from pathlib import Path
from xml.etree import ElementTree

HERE = Path(__file__).resolve().parent
SETS = [HERE.parent / "app/assets/test-resumes", HERE / "benchmark/set-a", HERE / "benchmark/set-b"]
PORT = next((arg for arg in sys.argv[1:] if arg.isdigit()), "19280")
ARG = lambda name: sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None
BASE = f"http://127.0.0.1:{PORT}"
MIME = {"pdf": "application/pdf", "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document"}
TODAY = date(2026, 11, 7)
# Our score should rank resumes as the reference does and land near it: rank correlation, mean gap, and the share of
# resumes within 15 points (a single worst case was the first gate, but two different rubrics can split on one resume).
GATES = {"spearman": 0.80, "meanAbsDiff": 10, "within15": 0.90}

# Keywords from a source the app's scorer never saw: O*NET 13-2051.00 "Financial and Investment Analysts" (US Department
# of Labor, public domain; https://www.onetonline.org/link/details/13-2051.00, read 2026-11-07). One keyword per concept
# its task statements name, matched by the words the tasks use, plus every Hot Technology in at least 3% of the
# occupation's 2025 job postings. Not tuned to our resumes or to the app's FIELD_SKILLS.
JOB = {
    "capitalization": r"capitali[sz]ation|capital structure|capital rais|raise capital",
    "restructuring": r"restructur|distressed|turnaround|bankruptcy",
    "debt": r"\bdebt\b|refinanc",
    "presentations": r"presentations?",
    "securities": r"securities|syndicat|offerings?\b",
    "client relationships": r"\bclients?\b",
    "charts": r"\bcharts?\b|\bgraphs?\b",
    "financial models": r"financial model",
    "transactions": r"\btransactions?\b|\bdeals?\b",
    "industry analysis": r"\bindustr(?:y|ies)\b",
    "market conditions": r"\bmarkets?\b",
    "forecasting": r"forecast",
    "investments": r"\binvestments?\b",
    "economic trends": r"\beconom",
    "valuation": r"valuation|pricing",
    "financial analysis": r"financial analys[ie]s|financial information|financial data",
    "reports": r"\breports?\b",
    "mentoring": r"\bmentor|\btrain(?:ed|ing)? (?:junior|new|analysts|interns)",
    "Excel": r"\bexcel\b",
    "PowerPoint": r"powerpoint",
    "Microsoft Office": r"microsoft office|ms office|\boffice suite",
    "Power BI": r"power ?bi\b",
    "SQL": r"\bsql\b",
    "SAP": r"\bsap\b",
    "Outlook": r"\boutlook\b",
    "Tableau": r"tableau",
    "Salesforce": r"salesforce",
    "Word": r"microsoft word|\bms word\b|\bword\b(?= *[,/;)]| and | or )",
}
HEADINGS = {
    "education": r"education|academic background",
    "experience": r"(?:professional |work |relevant |finance |financial |banking )?experience|employment(?: history)?|work history",
    "skills": r"skills(?:,? (?:and |& )?(?:interests|activities|certifications))?|technical skills|skills & interests|additional information",
}
MONTH = r"(?:jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?"
YEAR = r"(?:19|20)\d{2}"
POINT = rf"(?:{MONTH}\s+{YEAR}|\d{{1,2}}/{YEAR}|{YEAR}-\d{{2}}\b|(?:spring|summer|fall|autumn|winter)\s+{YEAR}|\b{YEAR}\b)"
DATE_ANY = re.compile(rf"{POINT}(?:\s*(?:-|to)\s*(?:{POINT}|present|current|now|ongoing))?", re.I)


def date_grade(match) -> float:
    text = match.group(0)
    months = "jan feb mar apr may jun jul aug sep oct nov dec".split()
    ends = [(int(year), months.index(month[:3]) + 1 if month else int(number or 0))
            for month, number, year in re.findall(rf"(?:({MONTH})\s+|(\d{{1,2}})/)?({YEAR})", text)]
    if len(ends) == 2 and ends[1] < ends[0]:
        return 0
    if re.search(r"spring|summer|fall|autumn|winter|\bnow\b|ongoing", text):
        return 0
    if re.search(rf"{MONTH}\s+{YEAR}|\d{{1,2}}/{YEAR}", text) and not re.search(rf"\b{YEAR}-\d{{2}}\b|(?:-|to)\s*{YEAR}\b", text):
        return 1
    return 0.5


VERBS = ("built", "led", "analyzed", "developed", "prepared", "created", "managed", "conducted", "modeled", "performed", "drafted",
         "executed", "supported", "designed", "researched", "evaluated", "assisted", "advised", "constructed", "presented", "identified",
         "coordinated", "launched", "reduced", "increased", "delivered", "organized", "directed", "streamlined", "co-authored", "authored",
         "valued", "structured", "underwrote", "pitched", "screened", "sourced", "assessed", "compiled", "spearheaded", "taught", "trained",
         "grew", "generated", "raised", "covered", "won", "placed", "ranked", "served", "founded", "oversaw", "implemented", "automated")


def call(path, payload=None, raw=False):
    request = urllib.request.Request(BASE + path, None if payload is None else json.dumps(payload).encode(), {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=180) as response:
            body = response.read()
            return body if raw else json.loads(body)
    except urllib.error.HTTPError as error:
        try:
            return {"error": json.loads(error.read() or b"{}").get("error", {"code": error.code})}
        except ValueError:
            return {"error": {"code": error.code}}
    except (urllib.error.URLError, OSError) as error:
        sys.exit(f"Can't reach the Resume backend at {BASE}: {error}")


def pdf_text(raw: bytes) -> str:
    done = subprocess.run(["pdftotext", "-q", "-enc", "UTF-8", "-", "-"], input=raw, capture_output=True, check=False)
    return done.stdout.decode("utf-8", "replace")


def docx_text(raw: bytes) -> str:
    """Body paragraphs and table cells in document order; text boxes, headers, footers and images are left out."""
    w = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
    body = ElementTree.fromstring(zipfile.ZipFile(io.BytesIO(raw)).read("word/document.xml")).find(f"{w}body")
    boxes = {id(node) for box in body.iter(f"{w}txbxContent") for node in box.iter()}
    lines = []
    for paragraph in body.iter(f"{w}p"):
        if id(paragraph) in boxes:
            continue
        text = "".join("\t" if node.tag == f"{w}tab" else node.text or "" for node in paragraph.iter() if node.tag in {f"{w}t", f"{w}tab"})
        lines.append(text)
    return "\n".join(lines)


def norm(text: str) -> str:
    text = (text or "").casefold().replace("’", "'")
    return " ".join(re.sub(r"[‐-―−]", "-", text).split())


def reference(text: str, expected: dict) -> dict:
    """Reference ATS score (0-100) of one extracted text, with each part's points."""
    flat = norm(text)
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    parts = {}
    first = lines[0] if lines else ""
    name = bool(re.fullmatch(r"[A-Z][A-Za-z'.-]+(?:\s+[A-Z][A-Za-z'.-]+){1,3}", first)) or norm(first) == norm(expected.get("name"))
    parts["contact"] = (5 * bool(re.search(r"[\w.+-]+@[\w-]+\.[\w.]+", text)) + 4 * bool(re.search(r"\(?\d{3}\)?[\s.-]*\d{3}[\s.-]*\d{4}", text))
                        + 3 * name + 2 * bool(re.search(r"\b[A-Z][a-zA-Z .]+,\s*[A-Z]{2}\b", text))
                        + 1 * bool(re.search(r"linkedin\.com|https?://|www\.|github\.com", text, re.I)))
    heads = {key: any(re.fullmatch(rf"(?:{pattern})\s*:?", norm(line)) for line in lines if len(line.split()) <= 6) for key, pattern in HEADINGS.items()}
    parts["sections"] = 4 * heads["education"] + 4 * heads["experience"] + 2 * heads["skills"]
    entries = expected.get("entries", [])
    found = [norm(value) in flat for entry in entries for value in (entry["org"], entry["role"]) if value]
    parts["entries"] = round(10 * sum(found) / len(found)) if found else 0
    grades = sorted((date_grade(match) for match in DATE_ANY.finditer(flat)), reverse=True)[:len(entries)]
    parts["dates"] = round(10 * sum(grades) / len(entries)) if entries else 0
    hits = [skill for skill, pattern in JOB.items() if re.search(pattern, flat)]
    parts["keywords"] = round(35 * min(1, len(hits) / (0.6 * len(JOB))))
    bullets = [line.lstrip("•▪◦●-–* ").strip() for line in lines if re.match(r"[•▪◦●\-–*]\s", line)] or [line for line in lines if len(line.split()) >= 8]
    quantified = sum(bool(re.search(r"\d|\$|%", bullet)) for bullet in bullets) / len(bullets) if bullets else 0
    verbs = sum(norm(bullet).split(" ")[0] in VERBS for bullet in bullets) / len(bullets) if bullets else 0
    words = len(re.findall(r"\w+", text))
    first_person = bool(re.search(r"\b(?:i|me|my|i'm|i've)\b", flat))
    parts["recruiter"] = round(8 * min(1, quantified / 0.5) + 4 * min(1, verbs / 0.6) + 4 * (not first_person and words > 0) + 4 * (250 <= words <= 900))
    return {"score": sum(parts.values()), "parts": parts, "keywords": hits, "words": words}


def spearman(xs, ys):
    pairs = [(x, y) for x, y in zip(xs, ys) if x is not None and y is not None]
    if len(pairs) < 3:
        return None

    def ranks(values):
        order = sorted(range(len(values)), key=values.__getitem__)
        result, i = [0.0] * len(values), 0
        while i < len(order):
            j = i
            while j + 1 < len(order) and values[order[j + 1]] == values[order[i]]:
                j += 1
            for k in range(i, j + 1):
                result[order[k]] = (i + j) / 2 + 1
            i = j + 1
        return result
    rx, ry = ranks([x for x, _ in pairs]), ranks([y for _, y in pairs])
    mx, my = sum(rx) / len(rx), sum(ry) / len(ry)
    cov = sum((a - mx) * (b - my) for a, b in zip(rx, ry))
    var = (sum((a - mx) ** 2 for a in rx) * sum((b - my) ** 2 for b in ry)) ** 0.5
    return round(cov / var, 2) if var else None


def run_one(folder: Path, item: dict, active: dict) -> dict:
    raw = (folder / item["filename"]).read_bytes()
    original = reference(pdf_text(raw) if item["format"] == "pdf" else docx_text(raw), item["expectedReadBack"])
    row = {"id": item["id"], "set": folder.name, "grade": item["qualityScore"], "layout": item.get("layout"), "format": item["format"],
           "ours": None, "ring": None, "notScored": None, "components": {}, "refOriginal": original["score"], "refOriginalParts": original["parts"],
           "refExport": None, "refExportParts": {}, "ref": original["score"], "keywords": original["keywords"]}
    imported = call("/api/import-audit", {"filename": item["filename"], "mime": MIME[item["format"]], "contentBase64": base64.b64encode(raw).decode(),
                                          "activeResume": active, "stateToken": "ats-benchmark"})
    if "error" in imported:
        row["notScored"] = f"import failed: {imported['error'].get('code')}"
        return row
    candidate = imported["validation"]["candidate"]
    analysis = call("/api/analyze", {"resume": candidate})
    ats = analysis.get("ats") or {}
    # The ATS read is what the reference measures; the ring adds the banker's read of content and layout (row["ring"]).
    row["ours"], row["ring"], row["notScored"] = ats.get("readScore", ats.get("score")), ats.get("score"), ats.get("notScored") or (f"analyze failed: {analysis['error'].get('code')}" if "error" in analysis else None)
    row["components"] = {part["id"]: part["earned"] for part in ats.get("readComponents", ats.get("components", []))}
    pdf = call("/api/export/pdf", {"resume": candidate}, raw=True)
    if isinstance(pdf, bytes) and pdf.startswith(b"%PDF"):
        exported = reference(pdf_text(pdf), item["expectedReadBack"])
        row["refExport"], row["refExportParts"] = exported["score"], exported["parts"]
    # The Builder's PDF is what the student sends; when it can't be exported (text overflows the page), the file is.
    row["ref"] = row["refExport"] if row["refExport"] is not None else row["refOriginal"]
    return row


def main():
    if not shutil.which("pdftotext"):
        sys.exit("pdftotext not found: install poppler (macOS `brew install poppler`, Debian `apt install poppler-utils`)")
    active = call("/api/bootstrap")["initialLibrary"]["resumes"][0]
    before = {row["id"]: row.get("ring", row["ours"]) for row in json.loads(Path(ARG("--before")).read_text())["rows"]} if ARG("--before") else {}
    rows = []
    for folder in SETS:
        manifest = folder / "manifest.json"
        if not manifest.is_file():
            sys.exit(f"Missing {manifest}: run that set's generate.py first")
        for item in json.loads(manifest.read_text())["resumes"]:
            row = run_one(folder, item, active)
            row["before"] = before.get(row["id"], row["ours"]) if before else None
            rows.append(row)
    print(f"{'resume':34} grade before  ours  ref(export) ref(file)  parts ours | ref export")
    for row in rows:
        ours = "n/s" if row["ours"] is None else row["ours"]
        print(f"{row['id'][:34]:34} {row['grade']:>5} {row['before']!s:>6} {ours!s:>5} {row['refExport']!s:>11} {row['refOriginal']:>9}  "
              f"{row['components']} | {row['refExportParts']}")
    scored = [row for row in rows if row["ours"] is not None]
    diffs = [abs(row["ours"] - row["ref"]) for row in scored]
    summary = {
        "resumes": len(rows), "scored": len(scored), "notScored": [row["id"] for row in rows if row["ours"] is None],
        "spearman": spearman([row["ours"] for row in scored], [row["ref"] for row in scored]),
        "spearmanGrade": {"ours": spearman([row["grade"] for row in scored], [row["ours"] for row in scored]),
                          "ref": spearman([row["grade"] for row in scored], [row["ref"] for row in scored]),
                          "refOriginal": spearman([row["grade"] for row in rows], [row["refOriginal"] for row in rows])},
        "spearmanWithoutKeywords": spearman([row["ours"] - row["components"].get("keywords", 0) for row in scored],
                                            [row["ref"] - (row["refExportParts"] or row["refOriginalParts"]).get("keywords", 0) for row in scored]),
        "meanAbsDiff": round(sum(diffs) / len(diffs), 1) if diffs else None, "maxAbsDiff": max(diffs, default=None),
        "within15": round(sum(diff <= 15 for diff in diffs) / len(diffs), 2) if diffs else None,
    }
    failed = [name for name, limit in GATES.items() if summary[name] is None or
              (summary[name] > limit if name == "meanAbsDiff" else summary[name] < limit)]
    summary["gates"], summary["failed"] = GATES, failed
    print(json.dumps(summary, indent=1))
    if ARG("--json"):
        Path(ARG("--json")).write_text(json.dumps({"summary": summary, "rows": rows}, indent=1))
    if ARG("--report"):
        Path(ARG("--report")).write_text(report(rows, summary))
    print("benchmark " + ("FAILED: " + ", ".join(failed) if failed else "passed"))
    sys.exit(1 if failed else 0)


def note(row) -> str:
    """Why a row looks as it does: the parts it lost most of, a file that reads worse than the Builder's PDF, a big gap."""
    if row["ours"] is None:
        return f"Not scored: {row['notScored']}"
    maxima = {"contact": 10, "sections": 10, "entries": 15, "text": 10, "keywords": 30, "content": 25}
    weak = [f"{key} {value}/{maxima[key]}" for key, value in row["components"].items() if key in maxima and value <= 0.6 * maxima[key]]
    notes = [("low: " + ", ".join(weak)) if weak else "no weak part"]
    if row["refExport"] is not None and row["refOriginal"] + 8 <= row["refExport"]:
        notes.append(f"original file reads {row['refExport'] - row['refOriginal']} points worse in an ATS (layout trap the Builder's PDF fixes)")
    if row["ours"] - row["ref"] > 15:
        notes.append("reference is stricter on bullet results, first person and month-less dates")
    return "; ".join(notes)


def report(rows, summary) -> str:
    lines = ["| Resume | Grade | Shown before | Ring | ATS read | ATS reference (Builder PDF) | ATS reference (original file) | Notes |",
             "|---|---|---|---|---|---|---|---|"]
    for row in rows:
        ours = "not scored" if row["ours"] is None else row["ours"]
        lines.append(f"| {row['id']} | {row['grade']} | {row['before'] if row['before'] is not None else 'not scored'} | "
                     f"{row['ring'] if row['ring'] is not None else 'not scored'} | {ours} | "
                     f"{row['refExport'] if row['refExport'] is not None else '—'} | {row['refOriginal']} | {note(row)} |")
    return "\n".join(lines) + "\n\n```json\n" + json.dumps(summary, indent=1) + "\n```\n"


if __name__ == "__main__":
    main()
