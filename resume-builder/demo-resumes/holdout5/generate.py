"""Build the fifth held-out calibration set from candidates.json in this folder (never used for tuning).

Written blind: neither the parser nor the scorer was read or run while these files were made. Four
layouts that no earlier set uses: a Canva-style PDF with the sidebar on the RIGHT (group A), a Word CV
whose sections are gridded tables with a column-label header row (group B), a cover-style PDF with a
profile box and a Selected Transactions table before the experience (group C), and a fully centered
PDF (group D). Groups A-C each hold a strong, a mid and a weak resume; group D one strong resume.
Grades and the rubric were fixed in candidates.json before any rendering or scoring; expectedReadBack
comes from each candidate's spec. Reuses holdout/generate.py (and through it the demo generator) and
adds only these layouts. Writes the files and manifest.json next to this script; needs macOS's fonts.

  DEMO_RESUMES=<resume-builder/demo-resumes> .workspace-runtime/python/bin/python -I -B <this folder>/generate.py
(DEMO_RESUMES defaults to this folder's parent, i.e. when the set lives at demo-resumes/holdout5.)
"""
import importlib.util
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True  # never leave __pycache__ next to the imported generators
from docx.enum.text import WD_ALIGN_PARAGRAPH  # noqa: E402
from docx.oxml import OxmlElement  # noqa: E402
from docx.oxml.ns import qn  # noqa: E402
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
for family in ("Trebuchet MS", "Georgia"):
    names = (family, f"{family}-Bold", f"{family}-Italic", f"{family}-BoldItalic")
    for name, file in zip(names, (family, f"{family} Bold", f"{family} Italic", f"{family} Bold Italic")):
        pdfmetrics.registerFont(TTFont(name, SUPPLEMENTAL / f"{file}.ttf"))
    base.FONTS[family] = names

LAYOUTS = {
    "sidebar-right-pdf": {"kind": "pdf", "font": "Trebuchet MS", "size": 9.5, "lead": 1.28, "margin": 34, "header": "sidebar",
                          "heading": "accent", "entry": "badge", "split": 396},
    "role-table-docx": {"kind": "docx", "font": "Calibri", "size": 10, "entry": "role-table",
                        "columns": ["Period", "Organisation", "Position", "Location"]},
    "cover-summary-pdf": {"kind": "pdf", "font": "Arial", "size": 10, "lead": 1.28, "margin": 44, "header": "split", "heading": "block",
                          "entry": "firm-caps", "summary_box": True, "running_header": True},
    "centered-pdf": {"kind": "pdf", "font": "Georgia", "size": 9.5, "lead": 1.25, "margin": 44, "header": "centered", "heading": "flanked",
                     "entry": "centered"},
}
ACCENT, GREY, SHADE, TRACK = (0.11, 0.42, 0.45), (0.42, 0.42, 0.42), (0.92, 0.95, 0.95), (0.82, 0.86, 0.86)
TABLE_WIDTHS = (0.11, 0.45, 0.11, 0.33)  # Year | Transaction | Value | Role
GRID_WIDTHS = (0.2, 0.3, 0.32, 0.18)  # Period | Organisation | Position | Location


