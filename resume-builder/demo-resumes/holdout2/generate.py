"""Build the second held-out calibration set from candidates.json in this folder (never used for tuning).

Eight fictional candidates in layouts neither the demo library nor holdout/ uses. Grades and
expectedReadBack (what a correct parser should read, from the spec) were fixed and committed before
any scoring run. Reuses holdout/generate.py (and through it the demo generator) and adds only what
these layouts need. Writes the files and manifest.json next to this script; needs macOS's Arial.

  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/holdout2/generate.py
  python3 resume-builder/demo-resumes/calibrate.py <port> --set resume-builder/demo-resumes/holdout2
"""
import importlib.util
from pathlib import Path
from xml.sax.saxutils import escape

from docx.oxml import parse_xml
from docx.shared import Inches
from reportlab.pdfgen.canvas import Canvas

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("holdout_generate", HERE.parent / "holdout/generate.py")
holdout = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(holdout)
base = holdout.base

LAYOUTS = {
    "mba-docx": {"kind": "docx", "font": "Georgia", "size": 10, "entry": "mba"},
    "dates-above-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10, "margin": 50, "align": "left", "entry": "dates-above"},
    "skills-first-pdf": {"kind": "pdf", "font": "Times", "size": 10.5, "margin": 45, "align": "left"},
    "textbox-header-docx": {"kind": "docx", "font": "Cambria", "size": 10.5, "entry": "tabs", "header": "textbox"},
    "europass-pdf": {"kind": "pdf", "font": "Arial", "size": 9.5, "page": (595, 842), "margin": 40, "header": "europass", "heading": "label",
                     "entry": "europass"},
    "intl-cv-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "entry": "tab-dates", "header": "personal", "a4": True},
    "design-template-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10, "margin": 48, "header": "banner", "heading": "bar"},
    "allcaps-docx": {"kind": "docx", "font": "Courier New", "size": 10, "margin": 1, "entry": "caps", "header": "caps"},
}
CONTACT_KEYS = ("location", "phone", "email", "link")
ICONS = {"location": "➤", "phone": "☎", "email": "✉", "link": "☛"}  # ZapfDingbats glyphs, as icon fonts put them in the text layer
BLUE, TEAL, GREY = (0.06, 0.27, 0.55), (0.05, 0.36, 0.40), (0.42, 0.42, 0.42)
TAB = Inches(1.5)

# Word's text box: a DrawingML shape with a VML fallback, both holding the same paragraphs.
TEXTBOX = """<w:r xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
 xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"
 xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
 xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
 xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape"
 xmlns:v="urn:schemas-microsoft-com:vml" xmlns:w10="urn:schemas-microsoft-com:office:word"><mc:AlternateContent>
<mc:Choice Requires="wps"><w:drawing><wp:anchor distT="0" distB="91440" distL="0" distR="0" simplePos="0" relativeHeight="251659264"
 behindDoc="0" locked="0" layoutInCell="1" allowOverlap="1"><wp:simplePos x="0" y="0"/>
<wp:positionH relativeFrom="margin"><wp:align>center</wp:align></wp:positionH>
<wp:positionV relativeFrom="paragraph"><wp:posOffset>0</wp:posOffset></wp:positionV>
<wp:extent cx="6675120" cy="777240"/><wp:effectExtent l="0" t="0" r="0" b="0"/><wp:wrapTopAndBottom/>
<wp:docPr id="1" name="Text Box 1"/><wp:cNvGraphicFramePr/>
<a:graphic><a:graphicData uri="http://schemas.microsoft.com/office/word/2010/wordprocessingShape"><wps:wsp><wps:cNvSpPr txBox="1"/>
<wps:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="6675120" cy="777240"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
<a:solidFill><a:srgbClr val="E6ECF2"/></a:solidFill><a:ln><a:noFill/></a:ln></wps:spPr>
<wps:txbx><w:txbxContent>{paras}</w:txbxContent></wps:txbx>
<wps:bodyPr rot="0" vert="horz" wrap="square" lIns="91440" tIns="45720" rIns="91440" bIns="45720" anchor="ctr"><a:noAutofit/></wps:bodyPr>
</wps:wsp></a:graphicData></a:graphic></wp:anchor></w:drawing></mc:Choice>
<mc:Fallback><w:pict><v:rect style="position:absolute;margin-left:0;margin-top:0;width:525.6pt;height:61.2pt;z-index:251659264;
mso-position-horizontal:center;mso-position-horizontal-relative:margin" fillcolor="#e6ecf2" stroked="f">
<v:textbox><w:txbxContent>{paras}</w:txbxContent></v:textbox><w10:wrap type="topAndBottom"/></v:rect></w:pict></mc:Fallback>
</mc:AlternateContent></w:r>"""


