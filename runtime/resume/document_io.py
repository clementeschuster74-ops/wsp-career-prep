from __future__ import annotations

from base64 import b64decode
from contextlib import contextmanager, suppress
from copy import deepcopy
from functools import lru_cache
import hashlib
from io import BytesIO
from html import escape
import json
from pathlib import Path
import itertools
import re
import threading
import unicodedata
import zlib
from zipfile import BadZipFile, ZipFile

from docx import Document
from docx.opc.exceptions import PackageNotFoundError
from lxml.etree import LxmlError
from docx.opc.constants import RELATIONSHIP_TYPE
from docx.enum.style import WD_STYLE_TYPE
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_LINE_SPACING, WD_TAB_ALIGNMENT, WD_TAB_LEADER
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor
from docx.table import Table
from docx.text.paragraph import Paragraph
from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.enums import TA_LEFT, TA_CENTER, TA_RIGHT, TA_JUSTIFY
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas
from reportlab.platypus import Paragraph as PdfParagraph
import pdfplumber
from pdfminer import pdftypes
from pdfminer.pdfdevice import PDFDevice
from pdfminer.pdfinterp import PDFPageInterpreter

from resume_import import REVIEW_TITLE, heading_kind, import_text, is_location, line_date, parse_contact as _parse_contact
from resume_core import (
    TEMPLATE_SPEC,
    US_STATE_ABBREVIATIONS,
    resolve_design, display_entry_date, display_entries, display_name, bullet_marker, contact_delimiter,
    blank_resume,
    deterministic_resume_audit,
    find_node,
    iter_nodes,
    new_id,
    standardize_resume_candidate,
    utc_now,
    validate_resume,
    normalize_bullet_formatting,
    bullet_inline_parts,
    safe_inline_href,
    text_fragments,
    visible_node_ids,
)


ROOT = Path(__file__).resolve().parent
TEMPLATE = ROOT / "template" / "Anonymized_Random_Resume.docx"
DOCX_MIME = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
PDF_MIME = "application/pdf"
FONT_PARTS = {
    "regular": "word/fonts/Garamond-regular.ttf",
    "bold": "word/fonts/Garamond-bold.ttf",
    "italic": "word/fonts/Garamond-italic.ttf",
    "bold-italic": "word/fonts/Garamond-boldItalic.ttf",
}
FONT_NAMES = {
    "regular": "ResumeGaramond",
    "bold": "ResumeGaramond-Bold",
    "italic": "ResumeGaramond-Italic",
    "bold-italic": "ResumeGaramond-BoldItalic",
}
_font_lock = threading.Lock()
_fonts_registered = set()

FONT_FAMILIES = {"garamond": "Garamond", "times": "Times New Roman", "georgia": "Georgia", "arial": "Arial", "verdana": "Verdana", "courier": "Courier New"}
SYSTEM_FONTS = Path("/System/Library/Fonts/Supplemental")
# Linux has no Arial; Liberation Sans has its metrics (fonts-liberation, which playwright install --with-deps adds).
LIBERATION_SANS = Path("/usr/share/fonts/truetype/liberation")
FONT_SUFFIXES = {"regular": "", "bold": " Bold", "italic": " Italic", "bold-italic": " Bold Italic"}
CONTACT_SYMBOL_FONTS = {"floral": ("Zapf Dingbats", "ZapfDingbats"), "diamond": ("Apple Symbols", "Apple Symbols")}

def available_fonts():
    available = []
    for key in FONT_FAMILIES:
        try:
            for face in FONT_PARTS:
                font_bytes(face, key)
        except (OSError, ValueError):
            continue
        available.append(key)
    return available


ACCENT_COLORS = {
    "ink": "303030",
    "primary-blue": "0B8ECC",
    "program-blue": "203766",
    "corporate-slate": "22384E",
    "orange": "FF501A",
}
PRESETS = {"classic", "wsp", "compact", "modern", "workday"}
INK_COLOR = HexColor("#303030")


class LayoutOverflow(ValueError):
    def __init__(self, node_id: str, field: str, message: str, *, axis: str = "", overflow_pt: float | None = None):
        super().__init__(message)
        self.node_id = node_id
        self.field = field
        self.axis = axis
        self.overflow_pt = overflow_pt


class ImportUploadError(ValueError):
    def __init__(self, code: str, message: str, status: int = 400):
        super().__init__(message)
        self.code = code
        self.status = status


def font_bytes(face: str, font_id: str = "garamond") -> bytes:
    if face not in FONT_PARTS or font_id not in FONT_FAMILIES:
        raise ValueError("Unknown font face.")
    if font_id != "garamond":
        path = SYSTEM_FONTS / f"{FONT_FAMILIES[font_id]}{FONT_SUFFIXES[face]}.ttf"
        if font_id == "arial" and not path.is_file():
            path = LIBERATION_SANS / f"LiberationSans-{FONT_SUFFIXES[face].replace(' ', '') or 'Regular'}.ttf"
        if not path.is_file():
            raise ValueError("This resume font is unavailable on this computer. Choose Garamond in Design.")
        return path.read_bytes()
    try:
        with ZipFile(TEMPLATE) as archive:
            return archive.read(FONT_PARTS[face])
    except (OSError, BadZipFile, KeyError) as exc:
        raise ValueError("The bundled Garamond font is unavailable. Restore template/Anonymized_Random_Resume.docx from the application distribution.") from exc


def _font_names(font_id):
    return FONT_NAMES if font_id == "garamond" else {face: f"Resume-{font_id}-{face}" for face in FONT_PARTS}


def _register_pdf_fonts(font_id="garamond") -> None:
    if font_id in _fonts_registered:
        return
    with _font_lock:
        if font_id in _fonts_registered:
            return
        for face, name in _font_names(font_id).items():
            stream = BytesIO(font_bytes(face, font_id))
            stream.name = f"{font_id}-{face}.ttf"
            pdfmetrics.registerFont(TTFont(name, stream))
        names = _font_names(font_id)
        pdfmetrics.registerFontFamily(names["regular"], normal=names["regular"], bold=names["bold"], italic=names["italic"], boldItalic=names["bold-italic"])
        _fonts_registered.add(font_id)


def _contact_parts(personal, fmt):
    keys = ("address", "phone", "email", "website") + (("workPreferences",) if fmt.get("groupWorkPreferences") != "on" else ())
    values = [(key, personal.get(key, "")) for key in keys if personal.get(key)]
    symbol_family = CONTACT_SYMBOL_FONTS.get(fmt["delimiter"], (None,))[0]
    parts = []
    for index, (key, value) in enumerate(values):
        if index:
            parts.append((contact_delimiter(fmt["delimiter"]), symbol_family, None, fmt.get("contactSpacing", 0)))
        href = "mailto:" + value if key == "email" else value if key == "website" else ""
        if key == "website" and re.match(r"^[^\s/:?#]+\.[^\s/:?#]+(?:[/?#]|$)", value):
            href = "https://" + value
        parts.append((value, None, href if safe_inline_href(href) else None, 0))
    return parts


def _pdf_contact_symbol_font(style):
    family, filename = CONTACT_SYMBOL_FONTS[style]
    name = f"ResumeContact-{style}"
    with _font_lock:
        if name not in _fonts_registered:
            path = SYSTEM_FONTS.parent / f"{filename}.ttf"
            if not path.is_file():
                raise ValueError(f"{family} is unavailable on this computer. Choose another contact separator in Design.")
            pdfmetrics.registerFont(TTFont(name, str(path)))
            _fonts_registered.add(name)
    return name


def available_contact_delimiters():
    available = ["bar", "dot", "dash", "none"]
    for style in CONTACT_SYMBOL_FONTS:
        try:
            _pdf_contact_symbol_font(style)
        except (OSError, ValueError):
            continue
        available.append(style)
    return available


def _presentation(resume: dict) -> dict[str, str]:
    raw = resume.get("presentation") if isinstance(resume.get("presentation"), dict) else {}
    preset = raw.get("preset", raw.get("template", "classic"))
    accent = raw.get("accent", "ink")
    return {
        "preset": preset if preset in PRESETS else "classic",
        "accent": accent if accent in ACCENT_COLORS else "ink",
        "format": raw.get("format", {}),
    }


def _template_contract(presentation: dict[str, str]) -> tuple[dict, dict]:
    design = resolve_design(presentation)
    return design["roles"], design["spacing"]


def _docx_font(run, role: dict, *, bold: bool | None = None, italic: bool | None = None, small_caps: bool = False, color: str = "303030", family: str | None = None) -> None:
    family = family or FONT_FAMILIES[role.get("font", "garamond")]
    run.font.name = family
    run.font.size = Pt(role["sizePt"])
    run.bold = role.get("bold", False) if bold is None else bold
    run.italic = role.get("italic", False) if italic is None else italic
    run.underline = role.get("underline", False)
    run.font.strike = role.get("strike", False)
    run.font.small_caps = small_caps
    run.font.color.rgb = RGBColor.from_string(color)
    fonts = run._element.get_or_add_rPr().get_or_add_rFonts()
    for attribute in ("ascii", "hAnsi", "eastAsia", "cs"):
        fonts.set(qn(f"w:{attribute}"), family)


def _style(doc: Document, name: str, role: dict, *, alignment=None):
    try:
        style = doc.styles[name]
    except KeyError:
        style = doc.styles.add_style(name, WD_STYLE_TYPE.PARAGRAPH)
    family = FONT_FAMILIES[role.get("font", "garamond")]
    style.font.name = family
    style.font.size = Pt(role["sizePt"])
    style.font.bold = role.get("bold", False)
    style.font.italic = role.get("italic", False)
    style.font.underline = role.get("underline", False)
    style.font.strike = role.get("strike", False)
    style.font.color.rgb = RGBColor.from_string("303030")
    rpr = style.element.get_or_add_rPr()
    fonts = rpr.get_or_add_rFonts()
    for attribute in ("ascii", "hAnsi", "eastAsia", "cs"):
        fonts.set(qn(f"w:{attribute}"), family)
    fmt = style.paragraph_format
    fmt.space_before = Pt(0)
    fmt.space_after = Pt(0)
    fmt.line_spacing_rule = WD_LINE_SPACING.EXACTLY
    fmt.line_spacing = Pt(role["lineHeightPt"])
    if alignment is not None:
        style.paragraph_format.alignment = alignment
    return style


def _prepare_document(roles: dict, presentation: dict[str, str]) -> Document:
    if not TEMPLATE.exists():
        raise FileNotFoundError(f"Missing template: {TEMPLATE}")
    doc = Document(TEMPLATE)
    body = doc._element.body
    for child in list(body):
        if child.tag != qn("w:sectPr"):
            body.remove(child)
    section = doc.sections[0]
    design = resolve_design(presentation)
    page = design["page"]
    section.page_width = Inches(page["widthIn"])
    section.page_height = Inches(page["heightIn"])
    section.top_margin = Inches(page["marginTopIn"])
    section.right_margin = Inches(page["marginRightIn"])
    section.bottom_margin = Inches(page["marginBottomIn"])
    section.left_margin = Inches(page["marginLeftIn"])

    header_alignment = {"left": WD_ALIGN_PARAGRAPH.LEFT, "center": WD_ALIGN_PARAGRAPH.CENTER, "right": WD_ALIGN_PARAGRAPH.RIGHT}[design["format"]["headerAlign"]]
    _style(doc, "Resume Name", roles["name"], alignment=header_alignment)
    _style(doc, "Resume Contact", roles["contact"], alignment=header_alignment)
    _style(doc, "Resume Work Preferences", roles["contact"], alignment=header_alignment)
    _style(doc, "Resume Section", roles["sectionHeading"])
    _style(doc, "Resume Organization", roles["organization"])
    _style(doc, "Resume Organization Group", roles["organization"])
    _style(doc, "Resume Grouped Role", roles["role"])
    _style(doc, "Resume Role", roles["role"])
    _style(doc, "Resume Education Detail", roles["detail"])
    _style(doc, "Resume Detail", roles["detail"])
    _style(doc, "Resume Transaction", roles["detail"])
    _style(doc, "Resume Bullet", roles["bullet"], alignment=WD_ALIGN_PARAGRAPH.LEFT if design["format"]["bulletAlign"] == "left" else WD_ALIGN_PARAGRAPH.JUSTIFY)
    _style(doc, "Resume Sub Bullet", roles["bullet"], alignment=WD_ALIGN_PARAGRAPH.LEFT if design["format"]["bulletAlign"] == "left" else WD_ALIGN_PARAGRAPH.JUSTIFY)
    _style(doc, "Resume Embedded Transaction", roles["detail"])
    _style(doc, "Resume Group Bullet", roles["bullet"])
    _style(doc, "Resume Group Sub Bullet", roles["bullet"])
    _style(doc, "Resume Labeled", roles["labeledRow"])
    return doc


