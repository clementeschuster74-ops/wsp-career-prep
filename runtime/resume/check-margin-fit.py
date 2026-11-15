"""Fit line (margin mode). The model never gets a length: one call cuts the bullet into fixed text and sites with true
alternatives (same meaning, or an optional phrase; its basis label is advisory). The engine drops each alternative that
fails on its own, enumerates the combinations, computes the exact PDF layout, keeps the policy's window on the target
lines (to 18 pt for a justified bullet, whose near-full last line is drawn flush; 3 pt for a left-aligned one), runs
every exact check, measures the best few in HTML too (fewest added words, detail and entry before inherent, then a gap
away from the window's edges) and returns the first that a proofread call passes. Rounds run until the deadline: a
follow-up asks for more material when nothing comes within 20 pt of the window (the ask with the shortfall only right
after that follow-up), finer steps when nothing lands, or fresh sites after rejections, and each one hears what was
dropped and why. The ask comes only when no round had a candidate in the window, and never for a shorten, which keeps
its leading verb, names, joins, lists and numbers as written, has its own proofread and runs to the deadline. With a detail, one call first writes it
into the bullet where it belongs; the segments then fit that sentence (two failed sentences fall back to the bullet).
Exact guards keep out the entry's organization and location and any tool beyond the detail's or one from the skills. A fill also gets the bullet's entry and the rest of the resume (never contact details);
additions are computed from the final text. The model, the renderer, the clock and the fact check are fakes: no key,
network or browser is used.
"""
from copy import deepcopy
from itertools import product
import json
import math
from unittest.mock import patch

import ai_service as ai
from resume_core import activity_owner, canonical_resume, find_node, iter_nodes

resume = canonical_resume()
bullet = next(node for node, _ in iter_nodes(resume) if node.get("type") == "bullet" and node["id"] in ai.visible_node_ids(resume))
SOURCE_TEXT = "Spread financial statements for 22 middle-market borrowers and calculated leverage, coverage and covenant headroom for annual reviews"
bullet["text"] = SOURCE_TEXT
bullet.pop("formatting", None)
SIBLING = "Wrote the credit memo for a $12 million revolving line renewal"
activity_owner(resume, bullet["id"])["bullets"].append({"id": "bullet-sibling", "type": "bullet", "text": SIBLING, "level": 0, "hidden": False})
personal = next(node for node, _ in iter_nodes(resume) if node.get("type") == "personal")
personal.update(name="Jordan Vale", email="jordan.vale@example.com", phone="(617) 555-0199", website="linkedin.com/in/jordan-vale")
CONTACT = [personal[key] for key in ("name", "email", "phone", "website")]
DETAIL = "in Excel from audited financials and compliance certificates"
WIDTH = 520.5
middle = (ai.MARGIN_POLICY["minGapPt"] + ai.MARGIN_POLICY["maxGapPt"]) / 2
stretch_middle = (ai.MARGIN_POLICY["minGapPt"] + ai.MARGIN_POLICY["stretchGapPt"]) / 2


def fixed(text):
    return {"text": text, "alternatives": []}


def site(text, *alternatives):
    return {"text": text, "alternatives": [{"text": value, "basis": basis} for value, basis in alternatives]}


def answer(*segments, needs_detail=""):
    return {"segments": list(segments), "needs_detail": needs_detail}


# A fill answer: optional true phrases from the detail, a same-meaning step or two, and two alternatives that must be
# dropped on their own, whatever their labels say ("Excel ledgers" and "credit relationship": ledgers and relationship
# are found nowhere on the resume or in the detail, and neither is labelled inherent).
FILL = answer(fixed("Spread"), site("", (" audited", "detail")), fixed(" financial statements"),
              site("", (" and compliance certificates", "detail")), fixed(" for 22 middle-market borrowers"),
              site("", (" in Excel", "detail"), (" in Excel ledgers", "detail")), fixed(" and calculated leverage, coverage"),
              site(" and", (", and", "same"), (" as well as", "same")), fixed(" covenant headroom for"),
              site(" annual reviews", (" the annual reviews", "same")), site("", (" of each credit relationship", "entry")))
LAND = "Spread audited financial statements and compliance certificates for 22 middle-market borrowers in Excel and calculated leverage, coverage, and covenant headroom for the annual reviews"
CHAR = (2 * WIDTH - middle) / len(LAND)  # with this width per character, exactly LAND's length ends in the window


def geometry(text, char, lines_cap=None):
    total = len(text) * char
    lines = max(1, math.ceil(total / WIDTH))
    return lines, lines * WIDTH - total


detail_calls = []