class Pdf(holdout.Pdf):
    headline = None

    def colored(self, color, x, text, font, size=None, align="left"):
        self.c.setFillColorRGB(*color)
        self.draw(x, text, font, size, align)
        self.c.setFillColorRGB(0, 0, 0)

    def header(self, name, parts):
        style = self.o.get("header")
        if style == "sidebar":  # main column top: large name and an accent headline; contact sits in the sidebar
            self.line(26)
            self.draw(self.left, name, self.bold, 24)
            if self.headline:
                self.line(16)
                self.colored(ACCENT, self.left, self.headline, self.regular, self.size + 2)
            self.y -= 4
        elif style == "split":  # name and headline at the left, contact stacked at the right
            top = self.y
            self.line(24)
            self.draw(self.left, name, self.bold, 22)
            if self.headline:
                self.line(16)
                self.colored(GREY, self.left, self.headline, self.italic, self.size + 1.5)
            left_end, self.y = self.y, top
            for part in parts:
                self.line(self.size * 1.3)
                self.draw(self.left, part, self.regular, self.size - 0.5, "right")
            self.y = min(self.y, left_end) - 7
            self.c.setStrokeColorRGB(*ACCENT)
            self.c.setLineWidth(1.4)
            self.c.line(self.left, self.y, self.right, self.y)
            self.c.setStrokeColorRGB(0, 0, 0)
            self.y -= 2
        elif style == "centered":
            self.line(24)
            self.draw(self.left, name, self.bold, 21, "center")
            self.line(self.size * 1.5)
            self.draw(self.left, "  ·  ".join(parts), self.regular, self.size - 0.5, "center")
            self.y -= 2
        else:
            super().header(name, parts)

    def heading(self, section):
        style = self.o.get("heading")
        if section.get("heading") is False:  # entries follow the previous block with no title above them
            self.section = section
            self.y -= 8
            return
        if style not in ("accent", "sidebar", "block", "flanked"):
            return super().heading(section)
        self.section = section
        title = section["title"].upper()
        self.y -= 9 if style != "sidebar" else 11
        self.line(self.size * 1.35)
        if style == "flanked":  # ——— TITLE ———
            width = self.width(title, self.bold, self.size + 0.5)
            middle = (self.left + self.right) / 2
            self.draw(self.left, title, self.bold, self.size + 0.5, "center")
            self.c.setLineWidth(0.6)
            for start, end in ((self.left, middle - width / 2 - 8), (middle + width / 2 + 8, self.right)):
                self.c.line(start, self.y + 3, end, self.y + 3)
        elif style == "block":  # a small accent block, the title, a hairline to the margin
            self.c.setFillColorRGB(*ACCENT)
            self.c.rect(self.left, self.y - 1, 4, self.size + 1, stroke=0, fill=1)
            self.colored(ACCENT, self.left + 9, title, self.bold, self.size + 0.5)
            self.c.setStrokeColorRGB(*TRACK)
            self.c.setLineWidth(0.6)
            self.c.line(self.left + 14 + self.width(title, self.bold, self.size + 0.5), self.y + 3, self.right, self.y + 3)
            self.c.setStrokeColorRGB(0, 0, 0)
        else:  # accent: title in the accent color with a short accent underline
            self.colored(ACCENT, self.left, title, self.bold, self.size + (1.5 if style == "accent" else 0.5))
            self.c.setStrokeColorRGB(*ACCENT)
            self.c.setLineWidth(1.6)
            self.c.line(self.left, self.y - 4, self.left + 28, self.y - 4)
            self.c.setStrokeColorRGB(0, 0, 0)
            self.y -= 5
        self.y -= 2
        if "table" in section:
            self.table(section["table"])
        for label, level in section.get("bars", []):
            self.bar(label, level)

    def table(self, spec):
        """Selected Transactions: a shaded header row, wrapped cells, hairlines between rows."""
        span = self.right - self.left
        xs = [self.left + span * sum(TABLE_WIDTHS[:i]) for i in range(len(TABLE_WIDTHS))]
        for index, cells in enumerate([spec["columns"], *spec["rows"]]):
            font = self.bold if index == 0 else self.regular
            wrapped = [self.wrap(text, font, span * width - 6) for text, width in zip(cells, TABLE_WIDTHS)]
            height, top = max(map(len, wrapped)) * self.lead, self.y
            if index == 0:
                self.c.setFillColorRGB(*SHADE)
                self.c.rect(self.left, top - height - 3, span, height + 3, stroke=0, fill=1)
                self.c.setFillColorRGB(0, 0, 0)
            for n in range(max(map(len, wrapped))):
                self.line()
                for x, lines in zip(xs, wrapped):
                    if n < len(lines):
                        self.draw(x + 3, lines[n], font)
            self.y -= 3
            self.c.setStrokeColorRGB(*TRACK)
            self.c.setLineWidth(0.5)
            self.c.line(self.left, self.y, self.right, self.y)
            self.c.setStrokeColorRGB(0, 0, 0)

    def bar(self, label, level):
        """A self-rated skill: the label, then a drawn bar that carries no text."""
        self.line()
        self.draw(self.left, label, self.regular)
        self.y -= 6
        width = self.right - self.left
        self.c.setFillColorRGB(*TRACK)
        self.c.roundRect(self.left, self.y - 1, width, 4, 2, stroke=0, fill=1)
        self.c.setFillColorRGB(*ACCENT)
        self.c.roundRect(self.left, self.y - 1, width * level / 5, 4, 2, stroke=0, fill=1)
        self.c.setFillColorRGB(0, 0, 0)
        self.y -= 2

    def entry(self, entry, same_org):
        style, role, place, date = self.o.get("entry"), entry.get("role", entry.get("degree", "")), entry["location"], entry["date"]
        if style == "badge":  # title, dates in a drawn badge at the right; employer | city in the accent color below
            self.y -= 5
            self.line(self.lead * 1.05)
            self.draw(self.left, role, self.bold, self.size + 0.5)
            badge = self.width(date, self.regular, self.size - 1) + 10
            assert self.width(role, self.bold, self.size + 0.5) + badge + 8 < self.right - self.left, f"{entry['org']}: title runs into the badge"
            self.c.setFillColorRGB(*SHADE)
            self.c.roundRect(self.right - badge, self.y - 3, badge, self.size + 3, 5, stroke=0, fill=1)
            self.c.setFillColorRGB(*ACCENT)
            self.c.setFont(self.regular, self.size - 1)
            self.c.drawString(self.right - badge + 5, self.y, date)
            self.c.setFillColorRGB(0, 0, 0)
            self.line()
            self.colored(ACCENT, self.left, entry["org"], self.bold)
            if place:
                self.colored(GREY, self.left + self.width(entry["org"], self.bold), f"  |  {place}", self.regular)
        elif style == "firm-caps":  # FIRM | City once per firm; title with dates at the right margin
            if not same_org:
                self.y -= 4
                self.line()
                self.runs(self.left, (entry["org"].upper(), self.bold), (f"  |  {place}" if place else "", self.regular))
            self.line()
            self.draw(self.left, role, self.italic)
            self.draw(self.left, date, self.regular, align="right")
        elif style == "centered":  # employer / title | city / dates, each line centered
            self.y -= 5
            self.line()
            self.draw(self.left, entry["org"], self.bold, self.size + 0.5, "center")
            self.line()
            self.draw(self.left, " | ".join(filter(None, (role, place))), self.italic, align="center")
            self.line()
            self.c.setFillColorRGB(*GREY)
            self.draw(self.left, date, self.regular, self.size - 0.5, "center")
            self.c.setFillColorRGB(0, 0, 0)
            self.y -= 1
        else:
            super().entry(entry, same_org)

    def row(self, label, value):
        if self.o.get("summary_box") and self.section.get("key") == "summary":  # profile text in a shaded box
            lines = self.wrap(value, self.regular, self.right - self.left - 16)
            self.c.setFillColorRGB(*SHADE)
            self.c.rect(self.left, self.y - len(lines) * self.lead - 8, self.right - self.left, len(lines) * self.lead + 6, stroke=0, fill=1)
            self.c.setFillColorRGB(0, 0, 0)
            for line in lines:
                self.line()
                self.draw(self.left + 8, line, self.regular)
            self.y -= 8
            return None
        if self.o.get("stack_rows") and label:  # sidebar: the label on its own line, the value below
            self.y -= 3
            self.line()
            self.draw(self.left, label, self.bold)
            label = ""
        return super().row(label, value)

    def contact_block(self, contact):
        """Sidebar contact list: a drawn icon (no glyph in the text layer) before each item."""
        for key in ("location", "phone", "email", "link"):
            if not contact[key]:
                continue
            self.line(self.lead * 1.25)
            x, y = self.left + 5, self.y + 3
            assert self.width(contact[key], self.regular, self.size - 1) < self.right - self.left - 15, f"{contact[key]} overflows the sidebar"
            self.c.setFillColorRGB(*ACCENT)
            self.c.circle(x, y, 5, stroke=0, fill=1)
            self.c.setFillColorRGB(1, 1, 1)
            if key == "location":
                self.c.circle(x, y + 0.5, 1.8, stroke=0, fill=1)
            elif key == "phone":
                self.c.roundRect(x - 1.5, y - 3, 3, 6, 0.8, stroke=0, fill=1)
            elif key == "email":
                self.c.rect(x - 3, y - 2, 6, 4, stroke=0, fill=1)
            else:
                self.c.circle(x - 1.3, y, 1.4, stroke=0, fill=1)
                self.c.circle(x + 1.3, y, 1.4, stroke=0, fill=1)
            self.c.setFillColorRGB(0, 0, 0)
            self.draw(self.left + 15, contact[key], self.regular, self.size - 1)