def _bottom_border(paragraph, color: str = "303030") -> None:
    ppr = paragraph._p.get_or_add_pPr()
    borders = ppr.find(qn("w:pBdr"))
    if borders is None:
        borders = OxmlElement("w:pBdr")
        ppr.append(borders)
    bottom = OxmlElement("w:bottom")
    bottom.set(qn("w:val"), "single")
    bottom.set(qn("w:sz"), "2")
    bottom.set(qn("w:space"), "1")
    bottom.set(qn("w:color"), color)
    borders.append(bottom)


def _add_section_heading(doc: Document, title: str, presentation: dict[str, str], roles: dict, spacing: dict) -> None:
    paragraph = doc.add_paragraph(style="Resume Section")
    paragraph.paragraph_format.space_before = Pt(spacing["sectionBeforePt"])
    paragraph.paragraph_format.space_after = Pt(spacing["sectionAfterPt"])
    fmt = resolve_design(presentation)["format"]
    run = paragraph.add_run(title.upper() if fmt["headingCase"] == "upper" else title)
    color = fmt["accentColor"].lstrip("#")
    small_caps = fmt["headingCase"] == "auto" and (presentation["preset"] == "wsp" or title.lower() != "professional experience")
    _docx_font(run, roles["sectionHeading"], small_caps=small_caps, color=color)
    if fmt["headingLine"] == "solid":
        _bottom_border(paragraph, color)


def _right_tab(paragraph, leader=WD_TAB_LEADER.SPACES) -> None:
    section = paragraph.part.document.sections[0]
    width = section.page_width - section.left_margin - section.right_margin
    paragraph.paragraph_format.tab_stops.add_tab_stop(width, WD_TAB_ALIGNMENT.RIGHT, leader)


def _add_org_line(doc: Document, entry: dict, roles: dict, spacing: dict, *, first: bool = False, fmt: dict) -> None:
    paragraph = doc.add_paragraph(style="Resume Organization Group" if entry["type"] == "experience-group" else "Resume Organization")
    paragraph.paragraph_format.space_before = Pt(0 if first else spacing["entryBeforePt"])
    paragraph.paragraph_format.keep_with_next = True
    _right_tab(paragraph)
    run = paragraph.add_run(entry.get("organization", ""))
    _docx_font(run, roles["organization"])
    location = entry.get("location", "")
    run = paragraph.add_run(f" | {location}" if location else "")
    _docx_font(run, roles["organization"], bold=False)
    run = paragraph.add_run(f"\t{display_entry_date(entry, fmt)}")
    _docx_font(run, roles["organization"], bold=False)


def _is_bullet_guide(text: str) -> bool:
    return bool(re.fullmatch(r"[_`]{3,}", re.sub(r"\s", "", text)))


def _docx_bullet_marker(paragraph, marker):
    """Native numbering anchors the marker while paragraph text changes alignment."""
    if not marker:
        paragraph.paragraph_format.first_line_indent = Pt(0)
        return
    numbering = paragraph.part.numbering_part.element
    abstract_id = max([int(el.get(qn("w:abstractNumId"))) for el in numbering.findall(qn("w:abstractNum"))], default=-1) + 1
    abstract = OxmlElement("w:abstractNum")
    abstract.set(qn("w:abstractNumId"), str(abstract_id))
    level = OxmlElement("w:lvl")
    level.set(qn("w:ilvl"), "0")
    for tag, value in (("start", "1"), ("numFmt", "bullet"), ("suff", "tab"), ("lvlText", marker), ("lvlJc", "left")):
        element = OxmlElement(f"w:{tag}")
        element.set(qn("w:val"), value)
        level.append(element)
    abstract.append(level)
    first_number = numbering.find(qn("w:num"))
    numbering.insert(numbering.index(first_number) if first_number is not None else len(numbering), abstract)
    number = numbering.add_num(abstract_id)
    number_properties = paragraph._p.get_or_add_pPr().get_or_add_numPr()
    number_properties.get_or_add_ilvl().val = 0
    number_properties.get_or_add_numId().val = number.numId


def _docx_hyperlink(doc, paragraph, run, href):
    link = OxmlElement("w:hyperlink")
    link.set(qn("r:id"), doc.part.relate_to(href, RELATIONSHIP_TYPE.HYPERLINK, is_external=True))
    link.append(run._r)
    paragraph._p.append(link)


def _add_formatted_bullet(doc, paragraph, bullet, role, marker, link_color):
    formatting = normalize_bullet_formatting(bullet.get("text", ""), bullet.get("formatting"))
    paragraph.alignment = {"left": WD_ALIGN_PARAGRAPH.LEFT, "center": WD_ALIGN_PARAGRAPH.CENTER,
                           "right": WD_ALIGN_PARAGRAPH.RIGHT, "justify": WD_ALIGN_PARAGRAPH.JUSTIFY}[formatting["align"]]
    _docx_bullet_marker(paragraph, marker)
    for text, marks in bullet_inline_parts(bullet):
        run = paragraph.add_run(text)
        _docx_font(run, role, bold=marks.get("bold", role.get("bold", False)), italic=marks.get("italic", role.get("italic", False)))
        run.underline = marks.get("underline", False)
        run.font.strike = marks.get("strike", False)
        if marks.get("href"):
            run.font.color.rgb = RGBColor.from_string(link_color.lstrip("#"))
            _docx_hyperlink(doc, paragraph, run, marks["href"])


def _add_bullet(doc: Document, bullet: dict, roles: dict, spacing: dict, *, first: bool, fmt: dict, index: int = 0, grouped: bool = False) -> None:
    nested = bullet.get("level", 0) == 1
    style = ("Resume Group Sub Bullet" if nested else "Resume Group Bullet") if grouped else ("Resume Sub Bullet" if nested else "Resume Bullet")
    paragraph = doc.add_paragraph(style=style)
    inset = spacing["subBulletInsetPt"] if nested else spacing["bulletInsetPt"]
    paragraph.paragraph_format.space_before = Pt(spacing["roleToBulletsPt"] if first else spacing["bulletToBulletPt"])
    paragraph.paragraph_format.left_indent = Pt(inset)
    paragraph.paragraph_format.first_line_indent = Pt(-14.25 if nested else -inset)
    paragraph.paragraph_format.tab_stops.add_tab_stop(Pt(inset))
    marker = bullet_marker(fmt["bulletStyle"], bullet.get("level", 0), index)
    if normalize_bullet_formatting(bullet.get("text", ""), bullet.get("formatting")) and not _is_bullet_guide(bullet.get("text", "")):
        _add_formatted_bullet(doc, paragraph, bullet, roles["bullet"], marker, fmt["linkColor"])
        return
    run = paragraph.add_run(f"{marker}\t" if marker else "")
    _docx_font(run, roles["bullet"])
    text = bullet.get("text", "")
    if _is_bullet_guide(text):
        _right_tab(paragraph, WD_TAB_LEADER.LINES)
        # With no marker, the first tab still reaches the bullet text inset.
        text = "\t" if marker or not inset else "\t\t"
    run = paragraph.add_run(text)
    _docx_font(run, roles["bullet"])


def _visible(items: list[dict]) -> list[dict]:
    return [item for item in items if not item.get("hidden")]


def _add_transaction(doc: Document, group: dict, roles: dict, spacing: dict, fmt: dict, *, embedded: bool = False) -> None:
    paragraph = doc.add_paragraph(style="Resume Embedded Transaction" if embedded else "Resume Transaction")
    paragraph.paragraph_format.space_before = Pt(spacing["transactionBeforePt"])
    paragraph.paragraph_format.space_after = Pt(0)
    paragraph.paragraph_format.keep_with_next = bool(_visible(group.get("bullets", [])))
    run = paragraph.add_run(group.get("title", ""))
    _docx_font(run, roles["detail"], bold=True)
    run.font.underline = True
    _add_bullet_list(doc, group.get("bullets", []), roles, spacing, fmt, grouped=embedded)


def _add_bullet_list(doc: Document, bullets: list[dict], roles: dict, spacing: dict, fmt: dict, *, grouped: bool = False) -> None:
    ordinal = 0
    for index, node in enumerate(_visible(bullets)):
        if node["type"] == "transaction":
            _add_transaction(doc, node, roles, spacing, fmt, embedded=True)
        else:
            _add_bullet(doc, node, roles, spacing, first=index == 0, fmt=fmt, index=ordinal, grouped=grouped)
            ordinal += 1


def build_docx(resume: dict, *, check_fit=True) -> bytes:
    if resume.get("documentRef"):
        raise ValueError("This resume requires its complete Docs document for export.")
    validate_resume(resume)
    # The PDF renderer is the authoritative physical one-page fit check.
    if check_fit:
        build_pdf(resume)
    presentation = _presentation(resume)
    roles, spacing = _template_contract(presentation)
    fmt = resolve_design(presentation)["format"]
    doc = _prepare_document(roles, presentation)
    doc.core_properties.title = resume.get("title", "Resume")
    doc.core_properties.subject = "AI Resume Builder export"
    doc.core_properties.comments = "Generated from the canonical structured resume model."

    for section in _visible(resume["sections"]):
        entries = display_entries(section.get("entries", []), fmt)
        if section["type"] == "personal":
            if not entries:
                continue
            personal = entries[0]
            paragraph = doc.add_paragraph(style="Resume Name")
            name = personal.get("name", "")
            run = paragraph.add_run(display_name(name, fmt["nameCase"]))
            name_color = fmt["accentColor"].lstrip("#")
            _docx_font(run, roles["name"], color=name_color)
            paragraph = doc.add_paragraph(style="Resume Contact")
            paragraph.paragraph_format.space_before = Pt(spacing["contactBeforePt"])
            for text, family, href, padding in _contact_parts(personal, fmt):
                pieces = [(text[0], padding), (text[1:-1], 0), (text[-1], padding)] if padding else [(text, 0)]
                for content, extra in pieces:
                    run = paragraph.add_run(content)
                    _docx_font(run, roles["contact"], family=family, color=fmt["linkColor"].lstrip("#") if href else "303030")
                    if extra:
                        spacing_element = OxmlElement("w:spacing")
                        spacing_element.set(qn("w:val"), str(round(extra * 20)))
                        run._r.get_or_add_rPr().append(spacing_element)
                    if href:
                        _docx_hyperlink(doc, paragraph, run, href)
            if fmt.get("groupWorkPreferences") == "on" and personal.get("workPreferences"):
                paragraph = doc.add_paragraph(style="Resume Work Preferences")
                paragraph.paragraph_format.space_before = Pt(spacing["detailGapPt"])
                _docx_font(paragraph.add_run(personal["workPreferences"]), roles["contact"])
            continue

        _add_section_heading(doc, section.get("title", ""), presentation, roles, spacing)
        first_entry = True
        for entry in entries:
            if entry["type"] == "education":
                _add_org_line(doc, entry, roles, spacing, first=first_entry, fmt=fmt)
                paragraph = doc.add_paragraph(style="Resume Education Detail")
                _right_tab(paragraph)
                run = paragraph.add_run(entry.get("degree", ""))
                _docx_font(run, roles["detail"], italic=True)
                if entry.get("gpa"):
                    run = paragraph.add_run("\tGPA: ")
                    _docx_font(run, roles["detail"], bold=True)
                    run = paragraph.add_run(entry["gpa"])
                    _docx_font(run, roles["detail"])
                for detail in _visible(entry.get("details", [])):
                    paragraph = doc.add_paragraph(style="Resume Detail")
                    paragraph.paragraph_format.space_before = Pt(spacing["detailGapPt"])
                    if detail.get("label"):  # an imported line such as "Dean's List" has none: no stray ": "
                        run = paragraph.add_run(f"{detail['label']}: ")
                        _docx_font(run, roles["detail"], bold=True)
                    run = paragraph.add_run(detail.get("value", ""))
                    _docx_font(run, roles["detail"])
            elif entry["type"] == "experience":
                _add_org_line(doc, entry, roles, spacing, first=first_entry, fmt=fmt)
                paragraph = doc.add_paragraph(style="Resume Role")
                paragraph.paragraph_format.space_after = Pt(0)
                paragraph.paragraph_format.keep_with_next = bool(_visible(entry.get("bullets", [])))
                run = paragraph.add_run(entry.get("role", ""))
                _docx_font(run, roles["role"])
                _add_bullet_list(doc, entry.get("bullets", []), roles, spacing, fmt)
            elif entry["type"] == "experience-group":
                _add_org_line(doc, entry, roles, spacing, first=first_entry, fmt=fmt)
                for index, position in enumerate(entry["entries"]):
                    paragraph = doc.add_paragraph(style="Resume Grouped Role")
                    paragraph.paragraph_format.space_before = Pt(spacing["entryBeforePt"] if index else 0)
                    paragraph.paragraph_format.keep_with_next = bool(_visible(position.get("bullets", [])))
                    _right_tab(paragraph)
                    _docx_font(paragraph.add_run(position.get("role", "")), roles["role"])
                    _docx_font(paragraph.add_run("\t" + display_entry_date(position, fmt)), roles["organization"], bold=False)
                    _add_bullet_list(doc, position.get("bullets", []), roles, spacing, fmt)
            elif entry["type"] == "transaction":
                _add_transaction(doc, entry, roles, spacing, fmt)
            elif entry["type"] == "labeled":
                paragraph = doc.add_paragraph(style="Resume Labeled")
                paragraph.paragraph_format.space_before = Pt(0 if first_entry else spacing["detailGapPt"])
                run = paragraph.add_run(f"{entry.get('label')}: " if entry.get("label") else "")
                _docx_font(run, roles["labeledRow"], bold=True)
                run = paragraph.add_run(entry.get("value", ""))
                _docx_font(run, roles["labeledRow"])
            first_entry = False

    output = BytesIO()
    doc.save(output)
    return output.getvalue()


