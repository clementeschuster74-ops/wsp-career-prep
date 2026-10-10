"""Build the fourth held-out calibration set from candidates.json in this folder (never used for tuning).

Quality, not layout, drives the rank here: three ordinary finance layouts (layoutGroup A, B, C), each
holding a strong, a mid and a weak resume for different candidates at the same career stage; group C
adds an off-target one. The rubric, grades and expectedReadBack were committed in candidates.json
before any scoring run; the generator checks each expectedReadBack against the candidate's spec.
Reuses holdout3/generate.py (and through it the earlier sets and the demo generator) and adds only
the three entry styles. Writes the files and manifest.json next to this script; needs macOS's Arial.

  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/holdout4/generate.py
  python3 resume-builder/demo-resumes/calibrate.py <port> --set resume-builder/demo-resumes/holdout4
"""
import importlib.util
import json
from pathlib import Path

from reportlab.pdfgen.canvas import Canvas

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("holdout3_generate", HERE.parent / "holdout3/generate.py")
holdout3 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(holdout3)
holdout, base = holdout3.holdout, holdout3.base

LAYOUTS = {
    "org-dates-docx": {"kind": "docx", "font": "Book Antiqua", "size": 10.5, "entry": "org-dates"},
    "one-line-pdf": {"kind": "pdf", "font": "Times", "size": 10.5, "margin": 40, "entry": "org-line"},
    "title-first-pdf": {"kind": "pdf", "font": "Arial", "size": 10, "margin": 46, "align": "left", "entry": "title-first"},
}


class Pdf(holdout3.Pdf):
    """Adds one-line entries ("Employer, City — Title", dates at the right margin) and title-first entries."""

    def entry(self, entry, same_org):
        style, role, place = self.o.get("entry"), entry.get("role", entry.get("degree", "")), entry["location"]
        if style == "org-line":  # a later title at the same firm gets a line of its own
            runs = [(role, self.italic)] if same_org else [(entry["org"], self.bold), (f", {place}" if place else "", self.regular), (" — ", self.regular),
                                                           (role, self.italic)]
            lines = [(runs, entry["date"])]
        elif style == "title-first":  # title and dates, then "Employer, City" in italics
            lines = [([(role, self.bold)], entry["date"]), ([(", ".join(filter(None, (entry["org"], place))), self.italic)], "")]
        else:
            return super().entry(entry, same_org)
        self.y -= 2
        for runs, date in lines:
            self.line()
            self.runs(self.left, *runs)
            room = self.right - self.left - sum(self.width(text, font) for text, font in runs)
            assert self.width(date, self.regular) + 12 < room, f"{entry['org']}: the entry line runs into its dates"
            self.draw(self.left, date, self.regular, align="right")


class Docx(holdout3.Docx):
    """Adds employer with dates at a right tab, then title with the city at a right tab."""

    def entry(self, entry, same_org):
        if self.o["entry"] != "org-dates":
            return super().entry(entry, same_org)
        role = entry.get("role", entry.get("degree", ""))
        for (text, fmt), right, before in (((entry["org"], "b"), entry["date"], 4), ((role, "i"), entry["location"], 0)):
            self.p((text, fmt), *([("\t" + right, "")] if right else []), tab=True, before=before)


def render(candidate, path):
    opts, contact = LAYOUTS[candidate["layout"]], candidate["contact"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = Docx(opts, contact)
    else:
        canvas = Canvas(str(path), pagesize=(612, 792))
        canvas.setTitle(f"{contact['name']} Resume")
        flow = Pdf(canvas, opts, contact)
    flow.header(contact["name"], parts)
    base.write_body(flow, candidate["sections"])
    return flow.finish(path if opts["kind"] == "docx" else parts)


NOTE = ("Fourth held-out calibration set, never used to tune the parser or score: quality, not layout, drives the rank. Three ordinary finance "
        "layouts (layoutGroup A, B, C) each hold a strong, a mid and a weak resume for candidates at the same career stage; group C adds an "
        "off-target one. The rubric, grades and expectedReadBack were committed in candidates.json before the first scoring run.")

if __name__ == "__main__":
    for candidate in json.loads((HERE / "candidates.json").read_text())["candidates"]:
        assert candidate["expectedReadBack"] == base.expected_read_back(candidate), f"{candidate['slug']}: expectedReadBack differs from the spec"
    holdout.main(HERE, LAYOUTS, render, NOTE)
