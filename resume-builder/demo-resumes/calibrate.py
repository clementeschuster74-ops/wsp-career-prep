"""Calibrate the Resume Builder's score and import against the graded demo library.

For each of the 20 demo resumes (manifest.json): score the structured library resume with
/api/analyze, upload its source file to /api/import-audit, score the imported candidate, and
compare what the importer read with expectedReadBack. Prints a table, the misses, and Spearman
rank correlations between the graders' quality grades and each score, over scored files and with
not-scored files (unread contact or core section, failed import) ranked lowest. Read-only; no AI calls.
--set <dir> reads manifest.json and the source files from a local folder instead (the held-out
sets in holdout/ and holdout2/); those resumes have no library copies, so only the file columns are reported.

  python3 resume-builder/demo-resumes/calibrate.py [backend_port] [--json results.json] [--set dir]
"""
import base64
import json
import re
import sys
from pathlib import Path
import urllib.error
import urllib.request

PORT = next((arg for arg in sys.argv[1:] if arg.isdigit()), "19280")
JSON_PATH = sys.argv[sys.argv.index("--json") + 1] if "--json" in sys.argv else None
SET = Path(sys.argv[sys.argv.index("--set") + 1]) if "--set" in sys.argv else None
BASE = f"http://127.0.0.1:{PORT}"
MIME = {"pdf": "application/pdf", "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document"}