def _wrap(text: str, font: str, size: float, width: float) -> list[str]:
    words = text.split()
    if not words:
        return [""]
    lines: list[str] = []
    current = words.pop(0)
    while True:
        if pdfmetrics.stringWidth(current, font, size) > width:
            chunk = ""
            for char in current:
                if chunk and pdfmetrics.stringWidth(chunk + char, font, size) > width:
                    lines.append(chunk)
                    chunk = char
                else:
                    chunk += char
            current = chunk
        if not words:
            break
        candidate = f"{current} {words[0]}"
        if pdfmetrics.stringWidth(candidate, font, size) <= width:
            current = candidate
            words.pop(0)
            continue
        lines.append(current)
        current = words.pop(0)
    lines.append(current)
    return lines


def _pdf_font(role: dict, *, bold: bool | None = None, italic: bool | None = None) -> str:
    is_bold = role.get("bold", False) if bold is None else bold
    is_italic = role.get("italic", False) if italic is None else italic
    return _font_names(role.get("font", "garamond"))["bold-italic" if is_bold and is_italic else "bold" if is_bold else "italic" if is_italic else "regular"]


def _pdf_bullet_paragraph(bullet, role, link_color="#303030"):
    formatting = normalize_bullet_formatting(bullet.get("text", ""), bullet.get("formatting"))
    if not formatting or not bullet.get("text", "").strip():
        return None
    fragments = []
    for text, marks in bullet_inline_parts(bullet):
        content = escape(text).replace("\n", "<br/>")
        for mark, tag in (("bold", "b"), ("italic", "i"), ("underline", "u"), ("strike", "strike")):
            if marks.get(mark):
                content = f"<{tag}>{content}</{tag}>"
        if marks.get("href"):
            content = f'<a href="{escape(marks["href"], quote=True)}" color="{link_color}">{content}</a>'
        fragments.append(content)
    style = ParagraphStyle("ResumeInlineBullet", fontName=_pdf_font(role), fontSize=role["sizePt"],
                           leading=role["lineHeightPt"], textColor=INK_COLOR, spaceBefore=0, spaceAfter=0,
                           alignment={"left": TA_LEFT, "center": TA_CENTER, "right": TA_RIGHT, "justify": TA_JUSTIFY}[formatting["align"]])
    return PdfParagraph("".join(fragments), style)


def bullet_line_count(text: str, level: int = 0, presentation: dict | None = None, formatting: dict | None = None) -> int:
    if level not in {0, 1}:
        raise ValueError("Bullet level must be 0 or 1.")
    if _is_bullet_guide(text):
        return 1
    design = resolve_design(presentation or {})
    page, spacing = design["page"], design["spacing"]
    role = design["roles"]["bullet"]
    _register_pdf_fonts(role["font"])
    content_width = (page["widthIn"] - page["marginLeftIn"] - page["marginRightIn"]) * 72
    text_width = content_width - (spacing["subBulletInsetPt"] if level == 1 else spacing["bulletInsetPt"])
    paragraph = _pdf_bullet_paragraph({"text": text, "formatting": formatting}, role)
    if paragraph:
        _, height = paragraph.wrap(text_width, 1_000_000)
        return round(height / role["lineHeightPt"])
    return len(_wrap(text, _pdf_font(role), role["sizePt"], text_width))


def bullet_pdf_layout(resume: dict, node_id: str) -> dict:
    """Measure glyph advances from the actual export draw path, in physical points."""
    node, _ = find_node(resume, node_id)
    if node.get("type") != "bullet":
        return {"measurable": False, "lines": 0, "horizontalOverflow": False, "forcedWordBreak": False}
    # Each measurement renders and re-parses a PDF; unchanged bullets reuse it between analyses.
    return dict(_bullet_pdf_layout(node.get("text", ""), node.get("level", 0), json.dumps(node.get("formatting"), sort_keys=True),
                                   json.dumps(_presentation(resume), sort_keys=True)))


@lru_cache(maxsize=512)
def _bullet_pdf_layout(text: str, level: int, formatting: str, presentation: str) -> dict:
    node = {"id": "bullet", "type": "bullet", "text": text, "level": level, "formatting": json.loads(formatting)}
    result = {"measurable": False, "lines": 0, "horizontalOverflow": False, "forcedWordBreak": False}
    if not text.strip() or _is_bullet_guide(text) or text != text.strip() or re.search(r"[\r\n\t]", text):
        return result
    output = BytesIO()
    renderer = _PdfRenderer(output, json.loads(presentation))
    left = renderer.left + renderer.spacing["subBulletInsetPt" if node.get("level") == 1 else "bulletInsetPt"]
    width = renderer.right - left
    renderer.bullet(node, first=True)
    renderer.finish()
    with pdfplumber.open(BytesIO(output.getvalue())) as pdf:
        # The marker ends before the text inset. Never include its width in the sentence.
        chars = [char for char in pdf.pages[0].chars if char["x1"] > left]
        rows = []
        for char in sorted(chars, key=lambda item: (round(item["bottom"], 1), item["x0"])):
            row = next((row for row in rows if abs(row[0]["bottom"] - char["bottom"]) < 1), None)
            if row is None:
                row = []
                rows.append(row)
            row.append(char)
        if not rows:
            return result
        rows = [sorted(row, key=lambda item: item["x0"]) for row in rows]
        extracted = ["".join(char["text"] for char in row) for row in rows]
        compact = lambda value: re.sub(r"\s", "", value)
        if compact("".join(extracted)) != compact(text):
            return result  # Missing or substituted glyphs cannot be certified.
        offset, broken = 0, False
        for row in extracted[:-1]:
            offset += len(compact(row))
            # Check the original boundary, including spaces omitted by PDF extraction.
            seen = 0
            for index, char in enumerate(text):
                if not char.isspace():
                    seen += 1
                if seen == offset:
                    broken |= index + 1 < len(text) and char.isalnum() and text[index + 1].isalnum()
                    break
        # PDF draw coordinates are serialized with limited precision; compare edges at .001 pt.
        last = rows[-1]
        advance = sum(char["adv"] for char in last)
        return {"measurable": True, "lines": len(rows), "availableWidthPt": width,
                "lastLineText": extracted[-1],
                "lastLineAdvancePt": advance, "lastLineGapPt": width - advance,
                "rightEdgeGapPt": renderer.right - max(char["x1"] for char in last),
                "horizontalOverflow": any(round(char["x0"], 3) < round(left, 3) or round(char["x1"], 3) > round(renderer.right, 3) for char in chars),
                "forcedWordBreak": broken}