def run(data, *, answers=(FILL,), char=CHAR, verdicts=(), html=lambda text: True, gap=None, source_gap=60.0, lines=2, justified=False,
        details=("",)):
    """One propose_rewrites call. Geometry is linear: each character is char points wide, wrapped without word breaks.
    answers are the segments replies in order (the last repeats); verdicts are the proofread replies (default: pass);
    html(text) says whether the HTML renderer agrees. A justified bullet's last line (of several words) is drawn flush
    when its natural gap is within the stretch window. details are the detail-step replies (the last repeats; the
    default fails, so a detail falls back to fitting the bullet); those calls go to detail_calls, not calls. Each model
    call but a detail call advances a fake clock by 5 seconds."""
    calls, clock, replies, judged, written = [], [0.0], list(answers), list(verdicts), list(details)
    detail_calls.clear()
    source = {"measurable": True, "lines": lines, "availableWidthPt": WIDTH, "lastLineAdvancePt": WIDTH - source_gap,
              "lastLineGapPt": source_gap, "lastLineText": "annual reviews"}

    def model(schema, envelope, **options):
        if schema is ai.MARGIN_DETAIL_SCHEMA:  # free on the clock, so the rounds after it match the cases without a detail
            detail_calls.append(deepcopy(envelope))
            return {"text": written.pop(0) if len(written) > 1 else written[0]}
        clock[0] += 5
        stage = "proofread" if "verdicts" in schema["properties"] else "segments"
        calls.append({"stage": stage, "schema": schema, "envelope": deepcopy(envelope), "instructions": options.get("instructions", "")})
        if stage == "proofread":
            passes = judged.pop(0) if judged else [True] * len(envelope["candidates"])
            return {"verdicts": [{"index": index, "pass": ok, "reason": "" if ok else "implies a sequence"} for index, ok in enumerate(passes)]}
        return deepcopy(replies.pop(0) if len(replies) > 1 else replies[0])

    def layout_for(_resume, _node):
        def layout(text):
            count, last_gap = geometry(text, char)
            return count, last_gap, text[-20:], justified and ai.stretches(last_gap, 2)
        return (lambda piece: len(piece) * char), layout, justified

    def measure(resume_, node_id, text, target):
        count, last_gap = geometry(text, char)
        flush = justified and ai.stretches(last_gap, 2)
        pdf = {"measurable": True, "lines": count, "availableWidthPt": WIDTH, "lastLineAdvancePt": WIDTH - last_gap,
               "lastLineGapPt": last_gap, "rightEdgeGapPt": 0.0 if flush else last_gap, "stretched": flush,
               "horizontalOverflow": False, "forcedWordBreak": False}
        candidate = deepcopy(resume_)
        find_node(candidate, node_id)[0]["text"] = text
        fits = ai.fits_margin(pdf, target) and html(text)
        return candidate, {"html": pdf, "pdf": pdf, "fits": fits, "targetLines": target, "policy": ai.MARGIN_POLICY}

    with patch.object(ai, "responses_json", model), patch.object(ai, "measure_candidate", measure), \
            patch.object(ai, "source_layout", lambda *_, **__: (lines, dict(source))), \
            patch.object(ai, "_margin_budget", lambda _resume, _node, target: (round(target * WIDTH / char), char)), \
            patch.object(ai, "_margin_layout", layout_for), patch.object(ai, "validate_candidate", lambda *_, **__: None), \
            patch.object(ai.time, "monotonic", lambda: clock[0]):
        try:
            return ai.propose_rewrites({"resume": resume, "nodeId": bullet["id"], "field": "text", "fitMode": "margin", **data}), calls
        except ai.AIError as error:
            return error, calls


def rejected(text, source, kind, **options):
    try:
        ai._margin_quality_check(text, source, **options)
    except ValueError as error:
        assert ai._rejection_kind(str(error)) == kind, (kind, str(error))
        return
    raise AssertionError(f"accepted: {text}")


stage = lambda calls: [call["stage"] for call in calls]

# A fill with the detail: one segments call, the dropped alternatives never combined, the one combination in the
# window measured, proofread and returned with additions computed from its text.
result, calls = run({"evidence": DETAIL})
assert stage(calls) == ["segments", "proofread"] and len(detail_calls) == 2, stage(calls)  # the detail step failed twice
option = result["options"][0]
assert option["text"] == LAND and result["targetLines"] == 2, option["text"]
assert option["additions"] == [{"phrase": "audited", "basis": "detail"}, {"phrase": "compliance certificates", "basis": "detail"},
                               {"phrase": "Excel", "basis": "detail"}], option["additions"]
