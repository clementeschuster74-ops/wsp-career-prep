"""The quality review keeps only real misspellings and findings, turns ratings into the quality grade, and sees what
an ATS parser read back. Run in the assembled engine."""
import ai_service
from quality_review import validate

FRAGMENTS = [{"nodeId": "b1", "field": "text", "text": "Built a merger modle for a $40M recieved bid."}]
RATINGS = {name: {"rating": 5, "reason": " Clear. "} for name in ("relevance", "impact", "clarity", "structure", "polish")}
SPELLING = [
    {"nodeId": "b1", "field": "text", "word": "modle", "correction": "model"},
    {"nodeId": "b1", "field": "text", "word": "Modle", "correction": "model"},  # Same word twice
    {"nodeId": "b1", "field": "text", "word": "recieved", "correction": "received"},
    {"nodeId": "b1", "field": "text", "word": "mod", "correction": "model"},  # Not a whole word in the text
    {"nodeId": "b2", "field": "text", "word": "modle", "correction": "model"},  # No such field
    {"nodeId": "b1", "field": "text", "word": "merger", "correction": "Merger"},  # Only case differs
]

result = validate({"ratings": RATINGS, "spelling": SPELLING}, FRAGMENTS)
assert [item["word"] for item in result["spelling"]] == ["modle", "recieved"], result["spelling"]
assert result["ratings"]["impact"]["reason"] == "Clear."
assert result["quality"] == 88, result["quality"]  # 100 minus 6 per misspelling
extra = [{"nodeId": "b1", "field": "text", "word": word, "correction": "x"} for word in ("teh", "acheive", "levrage")]
assert validate({"ratings": {**RATINGS, "polish": {"rating": 1, "reason": ""}}, "spelling": SPELLING + extra},
                [{**FRAGMENTS[0], "text": FRAGMENTS[0]["text"] + " teh acheive levrage"}])["quality"] == 56  # 80, and five typos cost at most 24
FINDINGS = [
    {"criterion": "clarity", "nodeId": "b1", "field": "text", "problem": " Opens with a duty, not your own action. "},
    {"criterion": "structure", "nodeId": "", "field": "", "problem": "Headings read as one block."},  # Whole resume
    {"criterion": "polish", "nodeId": "b2", "field": "text", "problem": "No such field."},  # Kept, but no longer tied to a field
    {"criterion": "impact", "nodeId": "b1", "field": "text", "problem": "  "},  # Empty problem
    {"criterion": "tone", "nodeId": "b1", "field": "text", "problem": "Not a criterion."},
] + [{"criterion": "impact", "nodeId": "b1", "field": "text", "problem": f"Extra {n}"} for n in range(10)]
found = validate({"ratings": RATINGS, "spelling": [], "findings": FINDINGS}, FRAGMENTS)
assert [(f["nodeId"], f["field"]) for f in found["findings"][:3]] == [("b1", "text"), ("", ""), ("", "")], found["findings"]
assert found["findings"][0]["problem"] == "Opens with a duty, not your own action." and len(found["findings"]) == 8
assert found["quality"] == 100, "Findings explain the grade; they never change it"
# A finding that quotes another field's text moves to that field; a quote found nowhere (or twice) leaves it put.
two = FRAGMENTS + [{"nodeId": "b3", "field": "text", "text": "Reconcile about $15,000 of daily cash receipts"}]
quoted = [{"criterion": "impact", "nodeId": nid, "field": "text", "problem": problem} for nid, problem in (
    ("b1", "'Reconcile about $15,000...cash receipts' shows no result."), ("", "“about $15,000 of daily” lacks scope."),
    ("b1", "'not in the resume at all' is vague."), ("b1", "'modle' and 'Reconcile about' differ."))]
assert [(f["nodeId"], f["field"]) for f in validate({"ratings": RATINGS, "spelling": [], "findings": quoted}, two)["findings"]] == [
    ("b3", "text"), ("b3", "text"), ("b1", "text"), ("b1", "text")]  # The last cites both; its own field stays
try:
    validate({"ratings": {**RATINGS, "impact": {"rating": 6, "reason": ""}}, "spelling": []}, FRAGMENTS)
    raise AssertionError("A rating outside 1 to 5 must fail")
except ai_service.AIError as error:
    assert error.code == "AI_MALFORMED"
print("quality review ok")

# Exercise the real serializer with synthetic transport: removing the privacy scope
# must expose the regression before any network or renderer can be used.
from copy import deepcopy
import io
import json
from unittest.mock import patch
import ai_privacy
import quality_review
from resume_core import blank_resume, iter_nodes

resume = blank_resume()
for node, _ in iter_nodes(resume):
    if node.get("type") == "personal":
        node.update(name="Synthetic Privacy Quillstone", email="privacy@example.invalid", phone="(212) 555-0187")
original = deepcopy(resume)
sent = []


def transport(request, **_kwargs):
    sent.append(json.loads(request.data))
    payload = {"status": "completed", "output": [{"type": "message", "content": [{
        "type": "output_text", "text": json.dumps({"ratings": RATINGS, "spelling": [], "findings": []})}]}]}
    return io.BytesIO(json.dumps(payload).encode())


quality_review._cache.clear()
with patch.object(ai_service, "_provider", return_value=("deepseek", "https://provider.invalid/responses", "synthetic-model", "not-a-key")), \
        patch.object(ai_service.urllib.request, "urlopen", side_effect=transport):
    reviewed = quality_review.review(resume)
    assert quality_review.review(resume) == reviewed
assert len(sent) == 1, "A cached review must not spend another provider request"
wire = json.dumps(sent[0])
for contact in ("Synthetic", "Privacy", "Quillstone", "privacy@example.invalid", "555-0187"):
    assert contact not in wire, "Quality review sent synthetic contact details"
assert "xxxxxxx@xxxxxxx.xxxxxxx" in wire, "The provider must receive a masked email"
assert reviewed["quality"] == 100 and reviewed["field"] == "finance"
assert resume == original, "Masking must not alter the learner's resume"
assert not ai_privacy.active(), "Privacy scope leaked into another request"
print("quality review transport privacy ok; no network calls")

# The model also sees what the parser read back: the text and each miss, still without contact details.
from resume_core import canonical_resume
resume = canonical_resume()
for node, _ in iter_nodes(resume):
    if node.get("type") == "personal" and "name" in node:
        node.update(name="Synthetic Privacy Quillstone", email="privacy@example.invalid", phone="(212) 555-0187")
    if node.get("type") == "experience" and node.get("date"):
        node["date"] = "Summer-ish"  # a date no parser reads
sent.clear()
quality_review._cache.clear()
with patch.object(ai_service, "_provider", return_value=("deepseek", "https://provider.invalid/responses", "synthetic-model", "not-a-key")), \
        patch.object(ai_service.urllib.request, "urlopen", side_effect=transport):
    quality_review.review(resume)
body = json.loads(sent[0]["input"][0]["content"][0]["text"])
parse = body["atsReadBack"]
assert "Halbrook University" in parse["parsedText"] and parse["score"] is not None
assert any("not a date" in miss["problem"] and miss["nodeId"] and miss["field"] == "date" for miss in parse["misses"]), parse["misses"]
wire = json.dumps(sent[0])
for contact in ("Synthetic", "Quillstone", "privacy@example.invalid", "555-0187"):
    assert contact not in wire, "The parsed text carried contact details"
assert "atsReadBack" in sent[0]["instructions"] and "quality-review-5" == quality_review.PROMPT_VERSION and "Deal Skills" in sent[0]["instructions"]
print("quality review sees the ATS read-back, masked")