class _PdfRenderer:
    def __init__(self, output: BytesIO, presentation: dict[str, str], pages: bool = False):
        design = resolve_design(presentation)
        self.pages = pages
        self.format = design["format"]
        page = design["page"]
        _register_pdf_fonts(self.format["font"])
        self.width, self.height = page["widthIn"] * 72, page["heightIn"] * 72
        self.canvas = canvas.Canvas(output, pagesize=(self.width, self.height), pageCompression=1)
        self.canvas.setFillColor(INK_COLOR)
        self.canvas.setStrokeColor(INK_COLOR)
        self.left = page["marginLeftIn"] * 72
        self.right = self.width - page["marginRightIn"] * 72
        self.bottom = page["marginBottomIn"] * 72
        self.content_width = self.right - self.left
        self.presentation = presentation
        self.roles, self.spacing = _template_contract(presentation)
        self.top = self.y = self.height - page["marginTopIn"] * 72 - 14.5

    def need(self, height: float, node_id: str, field: str) -> None:
        if self.y - height < self.bottom and self.pages:  # a natural multi-page build, for read-back only
            self.canvas.showPage()
            self.canvas.setFillColor(INK_COLOR)
            self.canvas.setStrokeColor(INK_COLOR)
            self.y = self.top
        elif self.y - height < self.bottom:
            raise LayoutOverflow(node_id, field, f"{node_id}.{field} crosses the one-page export boundary.", axis="vertical", overflow_pt=self.bottom - (self.y - height))

    def gap(self, points: float) -> None:
        self.y -= points

    def centered(self, text: str, role: dict, node_id: str, field: str, *, one_line: bool = False, left_aligned: bool = False) -> None:
        font = _pdf_font(role)
        size = role["sizePt"]
        lines = _wrap(text, font, size, self.content_width)
        if one_line and len(lines) != 1:
            raise LayoutOverflow(node_id, field, f"{node_id}.{field} must fit on one line.", axis="horizontal", overflow_pt=pdfmetrics.stringWidth(text, font, size) - self.content_width)
        self.need(len(lines) * role["lineHeightPt"], node_id, field)
        for line in lines:
            self.canvas.setFont(font, size)
            if left_aligned:
                self.canvas.drawString(self.left, self.y, line)
            else:
                if self.format["headerAlign"] == "right":
                    self.canvas.drawRightString(self.right, self.y, line)
                else:
                    self.canvas.drawCentredString((self.left + self.right) / 2, self.y, line)
            self.y -= role["lineHeightPt"]

    def section(self, title: str, node_id: str) -> None:
        role = self.roles["sectionHeading"]
        self.gap(self.spacing["sectionBeforePt"])
        self.need(role["lineHeightPt"] + self.spacing["sectionAfterPt"], node_id, "title")
        font = _pdf_font(role)
        size = role["sizePt"]
        text = title if self.presentation["preset"] != "wsp" and title.lower() == "professional experience" else title.upper()
        if self.format["headingCase"] != "auto":
            text = title.upper() if self.format["headingCase"] == "upper" else title
        color = HexColor(self.format["accentColor"])
        self.canvas.setFillColor(color)
        self.canvas.setStrokeColor(color)
        self.canvas.setFont(font, size)
        self.canvas.drawString(self.left, self.y, text)
        self.canvas.setLineWidth(0.1)
        if self.format["headingLine"] == "solid":
            self.canvas.line(self.left + 0.5, self.y - 2.1, self.right - 2.5, self.y - 2.1)
        self.canvas.setFillColor(INK_COLOR)
        self.canvas.setStrokeColor(INK_COLOR)
        self.y -= role["lineHeightPt"] + self.spacing["sectionAfterPt"]

    def contact(self, personal: dict) -> None:
        role = self.roles["contact"]
        font, size = _pdf_font(role), role["sizePt"]
        parts = [(text, _pdf_contact_symbol_font(self.format["delimiter"]) if family else font, href, padding)
                 for text, family, href, padding in _contact_parts(personal, self.format)]
        width = lambda row: sum(pdfmetrics.stringWidth(text, face, size) + 2 * padding for text, face, _, padding in row)
        # A long contact line (a full street address) flows onto a second line at a separator, never through one.
        rows = [[]]
        for index in range(0, len(parts), 2):  # values sit at even positions, each later one after its separator
            joined = rows[-1] + parts[index - 1:index + 1] if index else [parts[index]]
            if rows[-1] and width(joined) > self.content_width:
                rows.append([parts[index]])
            else:
                rows[-1] = joined
        widest = max(width(row) for row in rows)
        if widest > self.content_width:
            raise LayoutOverflow(personal["id"], "email", f"{personal['id']}.email must fit on one line.", axis="horizontal", overflow_pt=widest - self.content_width)
        self.need(len(rows) * role["lineHeightPt"], personal["id"], "email")
        for row in rows:
            x = self.left if self.format["headerAlign"] == "left" else self.right - width(row) if self.format["headerAlign"] == "right" else (self.left + self.right - width(row)) / 2
            for text, face, href, padding in row:
                x += padding
                self.canvas.setFont(face, size)
                self.canvas.setFillColor(HexColor(self.format["linkColor"]) if href else INK_COLOR)
                self.canvas.drawString(x, self.y, text)
                text_width = pdfmetrics.stringWidth(text, face, size)
                if href:
                    self.canvas.linkURL(href, (x, self.y - size * .25, x + text_width, self.y + size), relative=0)
                x += text_width + padding
            self.canvas.setFillColor(INK_COLOR)
            self.y -= role["lineHeightPt"]
        if self.format.get("groupWorkPreferences") == "on" and personal.get("workPreferences"):
            self.gap(self.spacing["detailGapPt"])
            self.centered(personal["workPreferences"], role, personal["id"], "workPreferences", one_line=True, left_aligned=self.format["headerAlign"] == "left")

    def org_line(self, entry: dict, *, first: bool) -> None:
        role = self.roles["organization"]
        size = role["sizePt"]
        if not first:
            self.gap(self.spacing["entryBeforePt"])
        self.need(role["lineHeightPt"], entry["id"], "organization")
        org = entry.get("organization", "")
        location = f" | {entry.get('location', '')}" if entry.get("location") else ""
        date = display_entry_date(entry, self.format)
        regular = _pdf_font(role, bold=False)
        bold = _pdf_font(role)
        date_width = pdfmetrics.stringWidth(date, regular, size)
        left_width = pdfmetrics.stringWidth(org, bold, size) + pdfmetrics.stringWidth(location, regular, size)
        if left_width + date_width + 10 > self.content_width:
            raise LayoutOverflow(entry["id"], "organization", f"{entry['id']} organization, location, and date collide on one line.", axis="horizontal", overflow_pt=left_width + date_width + 10 - self.content_width)
        self.canvas.setFont(bold, size)
        self.canvas.drawString(self.left, self.y, org)
        self.canvas.setFont(regular, size)
        self.canvas.drawString(self.left + pdfmetrics.stringWidth(org, bold, size), self.y, location)
        self.canvas.drawRightString(self.right - 1, self.y, date)
        self.y -= role["lineHeightPt"]

    def single(self, text: str, role: dict, node_id: str, field: str, *, bold: bool | None = None) -> None:
        font = _pdf_font(role, bold=bold)
        size = role["sizePt"]
        lines = _wrap(text, font, size, self.content_width)
        self.need(len(lines) * role["lineHeightPt"], node_id, field)
        self.canvas.setFont(font, size)
        for line in lines:
            self.canvas.drawString(self.left, self.y, line)
            if role.get("underline") or role.get("strike"):
                self.canvas.saveState()
                self.canvas.setLineWidth(max(.4, size / 24))
                for enabled, offset in ((role.get("underline"), -size * .12), (role.get("strike"), size * .3)):
                    if enabled:
                        self.canvas.line(self.left, self.y + offset, self.left + pdfmetrics.stringWidth(line, font, size), self.y + offset)
                self.canvas.restoreState()
            self.y -= role["lineHeightPt"]

    def grouped_role(self, entry: dict, *, first: bool) -> None:
        if not first:
            self.gap(self.spacing["entryBeforePt"])
        role = self.roles["role"]
        date_role = self.roles["organization"]
        date = display_entry_date(entry, self.format)
        date_font = _pdf_font(date_role, bold=False)
        date_width = pdfmetrics.stringWidth(date, date_font, date_role["sizePt"])
        role_width = self.content_width - date_width - 10
        if role_width < role["sizePt"]:
            raise LayoutOverflow(entry["id"], "date", f"{entry['id']} role and date collide on one line.", axis="horizontal", overflow_pt=role["sizePt"] - role_width)
        text = entry.get("role", "")
        if pdfmetrics.stringWidth(text, _pdf_font(role), role["sizePt"]) > role_width:
            raise LayoutOverflow(entry["id"], "role", f"{entry['id']} role and date collide on one line.", axis="horizontal", overflow_pt=pdfmetrics.stringWidth(text, _pdf_font(role), role["sizePt"]) - role_width)
        self.need(role["lineHeightPt"], entry["id"], "role")
        self.canvas.setFont(date_font, date_role["sizePt"])
        self.canvas.drawRightString(self.right - 1, self.y, date)
        self.single(text, role, entry["id"], "role")

    def education_detail(self, entry: dict) -> None:
        role = self.roles["detail"]
        size = role["sizePt"]
        degree = entry.get("degree", "")
        gpa = f"GPA: {entry.get('gpa', '')}" if entry.get("gpa") else ""
        regular = _pdf_font(role)
        italic = _pdf_font(role, italic=True)
        bold = _pdf_font(role, bold=True)
        left_width = pdfmetrics.stringWidth(degree, italic, size)
        right_width = pdfmetrics.stringWidth(gpa, regular, size)
        if left_width + right_width + 10 > self.content_width:
            raise LayoutOverflow(entry["id"], "degree", f"{entry['id']} degree and GPA collide on one line.", axis="horizontal", overflow_pt=left_width + right_width + 10 - self.content_width)
        self.need(role["lineHeightPt"], entry["id"], "degree")
        self.canvas.setFont(italic, size)
        self.canvas.drawString(self.left, self.y, degree)
        if gpa:
            label_width = pdfmetrics.stringWidth("GPA: ", bold, size)
            value_width = pdfmetrics.stringWidth(entry["gpa"], regular, size)
            x = self.right - label_width - value_width
            self.canvas.setFont(bold, size)
            self.canvas.drawString(x, self.y, "GPA: ")
            self.canvas.setFont(regular, size)
            self.canvas.drawString(x + label_width, self.y, entry["gpa"])
        self.y -= role["lineHeightPt"]

    def labeled(self, label: str, value: str, node_id: str, field: str) -> None:
        role = self.roles["labeledRow"]
        size = role["sizePt"]
        regular = _pdf_font(role)
        bold = _pdf_font(role, bold=True)
        label_text = f"{label}: " if label else ""
        label_width = pdfmetrics.stringWidth(label_text, bold, size)
        words = value.split()
        first = ""
        while words:
            candidate = f"{first} {words[0]}".strip()
            if pdfmetrics.stringWidth(candidate, regular, size) <= self.content_width - label_width:
                first = candidate
                words.pop(0)
            else:
                break
        rest = _wrap(" ".join(words), regular, size, self.content_width) if words else []
        lines = [first] + rest
        self.need(len(lines) * role["lineHeightPt"], node_id, field)
        self.canvas.setFont(bold, size)
        self.canvas.drawString(self.left, self.y, label_text)
        self.canvas.setFont(regular, size)
        self.canvas.drawString(self.left + label_width, self.y, first)
        self.y -= role["lineHeightPt"]
        for line in rest:
            self.canvas.drawString(self.left, self.y, line)
            self.y -= role["lineHeightPt"]

    def bullet(self, bullet: dict, *, first: bool, ordinal: int = 0) -> None:
        role = self.roles["bullet"]
        size = role["sizePt"]
        font = _pdf_font(role)
        nested = bullet.get("level", 0) == 1
        self.gap(self.spacing["roleToBulletsPt"] if first else self.spacing["bulletToBulletPt"])
        marker_x = self.left + (3.75 if nested else 0)
        text_x = self.left + (self.spacing["subBulletInsetPt"] if nested else self.spacing["bulletInsetPt"])
        text_width = self.right - text_x
        guide = _is_bullet_guide(bullet.get("text", ""))
        paragraph = None if guide else _pdf_bullet_paragraph(bullet, role, self.format["linkColor"])
        if paragraph:
            _, height = paragraph.wrap(text_width, 1_000_000)
            self.need(height, bullet["id"], "text")
            self.canvas.setFont(font, size)
            self.canvas.drawString(marker_x, self.y, bullet_marker(self.format["bulletStyle"], bullet.get("level", 0), ordinal))
            paragraph.drawOn(self.canvas, text_x, self.y - height + size)
            self.y -= height
            return
        lines = [""] if guide else _wrap(bullet.get("text", ""), font, size, text_width)
        self.need(len(lines) * role["lineHeightPt"], bullet["id"], "text")
        self.canvas.setFont(font, size)
        self.canvas.drawString(marker_x, self.y, bullet_marker(self.format["bulletStyle"], bullet.get("level", 0), ordinal))
        if guide:
            self.canvas.saveState()
            self.canvas.setLineWidth(.35)
            self.canvas.line(text_x, self.y - size * .15, self.right, self.y - size * .15)
            self.canvas.restoreState()
            self.y -= role["lineHeightPt"]
            return
        for index, line in enumerate(lines):
            self.canvas.setFont(font, size)
            if self.format["bulletAlign"] == "justify" and index < len(lines) - 1 and len(line.split()) > 1:
                words = line.split()
                words_width = sum(pdfmetrics.stringWidth(word, font, size) for word in words)
                gap = (text_width - words_width) / (len(words) - 1)
                x = text_x
                for word in words:
                    self.canvas.drawString(x, self.y, word)
                    x += pdfmetrics.stringWidth(word, font, size) + gap
            else:
                self.canvas.drawString(text_x, self.y, line)
            self.y -= role["lineHeightPt"]

    def finish(self) -> None:
        self.canvas.showPage()
        self.canvas.save()


def _pdf_transaction(renderer, group: dict) -> None:
    renderer.gap(renderer.spacing["transactionBeforePt"])
    renderer.single(group.get("title", ""), renderer.roles["detail"], group["id"], "title", bold=True)
    _pdf_bullet_list(renderer, group.get("bullets", []))


def _pdf_bullet_list(renderer, bullets: list[dict]) -> None:
    ordinal = 0
    for index, node in enumerate(_visible(bullets)):
        if node["type"] == "transaction":
            _pdf_transaction(renderer, node)
        else:
            renderer.bullet(node, first=index == 0, ordinal=ordinal)
            ordinal += 1


INVISIBLE_MARKS = re.compile("[\u00ad\u200b-\u200f\u2060\ufeff]")


@lru_cache(maxsize=16)
def pdf_glyphs(font_id: str) -> frozenset[int]:
    """Code points every face of this export font can draw."""
    _register_pdf_fonts(font_id)
    return frozenset.intersection(*(frozenset(pdfmetrics.getFont(name).face.charToGlyph) for name in _font_names(font_id).values()))


def printable(text: str, glyphs: frozenset[int]) -> list[str]:
    """Each character as the PDF font draws it: invisible marks and glyphs the font lacks are left out (a PDF would
    otherwise carry a NUL), symbol bullets such as ★ ✓ ◆ print as •."""
    return ["" if INVISIBLE_MARKS.match(char) else char if ord(char) in glyphs or char in "\n\t"
            else "•" if 0x25A0 <= ord(char) <= 0x27BF or 0x2B00 <= ord(char) <= 0x2BFF else "" for char in text]