class Pdf(holdout.Pdf):
    """Adds a Europass label column, dates above each entry, and a design template's banner and heading bars."""

    def __init__(self, canvas, opts, contact):
        super().__init__(canvas, opts, contact)
        if opts.get("entry") == "europass":
            self.indent = 135  # the content column; labels and dates end 14pt to its left

    def label(self, text, size=None):
        self.c.setFillColorRGB(*BLUE)
        self.c.setFont(self.regular, size or self.size - 1)
        self.c.drawRightString(self.left + self.indent - 14, self.y, text)
        self.c.setFillColorRGB(0, 0, 0)

    def header(self, name, parts):
        style, x = self.o.get("header"), self.left + self.indent
        if style == "europass":
            self.line(18)
            self.label("PERSONAL INFORMATION")
            self.draw(x, name, self.regular, 16)
            for part in parts:
                self.line(self.size * 1.6)
                self.c.setFillColorRGB(*BLUE)
                self.c.circle(x + 3, self.y + 3, 3, stroke=0, fill=1)  # Europass's contact icons are pictures, not text
                self.c.setFillColorRGB(0, 0, 0)
                self.draw(x + 14, part, self.regular)
        elif style == "banner":
            width, height = self.o.get("page", (612, 792))
            self.c.setFillColorRGB(*TEAL)
            self.c.rect(0, height - 96, width, 96, stroke=0, fill=1)
            self.c.setFillColorRGB(1, 1, 1)
            self.y = height - 50
            self.draw(self.left, name, self.bold, 24)
            self.y = height - 76
            for key in (key for key in CONTACT_KEYS if self.contact[key]):
                self.draw(x, ICONS[key], "ZapfDingbats", 9)
                self.draw(x + 13, self.contact[key], self.regular, 9)
                x += 13 + self.width(self.contact[key], self.regular, 9) + 16
            self.c.setFillColorRGB(0, 0, 0)
            self.y = height - 102
        else:
            super().header(name, parts)

    def heading(self, section):
        style = self.o.get("heading")
        if style not in ("label", "bar"):
            return super().heading(section)
        self.section = section
        self.y -= 8
        if style == "label":  # Europass: capitals in the label column, a rule across the content column
            self.line(self.size * 1.5)
            self.label(section["title"].upper())
            self.c.setStrokeColorRGB(*BLUE)
            self.c.setLineWidth(0.6)
            self.c.line(self.left + self.indent, self.y + 3, self.right, self.y + 3)
            self.c.setStrokeColorRGB(0, 0, 0)
            return
        self.line(self.size * 1.9)  # white heading text on a filled bar
        self.c.setFillColorRGB(*TEAL)
        self.c.rect(self.left, self.y - 5, self.right - self.left, self.size * 1.7, stroke=0, fill=1)
        self.c.setFillColorRGB(1, 1, 1)
        self.draw(self.left + 6, section["title"], self.bold, self.size + 1)
        self.c.setFillColorRGB(0, 0, 0)
        self.y -= 6

    def entry(self, entry, same_org):
        style, role, x = self.o.get("entry"), entry.get("role", entry.get("degree", "")), self.left + self.indent
        if style == "europass":  # date in the label column; title, then "Employer, City (Country)"
            self.y -= 4
            self.line()
            self.label(entry["date"])
            self.draw(x, role, self.regular, self.size + 1.5)
            self.line()
            self.draw(x, ", ".join(filter(None, (entry["org"], entry["location"]))), self.regular)
        elif style == "dates-above":  # small grey dates, then title, then "Employer | City"
            self.y -= 4
            self.line(self.size)
            self.c.setFillColorRGB(*GREY)
            self.draw(x, entry["date"], self.regular, self.size - 1.5)
            self.c.setFillColorRGB(0, 0, 0)
            self.line()
            self.draw(x, role, self.bold)
            self.line()
            self.draw(x, " | ".join(filter(None, (entry["org"], entry["location"]))), self.regular)
        else:
            super().entry(entry, same_org)

    def row(self, label, value):
        if self.o.get("entry") != "europass":
            return super().row(label, value)
        x = self.left + self.indent
        for index, line in enumerate(self.wrap(value, self.regular, self.right - x)):
            self.line()
            if index == 0 and label:
                self.label(label)
            self.draw(x, line, self.regular)


