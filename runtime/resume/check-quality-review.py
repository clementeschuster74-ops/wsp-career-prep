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