def _printable_resume(resume: dict) -> dict:
    glyphs = pdf_glyphs(resolve_design(_presentation(resume))["format"]["font"])
    resume = deepcopy(resume)
    for node, _ in iter_nodes(resume):
        for key, value in list(node.items()):
            if isinstance(value, str) and key not in {"id", "type"}:
                parts = printable(value, glyphs)
                node[key] = "".join(parts)
                formatting = node.get("formatting") if key == "text" else None
                if isinstance(formatting, dict) and formatting.get("text") == value and isinstance(formatting.get("runs"), list):
                    # Runs use code point offsets: move them with the characters that stay.
                    offsets = [0]
                    for part in parts:
                        offsets.append(offsets[-1] + len(part))
                    moved = [dict(run, start=offsets[run["start"]], end=offsets[run["end"]]) for run in formatting["runs"]
                             if isinstance(run, dict) and type(run.get("start")) is int and type(run.get("end")) is int and 0 <= run["start"] < run["end"] <= len(value)]
                    node["formatting"] = dict(formatting, text=node[key], runs=[run for run in moved if run["start"] < run["end"]])
    return resume


def build_pdf(resume: dict, *, pages: bool = False) -> bytes:
    """The one-page export; pages=True flows past the page end instead of raising (ATS read-back of a draft that overflows)."""
    if resume.get("documentRef"):
        raise ValueError("This resume requires its complete Docs document for export.")
    validate_resume(resume)
    resume = _printable_resume(resume)
    output = BytesIO()
    renderer = _PdfRenderer(output, _presentation(resume), pages)
    renderer.canvas.setTitle(resume.get("title") or "Resume")
    renderer.canvas.setSubject("Resume exported from AI Resume Builder")
    renderer.canvas.setCreator("AI Resume Builder")
    for section in _visible(resume["sections"]):
        entries = display_entries(section.get("entries", []), renderer.format)
        if section["type"] == "personal":
            if not entries:
                continue
            personal = entries[0]
            renderer.canvas.setFillColor(HexColor(renderer.format["accentColor"]))
            wsp_header = renderer.format["headerAlign"] == "left"
            name = personal.get("name", "")
            name = display_name(name, renderer.format["nameCase"])
            renderer.centered(name, renderer.roles["name"], personal["id"], "name", left_aligned=wsp_header)
            renderer.canvas.setFillColor(INK_COLOR)
            renderer.canvas.setStrokeColor(INK_COLOR)
            renderer.gap(renderer.spacing["contactBeforePt"])
            renderer.contact(personal)
            continue
        renderer.section(section.get("title", ""), section["id"])
        first = True
        for entry in entries:
            if entry["type"] == "education":
                renderer.org_line(entry, first=first)
                renderer.education_detail(entry)
                for detail in _visible(entry.get("details", [])):
                    renderer.gap(renderer.spacing["detailGapPt"])
                    renderer.labeled(detail.get("label", ""), detail.get("value", ""), detail["id"], "value")
            elif entry["type"] == "experience":
                renderer.org_line(entry, first=first)
                renderer.single(entry.get("role", ""), renderer.roles["role"], entry["id"], "role")
                _pdf_bullet_list(renderer, entry.get("bullets", []))
            elif entry["type"] == "experience-group":
                renderer.org_line(entry, first=first)
                for index, position in enumerate(entry["entries"]):
                    renderer.grouped_role(position, first=index == 0)
                    _pdf_bullet_list(renderer, position.get("bullets", []))
            elif entry["type"] == "transaction":
                _pdf_transaction(renderer, entry)
            elif entry["type"] == "labeled":
                if not first:
                    renderer.gap(renderer.spacing["detailGapPt"])
                renderer.labeled(entry.get("label", ""), entry.get("value", ""), entry["id"], "value")
            first = False
    renderer.finish()
    return output.getvalue()


def decode_upload(data: dict) -> tuple[str, str, bytes]:
    filename = data.get("filename", "")
    mime = data.get("mime", "")
    encoded = data.get("contentBase64", "")
    if not all(isinstance(value, str) for value in (filename, mime, encoded)):
        raise ImportUploadError("INVALID_REQUEST", "Upload metadata is malformed.")
    try:
        raw = b64decode(encoded, validate=True)
    except ValueError as exc:
        raise ImportUploadError("CORRUPT_FILE", "The uploaded file data is corrupt or incomplete.", 422) from exc
    if not raw:
        raise ImportUploadError("EMPTY_FILE", "The uploaded file is empty.", 422)
    if len(raw) > TEMPLATE_SPEC["limits"]["maxUploadBytes"]:
        raise ImportUploadError("FILE_TOO_LARGE", "Upload exceeds the 5 MB limit.", 413)
    return filename, mime, raw


def _validate_docx(raw: bytes) -> None:
    if not raw.startswith(b"PK"):
        raise ImportUploadError("CORRUPT_FILE", "The DOCX file is corrupt or has an invalid ZIP signature.", 422)
    try:
        with ZipFile(BytesIO(raw)) as archive:
            names = set(archive.namelist())
            if {"[Content_Types].xml", "word/document.xml"} - names:
                raise ImportUploadError("CORRUPT_FILE", "The DOCX file is missing required document parts.", 422)
            if len(names) > 500 or sum(item.file_size for item in archive.infolist()) > 20_000_000:
                raise ImportUploadError("FILE_TOO_LARGE", "The DOCX file expands beyond the safe parsing limit.", 413)
            # Each XML element becomes objects many times its size, so 20 MB of empty paragraphs is gigabytes.
            if archive.read("word/document.xml").count(b"<w:") > DOCX_ELEMENT_LIMIT:
                raise ImportUploadError("FILE_TOO_LARGE", "The DOCX file has more content than the safe parsing limit.", 413)
    except BadZipFile as exc:
        raise ImportUploadError("CORRUPT_FILE", "The DOCX file is corrupt.", 422) from exc


def _split_org(text: str) -> tuple[str, str, str]:
    pieces = text.split("\t")
    left = pieces[0].strip()
    date = pieces[-1].strip() if len(pieces) > 1 else ""
    if not date:
        # Dates can be year-only or deliberately inconsistent in imported drafts.
        parts = left.rsplit("|", 1)
        if len(parts) == 2 and re.match(r"^\s*(?:Expected\s+)?(?:(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?|Spring|Summer|Fall|Winter)\.?\s+)?(?:\d{1,2}/)?(?:19|20)\d{2}\b", parts[1], re.I) and not re.search(r"\bGPA\b", parts[1], re.I):
            left, date = parts[0].strip(), parts[1].strip()
        elif len(parts) == 2 and re.fullmatch(r"\s*\d{2}\s*[-–—/]\s*(?:\d{2,4}|NOW|Present|Current)\s*", parts[1], re.I):
            left, date = parts[0].strip(), parts[1].strip()
    if not date:
        date_match = re.search(
            r"\s+((?:Expected\s+)?(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\.?\s+\d{4}(?:\s*(?:-|–|—|to)\s*(?:(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\.?\s+\d{4}|Present))?)$",
            left,
            re.I,
        )
        if date_match:
            date = date_match.group(1).strip()
            left = left[:date_match.start()].strip()
        else:
            date_match = re.search(r"\s+((?:(?:Expected|Spring|Summer|Fall|Winter)\s+)?(?:19\d{2}|20\d{2}|\d{2})(?:\s*(?:[-–—/]|to)\s*(?:\d{2,4}|Present|Current|now))?(?:\s+weekends)?)$", left, re.I)
            if date_match:
                date = date_match.group(1).strip()
                left = left[:date_match.start()].strip()
    if " | " in left:
        organization, location = [part.strip() for part in left.split(" | ", 1)]
    elif "|" in left:
        organization, location = [part.strip() for part in left.split("|", 1)]
    else:
        organization, location = left, ""
    return organization, location, date


def _compact_activity_header(text: str, kind: str) -> dict:
    """Recognize explicit organization | degree/role | date [| GPA] rows."""
    parts = [part.strip() for part in text.split("|")]
    if len(parts) not in {3, 4} or not all(parts):
        return {}
    organization, descriptor, date = parts[:3]
    if _split_org("Organization | " + date)[2] != date:
        return {}
    if kind == "education":
        if not re.match(r"^(?:B\.?[AS]\.?\b|B\.?B\.?A\.?\b|M\.?[AS]\.?\b|M\.?B\.?A\.?\b|Bachelor\b|Master\b|Doctor\b|Ph\.?D\.?)", descriptor, re.I):
            return {}
        gpa = re.fullmatch(r"(?:Cumulative\s+)?GPA\s*:?\s*(\d(?:\.\d+)?(?:\s*/\s*\d(?:\.\d+)?)?)", parts[3], re.I) if len(parts) == 4 else None
        if len(parts) == 4 and not gpa:
            return {}
        return dict(organization=organization, location="", date=date, degree=descriptor, gpa=gpa.group(1) if gpa else "")
    # ponytail: only recognizable role names; ambiguous middle fields retain the normal location/review path.
    if len(parts) == 3 and re.search(r"\b(?:intern|analyst|associate|manager|director|president|officer|engineer|developer|researcher|assistant|consultant|advisor|adviser|coordinator|specialist|volunteer|treasurer)(?:\s*,.*)?$", descriptor, re.I):
        return dict(organization=organization, location="", date=date, role=descriptor)
    return {}


DOCX_STYLE_ROLES = {
    "Resume Name": "name",
    "Resume Contact": "contact",
    "Resume Section": "section heading",
    "Resume Organization": "organization",
    "Resume Role": "role",
    "Resume Education Detail": "detail",
    "Resume Detail": "detail",
    "Resume Transaction": "detail",
    "Resume Embedded Transaction": "detail",
    "Resume Group Bullet": "bullet",
    "Resume Group Sub Bullet": "bullet",
    "Resume Bullet": "bullet",
    "Resume Sub Bullet": "bullet",
    "Resume Labeled": "labeled row",
}


def _docx_typography_review_flags(doc: Document) -> list[dict]:
    values: dict[str, dict[str, set]] = {}
    for paragraph in doc.paragraphs:
        role = DOCX_STYLE_ROLES.get(paragraph.style.name)
        if not role:
            continue
        role_values = values.setdefault(role, {"fonts": set(), "sizes": set(), "weights": set(), "italics": set(), "line_heights": set()})
        line_spacing = paragraph.paragraph_format.line_spacing or paragraph.style.paragraph_format.line_spacing
        if line_spacing:
            role_values["line_heights"].add(round(line_spacing.pt if hasattr(line_spacing, "pt") else float(line_spacing), 3))
        for run in paragraph.runs:
            if not run.text.strip():
                continue
            family = run.font.name or paragraph.style.font.name
            size = run.font.size or paragraph.style.font.size
            if family:
                role_values["fonts"].add(family)
            if size:
                role_values["sizes"].add(round(size.pt, 3))
            if role in {"name", "section heading", "role"}:
                bold = run.bold if run.bold is not None else paragraph.style.font.bold
                italic = run.italic if run.italic is not None else paragraph.style.font.italic
                role_values["weights"].add(bool(bold))
                role_values["italics"].add(bool(italic))

    flags = []
    for role, role_values in values.items():
        mixed = []
        if len(role_values["fonts"]) > 1:
            mixed.append(f"font families ({', '.join(sorted(role_values['fonts'], key=str.casefold))})")
        if len(role_values["sizes"]) > 1:
            sizes = ", ".join(f"{size:g} pt" for size in sorted(role_values["sizes"]))
            mixed.append(f"sizes ({sizes})")
        if len(role_values["weights"]) > 1:
            mixed.append("font weights")
        if len(role_values["italics"]) > 1:
            mixed.append("italic treatments")
        if len(role_values["line_heights"]) > 1:
            mixed.append("line heights")
        if mixed:
            flags.append({
                "id": new_id("review"),
                "severity": "minor",
                "message": f"The imported {role} source typography used mixed {' and '.join(mixed)}; normalized to the template during import.",
            })
    return flags


