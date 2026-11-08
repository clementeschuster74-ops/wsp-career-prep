"""Build benchmark set B (15 synthetic IB / finance resumes) from candidates.json in this folder.

Part of the 50-resume resume-scorer benchmark (20 demo resumes + set A + this set). The 15 resumes span
quality (5 strong 8-10, 5 average 5-7, 5 weak 1-4) and parsing difficulty; each candidate's "traps" list in
candidates.json names the parsing hazards, and expectedAtsRisks / intentionalIssues in manifest.json repeat
them. Grades were written in candidates.json (holdout5's rubric) before any scoring run. expectedReadBack is
what a perfect parser should read: the visible text as typed, with ligature glyphs read as their letters, and
no entries for jobs whose employer, title and date lines are absent from the file.

Reuses holdout5/generate.py (and through it holdout4 .. holdout and the demo generator) for the writers, flows
and layouts; adds only a Pdf/Docx subclass for the new traps: a colored sidebar, contact icons, ligatures,
no headings, bullets-only experience and picture headings. Writes the files and manifest.json next to this
script; needs macOS's Arial and Georgia.

  .workspace-runtime/python/bin/python -I resume-builder/demo-resumes/benchmark/set-b/generate.py
  python3 resume-builder/demo-resumes/calibrate.py <port> --set resume-builder/demo-resumes/benchmark/set-b
"""
import importlib.util
import io
import json
from pathlib import Path

import pdfplumber
from PIL import Image, ImageDraw, ImageFont
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("holdout5_generate", HERE.parents[1] / "holdout5/generate.py")
holdout5 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(holdout5)
holdout4, holdout = holdout5.holdout4, holdout5.holdout
holdout3 = holdout4.holdout3
holdout2, base = holdout3.holdout2, holdout5.base

SUPPLEMENTAL = Path("/System/Library/Fonts/Supplemental")
GEORGIA = ("Georgia", "Georgia-Bold", "Georgia-Italic", "Georgia-BoldItalic")
for font, file in zip(GEORGIA, ("Georgia", "Georgia Bold", "Georgia Italic", "Georgia Bold Italic")):
    pdfmetrics.registerFont(TTFont(font, SUPPLEMENTAL / f"{file}.ttf"))
base.FONTS["Georgia"] = GEORGIA

LAYOUTS = {
    "banker-docx": holdout5.LAYOUTS["banker-docx"],
    "jake-pdf": holdout5.LAYOUTS["jake-pdf"],
    "banker-pdf": holdout5.LAYOUTS["banker-pdf"],
    "dates-left-pdf": base.LAYOUTS["dates-left-pdf"],
    "plain-docx": base.LAYOUTS["plain-docx"],
    "plain-text-pdf": base.LAYOUTS["plain-text-pdf"],
    "textbox-header-docx": holdout2.LAYOUTS["textbox-header-docx"],
    "wso-docx": holdout3.LAYOUTS["wso-docx"],
    "ligature-pdf": {"kind": "pdf", "font": "Georgia", "size": 10, "margin": 42, "ligatures": True, "entry": "org-line"},
    "icons-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10, "header": "icons"},
    "sidebar-color-pdf": {"kind": "pdf", "font": "Helvetica", "size": 9.5, "sidebar_color": True},
    "crammed-pdf": {"kind": "pdf", "font": "Helvetica", "size": 8, "lead": 1.12, "margin": 30, "align": "left", "name_size": 14},
    "image-headings-docx": {"kind": "docx", "font": "Calibri", "size": 10.5, "entry": "tabs", "heading": "image"},
    "no-headings-pdf": {"kind": "pdf", "font": "Times", "size": 11, "heading": "none"},
    "bullets-only-pdf": {"kind": "pdf", "font": "Helvetica", "size": 10.5, "margin": 50, "align": "left"},
}
LIGATURES = (("ffi", "ﬃ"), ("ff", "ﬀ"), ("fi", "ﬁ"), ("fl", "ﬂ"))
ICONS = {"location": "★", "phone": "✆", "email": "✉", "link": "★"}  # ZapfDingbats glyphs, as icon fonts leave them in the text layer
SIDEBAR, NAVY = 200, (0.10, 0.20, 0.38)


def heading_picture(title, width=1752):
    """A section heading as a picture of text with a rule under it (no text layer, no alt text)."""
    image = Image.new("RGB", (width, 84), "white")
    pen = ImageDraw.Draw(image)
    pen.text((0, 6), title.upper(), font=ImageFont.truetype(str(SUPPLEMENTAL / "Arial Bold.ttf"), 46), fill=(20, 40, 90))
    pen.line([(0, 72), (width, 72)], fill=(20, 40, 90), width=3)
    buffer = io.BytesIO()
    image.save(buffer, "PNG")
    buffer.seek(0)
    return buffer


class Pdf(holdout4.Pdf):
    """Adds ligature glyphs, a contact line with icons, no-heading and bullets-only flows, and a text colour for the sidebar."""
    ink = (0, 0, 0)

    def lig(self, text):
        if self.o.get("ligatures"):
            for letters, glyph in LIGATURES:
                text = text.replace(letters, glyph)
        return text

    def width(self, text, font, size=None):
        return super().width(self.lig(text), font, size)

    def draw(self, x, text, font, size=None, align="left"):
        self.c.setFillColorRGB(*self.ink)
        super().draw(x, self.lig(text), font, size, align)

    def header(self, name, parts):
        if self.o.get("header") != "icons":
            return super().header(name, parts)
        self.line(22)
        self.draw(self.left, name, self.bold, 20, "center")
        items = [(ICONS[key], self.contact[key]) for key in ("location", "phone", "email", "link") if self.contact[key]]
        widths = [14 + self.width(text, self.regular) for _, text in items]
        x = (self.left + self.right - sum(widths) - 14 * (len(items) - 1)) / 2
        self.line(self.size * 1.8)
        for (icon, text), width in zip(items, widths):
            self.draw(x, icon, "ZapfDingbats", self.size)
            self.draw(x + 14, text, self.regular)
            x += width + 14
        self.y -= 4

    def heading(self, section):
        if self.o.get("heading") != "none":
            return super().heading(section)
        self.section = section
        self.y -= 10

    def entry(self, entry, same_org):
        if entry.get("hideEntryLine"):  # bullets-only experience: the jobs are named only inside their bullets
            self.y -= 4
            return
        super().entry(entry, same_org)


