from __future__ import annotations

from base64 import b64decode
from copy import deepcopy
from functools import lru_cache
import hashlib
from io import BytesIO
from html import escape
import json
from pathlib import Path
import re
import threading
import unicodedata
from zipfile import BadZipFile, ZipFile

from docx import Document
from docx.opc.exceptions import PackageNotFoundError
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
                    run = paragraph.add_run(f"{detail.get('label', '')}: ")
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
    def __init__(self, output: BytesIO, presentation: dict[str, str]):
        design = resolve_design(presentation)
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
        self.y = self.height - page["marginTopIn"] * 72 - 14.5

    def need(self, height: float, node_id: str, field: str) -> None:
        if self.y - height < self.bottom:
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
        width = sum(pdfmetrics.stringWidth(text, face, size) + 2 * padding for text, face, _, padding in parts)
        if width > self.content_width:
            raise LayoutOverflow(personal["id"], "email", f"{personal['id']}.email must fit on one line.", axis="horizontal", overflow_pt=width - self.content_width)
        self.need(role["lineHeightPt"], personal["id"], "email")
        x = self.left if self.format["headerAlign"] == "left" else self.right - width if self.format["headerAlign"] == "right" else (self.left + self.right - width) / 2
        for text, face, href, padding in parts:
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


def build_pdf(resume: dict) -> bytes:
    if resume.get("documentRef"):
        raise ValueError("This resume requires its complete Docs document for export.")
    validate_resume(resume)
    output = BytesIO()
    renderer = _PdfRenderer(output, _presentation(resume))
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
    except BadZipFile as exc:
        raise ImportUploadError("CORRUPT_FILE", "The DOCX file is corrupt.", 422) from exc


def _parse_contact(text: str, personal: dict) -> None:
    parts = [part.strip() for part in re.split(r"\s*[|•◇❖]\s*|\s+[/–—]\s+|\s{2,}", text) if part.strip()]
    for part in parts:
        if re.match(r"(?:https?://|www\.|[\w.-]+\.(?:com|org|net|io|me|dev)(?:/|$))", part, re.I):
            personal["website"] = " | ".join(filter(None, [personal.get("website"), part]))
        elif "@" in part:
            personal["email"] = part
        elif len(re.sub(r"\D", "", part)) >= 10:
            personal["phone"] = part
        elif not personal["address"]:
            personal["address"] = part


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


def _docx_source_text(doc: Document, *, join_soft_breaks: bool = False) -> str:
    def lines_in(element, parent):
        lines = []
        for child in element.iterchildren():
            if child.tag == qn("w:p"):
                text = Paragraph(child, parent).text
                lines.append(text.replace("\n", " ") if join_soft_breaks else text)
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
                    if any(len(content) > 2 for content, _ in cells):
                        # Layout columns: start with the main heading, retaining paragraphs and nested tables.
                        for content, _ in sorted(cells, key=lambda cell: -cell[1]):
                            lines.extend(content)
                    else:
                        lines.append(" | ".join(" ".join(content) for content, _ in cells if content))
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


def import_docx(raw: bytes, filename: str) -> dict:
    _validate_docx(raw)
    doc = Document(BytesIO(raw))
    styled = any(paragraph.style.name.startswith("Resume ") for paragraph in doc.paragraphs)
    if not styled:
        return _fit_import_presentation(import_text(_docx_source_text(doc, join_soft_breaks=True), filename, source_kind="docx-import"))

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
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "major", "message": f"{unparsed} imported line(s) could not be mapped confidently. Compare the preserved source text before approval."})
        resume["source"]["needsReview"] = True
    if not personal_section["entries"]:
        personal_section["entries"] = [{"id": new_id("personal"), "type": "personal", "name": "", "address": "", "phone": "", "email": "", "hidden": False}]
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "major", "message": "The imported DOCX did not contain recognizable contact information."})
        resume["source"]["needsReview"] = True
    return _fit_import_presentation(_finish_import(resume, explicit_sections))