def _docx_source_text(doc: Document, *, for_import: bool = False) -> str:
    """Document text; for_import splits soft line breaks into lines and marks Word list paragraphs as bullets."""
    def boxes(element):
        """Text boxes anchored in an element, each once: the DrawingML copy, not its VML fallback."""
        for box in element.iter(qn("w:txbxContent")):
            above = box.getparent()
            while above is not element and above.tag not in {qn("w:txbxContent"), "{http://schemas.openxmlformats.org/markup-compatibility/2006}Fallback"}:
                above = above.getparent()
            if above is element:
                yield box

    def lines_in(element, parent):
        lines = []
        for child in element.iterchildren():
            if child.tag == qn("w:p"):
                for box in boxes(child):  # a text-box header (name and contact) reads before its paragraph
                    lines.extend(lines_in(box, parent))
                paragraph = Paragraph(child, parent)
                if for_import:
                    numbering = child.pPr.numPr if child.pPr is not None else None
                    listed = numbering is not None or paragraph.style.name.startswith("List")
                    # A second-level list ('List Bullet 2', or numbering level 1+) reads as a sub-bullet.
                    nested = re.search(r" [2-9]$", paragraph.style.name) or numbering is not None and numbering.ilvl is not None and numbering.ilvl.val > 0
                    lines.extend(((("◦ " if nested else "• ") if listed and paragraph.text.strip() else "") + paragraph.text).split("\n"))
                else:
                    lines.append(paragraph.text)
            elif child.tag == qn("w:tbl"):
                table = Table(child, parent)
                seen = set()
                for row in table.rows:
                    cells = []
                    for cell in row.cells:
                        if cell._tc in seen:
                            continue
                        seen.add(cell._tc)
                        content = [line for line in lines_in(cell._tc, cell) if line.strip()]
                        size = max((run.font.size.pt for p in cell.paragraphs[:3] for run in p.runs if run.font.size), default=0)
                        cells.append((content, size))
                    layout = any(len(content) > 2 or any(line.startswith(("• ", "◦ ")) for line in content) for content, _ in cells) or (
                        cells and cells[0][0] and heading_kind(cells[0][0][0]))
                    filled = [content for content, _ in cells if content]
                    # An entry beside narrow cells of its place and dates (one each side, or both on one): each place or
                    # date joins its own header line (the organization, the title), as the row shows, not after the bullets.
                    sides = [content for content in filled if layout and len(content) <= 3 and all(line_date(line) or is_location(line.strip()) for line in content)]
                    rest = [content for content in filled if all(content is not side for side in sides)]
                    main = rest[0] if len(rest) == 1 else []
                    heads = [index for index, line in enumerate(main) if not line.startswith(("• ", "◦ "))]
                    if main and any(line_date(line) for side in sides for line in side) and len(heads) >= max(map(len, sides)):
                        main = list(main)
                        for side in sorted(sides, key=lambda side: any(map(line_date, side))):  # the place before the dates
                            for index, extra in zip(heads, side):
                                main[index] += "\t" + extra
                        lines.extend(main)
                    elif layout:
                        # Layout columns (several lines, list paragraphs or a section heading in a cell): start with
                        # the main heading, retaining paragraphs and nested tables.
                        for content, _ in sorted(cells, key=lambda cell: -cell[1]):
                            lines.extend(content)
                    else:
                        # A header row (name | place, title | date): read it line by line, as it shows.
                        lines.extend(" | ".join(part for part in row_line if part)
                                     for row_line in itertools.zip_longest(*(content for content, _ in cells), fillvalue=""))
        return lines
    return "\n".join(lines_in(doc.element.body, doc))


def _docx_layout_review_flags(doc: Document) -> list[dict]:
    flags: list[dict] = []
    blank_count = sum(not paragraph.text.strip() for paragraph in doc.paragraphs)
    if blank_count:
        flags.append({"message": f"The source contained {blank_count} blank paragraph(s); redundant blank paragraphs were removed."})
    for style_name, label in (("Resume Section", "section"), ("Resume Role", "role"), ("Resume Bullet", "bullet"), ("Resume Sub Bullet", "sub-bullet")):
        paragraphs = [paragraph for paragraph in doc.paragraphs if paragraph.style.name == style_name and paragraph.text.strip()]
        spacing = {
            (
                round((paragraph.paragraph_format.space_before or paragraph.style.paragraph_format.space_before or Pt(0)).pt, 3),
                round((paragraph.paragraph_format.space_after or paragraph.style.paragraph_format.space_after or Pt(0)).pt, 3),
            )
            for paragraph in paragraphs
        }
        indentation = {
            (
                round((paragraph.paragraph_format.left_indent or paragraph.style.paragraph_format.left_indent or Pt(0)).pt, 3),
                round((paragraph.paragraph_format.first_line_indent or paragraph.style.paragraph_format.first_line_indent or Pt(0)).pt, 3),
            )
            for paragraph in paragraphs
        }
        if len(spacing) > 1:
            flags.append({"message": f"The imported {label} paragraphs used unequal spacing; normalized to the semantic contract."})
        if len(indentation) > 1:
            flags.append({"message": f"The imported {label} paragraphs used uneven indentation or alignment; normalized to the semantic contract."})
    return flags


def separate_imported_locations(resume: dict) -> None:
    """Recover a source-written City, State suffix without guessing a location."""
    for item, _parent in iter_nodes(resume):
        if item.get("type") not in {"education", "experience"} or item.get("location", "").strip():
            continue
        parts = item.get("organization", "").rsplit(",", 2)
        if len(parts) != 3:
            continue
        organization, city, state = (part.strip() for part in parts)
        # ponytail: only explicit US city/state suffixes; ambiguous or international names stay intact.
        if (organization and re.fullmatch(r"[A-Za-z][A-Za-z .'-]*", city)
                and state.lower() in US_STATE_ABBREVIATIONS):
            item["organization"] = organization
            item["location"] = parts[1].lstrip() + "," + parts[2]


def _finish_import(resume: dict, explicit_sections: set[str]) -> dict:
    # Keep real empty headings for review, but never invent template sections.
    resume["sections"] = [section for section in resume["sections"]
                          if section["entries"] or section["id"] in explicit_sections]
    separate_imported_locations(resume)
    validate_resume(resume)
    return resume


def _fit_import_presentation(resume: dict) -> dict:
    """Try the existing compact preset without dropping source content."""
    try:
        build_pdf(resume)
    except LayoutOverflow:
        compact = deepcopy(resume)
        compact["presentation"] = {"preset": "compact", "accent": "ink", "format": {}}
        try:
            build_pdf(compact)
        except LayoutOverflow:
            pass
        else:
            return compact
    return resume


def _docx_header_lines(doc: Document) -> list[str]:
    """Header and footer text, each distinct line once: Word templates often keep the name and contact there."""
    lines = dict.fromkeys(p.text for section in doc.sections for part in (section.header, section.footer) for p in part.paragraphs
                          if p.text.strip() and not re.fullmatch(r"(?:page\s*)?\d+(?:\s*(?:of|/)\s*\d+)?", p.text.strip(), re.I))
    return list(lines)


def import_docx(raw: bytes, filename: str) -> dict:
    _validate_docx(raw)
    doc = Document(BytesIO(raw))
    styled = any(paragraph.style.name.startswith("Resume ") for paragraph in doc.paragraphs)
    if not styled:
        text = "\n".join([*_docx_header_lines(doc), _docx_source_text(doc, for_import=True)])
        return _fit_import_presentation(import_text(text, filename, source_kind="docx-import", preserve_unmapped=True))

    typography_flags = _docx_typography_review_flags(doc)
    resume = blank_resume()
    explicit_sections = set()
    resume.update(
        id=new_id("resume"),
        title=f"Imported — {Path(filename).stem}",
        createdAt=utc_now(),
        updatedAt=utc_now(),
        source={"kind": "docx-import", "label": filename, "needsReview": bool(typography_flags)},
        reviewFlags=typography_flags,
    )
    for section in resume["sections"]:
        section["entries"] = []
    personal_section = next(section for section in resume["sections"] if section["type"] == "personal")
    current_section = None
    current_entry = None

    def section_for(title: str):
        normalized = title.lower().replace("&", "and")
        for section in resume["sections"]:
            if section["title"].lower().replace("&", "and") == normalized:
                return section
        new = {"id": new_id("sec"), "type": "experience", "title": title, "hidden": False, "entries": []}
        resume["sections"].append(new)
        return new

    current_activity = None
    current_organization_group = None
    unparsed = sum(bool(cell.text.strip()) for table in doc.tables for row in table.rows for cell in row.cells)
    for paragraph in doc.paragraphs:
        text = paragraph.text.strip()
        if not text:
            continue
        style = paragraph.style.name
        if style == "Resume Name":
            personal = {"id": new_id("personal"), "type": "personal", "name": text, "address": "", "phone": "", "email": "", "hidden": False}
            personal_section["entries"] = [personal]
        elif style == "Resume Contact" and personal_section["entries"]:
            _parse_contact(text, personal_section["entries"][0])
        elif style == "Resume Work Preferences" and personal_section["entries"]:
            personal_section["entries"][0]["workPreferences"] = text
        elif style == "Resume Section":
            current_organization_group = None
            current_section = section_for(text)
            explicit_sections.add(current_section["id"])
            current_entry = None
            current_activity = None
        elif style == "Resume Organization Group" and current_section:
            organization, location, _ = _split_org(text)
            current_organization_group = {"organization": organization, "location": location}
            current_entry = current_activity = None
        elif style == "Resume Grouped Role" and current_section and current_organization_group:
            role, _, date = text.partition("\t")
            current_entry = {"id": new_id("exp"), "type": "experience", **current_organization_group,
                             "date": date.strip(), "role": role.strip(), "bullets": [], "hidden": False}
            current_section["entries"].append(current_entry)
            current_activity = current_entry
        elif style == "Resume Organization" and current_section:
            current_organization_group = None
            organization, location, date = _split_org(text)
            node_type = "education" if current_section["type"] == "education" else "experience"
            current_entry = {
                "id": new_id("edu" if node_type == "education" else "exp"),
                "type": node_type,
                "organization": organization,
                "location": location,
                "date": date,
                "hidden": False,
            }
            if node_type == "education":
                current_entry.update(degree="", gpa="", details=[])
            else:
                current_entry.update(role="", bullets=[])
            current_section["entries"].append(current_entry)
            current_activity = current_entry
        elif style == "Resume Education Detail" and current_entry and current_entry["type"] == "education":
            degree, _, gpa = text.partition("GPA:")
            current_entry["degree"] = degree.strip()
            current_entry["gpa"] = gpa.strip()
        elif style == "Resume Detail" and current_entry and current_entry["type"] == "education":
            label, separator, value = text.partition(":")
            if not separator:
                label, value = "", text
            current_entry["details"].append({"id": new_id("detail"), "type": "detail", "label": label.strip(), "value": value.strip(), "hidden": False})
        elif style == "Resume Role" and current_entry and current_entry["type"] == "experience":
            current_entry["role"] = text
        elif style in {"Resume Transaction", "Resume Embedded Transaction"} and current_section:
            current_entry = {"id": new_id("tx"), "type": "transaction", "title": text, "hidden": False, "bullets": []}
            if style == "Resume Embedded Transaction" and current_activity and current_activity["type"] == "experience":
                current_activity["bullets"].append(current_entry)
            else:
                current_section["entries"].append(current_entry)
                current_activity = current_entry
        elif style in {"Resume Bullet", "Resume Sub Bullet", "Resume Group Bullet", "Resume Group Sub Bullet"} and current_entry:
            cleaned = re.sub(r"^(?:▪\s*|o\s+)", "", text).strip()
            owner = current_entry if style.startswith("Resume Group ") else current_activity
            owner.setdefault("bullets", []).append({"id": new_id("bullet"), "type": "bullet", "text": cleaned, "level": 1 if style in {"Resume Sub Bullet", "Resume Group Sub Bullet"} else 0, "hidden": False})
        elif style == "Resume Labeled" and current_section:
            label, separator, value = text.partition(":")
            if not separator:
                label, value = "", text
            if not current_section["entries"]:
                current_section["type"] = "skills"
            current_section["entries"].append({"id": new_id("skill"), "type": "labeled", "label": label.strip(), "value": value.strip(), "hidden": False})
        else:
            unparsed += 1
    if unparsed:
        # Text in another style (a line added in Word, a table) is kept for placement, not dropped or refused.
        preserve_unmapped_text(resume, "\n".join([*_docx_header_lines(doc), _docx_source_text(doc, for_import=True)]),
                               heading_lines={section["title"] for section in resume["sections"]})
        resume["source"]["needsReview"] = True
    if not personal_section["entries"]:
        personal_section["entries"] = [{"id": new_id("personal"), "type": "personal", "name": "", "address": "", "phone": "", "email": "", "hidden": False}]
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "major", "message": "The imported DOCX did not contain recognizable contact information."})
        resume["source"]["needsReview"] = True
    return _fit_import_presentation(_finish_import(resume, explicit_sections))


