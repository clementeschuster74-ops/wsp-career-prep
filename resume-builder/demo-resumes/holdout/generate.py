"""Build the held-out calibration set from candidates.json in this folder (never used for tuning).

Every candidate uses a source layout the demo library does not have. Grades and expectedReadBack
(what a correct parser should read, from the spec) were fixed here before any scoring run. Reuses
the demo generator's flows and adds only what these layouts need. Writes the files and
manifest.json next to this script; needs macOS's Arial for the Google Docs-style file.

  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/holdout/generate.py
  python3 resume-builder/demo-resumes/calibrate.py <port> --set resume-builder/demo-resumes/holdout
"""
import json
import sys
from pathlib import Path

from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.shared import Mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import generate as base  # noqa: E402  (also puts reportlab in repeatable-bytes mode)

ARIAL = Path("/System/Library/Fonts/Supplemental")
for font, file in (("Arial", "Arial"), ("Arial-Bold", "Arial Bold"), ("Arial-Italic", "Arial Italic"), ("Arial-BoldItalic", "Arial Bold Italic")):
    pdfmetrics.registerFont(TTFont(font, ARIAL / f"{file}.ttf"))
base.FONTS["Arial"] = ("Arial", "Arial-Bold", "Arial-Italic", "Arial-BoldItalic")

LAYOUTS = {
    "latex-pdf": {"kind": "pdf", "font": "Times", "size": 10.5, "name_size": 22, "heading": "smallcaps", "entry": "jake", "words": True},
    "two-page-pdf": {"kind": "pdf", "font": "Times", "size": 11, "lead": 1.3, "margin": 54, "running_header": True},
    "uk-cv-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10, "page": (595, 842), "margin": 48, "contact": "labelled"},
    "gdocs-pdf": {"kind": "pdf", "font": "Arial", "size": 11, "name_size": 26, "margin": 72, "align": "left", "heading": "docs", "entry": "docs",
                  "bullet": "●", "glyph_font": "Arial"},
    "twocol-pdf": {"kind": "pdf", "font": "Helvetica", "size": 9.5, "columns": True},
    "functional-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10.5, "entry": "one-line"},
    "entry-table-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "entry": "cells"},
    "title-line-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "entry": "title-line"},
    "word-styles-docx": {"kind": "docx", "font": "Calibri", "size": 11, "entry": "styles", "a4": True},
}


class Pdf(base.PdfFlow):
    def __init__(self, canvas, opts, contact):
        super().__init__(canvas, opts)
        width, height = opts.get("page", (612, 792))
        margin = opts.get("margin", 43)
        self.right, self.top, self.y, self.contact = width - margin, height - margin, height - margin, contact

    def draw(self, x, text, font, size=None, align="left"):
        if not self.o.get("words"):
            return super().draw(x, text, font, size, align)
        # pdfTeX-style text layer: each word placed on its own, no space characters between them
        width, space = self.width(text, font, size), self.width(" ", font, size)
        x = {"right": self.right - width, "center": (self.left + self.right - width) / 2}.get(align, x)
        for word in text.split():
            super().draw(x, word, font, size)
            x += self.width(word, font, size) + space

    def line(self, height=None):
        pages = self.pages
        super().line(height)
        if self.pages > pages and self.o.get("running_header"):  # continuation pages repeat name and page number
            y, self.y = self.y, self.top
            self.draw(self.left, f"{self.contact['name']} | Page {self.pages}", self.italic, self.size - 1)
            self.y = y - self.lead * 1.5

    def header(self, name, parts):
        if self.o.get("contact") != "labelled":
            return super().header(name, parts)
        self.line(self.size)
        self.draw(self.left, "CURRICULUM VITAE", self.bold, self.size, "center")
        self.line(22)
        self.draw(self.left, name, self.bold, 18, "center")
        labels = [(label, self.contact[key]) for label, key in (("Address", "location"), ("Mobile", "phone"), ("Email", "email"), ("LinkedIn", "link"))
                  if self.contact[key]]
        for i in range(0, len(labels), 2):
            self.line(self.size * 1.4)
            for j, (label, value) in enumerate(labels[i:i + 2]):
                self.runs(self.left + j * (self.right - self.left) / 2, (f"{label}: ", self.bold), (value, self.regular))
        self.y -= 4

    def heading(self, section):
        style = self.o.get("heading")
        if style == "docs":  # Docs "Heading 2": larger bold text, no rule
            self.section = section
            self.y -= 8
            self.line(18)
            return self.draw(self.left, section["title"], self.bold, 14)
        if style != "smallcaps":
            return super().heading(section)
        # LaTeX \scshape look: a full-size capital, then smaller capitals, with a rule below
        self.section = section
        self.y -= 6
        self.line(self.size * 1.5)
        x = self.left
        for word in section["title"].split():
            for text, size in ((word[0], self.size + 2), (word[1:].upper(), self.size * 0.82)):
                self.c.setFont(self.regular, size)
                self.c.drawString(x, self.y, text)
                x += self.width(text, self.regular, size)
            x += self.width(" ", self.regular)
        self.c.setLineWidth(0.5)
        self.c.line(self.left, self.y - 3, self.right, self.y - 3)
        self.y -= 3

    def entry(self, entry, same_org):
        style, role, place = self.o.get("entry"), entry.get("role", entry.get("degree", "")), entry["location"]
        if style == "jake":  # \resumeSubheading: employer and dates, then title and place in italics
            lines = [([(entry["org"], self.bold)], entry["date"], self.regular), ([(role, self.italic)], place, self.italic)]
        elif style == "docs":  # employer, city; dates at a right tab; title below
            lines = [([(entry["org"], self.bold), (f", {place}" if place else "", self.regular)], entry["date"], self.regular), ([(role, self.italic)], "", None)]
        elif style == "one-line":
            lines = [([(f"{role}, {entry['org']}", self.bold), (f" — {place}" if place else "", self.regular)], entry["date"], self.regular)]
        else:
            return super().entry(entry, same_org)
        self.y -= 2
        for runs, right, font in lines:
            self.line()
            self.runs(self.left, *runs)
            if right:
                self.draw(self.left, right, font, align="right")