first = calls[0]
assert first["schema"] is ai.MARGIN_SEGMENTS_SCHEMA and first["envelope"]["layout"]["fit_mode"] == "fill-segments-v1"
assert first["envelope"]["layout"]["needed_characters"] == round((60 - middle) / CHAR)
assert first["envelope"]["layout"]["alternatives_must_change_by"] == math.ceil(1.5 * round((60 - middle) / CHAR))
assert "never count characters" in first["instructions"] and "At least 4 sites must be among the last 12 words" in first["instructions"]
assert "inherently involves" in first["instructions"] and "Cut function words" not in first["instructions"]
assert "never appended at the end of the sentence" in first["instructions"] and "after 'sell-side process'" in first["instructions"]
assert "4. Each added phrase sits directly beside the words it describes" in ai.MARGIN_PROOFREAD_POLICY
assert "only when you have no criticism of it at all; any criticism, however small, is a fail" in ai.MARGIN_PROOFREAD_POLICY
assert all(pattern in ai.MARGIN_PROOFREAD_POLICY for pattern in ("with the deal team", "Excel and PowerPoint", "in the industrials sector",
                                                                  "occupancy-level", "a dropped 'and'", "no longer parallel"))
assert SIBLING in first["envelope"]["entry_context"]["other_bullets"] and set(first["envelope"]["resume_context"]) == {"skills", "education", "other_entries"}
contexts = json.dumps([first["envelope"]["entry_context"], first["envelope"]["resume_context"]])
assert not any(value in contexts for value in CONTACT), CONTACT
assert calls[1]["envelope"]["candidates"] == [{"index": 0, "text": LAND, "additions": option["additions"]}], calls[1]["envelope"]

# Per-alternative validation: "Excel models" and "credit relationship" are dropped here (their words are in none of these
# contexts); a sibling's number too.
# Labels are advisory: the basis is where the words are found (detail, entry, resume, in that order); only words found
# nowhere need the inherent label and its claim check.
problem = lambda site_text, text, basis, detail=DETAIL, shorten=False: ai._margin_alternative_problem(
    site_text, {"text": text, "basis": basis}, source=SOURCE_TEXT, shorten=shorten, known_text=SOURCE_TEXT + SIBLING, tool_text=DETAIL,
    detail=detail, contexts={"detail": detail, "entry": SIBLING, "resume": "Excel; Python"})
assert "model not found in the detail, entry or resume" in problem("", " in Excel models", "detail")[0]
assert "relationship not found in the detail, entry or resume" in problem("", " of each credit relationship", "entry")[0]
assert "adds a number" in problem("", " for the $12 million revolving line renewal", "entry")[0]
assert "yearly not found" in problem(" annual reviews", " the yearly reviews", "same")[0]
assert problem("", " in Excel", "detail") == problem("", " in Excel", "same") == ("", "detail")  # a "same" label with detail words
assert problem("", " in Excel", "detail", detail="") == ("", "resume")  # a "detail" label with no detail given
assert problem(" and", " as well as", "same") == ("", "same") and problem("", " for the credit memo", "entry") == ("", "entry")
assert "inherent" in problem("", " using Morgan Stanley research", "inherent")[0]
assert problem("", " from the company's financial statements", "inherent") == ("", "inherent")
assert "shorter wording" in problem("", " in Excel", "detail", shorten=True)[0]
# Exact guards: never the entry's organization or location; a tool only from the detail, or one from the skills when
# the detail names none.
guarded = lambda text, detail="", entry=SIBLING: ai._margin_alternative_problem(
    "", {"text": text, "basis": "entry"}, source=SOURCE_TEXT, shorten=False, known_text=SOURCE_TEXT + SIBLING, tool_text="", detail=detail,
    contexts={"detail": detail, "entry": entry + " Sablewood Capital Boston, MA", "resume": "Excel; PowerPoint; Python"},
    guards={"names": ["Sablewood Capital", "Boston, MA"], "entry": entry, "skills": "Excel; PowerPoint; Python", "detail": detail})
assert "organization or location ('Sablewood')" in guarded(" at Sablewood Capital")[0]
assert "organization or location ('Boston')" in guarded(" in Boston")[0]
assert "Adds a tool (Excel, PowerPoint)" in guarded(" in Excel and PowerPoint")[0]
assert guarded(" in PowerPoint") == ("", "resume")
assert "Adds a tool (PowerPoint)" in guarded(" in PowerPoint", detail="in Excel")[0]
assert guarded(" in Excel", detail="in Excel") == ("", "detail")
assert "Adds a tool" in ai._margin_guard_problem(SOURCE_TEXT + " in Excel and in Python", SOURCE_TEXT,
                                                 {"names": [], "entry": "", "skills": "Excel; Python", "detail": ""})

# Segments that do not join back into the bullet are rejected whole; the next call is told so.
broken = deepcopy(FILL)
broken["segments"][0]["text"] = "Spreads"
result, calls = run({"evidence": DETAIL}, answers=(broken, FILL))
assert stage(calls) == ["segments", "segments", "proofread"] and result["options"][0]["text"] == LAND, stage(calls)
assert calls[1]["envelope"]["prior_attempt"]["problem"] == "segments" and "join back" in calls[1]["envelope"]["prior_attempt"]["message"]