def preserve_unmapped_text(resume: dict, text: str, *, heading_lines=()) -> None:
    raw_lines = [re.sub(r"\s+", " ", line).strip() for line in text.splitlines()]
    # Account for complete source spans, not just a bag of words. Any line
    # with an unrepresented part remains visible for the user to place.
    source = re.sub(r"\s+", " ", text).strip()
    covered = [False] * len(source)
    offset = 0
    for line in raw_lines:
        if not line:
            continue
        start = source.find(line, offset)
        offset = start + len(line)
        if line in heading_lines or heading_kind(line):
            covered[start:offset] = [True] * (offset - start)
    section_ids = {section["id"] for section in resume["sections"]}
    for fragment in sorted(text_fragments(resume), key=lambda item: len(item["text"]), reverse=True):
        if fragment["nodeId"] in section_ids:
            continue
        value = re.sub(r"\s+", " ", fragment["text"]).strip()
        matches = list(re.finditer(r"(?<!\w)" + re.escape(value) + r"(?!\w)", source))
        match = next((item for item in matches if not any(covered[item.start():item.end()])), None)
        if match:
            covered[match.start():match.end()] = [True] * (match.end() - match.start())
            if fragment["field"] == "gpa":
                label = re.search(r"\bGPA:\s*$", source[:match.start()])
                if label:
                    covered[label.start():match.start()] = [True] * (match.start() - label.start())
    unmatched, offset = [], 0
    for line in raw_lines:
        if not line:
            continue
        start = source.find(line, offset)
        offset = start + len(line)
        remainder = "".join(" " if covered[index] else source[index] for index in range(start, offset))
        if remainder.strip(" \t•▪*–—-|:,;.`_") and line not in heading_lines and not heading_kind(line):
            unmatched.append(line)
    if unmatched:
        # One row per line so each can be moved; a long remainder stays one block within the node limit.
        rows = unmatched if len(unmatched) <= 20 else ["\n".join(unmatched)]
        resume["sections"].append({"id": new_id("section"), "type": "skills", "title": REVIEW_TITLE, "hidden": False,
            "entries": [{"id": new_id("labeled"), "type": "labeled", "label": "", "value": row[start:start + 10_000], "hidden": False}
                        for row in rows for start in range(0, len(row), 10_000)]})
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "major", "message": f"Some lines need placement. They are preserved in {REVIEW_TITLE}; move them to the correct section before exporting."})


def _canonical_hash(value: object) -> str:
    raw = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(raw).hexdigest()


def _pdf_lines(words: list[dict]) -> list[list[dict]]:
    lines: list[list[dict]] = []
    for word in sorted(words, key=lambda item: (item["top"], item["x0"])):
        center = (word["top"] + word["bottom"]) / 2
        line = next(
            (candidate for candidate in reversed(lines[-3:])
             if abs(center - sum((item["top"] + item["bottom"]) / 2 for item in candidate) / len(candidate)) <= 4),
            None,
        )
        if line is None:
            line = []
            lines.append(line)
        line.append(word)
    for line in lines:
        line.sort(key=lambda item: item["x0"])
    return lines


_ICON_FONT = re.compile(r"(?i)dingbat|wingding|webding|awesome|icon")


def _pdf_line_text(line: list[dict], gutter: float | None = None) -> str:
    """Words joined by spaces; a gap wider than two em is a column break (tab). An icon-font glyph
    (phone, envelope, pin) reads as a bullet at the start of a line and as a separator inside it.
    A gutter (between a label column and its content) is a column break too."""
    text = lambda word, first: ("•" if first else "|") if _ICON_FONT.search(word.get("fontname", "")) else unicodedata.normalize("NFKC", word["text"])
    parts = [text(line[0], True)]
    for previous, word in zip(line, line[1:]):
        gap, size = word["x0"] - previous["x1"], min(previous["size"], word["size"])
        across = gutter is not None and previous["x1"] <= gutter <= word["x0"]
        parts.append(("\t" if gap > size * 2 or across else " " if gap > size * 0.18 else "") + text(word, False))
    return "".join(parts).strip()


def _pdf_columns(lines: list[list[dict]], width: float) -> tuple[list[list[dict]] | None, float | None]:
    """([header band, left, right] word groups, None) when a clear gutter runs below the header band;
    (None, gutter) when the left side only labels the right (read rows across, split at the gutter)."""
    def is_column(words):
        texts = [_pdf_line_text(line) for line in _pdf_lines(words)]
        # Dates, places and section headings only label the other side (a Europass CV): read rows across instead.
        filler = sum(bool(line_date(text) or is_location(text) or heading_kind(text)) and len(text.split()) <= 6 for text in texts)
        return len(texts) >= 5 and sum(map(len, texts)) >= 100 and filler * 2 < len(texts)

    for start in range(min(len(lines), 12)):
        body = [word for line in lines[start:] for word in line]
        gaps, edge = [], None
        for x0, x1 in sorted((word["x0"], word["x1"]) for word in body):
            if edge is not None and x0 - edge >= 8 and width * .2 < (x0 + edge) / 2 < width * .75:
                gaps.append((x0 - edge, (x0 + edge) / 2))
            edge = x1 if edge is None else max(edge, x1)
        if gaps:
            gutter = max(gaps)[1]
            left = [word for word in body if word["x1"] <= gutter]
            right = [word for word in body if word["x0"] >= gutter]
            if is_column(left) and is_column(right):
                return [[word for line in lines[:start] for word in line], left, right], None
            if start == 0 and is_column(right) and len(_pdf_lines(left)) >= 5:
                return None, gutter
    return None, None


def _pdf_page_text(page) -> tuple[str, str]:
    """Rebuild reading-order lines from positioned words: columns below the header band, tabs for
    wide gaps, a blank line for a wide vertical gap, and drawn bullet squares or dots. Returns (text, aside):
    a narrower column read last (a sidebar) is set aside so the main column runs on into the next page."""
    words = page.extract_words(x_tolerance=2, y_tolerance=2, extra_attrs=["size", "fontname"])
    bullets = [((shape["top"] + shape["bottom"]) / 2, shape["x0"]) for shape in page.rects + page.curves
               if shape.get("fill") and 1 <= shape.get("width", 0) <= 8 and 1 <= shape.get("height", 0) <= 8]
    lines = _pdf_lines(words)
    parts = []
    groups, gutter = _pdf_columns(lines, page.width)
    groups = groups or [words]
    opener = lambda group: max(word["size"] for word in _pdf_lines(group)[0])
    if len(groups) == 3 and opener(groups[2]) > 1.2 * opener(groups[1]):
        groups = [groups[0], groups[2], groups[1]]  # the column that opens with the name (the largest text) reads first
    for group in groups:
        output = []
        parts.append(output)
        group_lines = _pdf_lines(group)
        steps = sorted(b[0]["top"] - a[0]["top"] for a, b in zip(group_lines, group_lines[1:]))
        pitch = steps[len(steps) // 2] if steps else 0
        for index, line in enumerate(group_lines):
            if index and pitch and line[0]["top"] - group_lines[index - 1][0]["top"] > pitch * 1.7:
                output.append("")
            text = _pdf_line_text(line, gutter)
            center = sum((item["top"] + item["bottom"]) / 2 for item in line) / len(line)
            if any(abs(bullet_center - center) <= 6 and line[0]["x0"] - 20 < bullet_x < line[0]["x0"] for bullet_center, bullet_x in bullets):
                text = f"• {text}"
            output.append(text)
    span = lambda group: max(word["x1"] for word in group) - min(word["x0"] for word in group)
    aside = len(groups) == 3 and span(groups[2]) < span(groups[1])
    texts = ["\n".join(output) for output in parts]
    return "\n".join(texts[:-1] if aside else texts), texts[-1] if aside else ""


# What one uploaded file may become in memory. A 250 KB PDF can inflate to gigabytes, and every glyph or path
# becomes an object of about a kilobyte, so both are counted before anything is built. A 50-page text document
# has about 150,000 characters and a resume's DOCX a few thousand elements.
PDF_INFLATE_LIMIT = 32 * 1024 * 1024
PDF_CONTENT_LIMIT = 250_000
DOCX_ELEMENT_LIMIT = 150_000
_pdf_budget = threading.local()
_upload_slots = threading.BoundedSemaphore(2)


@contextmanager
def _upload_slot():
    """At most two uploads parse at once: each may hold tens of megabytes, and the server has a thread per request."""
    if not _upload_slots.acquire(timeout=20):
        raise ImportUploadError("IMPORT_BUSY", "The importer is busy. Try again in a moment.", 503)
    try:
        yield
    finally:
        _upload_slots.release()


def _too_large(what: str) -> ImportUploadError:
    return ImportUploadError("FILE_TOO_LARGE", f"The PDF {what} beyond the safe parsing limit.", 413)


class _BoundedZlib:
    """zlib for pdfminer: every inflate is charged to the PDF being parsed on this thread, and stops at its limit."""
    error = zlib.error

    @staticmethod
    def _charge(size: int) -> None:
        if getattr(_pdf_budget, "inflate", None) is not None:
            _pdf_budget.inflate -= size
            if _pdf_budget.inflate < 0:
                raise _too_large("expands")

    @classmethod
    def decompress(cls, data: bytes) -> bytes:
        left = getattr(_pdf_budget, "inflate", None)
        if left is None:
            return zlib.decompress(data)
        inflater = zlib.decompressobj()
        output = inflater.decompress(data, max(left, 0) + 1)
        cls._charge(len(output))
        if not inflater.eof:
            raise zlib.error("incomplete or truncated stream")  # as zlib.decompress does; pdfminer then salvages it
        return output

    @classmethod
    def decompressobj(cls):
        inflater = zlib.decompressobj()

        class Charged:
            def decompress(self, data: bytes) -> bytes:
                output = inflater.decompress(data)
                cls._charge(len(output))
                return output

        return Charged()


pdftypes.zlib = _BoundedZlib


class _ContentBudget(PDFDevice):
    """Counts what a page would put in memory, a glyph or a path segment at a time, without building any of it."""

    def __init__(self, resources, left: int):
        super().__init__(resources)
        self.left = left

    def spend(self, amount: int) -> None:
        self.left -= amount
        if self.left < 0:
            raise _too_large("has more content")

    def render_string(self, textstate, seq, ncs, graphicstate) -> None:
        self.spend(sum(len(item) for item in seq if isinstance(item, bytes)))

    def paint_path(self, graphicstate, stroke, fill, evenodd, path) -> None:
        self.spend(max(1, len(path)))

    def render_image(self, name, stream) -> None:
        self.spend(1)


def _parse_pdf(raw: bytes, filename: str, *, fit: bool = True) -> tuple[dict, str]:
    """(resume, text) read from a PDF; fit=False skips the presentation fitting (an extra PDF build)."""
    if not raw.startswith(b"%PDF"):
        raise ImportUploadError("CORRUPT_FILE", "The PDF file is corrupt or has an invalid PDF signature.", 422)
    _pdf_budget.inflate = PDF_INFLATE_LIMIT
    try:
        with pdfplumber.open(BytesIO(raw)) as pdf:
            if not pdf.pages:
                raise ImportUploadError("EMPTY_FILE", "The PDF contains no pages.", 422)
            if len(pdf.pages) > 50:
                raise ImportUploadError("FILE_TOO_LARGE", "The PDF has more than the 50-page safe parsing limit.", 413)
            budget = _ContentBudget(pdf.rsrcmgr, PDF_CONTENT_LIMIT)
            counter = PDFPageInterpreter(pdf.rsrcmgr, budget)
            for page in pdf.pages:
                counter.process_page(page.page_obj)
            # A glyph a PDF font lacks extracts as a control character: lose that character, not the file.
            pages = [_pdf_page_text(page) for page in pdf.pages]
            text = re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]", "", "\n".join([main for main, _ in pages] + [aside for _, aside in pages if aside]))
    except ImportUploadError:
        raise
    except Exception as exc:
        if _pdf_budget.inflate < 0:  # the limit was reached inside a library that caught the error
            raise _too_large("expands") from exc
        raise ImportUploadError("CORRUPT_FILE", "The PDF could not be opened because it is corrupt, encrypted, or incomplete.", 422) from exc
    finally:
        over, _pdf_budget.inflate = _pdf_budget.inflate < 0, None
    if over:
        raise _too_large("expands")
    if not text.strip():
        raise ImportUploadError("EMPTY_FILE", "This PDF has no selectable text (it looks like a scanned image), so it can't be read or scored. Paste the resume text instead.", 422)
    try:
        resume = import_text(text, filename, source_kind="pdf-import", preserve_unmapped=True)
    except ValueError as exc:
        raise ImportUploadError("PARSE_ERROR", f"The PDF text could not be classified: {exc}", 422) from exc
    except Exception as exc:  # never surface a raw parser error
        raise ImportUploadError("PARSE_ERROR", "The PDF text could not be sorted into resume sections. Paste the text instead.", 422) from exc
    return (_fit_import_presentation(resume) if fit else resume), text


