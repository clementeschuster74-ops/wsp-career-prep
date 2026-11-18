"""Full last lines in the PDF: a justified bullet whose natural last-line gap is within line_refine.POLICY's
stretchGapPt is drawn flush (word spaces stretched), plain or formatted; one further short, or a left-aligned one,
keeps its natural last line. The layout reports the natural gap and advance, `stretched`, and the drawn right edge;
the Review check flags "End this bullet on a full line" only beyond the window. Real renderer and fonts; no browser.
"""
from copy import deepcopy

from reportlab.pdfbase import pdfmetrics

import document_io
from line_refine import POLICY, fits_margin
from resume_core import analyze_resume, canonical_resume, find_node, iter_nodes, visible_node_ids

resume = canonical_resume()
bullet_id = next(node["id"] for node, _ in iter_nodes(resume) if node.get("type") == "bullet" and node["id"] in visible_node_ids(resume))
renderer = document_io._PdfRenderer(document_io.BytesIO(), document_io._presentation(resume))
role = renderer.roles["bullet"]
font, size = document_io._pdf_font(role), role["sizePt"]
width = renderer.right - renderer.left - renderer.spacing["bulletInsetPt"]
assert document_io.resolve_design(document_io._presentation(resume))["format"]["bulletAlign"] == "justify"

# One-line texts whose natural gap is about 10 pt and about 25 pt.
WORDS = ("Built a three statement model and discounted cash flow analysis for a middle market industrial manufacturer "
         "using the company's audited financial statements and management projections to value the business").split()
texts = {}
for count in range(3, len(WORDS) + 1):
    for tail in ("", " in Excel", " each week", " for the bank", " in a model", " on deadline", " for review", " by hand"):
        text = " ".join(WORDS[:count]) + tail
        if len(document_io._wrap(text, font, size, width)) == 1:
            gap = width - pdfmetrics.stringWidth(text, font, size)
            for goal in (10, 25):
                if abs(gap - goal) < abs(texts.get(goal, ("", 99))[1] - goal):
                    texts[goal] = (text, gap)
assert all(abs(texts[goal][1] - goal) < 3 for goal in (10, 25)), texts


def layout(text, *, align="justify", formatted=False):
    probe = deepcopy(resume)
    probe.setdefault("presentation", {})["format"] = {**probe["presentation"].get("format", {}), "bulletAlign": align}
    node = find_node(probe, bullet_id)[0]
    node["text"] = text
    node.pop("formatting", None)
    if formatted:
        node["formatting"] = {"text": text, "runs": [{"start": 0, "end": 5, "bold": True}], "align": align}
    return probe, document_io.bullet_pdf_layout(probe, bullet_id)


for formatted in (False, True):
    near, natural_near = texts[10]
    far, natural_far = texts[25]
    _, flush = layout(near, formatted=formatted)
    assert flush["stretched"] is True and flush["lines"] == 1, flush
    assert abs(flush["rightEdgeGapPt"]) <= .05, flush  # the last glyph ends on the margin
    if not formatted:  # the natural numbers stay: the gap the line would have, not the drawn one
        assert abs(flush["lastLineGapPt"] - natural_near) < .001 and abs(flush["availableWidthPt"] - flush["lastLineAdvancePt"] - flush["lastLineGapPt"]) < .001, flush
    assert POLICY["maxGapPt"] < flush["lastLineGapPt"] <= POLICY["stretchGapPt"] and fits_margin(flush, 1), flush
    _, short = layout(far, formatted=formatted)
    assert short["stretched"] is False and abs(short["rightEdgeGapPt"] - short["lastLineGapPt"]) < .001, short
    assert short["lastLineGapPt"] > POLICY["stretchGapPt"] and not fits_margin(short, 1), short
    _, left = layout(near, align="left", formatted=formatted)
    assert left["stretched"] is False and left["rightEdgeGapPt"] > POLICY["maxGapPt"] and not fits_margin(left, 1), left

# The Review check: absent for the flush bullet, present beyond the window, with its texts unchanged.
for text, expected in ((texts[10][0], False), (texts[25][0], True)):
    probe, measured = layout(text)
    issues = [issue for issue in analyze_resume(probe, bullet_lines={bullet_id: measured["lines"]}, bullet_layouts={bullet_id: measured})["issues"]
              if issue["rule"] == "bullet-right-edge" and issue["nodeId"] == bullet_id]
    assert bool(issues) is expected, (text, issues)
    assert not issues or issues[0]["title"] == "End this bullet on a full line", issues

# The export draws the same flush line: the bullet's last glyph in the full PDF ends on the margin.
probe, _ = layout(texts[10][0])
import pdfplumber
with pdfplumber.open(document_io.BytesIO(document_io.build_pdf(probe))) as pdf:
    rows = {}
    for char in pdf.pages[0].chars:
        rows.setdefault(round(char["bottom"]), []).append(char)
    line = next(chars for chars in rows.values() if "".join(c["text"] for c in sorted(chars, key=lambda c: c["x0"])).replace(" ", "").endswith(texts[10][0].replace(" ", "")[-25:]))
    assert abs(renderer.right - max(char["x1"] for char in line)) <= .05, renderer.right - max(char["x1"] for char in line)
print("check-full-line: ok")