# Reach: nothing long enough gets one follow-up for more material, then the ask with the shortfall in characters.
SHORT = answer(fixed("Spread financial statements for 22 middle-market borrowers and calculated leverage, coverage"),
               site(" and", (", and", "same")), fixed(" covenant headroom for"), site(" annual reviews", (" the annual reviews", "same")))
error, calls = run({}, answers=(SHORT,))
assert stage(calls) == ["segments", "segments"] and calls[1]["envelope"]["prior_attempt"]["problem"] == "reach", stage(calls)
assert "more are needed" in calls[1]["envelope"]["prior_attempt"]["message"]
longest = SOURCE_TEXT.replace(" and covenant", ", and covenant").replace("for annual", "for the annual")
assert error.diagnostics["neededCharacters"] == round((geometry(longest, CHAR)[1] - middle) / CHAR), error.diagnostics
assert error.diagnostics["needsDetail"] == "Nothing true from the resume fills the line.", error.diagnostics

# Density: the reach is there but no combination ends at the margin; the follow-up asks for fine steps in the last
# line's words and hears what was dropped. Rounds run until the deadline (no call cap). A miss reports per-stage
# counts, rejections, drop reasons by kind, and no resume text.
error, calls = run({"evidence": DETAIL}, char=CHAR * 1.004)
prior = calls[1]["envelope"]["prior_attempt"]
assert prior["problem"] == "density" and "last-line words" in prior["message"] and any("ledger not found" in item for item in prior["dropped"]), prior
assert error.code == "AI_LAYOUT_MISS" and len(calls) >= 4 and set(stage(calls)) == {"segments"} and "neededCharacters" not in error.diagnostics
assert error.diagnostics["dropReasons"] == {"not found": 2 * len(calls)}, error.diagnostics["dropReasons"]
assert set(error.diagnostics["stages"]) == {"calls", "sites", "alternatives", "dropped", "combinations", "pdfWindow", "checked",
                                            "measured", "bothWindow", "proofread", "passed"}, error.diagnostics["stages"]
assert error.diagnostics["stages"]["dropped"] == 2 * len(calls) and error.diagnostics["closest"], error.diagnostics

# Reach tolerance: a longest combination 13 pt short goes to the density follow-up, never the ask; for a justified
# bullet the window reaches 18 pt, so 33 pt short is within the tolerance too.
longest_fill = LAND.replace(", and covenant", " as well as covenant")
error, calls = run({"evidence": DETAIL}, char=(2 * WIDTH - ai.MARGIN_POLICY["maxGapPt"] - 10) / len(longest_fill))
assert calls[1]["envelope"]["prior_attempt"]["problem"] == "density" and "neededCharacters" not in error.diagnostics, calls[1]["envelope"]["prior_attempt"]
assert "Spread" not in json.dumps(error.diagnostics)
error, calls = run({"evidence": DETAIL}, char=(2 * WIDTH - ai.MARGIN_POLICY["stretchGapPt"] - 15) / len(longest_fill), justified=True)
assert calls[1]["envelope"]["prior_attempt"]["problem"] == "density", calls[1]["envelope"]["prior_attempt"]
error, calls = run({"evidence": DETAIL}, char=(2 * WIDTH - ai.MARGIN_POLICY["stretchGapPt"] - 15) / len(longest_fill))
assert calls[1]["envelope"]["prior_attempt"]["problem"] == "reach", calls[1]["envelope"]["prior_attempt"]

# The ask comes only right after the reach follow-up: a short reply after a density follow-up gets the reach
# follow-up again, and only a second short reply in a row ends on the ask.
error, calls = run({"evidence": DETAIL}, answers=(SHORT, FILL, SHORT, SHORT), char=CHAR * 1.004)
assert [call["envelope"].get("prior_attempt", {}).get("problem") for call in calls] == [None, "reach", "density", "reach"], calls
assert error.diagnostics["neededCharacters"] and error.diagnostics["needsDetail"] == "Nothing true from the resume fills the line."

# The ask only when no round had a candidate in the window: here round 1 lands (and fails the proofread), so later
# short replies and the model's own needs_detail never end on the ask; rounds run to the deadline instead.
NEEDS = answer(fixed(SOURCE_TEXT), needs_detail="what the reviews decided")
error, calls = run({"evidence": DETAIL}, answers=(FILL, NEEDS, SHORT, SHORT, SHORT), verdicts=([False],))
assert error.diagnostics["stages"]["pdfWindow"] and "neededCharacters" not in error.diagnostics and "needsDetail" not in error.diagnostics, error.diagnostics
assert [call["envelope"].get("prior_attempt", {}).get("problem") for call in calls if call["stage"] == "segments"][2:5] == ["no_sites", "reach", "reach"], [(c["stage"], c["envelope"].get("prior_attempt", {}).get("problem")) for c in calls]