def call(path, payload=None, raw=False):
    request = urllib.request.Request(BASE + path, None if payload is None else json.dumps(payload).encode(), {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=180) as response:
            body = response.read()
            return body if raw else json.loads(body)
    except urllib.error.HTTPError as error:
        return {"error": json.loads(error.read() or b"{}").get("error", {"code": error.code})}


def norm(field, value):
    value = (value or "").strip()
    if field == "phone":
        return re.sub(r"\D", "", value)
    if field == "link":
        value = re.sub(r"^https?://|^www\.|/$", "", value.lower())
    return re.sub(r"\s+", " ", re.sub(r"\s*[–—-]\s*", "-", value)).strip(" ,.;|").casefold()


def read_back(resume):
    """Contact fields and education/experience entries as the importer structured them."""
    sections = resume["sections"]
    personal = next((section["entries"][0] for section in sections if section["type"] == "personal" and section["entries"]), {})
    entries = [entry for section in sections for entry in section["entries"] if entry["type"] in ("education", "experience")]
    return ({"name": personal.get("name"), "email": personal.get("email"), "phone": personal.get("phone"),
             "location": personal.get("address"), "link": personal.get("website")},
            [{"org": e.get("organization"), "role": e.get("role", e.get("degree")), "date": e.get("date")} for e in entries])


def compare(expected, resume):
    """Field-level hits: every expected contact field, and org/role/date of every expected entry."""
    contact, entries = read_back(resume)
    hits, total, misses = 0, 0, []
    for field in ("name", "email", "phone", "location", "link"):
        total += 1
        if norm(field, expected[field]) == norm(field, contact[field]):
            hits += 1
        else:
            misses.append(f"{field}: expected {expected[field]!r}, read {contact[field] or None!r}")
    pool = list(entries)
    for want in expected["entries"]:
        # Pair with the read entry sharing most of the expected employer's words, so a slightly
        # wrong employer still lets its title and dates be checked; on a tie, the one with fewest other words.
        words = set(norm("org", want["org"]).split())
        overlap = {id(got): len(words & set(norm("org", got["org"]).split())) / len(words) for got in pool}
        match = max(pool, key=lambda got: (overlap[id(got)], -len(norm("org", got["org"]).split())), default=None)
        if match is None or overlap[id(match)] < 0.5:
            match = None
        else:
            pool.remove(match)
        for field in ("org", "role", "date"):
            total += 1
            got = match and match[field]
            if norm(field, want[field]) == norm(field, got):
                hits += 1
            else:
                misses.append(f"{want['section']} / {want['org']} {field}: expected {want[field]!r}, read {got or None!r}")
    return hits, total, misses


def ranks(values):
    order = sorted(range(len(values)), key=values.__getitem__)
    result = [0.0] * len(values)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and values[order[j + 1]] == values[order[i]]:
            j += 1
        for k in range(i, j + 1):
            result[order[k]] = (i + j) / 2 + 1
        i = j + 1
    return result


def spearman(xs, ys):
    pairs = [(x, y) for x, y in zip(xs, ys) if x is not None and y is not None]
    if len(pairs) < 3:
        return None
    rx, ry = ranks([x for x, _ in pairs]), ranks([y for _, y in pairs])
    mx, my = sum(rx) / len(rx), sum(ry) / len(ry)
    cov = sum((a - mx) * (b - my) for a, b in zip(rx, ry))
    var = (sum((a - mx) ** 2 for a in rx) * sum((b - my) ** 2 for b in ry)) ** 0.5
    return round(cov / var, 2) if var else None


def scores(analysis):
    if "error" in analysis:
        return None, None, analysis["error"].get("code")
    page_fit = analysis.get("audit", {}).get("pageFit", {})
    return analysis.get("score"), (analysis.get("ats") or {}).get("score"), page_fit.get("status")


def main():
    library = {resume["id"]: resume for resume in call("/api/bootstrap")["initialLibrary"]["resumes"]}
    manifest = json.loads((SET / "manifest.json").read_text()) if SET else call("/assets/test-resumes/manifest.json")
    rows = []
    print(f"{'resume':28} grade  {'' if SET else 'lib score/ats  page fit   '}file score/ats  read-back")
    for item in manifest["resumes"]:
        resume = library.get(item["id"])  # a local set has no library copy: no library score, and the seed is the active resume
        lib_score, lib_ats, page_fit = scores(call("/api/analyze", {"resume": resume})) if resume else (None, None, None)
        raw = (SET / item["filename"]).read_bytes() if SET else call(f"/assets/test-resumes/{item['filename']}", raw=True)
        imported = call("/api/import-audit", {"filename": item["filename"], "mime": MIME[item["format"]], "contentBase64": base64.b64encode(raw).decode(),
                                              "activeResume": resume or next(iter(library.values())), "stateToken": "calibrate"})
        if "error" in imported:
            file_score = file_ats = None
            expected = item["expectedReadBack"]
            hits, total, misses = 0, 5 + 3 * len(expected["entries"]), [f"import failed: {imported['error']}"]
        else:
            candidate = imported["validation"]["candidate"]
            file_score, file_ats, _ = scores(call("/api/analyze", {"resume": candidate}))
            hits, total, misses = compare(item["expectedReadBack"], candidate)
        row = {"id": item["id"], "grade": item["qualityScore"], "layout": item["layout"], "libraryScore": lib_score, "libraryAts": lib_ats,
               "pageFit": page_fit, "fileScore": file_score, "fileAts": file_ats, "readBack": [hits, total], "misses": misses}
        rows.append(row)
        file = "not scored" if file_score is None else f"{file_score:>5}/{file_ats!s:<5}"
        lib = "" if SET else f"{lib_score!s:>5}/{lib_ats!s:<5}  {page_fit!s:10} "
        print(f"{item['id'][:28]:28} {row['grade']:>5}  {lib}{file:11}  {hits}/{total}")
    print("\nRead-back misses (expected vs what the importer read):")
    for row in rows:
        for miss in row["misses"]:
            print(f"  {row['id']}: {miss}")
    grades = [row["grade"] for row in rows]
    keys = ("libraryScore", "libraryAts", "fileScore", "fileAts")[2 if SET else 0:]
    summary = {key: spearman(grades, [row[key] for row in rows]) for key in keys}
    # Leaving not-scored files out can flatter the rank, so they are counted and also ranked lowest (conservative).
    summary["notScored"] = {key: sum(row[key] is None for row in rows) for key in keys}
    summary["conservative"] = {key: spearman(grades, [-1 if row[key] is None else row[key] for row in rows]) for key in keys}
    hits, total = sum(row["readBack"][0] for row in rows), sum(row["readBack"][1] for row in rows)
    summary["readBackFieldAccuracy"] = round(hits / total, 3)
    print("\nSpearman vs grade (scored files; not-scored ranked lowest):",
          ", ".join(f"{key} {summary[key]} ({summary['conservative'][key]}; {summary['notScored'][key]} not scored)" for key in keys))
    print(f"Read-back field accuracy: {hits}/{total} = {summary['readBackFieldAccuracy']:.1%}")
    if JSON_PATH:
        with open(JSON_PATH, "w") as handle:
            json.dump({"backend": BASE, "summary": summary, "rows": rows}, handle, indent=2)


if __name__ == "__main__":
    main()
