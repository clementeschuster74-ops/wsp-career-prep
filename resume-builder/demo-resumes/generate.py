"""Build the demo and calibration resume library from candidates.json (20 fictional candidates).

Writes resume-builder/app/assets/test-resumes/: one source file per candidate in a deliberately
varied layout (PDF or DOCX), demo-library.json (the structured resumes a fresh browser starts
with) and manifest.json (grades, intentional issues, expected ATS read-back and risks). It also
refreshes those files' hashes in resume-builder/manifest.json. Output is byte-for-byte repeatable.

Run with the backend's Python (reportlab, python-docx, Pillow):
  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/generate.py
"""
import hashlib
import io
import json
import zipfile
from datetime import datetime
from functools import lru_cache
from pathlib import Path

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_TAB_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt
from docx.table import _Cell
from PIL import Image, ImageDraw, ImageFont
from reportlab import rl_config
from reportlab.lib.utils import ImageReader
from reportlab.pdfgen.canvas import Canvas

rl_config.invariant = 1  # Repeatable PDF bytes: no creation date or random document ID.

HERE = Path(__file__).resolve().parent
APP = HERE.parent / "app"
OUT = APP / "assets/test-resumes"
STAMP = "2026-10-01T12:00:00Z"
SECTION_IDS = {"education": "sec-education", "professional": "sec-professional", "leadership": "sec-leadership", "skills": "sec-skills"}

# Source-file layouts. Each one is a set of options for the PDF, DOCX or scan renderer below.
LAYOUTS = {
    "wsp-pdf": {"kind": "pdf", "font": "Times", "size": 11},
    "dates-left-pdf": {"kind": "pdf", "font": "Times", "size": 10.5, "entry": "dates-left"},
    "inline-pdf": {"kind": "pdf", "font": "Times", "size": 10.5, "heading": "centered", "entry": "inline", "bullet": "–"},
    "dingbat-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10, "bullet": "➢", "row_glyph": "✔", "glyph_font": "ZapfDingbats"},
    "footer-contact-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10, "heading": "color", "align": "left", "contact": "footer"},
    "paragraph-pdf": {"kind": "pdf", "font": "Helvetica", "size": 12, "lead": 1.5, "margin": 72, "entry": "plain", "para": True, "gap": 12},
    "plain-text-pdf": {"kind": "pdf", "font": "Courier", "size": 11, "lead": 1.7, "margin": 72, "entry": "plain", "para": True, "heading": "plain", "align": "left", "gap": 22},
    "sidebar-pdf": {"kind": "pdf", "font": "Helvetica", "size": 9.5, "sidebar": True},
    "scan-pdf": {"kind": "scan", "font": "Times", "size": 11, "margin": 60},
    "wsp-docx": {"kind": "docx", "font": "Garamond", "size": 11},
    "arial-docx": {"kind": "docx", "font": "Arial", "size": 10, "align": "left"},
    "table-contact-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "contact": "table"},
    "header-contact-docx": {"kind": "docx", "font": "Times New Roman", "size": 10.5, "contact": "header"},
    "two-column-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "columns": 2},
    "table-body-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "entry": "table-body"},
    "mixed-format-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "entry": "spaces", "mixed": True},
    "keyword-table-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "keyword_table": True},
    "plain-docx": {"kind": "docx", "font": "Times New Roman", "size": 12, "heading": "plain", "entry": "plain", "para": True, "spacing": 6, "align": "left", "margin": 1},
}


def contact_parts(contact):
    return [contact[key] for key in ("location", "phone", "email", "link") if contact[key]]


