"""Build the sixth held-out calibration set from candidates.json in this folder (never used for tuning).

Written blind: neither the parser nor the scorer was read or run while these files were made. Four
layouts that no earlier set uses: a PDF that stacks employer, title and dates on three lines under
rules drawn ABOVE the section titles (group A), a hybrid Word resume grouped by function rather than
employer, with small-caps headings and dates in parentheses (group B), a Google Docs .docx export with
the name and contact in a borderless header table and underlined headings (group C), and a Word-to-PDF
resume with numbered section titles and dot leaders drawn as text (group D). Groups A-C each hold a
strong, a mid and a weak resume; group D one more. Grades and the rubric were fixed in candidates.json
before any rendering; expectedReadBack comes from each candidate's spec. Reuses holdout/generate.py
(and through it the demo generator) and adds only these layouts. Writes the files and manifest.json
next to this script; needs macOS's Verdana and Times New Roman.

  DEMO_RESUMES=<resume-builder/demo-resumes> .workspace-runtime/python/bin/python -I -B <this folder>/generate.py
(DEMO_RESUMES defaults to this folder's parent, i.e. when the set lives at demo-resumes/holdout6.)
"""
import importlib.util
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True  # never leave __pycache__ next to the imported generators
from docx.enum.text import WD_ALIGN_PARAGRAPH  # noqa: E402
from docx.shared import Pt  # noqa: E402
from reportlab.pdfbase import pdfmetrics  # noqa: E402
from reportlab.pdfbase.ttfonts import TTFont  # noqa: E402
from reportlab.pdfgen.canvas import Canvas  # noqa: E402

HERE = Path(__file__).resolve().parent
DEMO = Path(os.environ.get("DEMO_RESUMES", HERE.parent))
_spec = importlib.util.spec_from_file_location("holdout_generate", DEMO / "holdout/generate.py")
holdout = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(holdout)
base = holdout.base

SUPPLEMENTAL = Path("/System/Library/Fonts/Supplemental")
for family in ("Verdana", "Times New Roman"):
    names = (family, f"{family}-Bold", f"{family}-Italic", f"{family}-BoldItalic")
    for name, file in zip(names, (family, f"{family} Bold", f"{family} Italic", f"{family} Bold Italic")):
        pdfmetrics.registerFont(TTFont(name, SUPPLEMENTAL / f"{file}.ttf"))
    base.FONTS[family] = names

LAYOUTS = {
    "stacked-lines-pdf": {"kind": "pdf", "font": "Verdana", "size": 9.5, "lead": 1.36, "margin": 46, "header": "two-line", "heading": "overrule",
                          "entry": "stacked"},
    "function-grouped-docx": {"kind": "docx", "font": "Cambria", "size": 10.5, "margin": 0.7, "entry": "paren-dates"},
    "gdocs-header-table-docx": {"kind": "docx", "font": "Arial", "size": 10, "margin": 0.7, "entry": "gdocs"},
    "dot-leader-pdf": {"kind": "pdf", "font": "Times New Roman", "size": 10.5, "lead": 1.22, "margin": 50, "heading": "numbered", "entry": "leader"},
}
GREY = (0.4, 0.4, 0.4)


