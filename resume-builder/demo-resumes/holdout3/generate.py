"""Build the third held-out calibration set from candidates.json in this folder (never used for tuning).

Eight fictional candidates in layouts finance candidates commonly send that the demos, holdout/ and
holdout2/ do not cover. Grades and expectedReadBack were fixed in candidates.json and committed before
any scoring run; the generator checks each expectedReadBack against the candidate's spec. Reuses
holdout2/generate.py (and through it holdout/ and the demo generator) and adds only what these layouts
need. Writes the files and manifest.json next to this script; needs macOS's Arial.

  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/holdout3/generate.py
  python3 resume-builder/demo-resumes/calibrate.py <port> --set resume-builder/demo-resumes/holdout3
"""
import importlib.util
import io
import json
import re
import textwrap
from pathlib import Path

from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import parse_xml
from docx.shared import Inches
from PIL import Image, ImageDraw
from reportlab.lib.utils import ImageReader
from reportlab.pdfgen.canvas import Canvas

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("holdout2_generate", HERE.parent / "holdout2/generate.py")
holdout2 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(holdout2)
holdout, base = holdout2.holdout, holdout2.base

LAYOUTS = {
    "wso-docx": {"kind": "docx", "font": "Times New Roman", "size": 10, "margin": 0.5, "entry": "tabs", "header": "bullets", "caps_org": True},
    "harvard-docx": {"kind": "docx", "font": "Garamond", "size": 11, "margin": 0.75, "entry": "tabs", "header": "bullets", "caps_org": True,
                     "heading": "smallcaps", "contact_order": ("location", "email", "phone")},
    "vp-two-page-docx": {"kind": "docx", "font": "Calibri", "size": 11, "margin": 0.8, "align": "left", "entry": "firm", "running_header": True},
    "gdocs-template-pdf": {"kind": "pdf", "font": "Arial", "size": 10, "lead": 1.32, "margin": 54, "header": "stacked", "heading": "docs-color",
                           "entry": "docs-dash", "bullet": "●", "glyph_font": "Arial"},
    "table-grid-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "entry": "grid"},
    "canva-pdf": {"kind": "pdf", "font": "Helvetica", "size": 9.5, "lead": 1.3, "margin": 40, "header": "photo", "heading": "spaced", "entry": "canva",
                  "ratings": True},
    "linkedin-pdf": {"kind": "pdf", "font": "Arial", "size": 10.5, "lead": 1.35, "header": "linkedin", "heading": "linkedin", "entry": "linkedin"},
    "pasted-text-docx": {"kind": "docx", "font": "Calibri", "size": 11, "margin": 1, "entry": "pasted", "header": "pasted"},
}
GREY, CORAL, ACCENT = holdout2.GREY, (0.85, 0.36, 0.27), (0.11, 0.42, 0.45)
GLYPHS = ("- ", "* ", "• ", "\to ")  # bullets as typed in a pasted resume
PAGE_FIELD = '<w:fldSimple xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" w:instr="PAGE"><w:r><w:t>2</w:t></w:r></w:fldSimple>'


def pasted_lines(n, org, place, role, date):
    """Entry lines as typed four different ways in one pasted resume."""
    where = ", ".join(filter(None, (org, place)))
    return (
        [where, ", ".join(filter(None, (role, date)))],
        [", ".join(filter(None, (role, where))) + (f" ({date})" if date else "")],
        [" - ".join(filter(None, (org, role))) + (f", {date}" if date else "")],
        ["\t".join(filter(None, (org, place))), "\t".join(filter(None, (role, date)))],
    )[n % 4]


def photo():
    """A placeholder head-and-shoulders photo in a circle, embedded as a JPEG like a Canva export's picture."""
    face = Image.new("RGB", (240, 240), (214, 220, 226))
    pen = ImageDraw.Draw(face)
    pen.ellipse((80, 40, 160, 120), fill=(150, 160, 172))
    pen.ellipse((40, 135, 200, 300), fill=(150, 160, 172))
    mask = Image.new("L", (240, 240), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, 239, 239), fill=255)
    jpeg = io.BytesIO()
    Image.composite(face, Image.new("RGB", (240, 240), "white"), mask).save(jpeg, "JPEG", quality=80)
    return ImageReader(jpeg)