# With a detail: one call writes it where it belongs (an appended detail is refused and the call hears why), and the
# segments fit that sentence; the sentence itself is a candidate, and the detail's words are additions from the detail.
WITH = "Spread financial statements in Excel from audited financials and compliance certificates for 22 middle-market borrowers and calculated leverage, coverage and covenant headroom for annual reviews"
LATE = SOURCE_TEXT + " in Excel from audited financials and compliance certificates"
ON_WITH = answer(fixed(WITH[:-len(" annual reviews")]), site(" annual reviews", (" the annual reviews", "same")))
result, calls = run({"evidence": DETAIL}, answers=(ON_WITH,), details=(LATE, WITH), char=(2 * WIDTH - middle) / len(WITH))
assert len(detail_calls) == 2 and "Puts the detail after" in detail_calls[1]["prior_attempt"]["message"], detail_calls
assert calls[0]["envelope"]["current_text"] == WITH and result["options"][0]["text"] == WITH, result
assert result["options"][0]["additions"] == [{"phrase": "Excel from audited", "basis": "detail"},
                                             {"phrase": "compliance certificates", "basis": "detail"}], result["options"][0]["additions"]
# A detail sentence past the bullet's lines, or one that drops the detail, is refused too; two refusals fall back.
error, calls = run({"evidence": DETAIL}, answers=(SHORT,), details=(WITH + " " + WITH, SOURCE_TEXT))
assert [item.get("prior_attempt", {}).get("message", "")[:13] for item in detail_calls] == ["", "Runs past the"], detail_calls
assert calls[0]["envelope"]["current_text"] == SOURCE_TEXT and error.diagnostics["detailStep"] == "fallback", error.diagnostics

# A justified bullet: a last line ending 10 pt short (outside 3 pt, inside 18 pt) is drawn flush and returned.
result, calls = run({"evidence": DETAIL}, char=(2 * WIDTH - 10) / len(LAND), justified=True)
option = result["options"][0]
assert option["text"] == LAND and option["layout"]["pdf"]["stretched"] is True and option["layout"]["pdf"]["rightEdgeGapPt"] == 0, option
error, calls = run({"evidence": DETAIL}, char=(2 * WIDTH - 10) / len(LAND))  # left-aligned: no candidate lands in 3 pt
assert error.code == "AI_LAYOUT_MISS", error
# Inside the window, with the same additions, a gap of 1 to 15 pt is measured before one at the window's edge.
EDGE = answer(fixed("Spread financial statements for 22 middle-market borrowers and calculated leverage, coverage"),
              site(" and", (", and", "same")), fixed(" covenant headroom for"), site(" annual reviews", (" the annual reviews", "same")))
both = SOURCE_TEXT.replace(" and covenant", ", and covenant").replace("for annual", "for the annual")
seen = []
result, calls = run({}, answers=(EDGE,), char=(2 * WIDTH - .5) / len(both), justified=True, html=lambda text: seen.append(text) or True)
assert seen[0] == SOURCE_TEXT.replace("for annual", "for the annual") and both in seen, seen

# The proofread gate: a failed candidate is not returned; the next call hears why and fresh sites get proofread again.
result, calls = run({"evidence": DETAIL}, verdicts=([False], [True]))
assert stage(calls) == ["segments", "proofread", "segments", "proofread"] and result["options"][0]["text"] == LAND, stage(calls)
assert calls[2]["envelope"]["prior_attempt"]["problem"] == "rejected" and "implies a sequence" in calls[2]["envelope"]["prior_attempt"]["message"]

# HTML is measured for the best few only: the fewest added content words first, then detail and entry before
# inherent.
MANY = answer(fixed("Spread financial statements for 22 middle-market borrowers"), site("", (" in Excel", "detail"), (" into ledgers", "inherent")),
              fixed(" and calculated leverage, coverage"), site(" and", (", and", "same")),
              fixed(" covenant headroom for"), site(" annual reviews", (" the annual reviews", "same")),
              site("", (" from compliance certificates", "detail")))
pieces = [[item["text"], *(alt["text"] for alt in item["alternatives"])] for item in MANY["segments"]]
lengths = {}
for picks in product(*[range(len(choices)) for choices in pieces]):
    text = "".join(choices[pick] for choices, pick in zip(pieces, picks))
    lengths.setdefault(len(text), set()).add(text)