class Pdf(holdout.Pdf):
    numbered = 0

    def header(self, name, parts):
        if self.o.get("header") != "two-line":
            return super().header(name, parts)
        self.line(22)
        self.draw(self.left, name, self.bold, 20)
        for group in (parts[:2], parts[2:]):  # city | phone, then email | link
            if group:
                self.line(self.size * 1.45)
                self.draw(self.left, "  |  ".join(group), self.regular)
        self.y -= 2

    def heading(self, section):
        style = self.o.get("heading")
        if style not in ("overrule", "numbered"):
            return super().heading(section)
        self.section = section
        if style == "overrule":  # full-width rule, then the title below it
            self.y -= 10
            self.c.setLineWidth(0.8)
            self.c.line(self.left, self.y, self.right, self.y)
            self.line(self.size * 1.7)
            self.draw(self.left, section["title"], self.bold, self.size + 1.5)
            self.y -= 2
        else:  # "1.  Education": a number the document adds, no rule
            self.numbered += 1
            self.y -= 8
            self.line(self.size * 1.4)
            self.draw(self.left, f"{self.numbered}.  {section['title']}", self.bold, self.size + 1)
            self.y -= 1

    def entry(self, entry, same_org):
        style, role, place, date = self.o.get("entry"), entry.get("role", entry.get("degree", "")), entry["location"], entry["date"]
        if style == "stacked":  # employer, city / title / dates, each on its own line
            self.y -= 4
            self.line()
            self.runs(self.left, (entry["org"], self.bold), (f", {place}" if place else "", self.regular))
            self.line()
            self.draw(self.left, role, self.italic)
            self.line()
            self.c.setFillColorRGB(*GREY)
            self.draw(self.left, date, self.regular, self.size - 0.5)
            self.c.setFillColorRGB(0, 0, 0)
        elif style == "leader":  # Employer, City . . . . . dates  (Word tab leader exported as text dots)
            self.y -= 3
            self.line()
            left = [(entry["org"], self.bold), (f", {place}" if place else "", self.regular)]
            self.runs(self.left, *left)
            start = self.left + sum(self.width(text, font) for text, font in left) + 5
            end = self.right - self.width(date, self.regular) - 5
            dots = int((end - start) / self.width(" .", self.regular))
            assert dots > 3, f"{entry['org']}: no room for the leader"
            self.draw(end - self.width(" ." * dots, self.regular), " ." * dots, self.regular)
            self.draw(self.left, date, self.regular, align="right")
            self.line()
            self.draw(self.left, role, self.italic)
        else:
            super().entry(entry, same_org)


class Docx(holdout.Docx):
    def header(self, name, parts):
        if self.o["entry"] == "paren-dates":  # name at the left, one contact line split by bullets
            self.p((name, "b"), size=18)
            self.p(("  •  ".join(parts), "")).paragraph_format.space_after = Pt(6)
            return
        # Google Docs header: a borderless 1x2 table, name at the left, contact stacked right-aligned at the right
        left, right = self.doc.add_table(rows=1, cols=2).rows[0].cells
        for cell, share in ((left, 0.55), (right, 0.45)):
            cell.width = int(self.text_width * share)
        self.p((name, "b"), size=22, target=left)
        for part in parts:
            self.p((part, ""), size=9.5, target=right, align=WD_ALIGN_PARAGRAPH.RIGHT)

    def heading(self, section):
        self.section, self.font, self.target = section, None, self.doc
        if section.get("heading") is False:  # entries follow the previous block with no title above them
            return
        if self.o["entry"] == "paren-dates":  # Word small caps: displayed in capitals, stored in mixed case
            par = self.p((section["title"], "b"), size=12, before=10)
            par.runs[0].font.small_caps = True
        else:  # Docs: bold, underlined, no rule
            par = self.p((section["title"], "bu"), size=11.5, before=10)
        par.paragraph_format.space_after = Pt(2)

    def entry(self, entry, same_org):
        role, place, date = entry.get("role", entry.get("degree", "")), entry["location"], entry["date"]
        if self.o["entry"] == "paren-dates":
            self.p((entry["org"], "b"), (f", {place}" if place else "", ""), before=5)
            self.p((role, "i"), (f" ({date})" if date else "", ""))
        else:
            self.p((entry["org"], "b"), (f" — {place}" if place else "", ""), ("\t" + date, ""), tab=True, before=5)
            self.p((role, "i"))


def render(candidate, path):
    opts, contact, sections = LAYOUTS[candidate["layout"]], candidate["contact"], candidate["sections"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = Docx(opts)
        flow.header(contact["name"], parts)
        base.write_body(flow, sections)
        return flow.finish(path)
    canvas = Canvas(str(path), pagesize=(612, 792))
    canvas.setTitle(f"{contact['name']} Resume")
    flow = Pdf(canvas, opts, contact)
    flow.header(contact["name"], parts)
    base.write_body(flow, sections)
    return flow.finish(parts)


NOTE = ("Sixth held-out calibration set, written blind (the parser and scorer were neither read nor run while it was made) and never used to "
        "tune them. Four layouts no earlier set uses: groups A (PDF stacking employer, title and dates on three lines under rules drawn above the "
        "section titles), B (hybrid Word resume grouped by function, not employer, with small-caps headings and dates in parentheses) and C "
        "(Google Docs .docx export with a borderless header table and underlined headings) each hold a strong, a mid and a weak resume; group D "
        "(Word-to-PDF with numbered section titles and dot leaders drawn as text) holds one more. The rubric and grades were fixed in "
        "candidates.json before the files were rendered.")

if __name__ == "__main__":
    holdout.main(HERE, LAYOUTS, render, NOTE)