class Pdf(holdout2.Pdf):
    """Adds a Google Docs template, a Canva design and a LinkedIn profile export."""

    def grey(self, x, text, font, size=None):
        self.c.setFillColorRGB(*GREY)
        self.draw(x, text, font, size)
        self.c.setFillColorRGB(0, 0, 0)

    def spaced(self, x, text, font, size, space, color=(0, 0, 0)):
        """Letter-spaced text: one text object with character spacing, as design tools write it."""
        text_object = self.c.beginText(x, self.y)
        text_object.setFont(font, size)
        text_object.setCharSpace(space)
        text_object.setFillColorRGB(*color)
        text_object.textOut(text)
        text_object.setCharSpace(0)  # text state outlives the text object: reset it for the next lines
        text_object.setFillColorRGB(0, 0, 0)
        self.c.drawText(text_object)

    def header(self, name, parts):
        style = self.o.get("header")
        if style == "stacked":  # Docs template: large name, then one contact item per line
            self.line(30)
            self.draw(self.left, name, self.bold, 26)
            self.y -= 4
            for part in parts:
                self.line(12.5)
                self.grey(self.left, part, self.regular, 9)
            self.y -= 4
        elif style == "photo":  # Canva: photo at left; spaced name, title and an icon grid of contacts beside it
            top, x = self.y, self.left + 104
            self.c.drawImage(photo(), self.left, top - 84, 84, 84)
            self.y = top - 28
            self.spaced(x, name.upper(), self.bold, 22, 3)
            self.y = top - 46
            self.spaced(x, self.contact["headline"].upper(), self.regular, 10, 2.5, ACCENT)
            for index, key in enumerate(key for key in ("phone", "email", "location", "link") if self.contact[key]):
                self.y = top - 68 - index // 2 * 16
                cx = x + index % 2 * 200
                self.c.setFillColorRGB(*ACCENT)
                self.c.circle(cx + 4, self.y + 3, 4.5, stroke=0, fill=1)  # icons are vector shapes, not text
                self.c.setFillColorRGB(0, 0, 0)
                self.draw(cx + 14, self.contact[key], self.regular, 9)
            self.y = top - 104
            self.c.setLineWidth(0.6)
            self.c.line(self.left, self.y, self.right, self.y)
        elif style == "linkedin":  # main column: name, headline, location
            self.line(30)
            self.draw(self.left, name, self.regular, 26)
            self.line(17)
            self.draw(self.left, self.contact["headline"], self.regular, 12)
            self.line(15)
            self.grey(self.left, self.contact["location"], self.regular, 11)
        else:
            super().header(name, parts)

    def sidebar(self, sections):
        """LinkedIn page 1: Contact and the sidebar sections in a shaded left column; returns the main column's sections."""
        self.c.setFillColorRGB(0.95, 0.95, 0.96)
        self.c.rect(0, 0, 190, 792, stroke=0, fill=1)
        self.c.setFillColorRGB(0, 0, 0)
        self.left, self.right, self.side = 28, 172, True
        self.y -= 10
        self.heading({"title": "Contact"})
        contact = self.contact
        items = [f"{contact['phone']} (Mobile)" if contact["phone"] else "", contact["email"], f"www.{contact['link']} (LinkedIn)" if contact["link"] else ""]
        for item in filter(None, items):
            self.y -= 3
            lines, line = [], ""
            for piece in re.findall(r"[^\s-]+-?\s*", item):  # long profile URLs break after a hyphen
                if line and self.width((line + piece).rstrip(), self.regular, 10) > self.right - self.left:
                    lines.append(line)
                    line = ""
                line += piece
            for text in lines + [line]:
                self.line(13)
                self.draw(self.left, text.rstrip(), self.regular, 10)
        base.write_body(self, [section for section in sections if section.get("sidebar")])
        self.left, self.right, self.y, self.side = 214, 569, self.top, False
        return [section for section in sections if not section.get("sidebar")]

    def heading(self, section):
        style = self.o.get("heading")
        if style not in ("docs-color", "spaced", "linkedin"):
            return super().heading(section)
        self.section = section
        if style == "docs-color":
            self.y -= 10
            self.line(self.size * 1.7)
            self.c.setFillColorRGB(*CORAL)
            self.draw(self.left, section["title"].upper(), self.bold, self.size + 0.5)
            self.c.setFillColorRGB(0, 0, 0)
        elif style == "spaced":
            self.y -= 10
            self.line(self.size * 1.8)
            self.spaced(self.left, section["title"].upper(), self.bold, self.size + 1.5, 2.2, ACCENT)
            self.c.setStrokeColorRGB(*ACCENT)
            self.c.setLineWidth(1.2)
            self.c.line(self.left, self.y - 5, self.left + 40, self.y - 5)
            self.c.setStrokeColorRGB(0, 0, 0)
            self.y -= 6
        else:
            self.y -= 12 if self.side else 14
            self.line(18)
            self.draw(self.left, section["title"], self.regular, 13 if self.side else 15.5)
            self.y -= 2

    def entry(self, entry, same_org):
        style, role = self.o.get("entry"), entry.get("role", entry.get("degree", ""))
        if style == "docs-dash":  # "Employer, City — Title", then the dates in small grey capitals
            self.y -= 4
            self.line()
            self.runs(self.left, (entry["org"], self.bold), (f", {entry['location']}" if entry["location"] else "", self.regular), (" — ", self.regular),
                      (role, self.italic))
            self.line(self.size * 1.35)
            self.grey(self.left, entry["date"].upper(), self.regular, self.size - 1.5)
        elif style == "canva":  # title, then "Employer | years"
            self.y -= 5
            self.line()
            self.draw(self.left, role, self.bold, self.size + 1)
            self.line()
            self.grey(self.left, "  |  ".join(filter(None, (entry["org"], entry["date"]))), self.regular)
        elif style == "linkedin" and "degree" in entry:  # school, then "Degree · (years)"
            self.y -= 8
            self.line(15)
            self.draw(self.left, entry["org"], self.bold, 12)
            self.line()
            self.draw(self.left, f"{role} · ({entry['date']})", self.regular)
        elif style == "linkedin":  # company once (with total tenure over several titles), then title, dates (duration), place
            if not same_org:
                self.y -= 10
                self.line(15)
                self.draw(self.left, entry["org"], self.bold, 12)
                if entry.get("tenure"):
                    self.line()
                    self.grey(self.left, entry["tenure"], self.regular)
            self.y -= 5
            self.line(14)
            self.draw(self.left, role, self.regular, 11.5)
            self.line()
            self.grey(self.left, f"{entry['date']} ({entry['duration']})", self.regular)
            if entry["location"]:
                self.line()
                self.grey(self.left, entry["location"], self.regular)
            self.y -= 4
        else:
            super().entry(entry, same_org)

    def bullet(self, text, level=0):
        style = self.o.get("entry")
        if style not in ("canva", "linkedin"):
            return super().bullet(text, level)
        indent = 14 if style == "canva" else 0  # Canva: a "•" text glyph; LinkedIn: plain paragraphs
        for index, line in enumerate(self.wrap(text, self.regular, self.right - self.left - indent)):
            self.line()
            if index == 0 and indent:
                self.draw(self.left + 2, "•", self.regular)
            self.draw(self.left + indent, line, self.regular)
        if not indent:
            self.y -= 4

    def line(self, height=None):
        if self.o.get("header") == "linkedin" and self.y - (height or self.lead) < self.bottom:
            self.footer()
        super().line(height)

    def footer(self):
        self.c.setFont(self.regular, 9)
        self.c.setFillColorRGB(*GREY)
        self.c.drawCentredString(306, 26, f"Page {self.pages} of {self.total}")
        self.c.setFillColorRGB(0, 0, 0)

    def finish(self, parts):
        if self.o.get("header") == "linkedin":
            self.footer()
        return super().finish(parts)