for size in sorted((size for size, texts in lengths.items() if any("into ledgers" in text for text in texts)
                    and any("Excel" in text for text in texts)), reverse=True):
    seen = []
    result, calls = run({"evidence": DETAIL}, answers=(MANY,), char=(2 * WIDTH - middle) / size, html=lambda text: seen.append(text) or True)
    candidates = calls[1]["envelope"]["candidates"] if len(calls) > 1 and calls[1]["stage"] == "proofread" else []
    order = [(len(ai._content_tokens(" ".join(item["phrase"] for item in candidate["additions"]))),
              any(item["basis"] == "inherent" for item in candidate["additions"])) for candidate in candidates]
    if any(inherent for _, inherent in order) and len(order) >= 2:
        break
else:
    raise AssertionError("no length with both a detail and an inherent candidate")
assert len(candidates) <= ai.MARGIN_PROOFREAD and len(seen) <= ai.MARGIN_HTML_CHECKS, (len(candidates), len(seen))
assert order == sorted(order) and order[0][1] is False, order

# Proofread failures are counted by kind.
error, calls = run({"evidence": DETAIL}, verdicts=([False],) * 20)
assert error.diagnostics["proofreadReasons"] == {"unstated": error.diagnostics["stages"]["proofread"]}, error.diagnostics

# An empty answer with needs_detail is the ask after one call, naming the missing detail and no shortfall.
error, calls = run({}, answers=(answer(fixed(SOURCE_TEXT), needs_detail="what the reviews decided"),))
assert len(calls) == 1 and error.diagnostics["needsDetail"] == "what the reviews decided" and "neededCharacters" not in error.diagnostics

# Shortening by a line: the shorten rules, no contexts, alternatives that add no content word, no additions.
TIGHT = answer(fixed("Spread"), site(" financial statements", (" statements", "same")), fixed(" for 22 middle-market borrowers"),
               site(" and calculated", ("; calculated", "same"), (", calculated", "same")), fixed(" leverage, coverage and covenant headroom"),
               site(" for annual reviews", ("", "same"), (" for reviews", "same")))
ONE = "Spread statements for 22 middle-market borrowers; calculated leverage, coverage and covenant headroom for reviews"
result, calls = run({"goalLines": 1}, answers=(TIGHT,), char=(WIDTH - middle) / len(ONE), source_gap=400)
assert "Cut function words" in calls[0]["instructions"] and "entry_context" not in calls[0]["envelope"], calls[0]["instructions"][:80]
assert result["targetLines"] == 1 and result["options"][0]["text"] == ONE and result["options"][0]["additions"] == [], result["options"][0]
# A shorten has its own proofread (drops of an article, a qualifier or a list item are no criticism); a fill keeps the
# strict one.
assert calls[1]["stage"] == "proofread" and calls[1]["instructions"] == ai.MARGIN_SHORTEN_PROOFREAD_POLICY, calls[1]["instructions"][:60]
assert all(part in ai.MARGIN_SHORTEN_PROOFREAD_POLICY for part in (
    "fails only if", "ungrammatical", "says or implies anything the source does not", "changes a number or a named term",
    "no longer states the bullet's action and its result", "'annual' or 'first-round'", "one item of a list is allowed and is not a criticism"))
assert "any criticism" not in ai.MARGIN_SHORTEN_PROOFREAD_POLICY
result, calls = run({"evidence": DETAIL})
assert calls[-1]["stage"] == "proofread" and calls[-1]["instructions"] == ai.MARGIN_PROOFREAD_POLICY, stage(calls)
# Its exact checks: ONE leaves out 'financial' and 'annual' (no dropped-word check), but the leading verb, every name
# or acronym and every number stay.
assert ai._shorten_problem(ONE, SOURCE_TEXT) == ""
assert ai._rejection_kind(ai._shorten_problem("Entered statements for 22 borrowers", SOURCE_TEXT)) == "dropped"
BUILT = "Built a three-statement model and DCF in Excel for a $340 million sell-side process"
assert ai._shorten_problem("Built a three-statement model in Excel for a $340 million sell-side process", BUILT) == "Drops a name of the bullet: keep DCF."
assert ai._shorten_problem("Built a model and DCF in Excel for a $340 million process", BUILT) == ""
# Real shortens that broke a join or a list, or rewrote a number, are refused (joins; numbers); real good ones pass.
SCREENED_FULL = "Screened 120 strategic and financial buyers by acquisition history, leverage capacity and end-market fit; 14 of the buyers contacted submitted first-round bids"
BUILT_FULL = "Built a three-statement model and DCF for a $340 million sell-side process for a specialty packaging manufacturer, testing margin and capex cases used in the management presentation"
for text, source, kind in [
        ("Spread the financial statements of 22 middle-market borrowers, calculated leverage, coverage and headroom for reviews", SOURCE_TEXT, "joins"),
        ("Screened 120 strategic and financial buyers by acquisition history, leverage capacity; 14 buyers submitted first-round bids", SCREENED_FULL, "joins"),
        ("Screened 120 strategic and financial buyers by acquisition history, leverage, and end-market fit; 14 buyers submitted bids", SCREENED_FULL, "joins"),
        ("Spread statements for 22 middle-market borrowers, and calculated leverage, coverage, and headroom for annual reviews", SOURCE_TEXT, "joins"),
        ("Built a three-statement model and DCF for a $340M process, testing margin and capex in the management presentation", BUILT_FULL, "numbers"),
        ("Screened 120 buyers by acquisition history, leverage capacity and fit; 14 the buyers contacted submitted first-round bids", SCREENED_FULL, "joins")]:
    assert ai._rejection_kind(ai._shorten_problem(text, source)) == kind, (text, ai._shorten_problem(text, source))
