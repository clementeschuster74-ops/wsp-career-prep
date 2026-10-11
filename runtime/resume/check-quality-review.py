"""The quality review keeps only real misspellings and turns ratings into the score. Run in the assembled engine."""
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
assert result["quality"] == 92, result["quality"]  # 100 minus 4 per misspelling
extra = [{"nodeId": "b1", "field": "text", "word": word, "correction": "x"} for word in ("teh", "acheive", "levrage")]
assert validate({"ratings": {**RATINGS, "polish": {"rating": 1, "reason": ""}}, "spelling": SPELLING + extra},
                [{**FRAGMENTS[0], "text": FRAGMENTS[0]["text"] + " teh acheive levrage"}])["quality"] == 74  # 90, and five typos cost at most 16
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
        "type": "output_text", "text": json.dumps({"ratings": RATINGS, "spelling": []})}]}]}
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