SECTION_ALIASES = {
    "education": "education",
    "professional experience": "experience",
    "work experience": "experience",
    "experience": "experience",
    "leadership and extracurriculars": "leadership",
    "leadership & extracurriculars": "leadership",
    "leadership and extracurricular": "leadership",
    "leadership & extracurricular": "leadership",
    "leadership": "leadership",
    "skills and interests": "skills",
    "skills & interests": "skills",
    "skills": "skills",
    "work history": "experience", "work stuff": "experience", "more work experience": "experience", "other experience": "experience",
    "school": "education", "training": "education",
    "skills & things": "skills", "skills i have": "skills", "toolbox": "skills", "what i do": "skills",
    "activities": "leadership", "community": "leadership",
}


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
        if line in heading_lines or line.lower().strip(":!") in SECTION_ALIASES:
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
        if remainder.strip(" \t•▪*–—-|:,;.`_") and line not in heading_lines and line.lower().strip(":!") not in SECTION_ALIASES:
            unmatched.append(line)
    if unmatched:
        preserved = "\n".join(unmatched)
        resume["sections"].append({"id": new_id("section"), "type": "skills", "title": "Text to review", "hidden": False,
            "entries": [{"id": new_id("labeled"), "type": "labeled", "label": "", "value": preserved[start:start + 10_000], "hidden": False}
                        for start in range(0, len(preserved), 10_000)]})
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "major", "message": "Some lines need placement. They are preserved in Text to review; move them to the correct section before exporting."})