class Docx(holdout.Docx):
    """Each section a gridded table: a shaded header row of column labels, one row per entry, then a merged row of details."""

    def __init__(self, opts):
        super().__init__(opts)
        self.grid = self.pairs = self.detail = None

    def header(self, name, parts):
        self.p((name, "b"), size=18)
        self.p((" | ".join(parts), "")).paragraph_format.space_after = Pt(4)

    def heading(self, section):
        self.section, self.font, self.target, self.grid, self.pairs = section, None, self.doc, None, None
        par = self.p((section["title"].upper(), "b"), before=10)
        par.paragraph_format.space_after = Pt(3)
        par._p.get_or_add_pPr().insert_element_before(shading(), "w:tabs", "w:spacing", "w:ind", "w:jc", "w:rPr")
        if section.get("entries"):
            self.grid = self.add_grid(4, GRID_WIDTHS)
            for cell, label in zip(self.grid.rows[0].cells, section.get("columns") or self.o["columns"]):
                self.p((label, "b"), target=cell)
                cell._tc.get_or_add_tcPr().append(shading())

    def add_grid(self, cols, widths):
        table = self.doc.add_table(rows=1, cols=cols)
        table.style, table.autofit = self.doc.styles["Table Grid"], False
        for column, cell, share in zip(table.columns, table.rows[0].cells, widths):
            column.width = cell.width = int(self.text_width * share)
        return table

    def entry(self, entry, same_org):
        row = self.grid.add_row()
        values = (entry["date"], entry["org"], entry.get("role", entry.get("degree", "")), entry["location"])
        for cell, value, fmt, share in zip(row.cells, values, ("", "b", "i", ""), GRID_WIDTHS):
            cell.width = int(self.text_width * share)
            self.p((value, fmt), target=cell)
        self.detail = None

    def detail_cell(self):
        if self.detail is None:  # GPA, details and bullets share one merged row below the entry
            cells = self.grid.add_row().cells
            self.detail = cells[0].merge(cells[-1])
        self.target = self.detail

    def bullet(self, text, level=0):
        self.detail_cell()
        super().bullet(text, level)

    def row(self, label, value):
        if self.grid is not None:
            self.detail_cell()
            return super().row(label, value)
        if not label:
            return self.p((value, ""))
        if self.pairs is None:
            self.pairs = self.add_grid(2, (0.18, 0.82))
            cells = self.pairs.rows[0].cells
        else:
            cells = self.pairs.add_row().cells
        for cell, text, fmt, share in zip(cells, (label, value), ("b", ""), (0.18, 0.82)):
            cell.width = int(self.text_width * share)
            self.p((text, fmt), target=cell)