def write_body(flow, sections):
    """Shared walk over a candidate's sections; each renderer draws the pieces its own way."""
    for section in sections:
        flow.heading(section)
        previous = None
        for entry in section.get("entries", []):
            flow.entry(entry, same_org=previous is not None and previous["org"] == entry["org"])
            previous = entry
            if entry.get("gpa"):
                flow.row("GPA", entry["gpa"])
            for label, value in entry.get("details", []):
                flow.row(label, value)
            for bullet in entry.get("bullets", []):
                if isinstance(bullet, str):
                    flow.bullet(bullet)
                else:
                    flow.deal(bullet["deal"])
                    for text in bullet["bullets"]:
                        flow.bullet(text, level=1)
        for label, value in section.get("rows", []):
            flow.row(label, value)


FONTS = {
    "Times": ("Times-Roman", "Times-Bold", "Times-Italic", "Times-BoldItalic"),
    "Helvetica": ("Helvetica", "Helvetica-Bold", "Helvetica-Oblique", "Helvetica-BoldOblique"),
    "Courier": ("Courier", "Courier-Bold", "Courier-Oblique", "Courier-BoldOblique"),
}


class PdfFlow:
    """Letter-page text flow on a reportlab canvas (or the scan canvas, which takes the same calls)."""

    def __init__(self, canvas, opts):
        self.c, self.o = canvas, opts
        self.size = opts.get("size", 10.5)
        self.lead = self.size * opts.get("lead", 1.18)
        margin = opts.get("margin", 43)
        self.left, self.right, self.top, self.bottom = margin, 612 - margin, 792 - margin, margin
        self.y, self.pages, self.indent, self.section = self.top, 1, 0, {}
        self.regular, self.bold, self.italic, self.bold_italic = FONTS[opts.get("font", "Times")]

    def width(self, text, font, size=None):
        return self.c.stringWidth(text, font, size or self.size)

    def wrap(self, text, font, width):
        lines, line = [], ""
        for word in text.split():
            candidate = f"{line} {word}".strip()
            if line and self.width(candidate, font) > width:
                lines.append(line)
                line = word
            else:
                line = candidate
        return lines + [line] if line else lines

    def line(self, height=None):
        height = height or self.lead
        if self.y - height < self.bottom:
            self.c.showPage()
            self.pages += 1
            self.y = self.top
        self.y -= height

    def draw(self, x, text, font, size=None, align="left"):
        self.c.setFont(font, size or self.size)
        if align == "right":
            self.c.drawRightString(self.right, self.y, text)
        elif align == "center":
            self.c.drawCentredString((self.left + self.right) / 2, self.y, text)
        else:
            self.c.drawString(x, self.y, text)

    def runs(self, x, *runs):
        for text, font in runs:
            self.draw(x, text, font)
            x += self.width(text, font)

    def header(self, name, parts):
        align = self.o.get("align", "center")
        name_size = self.o.get("name_size", 16 if self.size < 12 else 18)
        self.line(name_size * 1.1)
        self.draw(self.left, name, self.bold, name_size, align)
        if parts and self.o.get("contact") != "footer":
            self.line(self.size * 1.4)
            self.draw(self.left, " | ".join(parts), self.regular, align=align)
        self.y -= 4

    def heading(self, section):
        self.section = section
        style = self.o.get("heading", "rule")
        self.y -= self.o.get("gap", 6)
        self.line(self.size * 1.3)
        title = section["title"] if style in ("plain", "color") else section["title"].upper()
        if style == "color":
            self.c.setFillColorRGB(0.12, 0.31, 0.47)
        self.draw(self.left, title, self.bold, self.size + (1 if style == "color" else 0), "center" if style == "centered" else "left")
        self.c.setFillColorRGB(0, 0, 0)
        if style in ("rule", "color"):
            self.c.setLineWidth(0.6)
            self.c.line(self.left, self.y - 3, self.right, self.y - 3)
            self.y -= 3

    def entry(self, entry, same_org):
        style = self.o.get("entry", "wsp")
        role = entry.get("role", entry.get("degree", ""))
        x = self.left
        if style != "plain":
            self.y -= 2
        if style == "wsp":
            if not same_org:
                self.line()
                self.draw(x, entry["org"], self.bold)
                self.draw(x, entry["location"], self.regular, align="right")
            self.line()
            self.draw(x, role, self.italic)
            self.draw(x, entry["date"], self.regular, align="right")
        elif style == "inline":
            self.line()
            rest = " — ".join(part for part in (role, entry["date"], entry["location"]) if part)
            self.runs(x, (entry["org"], self.bold), (f" — {rest}" if rest else "", self.regular))
        elif style == "stack":  # narrow column: employer, title, then place and dates
            for text, font in ((entry["org"], self.bold), (role, self.italic), (" · ".join(filter(None, (entry["location"], entry["date"]))), self.regular)):
                for line in self.wrap(text, font, self.right - x):
                    self.line()
                    self.draw(x, line, font)
        elif style == "dates-left":
            self.indent = 104
            if not same_org:
                self.line()
                self.runs(x + self.indent, (entry["org"], self.bold), (f", {entry['location']}" if entry["location"] else "", self.regular))
            self.line()
            self.draw(x, entry["date"], self.regular)
            self.draw(x + self.indent, role, self.italic)
        else:  # plain: "Role - Employer, City (dates)" typed on one line
            self.y -= self.o.get("gap", 6) / 2
            where = ", ".join(part for part in (entry["org"], entry["location"]) if part)
            text = " - ".join(part for part in (role, where) if part) + (f" ({entry['date']})" if entry["date"] else "")
            for line in self.wrap(text, self.bold, self.right - x):
                self.line()
                self.draw(x, line, self.bold)

    def bullet(self, text, level=0):
        para = self.o.get("para")
        marker_x = self.left + self.indent + 4 + 14 * level
        text_x = self.left + self.indent + (18 if para else 16 + 14 * level)
        for index, line in enumerate(self.wrap(text, self.regular, self.right - text_x)):
            self.line()
            if index == 0 and not para:
                glyph = "–" if level else self.o.get("bullet", "•")
                if glyph == "•":  # a drawn dot, as most PDF writers do, keeps the text layer clean
                    self.c.circle(marker_x + 2, self.y + self.size * 0.3, self.size * 0.15, stroke=0, fill=1)
                else:
                    self.draw(marker_x, glyph, self.o.get("glyph_font", self.regular) if not level else self.regular)
            self.draw(text_x, line, self.regular)

    def deal(self, title):
        x = self.left + self.indent + 16
        for line in self.wrap(title, self.bold_italic, self.right - x):
            self.line()
            self.draw(x, line, self.bold_italic)

    def row(self, label, value):
        x = self.left + self.indent
        if self.o.get("ratings") and self.section.get("key") == "skills" and label == "Technical":
            return self.ratings(value)
        glyph = self.o.get("row_glyph") if not label and self.section.get("key") == "skills" else None
        lead = f"{label}: " if label else ""
        offset = self.width(lead, self.bold) if lead else (14 if glyph else 0)
        for index, line in enumerate(self.wrap(value, self.regular, self.right - x - offset)):
            self.line()
            if index == 0 and lead:
                self.draw(x, lead, self.bold)
            if index == 0 and glyph:
                self.draw(x, glyph, self.o["glyph_font"])
            self.draw(x + offset, line, self.regular)

    def ratings(self, value):
        """Self-rated skill bars: drawn dots that carry no text."""
        for index, item in enumerate(value.split(", ")):
            self.line()
            self.draw(self.left, item, self.regular)
            for dot in range(5):
                self.c.circle(self.right - 40 + dot * 8, self.y + 3, 2.6, stroke=1, fill=int(dot < 5 - index % 3))

    def finish(self, parts):
        if self.o.get("contact") == "footer":
            self.c.setLineWidth(0.4)
            self.c.line(self.left, 40, self.right, 40)
            self.y = 28
            self.draw(self.left, "  ·  ".join(parts), self.regular, self.size - 1, "center")
        self.c.showPage()
        self.c.save()
        return self.pages