class Docx(holdout.Docx):
    """Adds a text-box header, MBA entries, an ALL-CAPS plain-text style and an international CV's tab-aligned blocks."""

    def __init__(self, opts, contact):
        super().__init__(opts)
        self.contact = contact

    def tabbed(self, label, *runs, before=0):
        par = self.p((label, ""), ("\t", ""), *runs, before=before)
        par.paragraph_format.tab_stops.add_tab_stop(TAB)
        return par

    def header(self, name, parts):
        style = self.o.get("header")
        if style == "textbox":
            lines = ((name, 40, "<w:b/>"), (" | ".join(parts), 20, ""))
            paras = "".join(f'<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:rPr>{bold}<w:sz w:val="{size}"/></w:rPr>'
                            f"<w:t>{escape(text)}</w:t></w:r></w:p>" for text, size, bold in lines)
            self.doc.add_paragraph()._p.append(parse_xml(TEXTBOX.format(paras=paras)))
        elif style == "caps":
            self.p((name.upper(), ""))
            self.p((" | ".join([parts[0].upper(), *parts[1:]]), ""))
        elif style == "personal":
            self.p((name, "b"), size=18)
            self.heading({"title": "Personal Details"})
            labels = dict(zip(CONTACT_KEYS, ("Address", "Phone", "Email", "LinkedIn")))
            for label, value in [(labels[key], self.contact[key]) for key in CONTACT_KEYS] + self.contact["personal"]:
                self.tabbed(f"{label}:", (value, ""))
        else:
            super().header(name, parts)

    def heading(self, section):
        if self.o.get("header") != "caps":
            return super().heading(section)
        self.section, rule = section, "-" * 64
        self.p((rule, ""), before=10)
        self.p((section["title"].upper(), ""))
        self.p((rule, ""))

    def entry(self, entry, same_org):
        mode, role = self.o["entry"], entry.get("role", entry.get("degree", ""))
        where = ", ".join(filter(None, (entry["org"], entry["location"])))
        if mode == "mba":
            if not same_org:
                self.p((entry["org"].upper(), "b"), ("\t" + entry["location"], ""), tab=True, before=6)
                if entry.get("descriptor"):
                    self.p((entry["descriptor"], "i"))
            self.p((role, "b"), ("\t" + entry["date"], ""), tab=True, before=2)
        elif mode == "caps":  # monospace columns lined up with spaces
            date = entry["date"].upper()
            self.p((where.upper(), ""), before=6)
            self.p((role.upper() + (" " * max(4, 76 - len(role) - len(date)) + date if date else ""), ""))
        elif mode == "tab-dates":
            self.tabbed(entry["date"], (role, "b"), before=6)
            self.tabbed("", (where, ""))
        else:
            base.DocxFlow.entry(self, entry, same_org)

    def bullet(self, text, level=0):
        if self.o["entry"] == "caps":
            return self.p(("  * " + text, ""))
        if self.o["entry"] == "tab-dates":
            return self.p((text, ""), style="List Bullet", indent=TAB + Inches(0.2))
        super().bullet(text, level)

    def row(self, label, value):
        if self.o["entry"] == "tab-dates":
            return self.tabbed(f"{label}:" if label else "", (value, ""))
        super().row(label, value)


def render(candidate, path):
    opts, contact = LAYOUTS[candidate["layout"]], candidate["contact"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = Docx(opts, contact)
    else:
        canvas = Canvas(str(path), pagesize=opts.get("page", (612, 792)))
        canvas.setTitle(f"{contact['name']} Resume")
        flow = Pdf(canvas, opts, contact)
    flow.header(contact["name"], parts)
    base.write_body(flow, candidate["sections"])
    return flow.finish(path if opts["kind"] == "docx" else parts)


NOTE = ("Second held-out calibration set: fictional candidates in layouts neither the 20 demo resumes nor holdout/ use, never used to tune "
        "the parser or score. Grades follow the demo manifest's rubric and, with expectedReadBack, were committed before the first scoring run.")

if __name__ == "__main__":
    holdout.main(HERE, LAYOUTS, render, NOTE)