def import_text(text: str, label: str = "Pasted resume", *, source_kind: str = "pasted-text", preserve_unmapped: bool = False) -> dict:
    if not isinstance(text, str) or not text.strip():
        raise ValueError("Pasted resume text is empty.")
    if len(text) > 100_000:
        raise ValueError("Pasted resume text is too long.")
    raw_lines = [re.sub(r"\s+", " ", line).strip() for line in text.splitlines()]
    guide_rows = sum(bool(re.fullmatch(r"[_`]+", line)) for line in raw_lines)
    trailing_artifacts = sum(len(match.group()) for line in raw_lines if not re.fullmatch(r"[_`]+", line) and (match := re.search(r"[_`]+$", line)))
    lines = [line if re.fullmatch(r"[_`]+", line) else re.sub(r"[_`]+$", "", line).strip() for line in raw_lines if line or preserve_unmapped]
    leading_guides = 0
    while lines and re.fullmatch(r"[_`]+", lines[0]):
        lines.pop(0)
        leading_guides += 1
    if not lines:
        raise ValueError("No usable resume text was found.")

    resume = blank_resume()
    explicit_sections = set()
    resume.update(
        id=new_id("resume"),
        title=f"Imported — {Path(label).stem}" if label else "Imported Resume",
        createdAt=utc_now(),
        updatedAt=utc_now(),
        source={"kind": source_kind, "label": label, "needsReview": True},
        reviewFlags=[{"id": new_id("review"), "severity": "major", "message": "Check that the imported names, dates and details match your original file."}],
    )
    if trailing_artifacts:
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "minor", "message": f"Removed {trailing_artifacts} trailing underscore/backtick layout marker(s) during import."})
    for section in resume["sections"]:
        section["entries"] = []
    personal_section = next(section for section in resume["sections"] if section["type"] == "personal")
    while lines and not lines[0]:
        lines.pop(0)
    if not lines:
        raise ValueError("No usable resume text was found.")
    name = "" if preserve_unmapped and lines[0].lower().strip(":") in SECTION_ALIASES else lines.pop(0)
    personal = {"id": new_id("personal"), "type": "personal", "name": name, "address": "", "phone": "", "email": "", "hidden": False}
    personal_section["entries"] = [personal]
    headline = lines[0] if lines and "@" not in lines[0] and lines[0].lower().strip(":!") not in SECTION_ALIASES else ""
    section_order = [personal_section["id"]]
    # A headline may sit between the name and contact row.
    contact_index = next((i for i, line in enumerate(lines[:5]) if "@" in line and not re.match(r"^[•▪*]", line)), None)
    if contact_index is not None:
        contact_line = lines.pop(contact_index)
        if contact_index and len(re.sub(r"\D", "", lines[contact_index - 1])) >= 10:
            contact_line = lines.pop(contact_index - 1) + " " + contact_line
        _parse_contact(contact_line, personal)

    sections = {
        "education": next(section for section in resume["sections"] if section["type"] == "education"),
        "experience": next(section for section in resume["sections"] if section["id"] == "sec-professional"),
        "leadership": next(section for section in resume["sections"] if section["id"] == "sec-leadership"),
        "skills": next(section for section in resume["sections"] if section["type"] == "skills"),
    }
    current_section = sections["experience"]
    current_entry = None
    pending_role = False
    unparsed = leading_guides
    preserved_guides = 0
    last_bullet = None
    heading_lines = set()
    started_section = False
    contact_section = False
    transaction_section = False
    repeated_header = False
    consumed_lines = set()
    for line_index, line in enumerate(lines):
        if line_index in consumed_lines:
            continue
        if not line:
            if preserve_unmapped:
                current_entry = last_bullet = None
                pending_role = False
            continue
        if line == name or (name and (line.startswith(name + " - PAGE") or line == name + " CONTINUED")):
            repeated_header = True
            continue
        if repeated_header and headline and line == headline:
            repeated_header = False
            continue
        repeated_header = False
        if personal.get("email") and personal["email"] in line and len(line) < 250:
            _parse_contact(line, personal)
            continue
        if preserve_unmapped and not line:
            current_entry = None
            pending_role = False
            last_bullet = None
            continue
        if re.fullmatch(r"[_`]+", line):
            if last_bullet is None:
                unparsed += 1
            else:
                target_lines = last_bullet.get("targetLines", 0) + 1
                if target_lines > 6:
                    raise ValueError("A bullet line guide cannot exceed 6 lines.")
                last_bullet["targetLines"] = target_lines
                preserved_guides += 1
            continue
        line = re.sub(r"^(?:\(cid:127\)|n)\s+", "• ", line)
        bullet_marker = bool(re.match(r"^[•▪*\-–—o◦]\s+", line))
        if transaction_section and not bullet_marker and re.search(r"[$€£]\s*\d", line) and line_index + 1 < len(lines):
            following = lines[line_index + 1]
            if re.fullmatch(r"(?:[a-z][a-z -]*\s*)?\|?\s*(?:Closed\s+)?(?:19|20)\d{2}", following):
                # A right-aligned deal value/date may wrap independently of its title.
                line += " " + following
                consumed_lines.add(line_index + 1)
        normalized = line.lower().strip(":!")
        alias = SECTION_ALIASES.get(normalized)
        if alias:
            started_section = True
            contact_section = False
            transaction_section = False
            heading_lines.add(line)
            current_section = sections[alias]
            if current_section["id"] not in section_order:
                section_order.append(current_section["id"])
            explicit_sections.add(current_section["id"])
            current_entry = None
            pending_role = False
            last_bullet = None
            continue
        if re.match(r"selected transaction(?:-ish)? experience", normalized):
            heading_lines.add(line)
            contact_section = False
            current_section = sections["experience"]
            transaction_section = True
            owner = current_entry if preserve_unmapped and current_entry and current_entry.get("type") == "experience" else None
            current_entry = {"id": new_id("tx"), "type": "transaction", "title": "Selected Transaction Experience" if preserve_unmapped else line, "hidden": False, "bullets": []}
            (owner["bullets"] if owner else sections["experience"]["entries"]).append(current_entry)
            pending_role = False
            last_bullet = None
            continue
        if normalized == "contact":
            contact_section = True
            heading_lines.add(line)
            continue
        if contact_section and not line.isupper():
            _parse_contact(line, personal)
            continue
        generic_heading = ((line.isupper() and len(line.split()) > 1) or normalized in {"objective", "profile", "summary", "accomplishments", "projects and stuff", "awards maybe", "other", "courses", "references", "random projects", "more skills", "things i did", "activities / more information", "relevant classes", "transferable experience", "client examples", "more client situations"}) and len(line) < 80 and not bullet_marker and not re.search(r"[|@\d]", line)
        if generic_heading and not pending_role and (started_section or line_index > 2):
            contact_section = False
            started_section = True
            transaction_section = False
            heading_lines.add(line)
            current_section = {"id": new_id("section"), "type": "skills", "title": line, "hidden": False, "entries": []}
            resume["sections"].append(current_section)
            section_order.append(current_section["id"])
            explicit_sections.add(current_section["id"])
            current_entry = last_bullet = None
            continue
        if not started_section and not ("|" in line and re.search(r"\b(?:19|20)\d{2}\b", line)):
            profile = next((s for s in resume["sections"] if s["title"] == "Profile"), None)
            if profile is None:
                profile = {"id": new_id("section"), "type": "skills", "title": "Profile", "hidden": False, "entries": []}
                resume["sections"].append(profile)
                section_order.append(profile["id"])
            if not any(entry["value"] == line for entry in profile["entries"]):
                if len(profile["entries"]) > 1 and not preserve_unmapped:
                    profile["entries"][-1]["value"] += f" {line}"
                else:
                    profile["entries"].append({"id": new_id("detail"), "type": "labeled", "label": "", "value": line, "hidden": False})
            continue
        starts_entry = "|" in line and bool(_split_org(line)[2]) and not bullet_marker and (not transaction_section or preserve_unmapped)
        if starts_entry and current_section["type"] == "skills" and current_section is not sections["skills"]:
            if current_section["entries"]:
                current_section = {"id": new_id("section"), "type": "experience", "title": current_section["title"], "hidden": False, "entries": []}
                resume["sections"].append(current_section)
                section_order.append(current_section["id"])
            else:
                current_section["type"] = "experience"
        if current_section["type"] == "skills":
            if bullet_marker:
                current_section["entries"].append({"id": new_id("skill"), "type": "labeled", "label": "", "value": re.sub(r"^[•▪*\-–—o◦]\s+", "", line), "hidden": False})
                current_entry = current_section["entries"][-1]
                continue
            label_text, separator, value = line.partition(":")
            if separator:
                current_section["entries"].append({"id": new_id("skill"), "type": "labeled", "label": label_text.strip(), "value": value.strip(), "hidden": False})
                current_entry = current_section["entries"][-1]
            elif current_section["entries"] and current_entry is not None and source_kind != "docx-import":
                current_section["entries"][-1]["value"] += f" {line}"
            else:
                if preserve_unmapped:
                    unparsed += 1
                else:
                    current_section["entries"].append({"id": new_id("skill"), "type": "labeled", "label": "", "value": line, "hidden": False})
                    if current_section is sections["skills"]:
                        current_entry = current_section["entries"][-1]
            last_bullet = None
            continue
        if current_section["type"] == "education" and (not current_section["entries"] or ("|" in line and bool(re.search(r"\b(?:19|20)\d{2}\b", line)) and not bullet_marker)):
            compact_header = _compact_activity_header(line, "education")
            if compact_header:
                current_entry = {"id": new_id("edu"), "type": "education", **compact_header, "hidden": False, "details": []}
                current_section["entries"].append(current_entry)
                pending_role = False
                last_bullet = None
                continue
            compact_education = re.fullmatch(r"((?:B\.?A\.?|B\.?S\.?|B\.?B\.?A\.?|M\.?B\.?A\.?).*?),\s*(.+?)\s*\(((?:19|20)\d{2})\)", line)
            if compact_education:
                degree, organization, date = compact_education.groups()
                current_entry = {"id": new_id("edu"), "type": "education", "organization": organization, "location": "", "date": date, "degree": degree, "gpa": "", "hidden": False, "details": []}
                current_section["entries"].append(current_entry)
                pending_role = False
                last_bullet = None
                continue
            gpa_match = re.search(r"\s+(?:Cumulative\s+)?GPA:\s*(.+)$", line, re.I)
            header = line[:gpa_match.start()].strip() if gpa_match else line
            organization, location, date = _split_org(header)
            current_entry = {"id": new_id("edu"), "type": "education", "organization": organization, "location": location, "date": date, "degree": "", "gpa": gpa_match.group(1).strip() if gpa_match else "", "hidden": False, "details": []}
            current_section["entries"].append(current_entry)
            pending_role = True
            last_bullet = None
            continue
        if current_section["type"] == "education" and current_entry:
            if pending_role and re.fullmatch(r"[A-Z]{2}", line) and current_entry.get("location", "").endswith(","):
                current_entry["location"] += " " + line
                continue
            gpa_line = re.match(r"^(?:Cumulative\s+)?GPA\s*:?\s*(.+)$", line, re.I)
            if gpa_line:
                current_entry["gpa"] = gpa_line.group(1)
            elif pending_role:
                degree, _, gpa = line.partition("GPA:")
                current_entry["degree"] = degree.strip()
                if gpa:
                    current_entry["gpa"] = gpa.strip()
                pending_role = False
            elif ":" in line:
                label_text, value = line.split(":", 1)
                current_entry["details"].append({"id": new_id("detail"), "type": "detail", "label": label_text.strip(), "value": value.strip(), "hidden": False})
            elif current_entry["details"]:
                current_entry["details"][-1]["value"] += f" {line}"
            else:
                current_entry["details"].append({"id": new_id("detail"), "type": "detail", "label": "", "value": line, "hidden": False})
            last_bullet = None
            continue

        if starts_entry:
            transaction_section = False
            organization, location, date = _split_org(line)
            if preserve_unmapped:
                location = location.rstrip(" `")
            current_entry = {"id": new_id("exp"), "type": "experience", "organization": organization, "location": location, "date": date, "role": "", "hidden": False, "bullets": []}
            compact_header = _compact_activity_header(line, "experience")
            current_entry.update(compact_header)
            current_section["entries"].append(current_entry)
            pending_role = not bool(compact_header)
            last_bullet = None
            continue
        if current_entry and current_entry.get("type") == "experience" and pending_role:
            pending_role = False
            if not bullet_marker:
                current_entry["role"] = line
                last_bullet = None
                continue
        if current_entry and current_entry.get("type") in {"experience", "transaction"}:
            if current_entry["type"] == "transaction" and last_bullet is None and current_entry["title"].endswith("|") and re.fullmatch(r"(?:Closed\s+)?(?:19|20)\d{2}", line):
                current_entry["title"] += " " + line
                continue
            if current_entry["type"] == "transaction" and not bullet_marker and (last_bullet is None or "|" in line or line.startswith("Project ")):
                current_entry = {"id": new_id("tx"), "type": "transaction", "title": line, "hidden": False, "bullets": []}
                current_section["entries"].append(current_entry)
                last_bullet = None
                continue
            continuation = source_kind != "docx-import" and (not preserve_unmapped or line[:1].islower())
            if last_bullet is not None and not bullet_marker and continuation:
                last_bullet["text"] += f" {line}"
                continue
            if not bullet_marker and not preserve_unmapped and source_kind != "docx-import":
                unparsed += 1
                last_bullet = None
                continue
            nested = bool(re.match(r"^[o◦]", line) and bullet_marker) or bool(preserve_unmapped and current_entry.get("type") == "transaction" and not bullet_marker)
            cleaned = re.sub(r"^[•▪*\-–—o◦]+\s*", "", line) if bullet_marker else line
            last_bullet = {"id": new_id("bullet"), "type": "bullet", "text": cleaned, "level": 1 if nested else 0, "hidden": False}
            current_entry["bullets"].append(last_bullet)
        else:
            # Unstructured activities remain individual editable rows under their source heading.
            if preserve_unmapped:
                unparsed += 1
                continue
            if not current_section["entries"]:
                if current_section is sections["experience"] and _split_org(line)[2] and "|" not in line:
                    # Retain the words, but do not certify an ambiguous employer/role boundary.
                    unparsed += 1
                current_section["type"] = "skills"
            if current_section["type"] == "skills":
                value = re.sub(r"^[•▪*\-–—o◦]\s+", "", line) if bullet_marker else line
                current_section["entries"].append({"id": new_id("detail"), "type": "labeled", "label": "", "value": value, "hidden": False})
                if bullet_marker:
                    current_entry = current_section["entries"][-1]
            else:
                unparsed += 1
    if preserved_guides:
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "minor", "message": f"Preserved {preserved_guides} of {guide_rows} underscore/backtick guide line(s) as bullet length targets; review each target."})
    if not started_section and len(lines) > 1:
        unparsed += 1
    unparsed += sum(not section["entries"] for section in resume["sections"] if section["id"].startswith("section-") and section["id"] in explicit_sections)
    if unparsed:
        resume["reviewFlags"].append({"id": new_id("review"), "severity": "minor", "message": f"{unparsed} imported line(s) could not be mapped confidently."})
    if preserve_unmapped:
        preserve_unmapped_text(resume, text, heading_lines=heading_lines)
    if not preserve_unmapped:
        resume["sections"].sort(key=lambda section: section_order.index(section["id"]) if section["id"] in section_order else len(section_order))
    return _finish_import(resume, explicit_sections)