for text, source in [
        ("Spread statements for 22 middle-market borrowers and calculated leverage, coverage and covenant headroom for reviews", SOURCE_TEXT),
        ("Screened 120 strategic and financial buyers on acquisition history and fit; 14 contacted buyers submitted first-round bids", SCREENED_FULL),
        ("Screened 120 buyers by acquisition history, leverage capacity and fit; 14 of the buyers contacted submitted first-round bids", SCREENED_FULL),
        ("Built a three-statement model and DCF for a $340 million process, testing margin and capex cases used in the management presentation", BUILT_FULL),
        ("Built a DCF for a $340 million process, testing capex cases", "Built a DCF for a $340 million sell-side process, testing capex cases"),
        ("Built models, ran comps", "Built the models, ran the comps")]:  # the source's own list has no "and"
    assert ai._shorten_problem(text, source) == "", (text, ai._shorten_problem(text, source))
# A hyphenated word of the bullet keeps its hyphen (every candidate, fill or shorten).
rejected("Screened 120 buyers by acquisition history, leverage capacity and fit; 14 buyers contacted submitted first round bids", SCREENED_FULL, "dropped")
ai._margin_quality_check("Screened 120 buyers by acquisition history, leverage capacity and fit; 14 of the buyers contacted submitted first-round bids", SCREENED_FULL)
# Options are unique by text: three picks that spell the same sentence give one option.
SAME = answer(fixed("Spread financial statements for 22 middle-market borrowers and calculated leverage, coverage and covenant headroom"),
              site(" for", (" for the", "same")), site("", (" the", "same")), site(" annual reviews", (" the annual reviews", "same")))
THE = SOURCE_TEXT.replace("for annual", "for the annual")
result, calls = run({}, answers=(SAME,), char=(2 * WIDTH - middle) / len(THE))
assert [option["text"] for option in result["options"]] == [THE] and len(calls[1]["envelope"]["candidates"]) == 1, result["options"]
try:
    ai._margin_checks({"text": ONE.replace("22 ", "")}, SOURCE_TEXT, detail_numbers=set(), reference="", restated=())
    raise AssertionError("a shorten dropped a number")
except ValueError as error:
    assert ai._rejection_kind(str(error)) in {"numbers", "renamed"}, error  # whichever number check sees it first
VERBLESS = SOURCE_TEXT.replace("Spread financial", "Financial")
NO_VERB = answer(site("Spread financial statements", ("Financial statements", "same")), fixed(SOURCE_TEXT[len("Spread financial statements"):]))
error, calls = run({"goalLines": 1}, answers=(NO_VERB,), char=(WIDTH - middle) / len(VERBLESS), source_gap=400)
assert error.code == "AI_LAYOUT_MISS" and error.diagnostics["rejections"].get("dropped"), error.diagnostics
# A shorten never takes the two-call stop or the model's needs_detail: rounds run to the deadline, and the miss is the
# plain failed state (no ask, no shortfall).
SHORTEST = ONE.replace(" for reviews", "")
error, calls = run({"goalLines": 1}, answers=(TIGHT,), char=(WIDTH + 10) / len(SHORTEST), source_gap=400)
problems = [call["envelope"].get("prior_attempt", {}).get("problem") for call in calls]
assert len(calls) > 2 and set(stage(calls)) == {"segments"} and problems[1:] == ["reach"] * (len(calls) - 1), problems
assert "needsDetail" not in error.diagnostics and "neededCharacters" not in error.diagnostics, error.diagnostics
error, calls = run({"goalLines": 1}, answers=(answer(fixed(SOURCE_TEXT), needs_detail="what the reviews decided"),), source_gap=400)
assert len(calls) > 2 and "needsDetail" not in error.diagnostics, (len(calls), error.diagnostics)

