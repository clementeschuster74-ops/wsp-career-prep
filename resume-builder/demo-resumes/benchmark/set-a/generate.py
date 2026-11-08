"""Build benchmark set A (15 fictional IB resumes) from candidates.json in this folder.

Part of the 50-resume ATS-score benchmark (20 demo resumes + 30 new). Five strong, five average and five weak
resumes, grades fixed in candidates.json before any scoring run. Parsing traps are spread on purpose (contact in
a Word table, contact only in the Word header, a two-column table body, a two-column PDF around a strong
candidate, odd and reversed dates, all-caps nonstandard headings, a keyword-stuffed skills block, a two-page
resume), listed per resume in expectedAtsRisks. Reuses the held-out generators (holdout5 and, through it,
holdout4 down to the demo generator) and adds no new drawing code. Writes the files and manifest.json here.

  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/benchmark/set-a/generate.py
  python3 resume-builder/demo-resumes/calibrate.py <port> --set resume-builder/demo-resumes/benchmark/set-a
"""
import importlib.util
import json
from pathlib import Path

from reportlab.pdfgen.canvas import Canvas

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("holdout5_generate", HERE.parents[1] / "holdout5/generate.py")
holdout5 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(holdout5)
holdout4, holdout, base = holdout5.holdout4, holdout5.holdout, holdout5.base

LAYOUTS = {
    **{name: holdout5.LAYOUTS[name] for name in ("banker-pdf", "banker-docx", "firm-docx", "jake-pdf")},
    **{name: base.LAYOUTS[name] for name in ("dates-left-pdf", "plain-text-pdf", "paragraph-pdf")},
    **{name: holdout.LAYOUTS[name] for name in ("two-page-pdf",)},
    "twocol-pdf": {**holdout.LAYOUTS["twocol-pdf"], "entry": "stack"},  # narrow columns: employer, title, then place and dates on their own lines
    # Word layouts need an explicit entry style in the held-out Docx flows (the demo generator defaults to tabs)
    **{name: {**base.LAYOUTS[name], "entry": base.LAYOUTS[name].get("entry", "tabs")}
       for name in ("table-contact-docx", "header-contact-docx", "table-body-docx", "keyword-table-docx", "plain-docx", "mixed-format-docx")},
}


def render(candidate, path):
    opts, contact = LAYOUTS[candidate["layout"]], candidate["contact"]
    parts, sections = base.contact_parts(contact), candidate["sections"]
    if opts["kind"] == "docx":
        flow = holdout4.Docx(opts, contact)
    else:
        canvas = Canvas(str(path), pagesize=(612, 792))
        canvas.setTitle(f"{contact['name']} Resume")
        flow = holdout4.Pdf(canvas, opts, contact)
    flow.header(contact["name"], parts)
    if opts.get("columns"):  # two equal columns under the header: left-marked sections, then the rest
        top, middle, right = flow.y, (flow.left + flow.right) / 2, flow.right
        flow.right = middle - 9
        base.write_body(flow, [s for s in sections if s.get("column") == "left"])
        flow.left, flow.right, flow.y = middle + 9, right, top
        sections = [s for s in sections if s.get("column") != "left"]
    base.write_body(flow, sections)
    return flow.finish(path if opts["kind"] == "docx" else parts)


NOTE = ("Benchmark set A for the Resume Builder ATS score: 15 fictional investment banking resumes, five strong, five average and five weak, "
        "in layouts chosen to include parsing traps (see expectedAtsRisks). Grades are content-only, assigned like a first-round recruiter and "
        "fixed in candidates.json before any scoring run; expectedReadBack is what a perfect parser reads from the file as written.")

if __name__ == "__main__":
    for candidate in json.loads((HERE / "candidates.json").read_text())["candidates"]:
        assert candidate["expectedReadBack"] == base.expected_read_back(candidate), f"{candidate['slug']}: expectedReadBack differs from the spec"
    holdout.main(HERE, LAYOUTS, render, NOTE)
    manifest = json.loads((HERE / "manifest.json").read_text())
    for resume in manifest["resumes"]:
        resume["id"] = resume["id"].replace("set-a-", "bench-a-", 1)
    (HERE / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