def shading(fill="DCE6E8"):
    shd = OxmlElement("w:shd")
    for key, value in (("val", "clear"), ("color", "auto"), ("fill", fill)):
        shd.set(qn(f"w:{key}"), value)
    return shd


def render(candidate, path):
    opts, contact, sections = {**LAYOUTS[candidate["layout"]], **candidate.get("options", {})}, candidate["contact"], candidate["sections"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = Docx(opts)
        flow.header(contact["name"], parts)
        base.write_body(flow, sections)
        return flow.finish(path)
    canvas = Canvas(str(path), pagesize=(612, 792))
    canvas.setTitle(f"{contact['name']} Resume")
    flow = Pdf(canvas, opts, contact)
    flow.headline = candidate.get("headline")
    if opts.get("split"):  # shaded sidebar on the right; the main column is drawn first, then the sidebar
        split = opts["split"]
        canvas.setFillColorRGB(*SHADE)
        canvas.rect(split, 0, 612 - split, 792, stroke=0, fill=1)
        canvas.setFillColorRGB(0, 0, 0)
        flow.right = split - 22
        flow.header(contact["name"], parts)
        base.write_body(flow, [section for section in sections if not section.get("sidebar")])
        assert flow.pages == 1, f"{contact['name']}: the main column runs past page 1"
        flow.left, flow.right, flow.y = split + 16, 612 - 20, flow.top - 8
        flow.o = {**opts, "heading": "sidebar", "entry": "stack", "stack_rows": True}
        flow.heading({"title": "Contact"})
        flow.contact_block(contact)
        base.write_body(flow, [section for section in sections if section.get("sidebar")])
    else:
        flow.header(contact["name"], parts)
        base.write_body(flow, sections)
    return flow.finish(parts)


NOTE = ("Fifth held-out calibration set, written blind (the parser and scorer were neither read nor run while it was made) and never used to "
        "tune them. Four layouts no earlier set uses: groups A (right-sidebar Canva-style PDF), B (Word CV of gridded tables with a column-label "
        "header row) and C (cover-style PDF with a profile box and a Selected Transactions table) each hold a strong, a mid and a weak resume; "
        "group D (fully centered PDF) holds one strong resume. The rubric and grades were fixed in candidates.json before the files were rendered.")

if __name__ == "__main__":
    holdout.main(HERE, LAYOUTS, render, NOTE)