# Exact quality checks.
DETAIL_TEXT = "in Excel from audited financials and compliance certificates"
SCREENED = "Screened 120 strategic and financial buyers by acquisition history; 14 of the buyers contacted submitted first-round bids"
CAP = "Ran cap rate and occupancy sensitivity tables for a pitch book used in a client meeting"
rejected(SOURCE_TEXT + " and for the annual reviews", SOURCE_TEXT, "repetition")                       # a word twice
# A word the bullet lacks appears once, however many declared phrases contain it.
rejected(SOURCE_TEXT.replace("Spread", "Spread audited") + " from audited financials", SOURCE_TEXT, "repetition",
         declared=[{"phrase": "audited", "basis": "detail"}, {"phrase": "from audited financials", "basis": "detail"}])
rejected("Ran loan reviews, loan reviews and pricing of covenants", "Ran loan reviews, loan pricing and reviews of covenants", "repetition")  # a phrase twice
rejected("Ran cap and occupancy sensitivity tables for a pitch book used in a client meeting", CAP, "dropped", fill=True)
rejected("Lead the weekly accounting and valuation sessions for 60 members; and 11 members received 2026 summer analyst offers",
         "Lead weekly accounting and valuation sessions for 60 members; 11 members received 2026 summer analyst offers", "joins")
rejected(CAP + " on it", CAP, "endings")
rejected(CAP + " in this case", CAP, "endings")
rejected(CAP + ".", CAP, "endings")
rejected("Spread financial statements, entering each lines item into the model", "Spread financial statements",
         "plurals", declared=[{"phrase": "entering each statement line item into the model", "basis": "inherent"}])
rejected(CAP + " as a Real Estate and Lodging analysts", CAP, "plurals", reference="Real Estate and Lodging Summer Analyst")
rejected("Built a model for that processes", "Built a model for the sell-side process", "plurals")
LEAD = "Lead weekly accounting and valuation sessions for 60 members; 11 members received 2026 summer analyst offers"
rejected("Lead weekly accounting and valuation sessions for 60 members; 11 members received a 2026 summer analyst offer", LEAD, "plurals")
rejected("As a Commercial Credit Intern, spread financial statements for 22 middle-market borrowers and calculated leverage, coverage and covenant headroom for annual reviews",
         SOURCE_TEXT, "filler", restated=("Commercial Credit Intern",))
ai._margin_quality_check(SOURCE_TEXT + " from audited financials", SOURCE_TEXT, reference=DETAIL_TEXT, fill=True, restated=("Commercial Credit Intern",),
                         declared=[{"phrase": "from audited financials", "basis": "detail"}])
rejected("Screened 120 strategic and financial acquirers by acquisition history; 14 of the buyers contacted submitted first-round bids", SCREENED, "renamed")
ai._margin_quality_check(CAP + " as a Real Estate and Lodging analyst", CAP, reference="Real Estate and Lodging Summer Analyst", fill=True)
ai._margin_quality_check("Screened 120 strategic and financial buyers by acquisition history and leverage; 14 of the buyers contacted submitted first-round bids", SCREENED, fill=True)
assert ai._number_heads(SCREENED) == [("120", "buyers"), ("14", "buyers")], ai._number_heads(SCREENED)


# The engine never picks a shorter target itself: "auto" is refused before any model call.
try:
    run({"goalLines": "auto"})
    raise AssertionError('"auto" was accepted')
except ValueError as error:
    assert "one- or two-line target" in str(error), error

# What the task inherently involves: your example passes the fact check (no rule changed), and the computed additions
# list it when declared inherent, refuse it undeclared, and refuses an "inherent" number, name, off-resume tool or outcome.
DCF, EXAMPLE = "Built a DCF", "Used the company's existing accounting data to build a DCF valuing the company"
ai.validate_candidate(EXAMPLE, [{"id": "b", "text": DCF}], DCF, cited_ids=["b"])
check = lambda text, additions: ai._margin_additions(text, DCF, contexts=[], declared=additions, known_text=DCF, tool_text=DCF)
assert check(EXAMPLE, [{"phrase": "Used the company's existing accounting data", "basis": "inherent"}, {"phrase": "valuing the company", "basis": "inherent"}]) == [
    {"phrase": "Used the company's existing accounting data", "basis": "inherent"}, {"phrase": "valuing the company", "basis": "inherent"}]
for text, additions in [(EXAMPLE, []),
                        ("Used 3 years of accounting data to build a DCF", [{"phrase": "Used 3 years of accounting data", "basis": "inherent"}]),
                        ("Used Morgan Stanley research to build a DCF", [{"phrase": "Used Morgan Stanley research", "basis": "inherent"}]),
                        ("Used python to build a DCF", [{"phrase": "Used python", "basis": "inherent"}]),
                        ("Built a DCF improving the valuation", [{"phrase": "improving the valuation", "basis": "inherent"}])]:
    try:
        check(text, additions)
        raise AssertionError(f"accepted: {text} {additions}")
    except ValueError:
        pass
print("check-margin-fit: ok")