def _parse_docx(raw: bytes, filename: str) -> tuple[dict, str, list[dict]]:
    _validate_docx(raw)
    try:
        doc = Document(BytesIO(raw))
        text = "\n".join([*_docx_header_lines(doc), _docx_source_text(doc)])
        if not text.strip():
            raise ImportUploadError("EMPTY_FILE", "No resume text was found in the DOCX file.", 422)
        flags = [*_docx_typography_review_flags(doc), *_docx_layout_review_flags(doc)]
        return import_docx(raw, filename), text, flags
    except ImportUploadError:
        raise
    except (BadZipFile, PackageNotFoundError, KeyError, ValueError) as exc:
        raise ImportUploadError("CORRUPT_FILE", "The DOCX file is corrupt or incomplete.", 422) from exc
    except Exception as exc:
        raise ImportUploadError("PARSE_ERROR", "The DOCX text could not be classified.", 422) from exc


def _refresh_audit(audit: dict) -> None:
    findings = [item for name in ("structural", "consistency", "language", "completeness", "evidence") for item in audit["groups"][name]]
    blocking_count = sum(bool(item.get("blocking")) for item in findings)
    fit_blocked = bool(audit.get("pageFit", {}).get("blocking"))
    status = "blocked" if blocking_count or fit_blocked else "ready-with-warnings" if findings else "ready"
    label = "Blocked — resolve findings or page overflow" if status == "blocked" else "Ready with review findings" if findings else "Ready to open"
    audit["remainingFindings"] = findings
    audit["readiness"] = {
        "status": status,
        "label": label,
        "blockingCount": blocking_count + int(fit_blocked),
        "findingCount": len(findings),
    }


def audit_with_page_fit(
    resume: dict,
    source_text: str = "",
    *,
    applied_safe_fixes: list[dict] | None = None,
    source_findings: list[dict] | None = None,
    keep_pdf: bool = False,
) -> dict:
    audit = deterministic_resume_audit(
        resume,
        source_text,
        applied_safe_fixes=applied_safe_fixes,
        source_findings=source_findings,
    )
    audit["bulletLines"] = {}
    audit["bulletLayouts"] = {}
    visible_ids = visible_node_ids(resume)
    for node, _ in iter_nodes(resume):
        if node.get("type") != "bullet" or node["id"] not in visible_ids or not node.get("text", "").strip():
            continue
        actual = bullet_line_count(node["text"], node.get("level", 0), resume.get("presentation"), node.get("formatting"))
        audit["bulletLines"][node["id"]] = actual
        audit["bulletLayouts"][node["id"]] = bullet_pdf_layout(resume, node["id"])
        limit = node.get("targetLines", 2) if node.get("fitMode") == "lines" else 2
        if actual > limit:
            audit["groups"]["language"].append({
                "id": f"line-target-mismatch:{node['id']}:text",
                "ruleId": "line-target-mismatch",
                "category": "language",
                "status": "Inconsistent",
                "severity": "warning",
                "blocking": False,
                "nodeId": node["id"],
                "field": "text",
                "title": "Rendered-line limit exceeded",
                "message": f"The bullet renders at {actual} line{'s' if actual != 1 else ''}; its limit is {limit}.",
                "question": "Shorten with only supported facts to stay within the rendered-line limit.",
            })
    try:
        # The PDF renderer is the only fit check; DOCX export runs the same check itself.
        pdf = build_pdf(resume)
        if keep_pdf:
            audit["pdf"] = pdf  # for the ATS read-back; the caller removes it before sending JSON
        audit["pageFit"] = {
            "status": "verified",
            "blocking": False,
            "message": "The canonical candidate fits one page and both exports use this snapshot.",
        }
    except LayoutOverflow as exc:
        if keep_pdf and exc.axis == "vertical":
            with suppress(LayoutOverflow):  # a later line collision still leaves no PDF to read
                audit["pdf"] = build_pdf(resume, pages=True)  # an honest read-back of the overflowing draft
        audit["pageFit"] = {
            "status": "overflow",
            "blocking": True,
            "message": str(exc),
            "axis": exc.axis,
            "nodeId": exc.node_id,
            "field": exc.field,
        }
    audit["pageFit"]["candidateHash"] = _canonical_hash(resume)
    _refresh_audit(audit)
    return audit


def import_audit_upload(data: dict) -> dict:
    filename_value = data.get("filename", "")
    mime_value = data.get("mime", "")
    if not isinstance(filename_value, str) or not isinstance(mime_value, str):
        raise ImportUploadError("INVALID_REQUEST", "Upload metadata is malformed.")
    suffix = Path(filename_value).suffix.lower()
    allowed_mimes = {".pdf": {PDF_MIME, "application/octet-stream", ""}, ".docx": {DOCX_MIME, "application/octet-stream", ""}}
    if suffix not in allowed_mimes or mime_value not in allowed_mimes[suffix]:
        raise ImportUploadError("UNSUPPORTED_FILE", "Upload a PDF or DOCX resume only. Other file types are not supported.")
    active = deepcopy(validate_resume(data.get("activeResume")))
    state_token = data.get("stateToken", "")
    if not isinstance(state_token, str):
        raise ImportUploadError("INVALID_REQUEST", "Import state token must be text.")
    filename, mime, raw = decode_upload(data)
    if suffix == ".pdf":
        with _upload_slot():
            imported, parsed_text = _parse_pdf(raw, filename)
        source_kind = "pdf-import"
        canonical_mime = PDF_MIME
        typography_flags: list[dict] = []
    else:
        with _upload_slot():
            imported, parsed_text, typography_flags = _parse_docx(raw, filename)
        source_kind = "docx-import"
        canonical_mime = DOCX_MIME
    file_hash = hashlib.sha256(raw).hexdigest()
    parsed_hash = hashlib.sha256(parsed_text.encode()).hexdigest()
    candidate = deepcopy(active)
    # The uploaded file creates a separate structured resume, never a second
    # library record pointing at the active complete document.
    candidate.pop("documentRef", None)
    candidate["sections"] = deepcopy(imported["sections"])
    if imported.get("presentation"):
        candidate["presentation"] = deepcopy(imported["presentation"])
    candidate["reviewFlags"] = deepcopy(imported.get("reviewFlags", []))
    candidate["source"] = {
        "kind": source_kind,
        "label": filename,
        "needsReview": True,
        "sha256": file_hash,
        "sizeBytes": len(raw),
        "unread": imported["source"].get("unread", []),
    }
    candidate, content_fixes = standardize_resume_candidate(candidate)

    format_summary = "; ".join(flag["message"] for flag in typography_flags) or (
        "PDF positioned text" if source_kind == "pdf-import" else "DOCX source styles"
    )
    format_fix = {
        "ruleId": "semantic-style-contract",
        "nodeId": candidate["id"],
        "field": "presentation",
        "original": format_summary,
        "replacement": TEMPLATE_SPEC["id"],
        "explanation": "Rebuilt equivalent name, contact, heading, organization, role, detail, and bullet content with the canonical semantic typography and spacing contract.",
        "confidence": 1.0,
        "undoSafe": True,
    }
    safe_fixes = [format_fix, *content_fixes]
    source_findings = []
    for flag in imported.get("reviewFlags", []):
        message = flag.get("message", "")
        if "could not be mapped" in message:
            source_findings.append({
                "category": "structural",
                "ruleId": "unclassified-source-content",
                "nodeId": candidate["id"],
                "field": "sections",
                "title": "Imported content was not classified",
                "message": message,
                "status": "Blocked",
                "severity": "error",
                "blocking": True,
                "question": "Compare the preserved parsed text and place each omitted line before approval.",
            })
    audit = audit_with_page_fit(candidate, parsed_text, applied_safe_fixes=safe_fixes, source_findings=source_findings)
    candidate["source"]["needsReview"] = audit["readiness"]["status"] != "ready"
    validate_resume(candidate)
    candidate_hash = _canonical_hash(candidate)
    audit["pageFit"]["candidateHash"] = candidate_hash

    source = {
        "filename": filename,
        "mime": canonical_mime,
        "sizeBytes": len(raw),
        "sha256": file_hash,
        "parsedText": parsed_text,
        "parsedTextSha256": parsed_hash,
    }
    source_hash = _canonical_hash({
        "activeResume": active,
        "stateToken": state_token,
        "original": {key: source[key] for key in ("filename", "mime", "sizeBytes", "sha256", "parsedTextSha256")},
    })
    proposal_hash = _canonical_hash({"sourceHash": source_hash, "safeFixes": safe_fixes, "audit": audit, "candidate": candidate})
    selected_ids = [f"fix:{index}:{fix['ruleId']}" for index, fix in enumerate(safe_fixes)]
    selected_ids.append(f"import:{file_hash[:20]}")
    return {
        "source": source,
        "audit": audit,
        "validation": {
            "kind": "import-standardization",
            "valid": True,
            "status": "validated",
            "resumeId": active["id"],
            "baseRevision": active.get("revision", 0),
            "stateToken": state_token,
            "sourceHash": source_hash,
            "proposalHash": proposal_hash,
            "candidateHash": candidate_hash,
            "selectedChangeIds": selected_ids,
            "candidate": candidate,
        },
    }


def import_upload(data: dict) -> dict:
    if "text" in data:
        return import_text(data.get("text", ""), data.get("label", "Pasted resume"))
    filename, mime, raw = decode_upload(data)
    suffix = Path(filename).suffix.lower()
    if suffix == ".pdf" and mime in {PDF_MIME, "application/octet-stream", ""}:
        with _upload_slot():
            return _parse_pdf(raw, filename)[0]
    if suffix == ".docx" and mime in {DOCX_MIME, "application/octet-stream", ""}:
        with _upload_slot():
            try:
                return import_docx(raw, filename)
            except (BadZipFile, PackageNotFoundError, KeyError, LxmlError) as exc:
                raise ImportUploadError("CORRUPT_FILE", "The DOCX file is corrupt or incomplete.", 422) from exc
            except ValueError:
                raise  # the importer's own plain-language refusals
            except Exception as exc:
                raise ImportUploadError("PARSE_ERROR", "The DOCX text could not be classified.", 422) from exc
    if suffix == ".txt" and mime in {"text/plain", "application/octet-stream", ""}:
        try:
            return import_text(raw.decode("utf-8-sig"), filename, source_kind="text-import", preserve_unmapped=True)
        except UnicodeDecodeError as exc:
            raise ValueError("Text upload must be UTF-8 encoded.") from exc
    raise ValueError("Supported imports are .pdf, .docx, and UTF-8 .txt files.")
