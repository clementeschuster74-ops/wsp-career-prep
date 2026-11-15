"""Strict, evidence-bound line fitting for the existing Bullet Coach pipeline."""
from copy import deepcopy
import math

from document_io import bullet_pdf_layout, build_pdf, LayoutOverflow
from resume_core import find_node, normalize_bullet_formatting, visible_node_ids
from ai_privacy import capture_resume

# A justified bullet whose natural last-line gap is within stretchGapPt is drawn flush (its word spaces stretched).
POLICY = {"minGapPt": .25, "maxGapPt": 3, "stretchGapPt": 18, "epsilonPt": .01}


def stretches(gap, words):
    """The full-line rule for a justified bullet: a natural last-line gap from minGapPt to stretchGapPt, with more
    than one word on that line, is stretched to the margin."""
    return words > 1 and POLICY["minGapPt"] <= gap <= POLICY["stretchGapPt"]


def _in_transaction(resume, node_id):
    _, parent = find_node(resume, node_id)
    while parent:
        if parent.get("type") == "transaction":
            return True
        _, parent = find_node(resume, parent["id"])
    return False


def fits_margin(layout, lines):
    values = [layout.get(key) for key in ("lastLineGapPt", "rightEdgeGapPt")]
    if not (layout.get("measurable") is True and layout.get("lines") == lines
            and not layout.get("horizontalOverflow") and not layout.get("forcedWordBreak")
            and all(type(value) in (int, float) and math.isfinite(value) for value in values)):
        return False
    gap, edge = values
    if layout.get("stretched") is True:  # drawn flush: the natural gap is within the stretch window
        return POLICY["minGapPt"] <= gap <= POLICY["stretchGapPt"] and abs(edge) <= POLICY["epsilonPt"]
    return POLICY["minGapPt"] <= gap <= POLICY["maxGapPt"] and 0 <= edge <= POLICY["maxGapPt"]


def target_lines(resume, node_id, html, pdf):
    if node_id not in visible_node_ids(resume):
        raise ValueError("Choose a visible bullet to refine.")
    if _in_transaction(resume, node_id):
        return 1
    count = html.get('lines')
    if count not in (1, 2) or count != pdf.get('lines'):
        raise ValueError("This bullet needs a matching one- or two-line layout in preview and PDF before Refine can fit it.")
    return count


def rewrite_node(node, text):
    result = deepcopy(node)
    result['text'] = text
    formatting = normalize_bullet_formatting(node['text'], node.get('formatting'))
    if formatting:
        runs = []
        for run in formatting['runs']:
            phrase = node['text'][run['start']:run['end']]
            if run['start'] == 0 and run['end'] == len(node['text']) and not run.get('href'):
                start, end = 0, len(text)
            elif phrase and text.count(phrase) == 1:
                start = text.index(phrase)
                end = start + len(phrase)
            else:
                raise ValueError(f"Keep the exact formatted or linked phrase when rewriting: “{phrase}”.")
            runs.append({**run, 'start': start, 'end': end})
        mapped = normalize_bullet_formatting(text, {**formatting, 'text': text, 'runs': sorted(runs, key=lambda run: run['start'])})
        if mapped is None:
            raise ValueError("The rewrite could not preserve the bullet's formatting and links.")
        result['formatting'] = mapped
    return result


def source_layout(resume, node_id, *, goal_lines=None):
    if goal_lines is not None and (type(goal_lines) is not int or goal_lines not in (1, 2)):
        raise ValueError("Choose a one- or two-line target for this bullet.")
    pdf = bullet_pdf_layout(resume, node_id)
    if _in_transaction(resume, node_id):
        if goal_lines == 2:
            raise ValueError("Transaction bullets use one line.")
        if node_id not in visible_node_ids(resume) or not pdf.get('measurable'):
            raise ValueError("The current font or bullet cannot be measured reliably. Keep the original and check its formatting.")
        return 1, pdf
    visual = capture_resume(resume)
    html = visual.get('bullets', {}).get(node_id, {}).get('margin', {})
    if not html.get('measurable') or not pdf.get('measurable'):
        raise ValueError("The current font or bullet cannot be measured reliably. Keep the original and check its formatting.")
    if node_id not in visible_node_ids(resume):
        raise ValueError("Choose a visible bullet to refine.")
    # An explicit target can repair a draft that currently wraps too far.
    # Final candidates still have to satisfy the exact HTML and PDF geometry.
    return goal_lines or target_lines(resume, node_id, html, pdf), {**html, 'lastLineText': pdf.get('lastLineText', '')}


def measure_candidate(resume, node_id, text, lines):
    candidate = deepcopy(resume)
    node, _ = find_node(candidate, node_id)
    node.update(rewrite_node(node, text))
    # No presentation, indent, spacing or font changes are permitted to obtain a fit.
    pdf = bullet_pdf_layout(candidate, node_id)
    pdf_fits = fits_margin(pdf, lines)
    visual = capture_resume(candidate) if pdf_fits else None
    html = visual.get('bullets', {}).get(node_id, {}).get('margin', {}) if visual else {}
    fits = pdf_fits and fits_margin(html, lines)
    if fits:
        fits = not visual.get('horizontalOverflowIds') and visual.get('overflowPx', 0) <= 0
        try:
            build_pdf(candidate)
        except LayoutOverflow:
            fits = False
    return candidate, {'html': html, 'pdf': pdf, 'fits': fits, 'targetLines': lines, 'policy': POLICY}