class Docx(holdout2.Docx):
    """Adds the WSO and Harvard templates, an experienced-hire layout, a whole-body table and pasted plain text."""

    def __init__(self, opts, contact):
        super().__init__(opts, contact)
        self.grid, self.entries_typed, self.bullets_typed = None, 0, 0

    def header(self, name, parts):
        style = self.o.get("header")
        if style == "bullets":  # WSO / Harvard: centered name, contact items between bullets
            self.p((name, "b"), align=WD_ALIGN_PARAGRAPH.CENTER, size=self.o["size"] + 4)
            keys = self.o.get("contact_order", holdout2.CONTACT_KEYS)
            self.p(("  •  ".join(self.contact[key] for key in keys if self.contact[key]), ""), align=WD_ALIGN_PARAGRAPH.CENTER)
            return
        if style == "pasted":
            self.p((name, ""))
            self.p(("  |  ".join(parts), ""))
            return
        super().header(name, parts)
        if self.o.get("running_header"):  # from page 2: "Name | Page N" in the Word header
            section = self.doc.sections[0]
            section.different_first_page_header_footer = True
            paragraph = section.header.paragraphs[0]
            paragraph.add_run(f"{name} | Page ")
            paragraph._p.append(parse_xml(PAGE_FIELD))
        if self.o["entry"] == "grid":
            self.grid = self.doc.add_table(rows=0, cols=2)
            for column, width in zip(self.grid.columns, self.grid_widths()):
                column.width = width

    def grid_widths(self):
        return self.text_width - Inches(1.7), Inches(1.7)

    def heading(self, section):
        if self.o["entry"] == "grid":  # the usual capital heading and rule, inside a merged full-width row
            row = self.grid.add_row()
            self.target = row.cells[0].merge(row.cells[1])
            self.target.width = self.text_width
        elif self.o.get("heading") == "smallcaps":  # Harvard: centered, bold Word small caps, no rule
            self.section = section
            self.p((section["title"], "b"), align=WD_ALIGN_PARAGRAPH.CENTER, before=10).runs[0].font.small_caps = True
            return
        elif self.o["entry"] == "pasted":
            self.section = section
            self.p(("", ""))
            self.p((section["title"].upper(), ""))
            return
        super().heading(section)

    def entry(self, entry, same_org):
        mode, role = self.o["entry"], entry.get("role", entry.get("degree", ""))
        if self.o.get("caps_org"):
            super().entry({**entry, "org": entry["org"].upper()}, same_org)
        elif mode == "firm":  # "Employer, City" once per firm; each title with its dates at a right tab
            if not same_org:
                self.p((entry["org"], "b"), (f", {entry['location']}" if entry["location"] else "", ""), before=8)
            self.p((role, "i"), *([("\t" + entry["date"], "")] if entry["date"] else []), tab=True, before=2)
        elif mode == "grid":  # employer, title and (later) bullets left; city and dates right
            left, right = self.grid.add_row().cells
            left.width, right.width = self.grid_widths()
            self.p((entry["org"], "b"), target=left, before=4)
            self.p((role, "i"), target=left)
            for index, text in enumerate(filter(None, (entry["location"], entry["date"]))):
                self.p((text, ""), target=right, align=WD_ALIGN_PARAGRAPH.RIGHT, before=0 if index else 4)
            self.target = left
        elif mode == "pasted":
            for line in pasted_lines(self.entries_typed, entry["org"], entry["location"], role, entry["date"]):
                self.p((line, ""))
            self.entries_typed += 1
        else:
            super().entry(entry, same_org)

    def bullet(self, text, level=0):
        if self.o["entry"] != "pasted":
            return super().bullet(text, level)
        self.p((GLYPHS[self.bullets_typed // 2 % 4] + text, ""))
        self.bullets_typed += 1

    def row(self, label, value):
        if self.section.get("key") == "transactions":
            return self.p((value, ""), style="List Bullet")
        if self.o["entry"] != "pasted":
            return super().row(label, value)
        for line in [f"{label}: {value}"] if label else textwrap.wrap(value, 78):  # copied text keeps the source's line breaks
            self.p((line, ""))


def render(candidate, path):
    opts, contact, sections = LAYOUTS[candidate["layout"]], candidate["contact"], candidate["sections"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = Docx(opts, contact)
    else:
        canvas = Canvas(str(path), pagesize=(612, 792))
        canvas.setTitle(f"{contact['name']} Resume")
        flow = Pdf(canvas, opts, contact)
        flow.total, flow.side = candidate["pageCount"], False
        if opts.get("header") == "linkedin":
            sections = flow.sidebar(sections)
    flow.header(contact["name"], parts)
    base.write_body(flow, sections)
    return flow.finish(path if opts["kind"] == "docx" else parts)


NOTE = ("Third held-out calibration set: fictional candidates in layouts finance candidates commonly send that the demo resumes, holdout/ and "
        "holdout2/ do not use, never used to tune the parser or score. Grades and expectedReadBack were committed in candidates.json before the "
        "first scoring run.")

if __name__ == "__main__":
    for candidate in json.loads((HERE / "candidates.json").read_text()):
        assert candidate["expectedReadBack"] == base.expected_read_back(candidate), f"{candidate['slug']}: expectedReadBack differs from the spec"
    holdout.main(HERE, LAYOUTS, render, NOTE)
