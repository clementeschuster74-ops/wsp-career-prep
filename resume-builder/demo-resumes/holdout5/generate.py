"""Build the fifth held-out calibration set from candidates.json in this folder (never used for tuning).

Content quality, not layout or parsing, drives the rank here: four triplets (layoutGroup A-D), each
three different candidates at one career stage in one shared, ordinary layout, at a strong, a mid
and a weak level. A is a junior targeting an IB summer analyst role, B a 2-3 year banker or
consultant targeting PE, C a lateral into corporate finance or equity research, D a new-grad
software engineer (judged as SWE, not finance). Mid resumes carry exactly one planted typo, weak
ones three or four, strong ones none; candidates.json lists them in plannedTypos, and this script
checks each appears verbatim in the extracted text. The rubric (holdout4's criteria and anchors)
and the grades were written in candidates.json before any scoring run. Reuses holdout4/generate.py
(and through it the earlier sets and the demo generator) and adds no new drawing code. Writes the
files and manifest.json next to this script.

  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/holdout5/generate.py
  python3 resume-builder/demo-resumes/calibrate.py <port> --set resume-builder/demo-resumes/holdout5
"""
import importlib.util
import json
from pathlib import Path

import docx
import pdfplumber
from reportlab.pdfgen.canvas import Canvas

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("holdout4_generate", HERE.parent / "holdout4/generate.py")
holdout4 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(holdout4)
holdout, base = holdout4.holdout, holdout4.base

LAYOUTS = {
    "banker-docx": {"kind": "docx", "font": "Garamond", "size": 10.5, "entry": "tabs"},
    "banker-pdf": {"kind": "pdf", "font": "Times", "size": 10.5},
    "firm-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "margin": 0.7, "align": "left", "entry": "firm"},
    "jake-pdf": {"kind": "pdf", "font": "Times", "size": 10.5, "name_size": 20, "margin": 40, "entry": "jake"},
}


def render(candidate, path):
    opts, contact = LAYOUTS[candidate["layout"]], candidate["contact"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = holdout4.Docx(opts, contact)
    else:
        canvas = Canvas(str(path), pagesize=(612, 792))
        canvas.setTitle(f"{contact['name']} Resume")
        flow = holdout4.Pdf(canvas, opts, contact)
    flow.header(contact["name"], parts)
    base.write_body(flow, candidate["sections"])
    return flow.finish(path if opts["kind"] == "docx" else parts)


def text_of(path):
    if path.suffix == ".pdf":
        with pdfplumber.open(path) as pdf:
            return "\n".join(page.extract_text() for page in pdf.pages)
    document = docx.Document(path)
    return "\n".join(p.text for p in document.paragraphs)


NOTE = ("Fifth held-out calibration set, never used to tune the parser or score: content quality, not layout or parsing, drives the rank. "
        "Four ordinary layouts (layoutGroup A-D, two PDF and two DOCX) each hold a strong, a mid and a weak resume for different candidates "
        "at the same career stage; group D is a new-grad software engineer judged as software engineering. Mid resumes have exactly one "
        "planted typo, weak ones three or four, strong ones none (plannedTypos). The rubric and grades were written in candidates.json "
        "before the first scoring run.")

if __name__ == "__main__":
    holdout.main(HERE, LAYOUTS, render, NOTE)
    candidates = json.loads((HERE / "candidates.json").read_text())["candidates"]
    manifest = json.loads((HERE / "manifest.json").read_text())
    every_typo = {typo["word"] for candidate in candidates for typo in candidate["plannedTypos"]}
    for resume, candidate in zip(manifest["resumes"], candidates):
        resume |= {"field": candidate["field"], "plannedTypos": candidate["plannedTypos"]}
        text, planted = text_of(HERE / resume["filename"]), {typo["word"] for typo in candidate["plannedTypos"]}
        assert {word for word in every_typo if word in text} == planted, f"{resume['filename']}: planted typos differ from the text"
        assert len(planted) in {"strong": {0}, "mid": {1}, "weak": {3, 4}}[candidate["qualityLevel"]], f"{resume['filename']}: typo count"
    order = ["id", "filename", "person", "financeRole", "field", "template", "layout", "layoutGroup", "qualityLevel", "format", "qualityScore",
             "pageCount", "intentionalIssues", "plannedTypos", "expectedReadBack", "expectedAtsRisks"]
    manifest["resumes"] = [{key: resume[key] for key in order} for resume in manifest["resumes"]]
    (HERE / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    print("Planted typos found verbatim; strong files contain none.")