class ScanCanvas:
    """Takes the reportlab calls PdfFlow makes and paints 150-dpi page images instead, so the
    finished PDF holds only pictures of text (a scanned printout with no text layer)."""

    def __init__(self, path):
        self.path, self.images, self.scale = path, [], 150 / 72
        self.new_page()

    def new_page(self):
        self.image = Image.new("L", (1275, 1650), 250)
        self.pen = ImageDraw.Draw(self.image)

    @staticmethod
    @lru_cache(maxsize=None)
    def font(size):
        return ImageFont.load_default(size * 150 / 72)

    def setFont(self, name, size):
        self.size, self.stroke = size, int("Bold" in name)

    def stringWidth(self, text, name, size):
        return self.font(size).getlength(text) / self.scale

    def drawString(self, x, y, text):
        self.pen.text((x * self.scale, (792 - y) * self.scale), text.replace("–", "-"), font=self.font(self.size), anchor="ls", fill=20,
                      stroke_width=self.stroke, stroke_fill=20)

    def drawRightString(self, x, y, text):
        self.drawString(x - self.stringWidth(text, "", self.size), y, text)

    def drawCentredString(self, x, y, text):
        self.drawString(x - self.stringWidth(text, "", self.size) / 2, y, text)

    def line(self, x1, y1, x2, y2):
        self.pen.line([(x1 * self.scale, (792 - y1) * self.scale), (x2 * self.scale, (792 - y2) * self.scale)], fill=40, width=2)

    def circle(self, x, y, radius, stroke=1, fill=1):
        box = [((x - radius) * self.scale, (792 - y - radius) * self.scale), ((x + radius) * self.scale, (792 - y + radius) * self.scale)]
        self.pen.ellipse(box, fill=20 if fill else None, outline=20)

    def setLineWidth(self, width):
        pass

    def setFillColorRGB(self, *rgb):
        pass

    def showPage(self):
        self.images.append(self.image.rotate(0.35, resample=Image.BICUBIC, fillcolor=250))
        self.new_page()

    def save(self):
        canvas = Canvas(str(self.path), pagesize=(612, 792))
        for image in self.images:
            jpeg = io.BytesIO()
            image.save(jpeg, "JPEG", quality=55)
            canvas.drawImage(ImageReader(jpeg), 0, 0, 612, 792)
            canvas.showPage()
        canvas.save()