class Docx(holdout4.Docx):
    """Adds section headings drawn as pictures."""

    def heading(self, section):
        if self.o.get("heading") != "image":
            return super().heading(section)
        self.section = section
        self.p(("", ""), before=8).add_run().add_picture(heading_picture(section["title"]), width=self.text_width)

    def entry(self, entry, same_org):
        if not entry.get("hideEntryLine"):
            super().entry(entry, same_org)


def sidebar_body(flow, canvas, contact, parts, sections):
    """Navy left column with the name and contact in white, then education and skills; the other sections on the right."""
    opts = flow.o
    canvas.setFillColorRGB(*NAVY)
    canvas.rect(0, 0, SIDEBAR, 792, stroke=0, fill=1)
    flow.ink, flow.left, flow.right = (1, 1, 1), 22, SIDEBAR - 16
    flow.o = {**opts, "align": "left", "entry": "stack", "heading": "plain"}
    for word in contact["name"].split():
        flow.line(26)
        flow.draw(flow.left, word, flow.bold, 22)
    flow.y -= 6
    flow.heading({"title": "Contact"})
    for part in parts:
        flow.row("", part)
    base.write_body(flow, [section for section in sections if section["key"] in ("education", "skills")])
    flow.ink, flow.left, flow.right, flow.y, flow.o = (0, 0, 0), SIDEBAR + 20, 612 - 30, flow.top, {**opts, "heading": "rule"}
    base.write_body(flow, [section for section in sections if section["key"] not in ("education", "skills")])


def render(candidate, path):
    opts, contact = LAYOUTS[candidate["layout"]], candidate["contact"]
    parts = base.contact_parts(contact)
    if opts["kind"] == "docx":
        flow = Docx(opts, contact)
        flow.header(contact["name"], parts)
        base.write_body(flow, candidate["sections"])
        return flow.finish(path)
    canvas = Canvas(str(path), pagesize=(612, 792))
    canvas.setTitle(f"{contact['name']} Resume")
    flow = Pdf(canvas, opts, contact)
    if opts.get("sidebar_color"):
        sidebar_body(flow, canvas, contact, parts, candidate["sections"])
    else:
        flow.header(contact["name"], parts)
        base.write_body(flow, candidate["sections"])
    return flow.finish(parts)


def expected_read_back(candidate):
    """What a perfect parser reads: the spec's contact and entries, minus jobs the file shows no employer / title / date line for."""
    result = base.expected_read_back(candidate)
    result["entries"] = [{"section": section["title"], "org": entry["org"], "role": entry.get("role", entry.get("degree")) or None, "date": entry["date"] or None}
                         for section in candidate["sections"] for entry in section.get("entries", []) if not entry.get("hideEntryLine")]
    return result


NOTE = ("Benchmark set B: 15 synthetic investment banking resumes (5 strong, 5 average, 5 weak) for the resume-scorer benchmark, spanning career stages "
        "and parsing difficulty (colored sidebar, dates column, icons, picture headings, text box, 8pt crammed, ligatures, ISO and MM/YYYY dates, "
        "no headings, comma-blob skills, bullets-only experience). Grades were written in candidates.json before any scoring run. All people, "
        "firms and schools are fictional.")

if __name__ == "__main__":
    holdout.main(HERE, LAYOUTS, render, NOTE)
    data = json.loads((HERE / "candidates.json").read_text())
    manifest = json.loads((HERE / "manifest.json").read_text())
    order = ["id", "filename", "person", "financeRole", "field", "template", "layout", "qualityLevel", "format", "qualityScore", "pageCount",
             "intentionalIssues", "plannedTypos", "expectedReadBack", "expectedAtsRisks"]
    every_typo = {typo["word"] for candidate in data["candidates"] for typo in candidate["plannedTypos"]}
    for n, (resume, candidate) in enumerate(zip(manifest["resumes"], data["candidates"]), 1):
        resume |= {"id": f"bench-b-{n:02d}-{candidate['slug']}", "field": candidate["field"], "plannedTypos": candidate["plannedTypos"],
                   "expectedReadBack": expected_read_back(candidate)}
        text = holdout5.text_of(HERE / resume["filename"])
        planted = {typo["word"] for typo in candidate["plannedTypos"]}
        assert {word for word in every_typo if word in text} == planted, f"{resume['filename']}: planted typos differ from the text"
        if candidate["layout"] == "ligature-pdf":  # the glyphs are in the character stream even where extract_text expands them to letters
            with pdfplumber.open(HERE / resume["filename"]) as pdf:
                assert any(char["text"] == "\ufb01" for char in pdf.pages[0].chars), f"{resume['filename']}: no ligature glyphs"
    manifest["resumes"] = [{key: resume[key] for key in order} for resume in manifest["resumes"]]
    (HERE / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    print("Planted typos found verbatim; clean files contain none.")
