"""AI output guards: invented claims are rejected, and one bad tailoring item never sinks the plan.

Run in the packaged Resume runtime (with its assets). The provider is a fake; no key or network.
"""
import os
from unittest.mock import patch

os.environ.pop("AI_PROVIDER", None)
import ai_service as ai
import tailor_service
from resume_core import canonical_resume, find_node, iter_nodes, visible_node_ids

# Bullet rewrite guard (AI-07): qualitative outcomes and new activities need evidence.
source = "Built a discounted cash flow model for a consumer client"
evidence = [{"id": "b", "text": source}, {"id": "role", "text": "Summer Investment Banking Analyst"}]
for invented in ["Built a discounted cash flow model for a consumer client, improving valuation accuracy",
                 "Built a discounted cash flow model for a consumer client, accelerating the sale process",
                 "Built a discounted cash flow model that informed the client's acquisition decision",
                 "Built a discounted cash flow model for a consumer client and presented results to the board",
                 "Built a discounted cash flow model for a consumer client, enabling senior bankers to win the mandate",
                 # Recognition, praise, awards, superlatives and schedule claims (V-AI AI-07 follow-up).
                 source + ", recognized by senior leadership", source + " ahead of schedule", source + " under tight deadlines",
                 "Built a complex, award-winning discounted cash flow model for a consumer client",
                 "Built a discounted cash flow model for a high-profile consumer client",
                 "Single-handedly built a discounted cash flow model for a consumer client",
                 source + ", praised as best-in-class", "Built a discounted cash flow model that became the team's standard template",
                 source + ", earning praise from the managing director"]:
    try:
        ai.validate_candidate(invented, evidence, source, cited_ids=["b"])
        raise AssertionError(f"Accepted an invented claim: {invented}")
    except ai.AIError as error:
        assert error.code == "AI_UNSUPPORTED_CLAIM", error.code
for faithful, cited in [("Built a discounted cash flow model for a consumer client", source),
                        ("Developed a discounted cash flow model for a consumer client", source),
                        ("Built a discounted cash flow model that improved pricing accuracy", "Built a discounted cash flow model that improved pricing accuracy"),
                        ("Presented a discounted cash flow model to the client", "Built and presented a discounted cash flow model to the client"),
                        ("Built a DCF model for a consumer client", source)]:  # a reviewed synonym restates the evidence
    ai.validate_candidate(faithful, [{"id": "b", "text": cited}], cited, cited_ids=["b"])
try:  # A managing director is a title, not an ownership claim: the invented praise is the reason.
    ai.validate_candidate(source + ", earning praise from the managing director", evidence, source, cited_ids=["b"])
    raise AssertionError("Accepted invented praise")
except ai.AIError as error:
    assert "recognition" in str(error), str(error)

# Tailor (AI-06): valid items apply, invalid ones are dropped and reported, job match is supplied.
resume = canonical_resume()
visible = visible_node_ids(resume)
groups = tailor_service._groups(resume, visible)
group = next(g for g in groups if g["key"] == "bullets" and len(g["items"]) >= 3)
ids = [item["id"] for item in group["items"]]
bullets = [node for node, _ in iter_nodes(resume) if node.get("type") == "bullet" and node["id"] in ids]
first, second = bullets[0], bullets[1]
plan = {"is_job_description": True, "target": {"role": "Investment Banking Analyst", "company": "Example Capital"},
        "orders": [{"group_id": group["id"], "ordered_ids": ids[::-1]}, {"group_id": "unknown", "ordered_ids": []},
                   {"group_id": group["id"], "ordered_ids": ids}],
        "rewrites": [{"bullet_id": first["id"], "text": first["text"].rstrip(".") + ", improving deal outcomes"},
                     {"bullet_id": second["id"], "text": second["text"] + "."}, {"bullet_id": "missing", "text": "Built models"}]}
JOB = ("Investment Banking Analyst at Example Capital. Build financial models and DCF analyses, prepare pitch "
       "materials and board materials, support M&A execution. Requirements: Excel, accounting, teamwork.")
sent = []
with patch.object(ai, "responses_json", lambda schema, envelope, **_: sent.append(envelope) or plan):
    result = tailor_service.tailor_resume({"resume": resume, "jobText": JOB, "role": "", "company": ""})
assert sent[0]["job_match"] and all(item["evidence_ids"] for item in sent[0]["job_match"]), "Tailor must see what the resume supports"
assert find_node(result["resume"], group["parent_id"])[0]["bullets"] != find_node(resume, group["parent_id"])[0]["bullets"], "The valid reorder applies"
assert find_node(result["resume"], first["id"])[0]["text"] == first["text"], "An invented outcome is dropped"
assert [item["kind"] for item in result["changes"]["items"]] == ["reorder", "rewrite"], result["changes"]
assert result["changes"]["items"][1]["after"] == second["text"] + "."
assert any("Skipped 2 AI rewrites" in note for note in result["warnings"]), result["warnings"]
assert any("Skipped 2 invalid AI reorderings" in note for note in result["warnings"]), result["warnings"]
print("ok: invented claims rejected; tailoring kept 2 valid changes and reported 4 dropped items")