def _canonical_hash(value: object) -> str:
    raw = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(raw).hexdigest()


def _pdf_page_text(page, *, split_columns: bool = True) -> str:
    """Rebuild semantic lines from positioned words, including drawn bullet squares."""
    words = page.extract_words(x_tolerance=2, y_tolerance=2, extra_attrs=["size"])
    if split_columns and len(words) > 60:
        # ponytail: split only a continuous clear gutter; irregular/overlapping columns still require review.
        gutters = [x for x in range(int(page.width * .25), int(page.width * .6))
                   if not any(word["x0"] < x + 3 and word["x1"] > x - 3 for word in words)]
        if gutters:
            x = gutters[len(gutters) // 2]
            left = [word for word in words if word["x1"] <= x]
            right = [word for word in words if word["x0"] >= x]
            if min(len(left), len(right)) > 25 and all(max(w["bottom"] for w in side) - min(w["top"] for w in side) > page.height * .35 for side in (left, right)):
                return "\n".join(_pdf_page_text(page.crop(box), split_columns=False) for box in ((0, 0, x, page.height), (x, 0, page.width, page.height)))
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

    bullets = [
        ((shape["top"] + shape["bottom"]) / 2, shape["x0"])
        for shape in page.rects
        if shape.get("fill") and 1 <= shape.get("width", 0) <= 8 and 1 <= shape.get("height", 0) <= 8
    ]
    output = []
    for line in lines:
        line.sort(key=lambda item: item["x0"])
        parts = [unicodedata.normalize("NFKC", line[0]["text"])]
        for previous, word in zip(line, line[1:]):
            gap = word["x0"] - previous["x1"]
            separator = " " if gap > min(previous["size"], word["size"]) * 0.18 else ""
            parts.append(separator + unicodedata.normalize("NFKC", word["text"]))
        text = "".join(parts).strip()
        center = sum((item["top"] + item["bottom"]) / 2 for item in line) / len(line)
        if any(abs(bullet_center - center) <= 6 and bullet_x < line[0]["x0"] for bullet_center, bullet_x in bullets):
            text = f"• {text}"
        output.append(text)
    return "\n".join(output)


def _parse_pdf(raw: bytes, filename: str) -> tuple[dict, str]:
    if not raw.startswith(b"%PDF"):
        raise ImportUploadError("CORRUPT_FILE", "The PDF file is corrupt or has an invalid PDF signature.", 422)
    try:
        with pdfplumber.open(BytesIO(raw)) as pdf:
            if not pdf.pages:
                raise ImportUploadError("EMPTY_FILE", "The PDF contains no pages.", 422)
            if len(pdf.pages) > 50:
                raise ImportUploadError("FILE_TOO_LARGE", "The PDF has more than the 50-page safe parsing limit.", 413)
            text = "\n".join(_pdf_page_text(page) for page in pdf.pages)
    except ImportUploadError:
        raise
    except Exception as exc:
        raise ImportUploadError("CORRUPT_FILE", "The PDF could not be opened because it is corrupt, encrypted, or incomplete.", 422) from exc
    if not text.strip():
        raise ImportUploadError("EMPTY_FILE", "No selectable resume text was found in the PDF. Scanned image-only PDFs are not supported.", 422)
    try:
        resume = import_text(text, filename, source_kind="pdf-import")
        return _fit_import_presentation(resume), text
    except ValueError as exc:
        raise ImportUploadError("PARSE_ERROR", f"The PDF text could not be classified: {exc}", 422) from exc


def _parse_docx(raw: bytes, filename: str) -> tuple[dict, str, list[dict]]:
    _validate_docx(raw)
    try:
        doc = Document(BytesIO(raw))
        text = _docx_source_text(doc)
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
        audit["pageFit"] = {
            "status": "overflow",
            "blocking": True,
            "message": str(exc),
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
        imported, parsed_text = _parse_pdf(raw, filename)
        source_kind = "pdf-import"
        canonical_mime = PDF_MIME
        typography_flags: list[dict] = []
    else:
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
        return _parse_pdf(raw, filename)[0]
    if suffix == ".docx" and mime in {DOCX_MIME, "application/octet-stream", ""}:
        return import_docx(raw, filename)
    if suffix == ".txt" and mime in {"text/plain", "application/octet-stream", ""}:
        try:
            return import_text(raw.decode("utf-8-sig"), filename, source_kind="text-import")
        except UnicodeDecodeError as exc:
            raise ValueError("Text upload must be UTF-8 encoded.") from exc
    raise ValueError("Supported imports are .pdf, .docx, and UTF-8 .txt files.")