class Docx(base.DocxFlow):
    def __init__(self, opts):
        super().__init__(opts)
        if opts.get("a4"):
            section = self.doc.sections[0]
            section.page_width, section.page_height = Mm(210), Mm(297)
            self.text_width = section.page_width - section.left_margin - section.right_margin

    def header(self, name, parts):
        if self.o["entry"] != "styles":
            return super().header(name, parts)
        self.doc.add_paragraph(name, style="Title")
        self.p((" | ".join(parts), ""))

    def heading(self, section):
        if self.o["entry"] != "styles":
            return super().heading(section)
        self.section = section
        self.doc.add_paragraph(section["title"], style="Heading 1")

    def entry(self, entry, same_org):
        role, place, mode = entry.get("role", entry.get("degree", "")), entry["location"], self.o["entry"]
        if mode == "cells":  # one borderless two-cell table per entry: employer and title | place and dates
            left, right = self.doc.add_table(rows=1, cols=2).rows[0].cells
            self.p((entry["org"], "b"), target=left, before=4)
            self.p((role, "i"), target=left)
            self.p((place, ""), target=right, before=4, align=WD_ALIGN_PARAGRAPH.RIGHT)
            self.p((entry["date"], ""), target=right, align=WD_ALIGN_PARAGRAPH.RIGHT)
        elif mode == "title-line":
            self.p((role, "b"), (" | " + ", ".join(filter(None, (entry["org"], place))), ""), ("\t" + entry["date"], ""), tab=True, before=6)
        else:  # Word's own heading style for "Role, Employer"; dates and place below
            self.doc.add_paragraph(f"{role}, {entry['org']}", style="Heading 2")
            self.p((" | ".join(filter(None, (entry["date"], place))), "i"))


def render(candidate, path):
    opts, contact, sections = LAYOUTS[candidate["layout"]], candidate["contact"], candidate["sections"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = Docx(opts)
        flow.header(contact["name"], parts)
        base.write_body(flow, sections)
        return flow.finish(path)
    canvas = Canvas(str(path), pagesize=opts.get("page", (612, 792)))
    canvas.setTitle(f"{contact['name']} Resume")
    flow = Pdf(canvas, opts, contact)
    flow.header(contact["name"], parts)
    if opts.get("columns"):  # two equal columns under the header: left-marked sections, then the rest
        top, middle, right = flow.y, (flow.left + flow.right) / 2, flow.right
        flow.right = middle - 9
        base.write_body(flow, [section for section in sections if section.get("column") == "left"])
        flow.left, flow.right, flow.y = middle + 9, right, top
        sections = [section for section in sections if section.get("column") != "left"]
    base.write_body(flow, sections)
    return flow.finish(parts)


NOTE = ("Held-out calibration set: fictional candidates in layouts the 20 demo resumes do not use, never used to tune the parser "
        "or score. Grades follow the demo manifest's rubric and, with expectedReadBack, were fixed before the first scoring run.")


def main(here=HERE, layouts=LAYOUTS, render=render, note=NOTE):
    """Render every candidate in here/candidates.json and write here/manifest.json (later sets reuse this).
    candidates.json is a list, or {"rubric": ..., "candidates": [...]} (holdout4), whose rubric and each
    candidate's layoutGroup and qualityLevel are carried into the manifest."""
    data = json.loads((here / "candidates.json").read_text())
    candidates, head = (data["candidates"], {"rubric": data["rubric"]}) if isinstance(data, dict) else (data, {})
    manifest = []
    for n, candidate in enumerate(candidates, 1):
        filename = f"{n:02d}-{candidate['slug']}.{layouts[candidate['layout']]['kind']}"
        pages = render(candidate, here / filename)
        assert pages in (None, candidate["pageCount"]), f"{filename}: {pages} pages, expected {candidate['pageCount']}"
        manifest.append({"id": f"{here.name}-{n:02d}-{candidate['slug']}", "filename": filename, "person": candidate["contact"]["name"],
                         "financeRole": candidate["financeRole"], "template": candidate["template"], "layout": candidate["layout"],
                         **{key: candidate[key] for key in ("layoutGroup", "qualityLevel") if key in candidate}, "format": filename.rsplit(".", 1)[1], "qualityScore": candidate["grade"], "pageCount": candidate["pageCount"],
                         "intentionalIssues": candidate["intentionalIssues"], "expectedReadBack": base.expected_read_back(candidate),
                         "expectedAtsRisks": candidate["expectedAtsRisks"]})
    (here / "manifest.json").write_text(json.dumps({"note": note, **head, "resumes": manifest}, ensure_ascii=False, indent=2) + "\n")
    print(f"Wrote {len(manifest)} held-out resumes to {here.name}/")


if __name__ == "__main__":
    main()