class DocxFlow:
    """Word document flow with python-docx: real Word bullets, tab stops, tables, headers, columns."""

    def __init__(self, opts):
        self.o, self.doc = opts, Document()
        style = self.doc.styles["Normal"]
        style.font.name, style.font.size = opts["font"], Pt(opts["size"])
        style.element.rPr.rFonts.set(qn("w:eastAsia"), opts["font"])
        for name in ("Normal", "List Bullet", "List Bullet 2"):
            fmt = self.doc.styles[name].paragraph_format
            fmt.space_before, fmt.space_after, fmt.line_spacing = Pt(0), Pt(opts.get("spacing", 0)), 1.0
        section = self.doc.sections[0]
        section.page_width, section.page_height = Inches(8.5), Inches(11)
        section.top_margin = section.bottom_margin = section.left_margin = section.right_margin = Inches(opts.get("margin", 0.6))
        self.text_width = section.page_width - section.left_margin - section.right_margin
        self.target, self.table, self.section, self.font, self.entries = self.doc, None, {}, None, 0

    def p(self, *runs, align=None, style=None, indent=None, before=0, tab=False, size=None, target=None):
        target = target or self.target
        reuse = isinstance(target, _Cell) and len(target.paragraphs) == 1 and not target.paragraphs[0].runs
        par = target.paragraphs[0] if reuse else target.add_paragraph()
        if style:
            par.style = self.doc.styles[style]
        for text, fmt in runs:
            run = par.add_run(text)
            run.bold, run.italic, run.underline = ("b" in fmt) or None, ("i" in fmt) or None, ("u" in fmt) or None
            if size:
                run.font.size = Pt(size)
            if self.font:
                run.font.name = self.font
        if align:
            par.alignment = align
        if indent is not None:
            par.paragraph_format.left_indent = indent
        if before:
            par.paragraph_format.space_before = Pt(before)
        if tab:
            par.paragraph_format.tab_stops.add_tab_stop(self.text_width, WD_TAB_ALIGNMENT.RIGHT)
        return par

    def header(self, name, parts):
        align = WD_ALIGN_PARAGRAPH.LEFT if self.o.get("align") == "left" else WD_ALIGN_PARAGRAPH.CENTER
        mode = self.o.get("contact", "line")
        if mode == "header":
            header = self.doc.sections[0].header
            self.p((name, "b"), align=align, size=15, target=header).paragraph_format.space_after = Pt(0)
            header.paragraphs[0]._p.getparent().remove(header.paragraphs[0]._p)
            self.p((" | ".join(parts), ""), align=align, target=header)
            return
        self.p((name, "b"), align=align, size=16)
        if mode == "table":
            table = self.doc.add_table(rows=1, cols=3)
            table.alignment = WD_TABLE_ALIGNMENT.CENTER
            groups = [" | ".join(parts[:2]), parts[2] if len(parts) > 2 else "", parts[3] if len(parts) > 3 else ""]
            for cell, text in zip(table.rows[0].cells, groups):
                self.p((text, ""), align=WD_ALIGN_PARAGRAPH.CENTER, target=cell)
        else:
            self.p((" | ".join(parts), ""), align=align)
        if self.o.get("columns"):
            section = self.doc.add_section(WD_SECTION.CONTINUOUS)
            cols = section._sectPr.xpath("./w:cols")[0]
            cols.set(qn("w:num"), str(self.o["columns"]))
            cols.set(qn("w:space"), "360")
        if self.o.get("entry") == "table-body":
            self.table = self.doc.add_table(rows=0, cols=2)
            for column, width in zip(self.table.columns, (Inches(1.35), Inches(5.95))):
                column.width = width

    def heading(self, section):
        self.section, self.font = section, None
        title = section["title"]
        if self.table is not None:
            row = self.table.add_row()
            self.p((title.upper(), "b"), target=row.cells[0], before=8)
            self.target = row.cells[1]
            return
        if self.o.get("heading") == "plain":
            self.p((title, ""), before=12)
            return
        border = OxmlElement("w:pBdr")
        bottom = OxmlElement("w:bottom")
        for key, value in (("val", "single"), ("sz", "6"), ("space", "1"), ("color", "000000")):
            bottom.set(qn(f"w:{key}"), value)
        border.append(bottom)
        self.p((title.upper(), "b"), before=8)._p.get_or_add_pPr().insert_element_before(border, "w:shd", "w:tabs", "w:spacing", "w:ind", "w:jc")

    def entry(self, entry, same_org):
        role = entry.get("role", entry.get("degree", ""))
        mode = self.o.get("entry", "tabs")
        if self.o.get("mixed"):  # each entry styled a little differently, as in a hand-edited file
            self.entries += 1
            self.font = ("Calibri", "Times New Roman", "Cambria")[self.entries % 3]
        role_fmt = ("i", "b", "")[self.entries % 3] if self.o.get("mixed") else "i"
        if self.table is not None:
            row = self.table.add_row()
            self.p((entry["date"], ""), target=row.cells[0], before=4)
            self.target = row.cells[1]
            if not same_org:
                self.p((entry["org"], "b"), (f", {entry['location']}" if entry["location"] else "", ""), before=4)
            self.p((role, "i"))
        elif mode == "plain":
            where = ", ".join(part for part in (entry["org"], entry["location"]) if part)
            self.p((where, "b"), before=6)
            self.p((role + (f" ({entry['date']})" if entry["date"] else ""), ""))
        else:
            def pair(left, right):
                return "\t" + right if mode == "tabs" else " " * max(4, 92 - len(left) - len(right)) + right
            if not same_org:
                self.p((entry["org"], "bu" if self.entries % 3 == 2 else "b"), (pair(entry["org"], entry["location"]), ""), tab=mode == "tabs", before=4)
            self.p((role, role_fmt), (pair(role, entry["date"]), ""), tab=mode == "tabs")

    def bullet(self, text, level=0):
        if self.o.get("para"):
            self.p(("- " + text, ""), indent=Inches(0.25))
        else:
            self.p((text, ""), style="List Bullet 2" if level else "List Bullet")

    def deal(self, title):
        self.p((title, "bi"), indent=Inches(0.25))

    def row(self, label, value):
        if self.o.get("keyword_table") and self.section.get("key") == "skills":
            terms = value.split(", ")
            table = self.target.add_table(rows=(len(terms) + 3) // 4, cols=4)
            table.style = self.doc.styles["Table Grid"]
            for index, term in enumerate(terms):
                self.p((term, ""), target=table.cell(index // 4, index % 4))
            return
        self.p(*([(f"{label}: ", "b")] if label else []), (value, ""))

    def finish(self, path):
        properties = self.doc.core_properties
        properties.author = properties.last_modified_by = ""
        properties.created = properties.modified = datetime(2026, 10, 1, 12)
        properties.revision = 1
        buffer = io.BytesIO()
        self.doc.save(buffer)
        with zipfile.ZipFile(buffer) as source, zipfile.ZipFile(path, "w") as target:
            for info in source.infolist():  # fixed timestamps for repeatable bytes
                target.writestr(zipfile.ZipInfo(info.filename, (2026, 10, 1, 12, 0, 0)), source.read(info.filename), zipfile.ZIP_DEFLATED)


def render(candidate, path):
    opts = LAYOUTS[candidate["layout"]]
    contact, sections = candidate["contact"], candidate["sections"]
    parts = contact_parts(contact)
    if opts["kind"] == "docx":
        flow = DocxFlow(opts)
        flow.header(contact["name"], parts)
        write_body(flow, sections)
        flow.finish(path)
        return None
    canvas = ScanCanvas(path) if opts["kind"] == "scan" else Canvas(str(path), pagesize=(612, 792))
    if opts["kind"] == "pdf":
        canvas.setTitle(f"{contact['name']} Resume")
    flow = PdfFlow(canvas, opts)
    if opts.get("sidebar"):  # contact, education and skills in a shaded left column; the rest on the right
        canvas.setFillColorRGB(0.93, 0.94, 0.96)
        canvas.rect(0, 0, 200, 792, stroke=0, fill=1)
        canvas.setFillColorRGB(0, 0, 0)
        flow.left, flow.right, flow.o = 26, 184, {**opts, "align": "left", "ratings": True, "entry": "stack"}
        flow.y -= 30
        flow.heading({"title": "Contact"})
        for part in parts:
            flow.row("", part)
        write_body(flow, [section for section in sections if section.get("sidebar")])
        flow.left, flow.right, flow.y, flow.o = 218, 576, flow.top, {**opts, "align": "left"}
        flow.header(contact["name"], [])
        write_body(flow, [section for section in sections if not section.get("sidebar")])
    else:
        flow.header(contact["name"], parts)
        write_body(flow, sections)
    return flow.finish(parts)


def node_id(prefix, *path):
    return f"{prefix}-{hashlib.sha1('/'.join(map(str, path)).encode()).hexdigest()[:12]}"


def structured(candidate, resume_id, filename):
    """The candidate's resume in the app's schema (what they wrote, without the file's layout)."""
    contact = candidate["contact"]
    sections = [{"id": "sec-personal", "type": "personal", "title": "Personal information", "hidden": False, "entries": [{
        "id": node_id("personal", resume_id), "type": "personal", "name": contact["name"], "address": contact["location"],
        "phone": contact["phone"], "email": contact["email"], "website": contact["link"], "hidden": False}]}]
    for i, section in enumerate(candidate["sections"]):
        kind = "skills" if "rows" in section else "education" if section.get("key") == "education" else "experience"
        if kind == "skills":
            entries = [{"id": node_id("skill", resume_id, i, j), "type": "labeled", "label": label, "value": value, "hidden": False}
                       for j, (label, value) in enumerate(section["rows"])]
        elif kind == "education":
            entries = [{"id": node_id("edu", resume_id, i, j), "type": "education", "organization": e["org"], "location": e["location"],
                        "date": e["date"], "degree": e["degree"], "gpa": e["gpa"], "hidden": False,
                        "details": [{"id": node_id("detail", resume_id, i, j, k), "type": "detail", "label": label, "value": value, "hidden": False}
                                    for k, (label, value) in enumerate(e["details"])]} for j, e in enumerate(section["entries"])]
        else:
            entries = [{"id": node_id("exp", resume_id, i, j), "type": "experience", "organization": e["org"], "location": e["location"],
                        "date": e["date"], "role": e["role"], "hidden": False, "bullets": bullet_nodes(e["bullets"], resume_id, i, j)}
                       for j, e in enumerate(section["entries"])]
        sections.append({"id": SECTION_IDS.get(section.get("key")) or node_id("section", resume_id, i), "type": kind,
                         "title": section["title"], "hidden": False, "entries": entries})
    return {"schemaVersion": 1, "id": resume_id, "title": f"{contact['name']} — {candidate['financeRole']}", "kind": "base",
            "baseResumeId": None, "createdAt": STAMP, "updatedAt": STAMP, "revision": 0,
            "source": {"kind": "example", "label": filename, "needsReview": False},
            "target": {"role": "", "company": "", "jobText": ""}, "reviewFlags": [],
            "presentation": {"preset": "classic", "accent": "ink"}, "sections": sections}


def bullet_nodes(bullets, *path):
    nodes = []
    for k, bullet in enumerate(bullets):
        if isinstance(bullet, str):
            nodes.append({"id": node_id("bullet", *path, k), "type": "bullet", "text": bullet, "level": 0, "hidden": False})
        else:
            nodes.append({"id": node_id("tx", *path, k), "type": "transaction", "title": bullet["deal"], "hidden": False,
                          "bullets": bullet_nodes(bullet["bullets"], *path, k)})
    return nodes


def expected_read_back(candidate):
    contact = candidate["contact"]
    return {**{key: contact[key] or None for key in ("name", "email", "phone", "location", "link")},
            "entries": [{"section": section["title"], "org": e["org"], "role": e.get("role", e.get("degree")) or None, "date": e["date"] or None}
                        for section in candidate["sections"] for e in section.get("entries", [])]}


def main():
    candidates = json.loads((HERE / "candidates.json").read_text())
    assert sorted(c["grade"] for c in candidates) == sorted(list(range(1, 11)) * 2), "Two candidates per grade 1-10"
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.iterdir():
        old.unlink()
    resumes, manifest = [], []
    for n, candidate in enumerate(candidates, 1):
        layout = LAYOUTS[candidate["layout"]]
        filename = f"{n:02d}-{candidate['slug']}.{'docx' if layout['kind'] == 'docx' else 'pdf'}"
        pages = render(candidate, OUT / filename)
        assert pages in (None, candidate["pageCount"]), f"{filename}: {pages} pages, expected {candidate['pageCount']}"
        resume_id = f"demo-{n:02d}-{candidate['slug']}"
        resumes.append(structured(candidate, resume_id, filename))
        manifest.append({"id": resume_id, "filename": filename, "person": candidate["contact"]["name"], "financeRole": candidate["financeRole"],
                         "template": candidate["template"], "layout": candidate["layout"], "format": filename.rsplit(".", 1)[1],
                         "qualityScore": candidate["grade"], "pageCount": candidate["pageCount"],
                         "intentionalIssues": candidate["intentionalIssues"], "expectedReadBack": expected_read_back(candidate),
                         "expectedAtsRisks": candidate["expectedAtsRisks"]})
    # The first resume is also the app's canonical seed: blank and imported resumes copy its
    # section skeleton, so it must keep these section ids.
    assert {"sec-personal", "sec-education", "sec-professional", "sec-leadership", "sec-skills"} <= {s["id"] for s in resumes[0]["sections"]}
    # No defaultResumeId: a fresh library has no demo marked as the user's default.
    library = {"schemaVersion": 1, "libraryRevision": 0, "activeResumeId": resumes[0]["id"], "resumes": resumes,
               "revisions": {resume["id"]: [] for resume in resumes}, "notes": {}}
    overlong = [item["person"] for item in manifest if item["pageCount"] > 1]
    header = {
        "reference": "Wall Street Prep finance resume format",
        "scoringBasis": "Holistic grade from an investment banking / private equity recruiter's view: bullet evidence (action, scale, result), "
                        "finance-format fidelity (WSP banking template: education, experience, leadership, skills; employer and location on one line, "
                        "title and dates on the next), complete contact details and dates, concision and consistency. A layout risk in the source file "
                        "lowers the grade only where a recruiter or parser would lose information. All people, firms and schools are fictional.",
        "pageDesign": f"Every resume is one page except {', '.join(overlong)}, which are intentionally overlong. Source layouts: "
                      + "; ".join(sorted({c["template"] for c in candidates})) + ".",
        "readBack": "expectedReadBack lists what a correct ATS-style parser should read from each source file (null: the file does not contain it); "
                    "entries cover education, experience and leadership, with the degree as the education role. expectedAtsRisks lists what that parser should flag.",
        "rubric": {
            "10": "Reference quality in the WSP banking template; every bullet shows action, scale and result; complete and consistent.",
            "9": "Excellent; one cosmetic or minor wording issue.",
            "8": "Strong content with one real format or completeness gap (missing GPA, header contact, mixed dates).",
            "7": "Good content with a material convention issue (summary or objective, footer contact, process bullets without outcomes).",
            "6": "Average: mixed bullet quality, several 'Responsible for' bullets or inconsistent formatting.",
            "5": "Mediocre: generic bullets with few numbers, layout that stresses parsers, fluff.",
            "4": "Weak: nonstandard headings or table layout, vague bullets, missing dates or locations.",
            "3": "Poor: casual headings, paragraph bullets, missing contact details or dates, or an unreadable scan.",
            "2": "Very poor: buzzword or paragraph content, impossible or missing dates, padded to two pages or keyword-stuffed.",
            "1": "Lowest: almost no relevant content, missing contact details and dates, unformatted, two pages.",
        },
    }
    (OUT / "demo-library.json").write_text(json.dumps(library, ensure_ascii=False, indent=2) + "\n")
    (OUT / "manifest.json").write_text(json.dumps({**header, "resumes": manifest}, ensure_ascii=False, indent=2) + "\n")
    refresh_hash_inventory()
    print(f"Wrote {len(resumes)} resumes and source files to {OUT.relative_to(HERE.parent.parent)}")


def refresh_hash_inventory():
    """Keep resume-builder/manifest.json (checked by check.py) in step with the regenerated files."""
    path = HERE.parent / "manifest.json"
    inventory = json.loads(path.read_text())
    prefix = "assets/test-resumes/"
    index = next(i for i, item in enumerate(inventory["files"]) if item["path"].startswith(prefix))
    others = [item for item in inventory["files"] if not item["path"].startswith(prefix)]
    ours = [{"path": prefix + file.name, "bytes": file.stat().st_size, "sha256": hashlib.sha256(file.read_bytes()).hexdigest()}
            for file in sorted(OUT.iterdir())]
    inventory["files"] = others[:index] + ours + others[index:]
    path.write_text(json.dumps(inventory, indent=2) + "\n")


if __name__ == "__main__":
    main()
