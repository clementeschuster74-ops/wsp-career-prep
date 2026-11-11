"""No AI request carries the candidate's contact details, in text or in the page image.

Run in the packaged Resume runtime (with its assets). The provider and the renderer are fakes:
every request body is captured and no key, network or browser is used.
"""
from copy import deepcopy
import io
import json
import os
from unittest.mock import patch
import urllib.request

os.environ.pop("AI_PROVIDER", None)
import ai_privacy
import ai_service as ai
import coach_edits
import coach_run
import docs_service
import quality_review
import resume_vision
import tailor_service
from resume_core import canonical_resume, find_node, iter_nodes

CONTACT = {"name": "Jordan Q. Testcase", "email": "jordan.testcase@example.org", "phone": "(212) 555-0147",
           "address": "41 Elm St, Hoboken, NJ", "website": "https://linkedin.com/in/jqtest"}
SECRETS = [*CONTACT.values(), "Testcase", "Jordan", "linkedin.com/in/jqtest", "41 Elm", "555-0147", "7946", "0958", "github.com", "jqtest", "07030"]
# Contact details written in body text, not the personal fields (D3): a bullet, a Skills row, a pasted address.
HOSTILE = "Reach Jordan at jordan [at] example.org, +44 20 7946 0958 or github.com/jqtest; home 41 Elm Street, Apt 3B, Hoboken, NJ 07030."
resume = canonical_resume()
personal = next(node for node, _ in iter_nodes(resume) if node.get("type") == "personal" and "name" in node)
personal.update(CONTACT)
resume["title"] = "Jordan Testcase IB resume"
bullet = next(node for node, _ in iter_nodes(resume) if node.get("type") == "bullet" and node["id"] in ai.visible_node_ids(resume))
experience = next(node for node, _ in iter_nodes(resume) if node.get("type") == "experience")
next(node for node, _ in iter_nodes(resume) if node.get("type") == "bullet" and node is not bullet)["text"] = HOSTILE
next(node for node, _ in iter_nodes(resume) if node.get("type") == "labeled")["value"] = f"Jordan Testcase, {HOSTILE}"
JOB = ("Investment Banking Analyst at Example Capital. Build financial models, prepare pitch materials, "
       "support M&A execution and perform valuation analysis. Requirements: Excel, accounting, teamwork.")

bodies, rendered, images = [], [], set()
RATINGS = {name: {"rating": 4, "reason": "Fine."} for name in ("relevance", "impact", "clarity", "structure", "polish")}
canned = {"resume_coach_route": {"mode": "chat", "referenceMessageIndexes": []},
          "resume_quality": {"ratings": RATINGS, "spelling": [], "findings": []}}


class Stop(Exception):
    pass


class Response(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *_):
        return False


def fake_urlopen(request, timeout=None):
    body = json.loads(request.data)
    bodies.append(body)
    name = body["text"]["format"]["name"]
    if name not in canned:
        raise Stop(name)
    payload = {"status": "completed", "output": [{"type": "message", "content": [{"type": "output_text", "text": json.dumps(canned[name])}]}]}
    return Response(json.dumps(payload).encode())


def fake_capture(page):
    rendered.append(page)
    image = f"data:image/png;base64,ZmFrZS{len(rendered)}="
    images.add(image)
    bullets = {node["id"]: {"lines": 1, "horizontal": False, "margin": {}} for node, _ in iter_nodes(page) if node.get("type") == "bullet"}
    return {"width": 816, "height": 1056, "firstOverflowNodeId": None, "overflowPx": 0, "horizontalOverflowIds": [],
            "horizontalOverflowPx": {}, "bullets": bullets, "image": image, "sha256": str(len(rendered))}


def attempt(function):
    try:
        function()
    except Stop:
        pass


def coach_turn(edit, findings=None):
    """Route, edit and (for a real edit) review calls of one Coach turn; advice skips the review."""
    started = coach_run.create({"resume": resume, "messages": [{"role": "user", "content": "Tighten my first bullet."}], "permission": "ask", "mode": "auto",
                                **({"findings": findings} if findings else {})})
    real = coach_edits.generate

    def generate(*args, **kwargs):  # Capture the edit call, then continue with a fixed draft.
        try:
            return real(*args, **kwargs)
        except Stop:
            if not edit:
                return {"reply": "The first bullet is clear.", "proposal": None}
            candidate = deepcopy(resume)
            find_node(candidate, bullet["id"])[0]["text"] = bullet["text"].rstrip(".") + "."
            return {"reply": "Tightened the first bullet.", "candidate": candidate, "visual": ai_privacy.capture_resume(candidate),
                    "proposal": {"changes": [{"id": "c1", "kind": "replace-field", "targetId": bullet["id"], "field": "text",
                                              "value": find_node(candidate, bullet["id"])[0]["text"]}], "layout": {"remainingOverflow": False}}}
    before = len(bodies)
    with patch.object(coach_edits, "generate", generate):
        sequence, state = started["sequence"], "editing"
        while state in {"editing", "reviewing"}:
            result = coach_run.step({"runId": started["runId"], "sequence": sequence})
            sequence, state = result["sequence"], result["state"]
    assert edit or [body["text"]["format"]["name"] for body in bodies[before:]] == ["resume_coach_route", "resume_coach_edits"], \
        "An advice turn must not spend a review call"


def docs_coach():
    text = bullet["text"]
    blocks = [{"id": "b1", "text": text}, {"id": "b2", "text": CONTACT["email"]}]
    fields = [{"status": "mapped", "nodeId": bullet["id"], "field": "text", "blockId": "b1", "from": 0, "to": len(text.encode("utf-16-le")) // 2, "expectedText": text},
              {"status": "mapped", "nodeId": personal["id"], "field": "email", "blockId": "b2", "from": 0, "to": len(CONTACT["email"]), "expectedText": CONTACT["email"]}]
    render = {"inspection": {"blocks": blocks}, "documentHash": "0" * 64, "revision": "1", "pageCount": 1, "width": 816, "height": 1056}
    with patch.object(docs_service, "render_document", lambda *_args, **_kwargs: render):
        docs_service.coach({"resume": resume, "document": {"revision": "1"}, "mappings": {"revision": "1", "fields": fields},
                            "messages": [{"role": "user", "content": f"Tighten my first bullet. My email is {CONTACT['email']}."}], "permission": "ask"})


with patch.object(ai, "_provider", lambda: ("deepseek", "https://provider.invalid/responses", "deepseek-flash", "not-a-key")), \
        patch.object(urllib.request, "urlopen", fake_urlopen), patch.object(resume_vision, "capture_resume", fake_capture):
    for flow in [
        lambda: coach_turn(edit=False),
        lambda: coach_turn(edit=True),
        # The ATS misses and quality findings the student sees ride along; a contact miss is dropped, the rest is masked.
        lambda: coach_turn(edit=False, findings=[
            {"source": "ats", "label": "Email", "wrote": CONTACT["email"], "read": "", "problem": f"We couldn't read {CONTACT['email']}", "nodeId": personal["id"], "field": "email"},
            {"source": "ats", "label": "Date", "wrote": "Summer 2026", "problem": f"Not a date; {HOSTILE}", "nodeId": experience["id"], "field": "date"},
            {"source": "quality", "problem": f"{CONTACT['name']} should lead with results."}]),
        lambda: quality_review.review(resume),
        lambda: ai.coach_reply({"resume": resume, "messages": [{"role": "user", "content": "Grade my resume"}], "mode": "grade", "permission": "ask"}),
        lambda: ai.coach_reply({"resume": resume, "messages": [{"role": "user", "content": "Is my header complete?"}], "mode": "chat", "permission": "read-only"}),
        lambda: ai.propose_rewrites({"resume": resume, "nodeId": bullet["id"], "field": "text", "jobText": JOB}),
        lambda: tailor_service.tailor_resume({"resume": resume, "jobText": JOB, "role": "", "company": ""}),
        lambda: ai.generate_intake_proposals({"resume": resume, "sourceText": f"Built an LBO model; reach me at {CONTACT['phone']}.", "targetIds": [experience["id"]]}),
        lambda: ai.coach_title({"message": f"Fix my header, I'm Jordan, email {CONTACT['email']}, home 41 Elm Street", "resume": resume}),
        lambda: ai.organize_pasted_resume({"text": "Personal information\nJordan Testcase\nAddress: 41 Elm St, Hoboken, NJ 07030\n"
                                                   "jqtest.dev | (212) 555 - 0147\n\nSUMMARY\nJordan lives at 41 Elm Street.\n\nEXPERIENCE\n"
                                                   "Sample Partners\tNew York, NY\nSummer Analyst\tJune 2026 - August 2026\n- Built a DCF model\n"}),
        docs_coach,
    ]:
        attempt(flow)
    names = {body["text"]["format"]["name"] for body in bodies}
    expected = {"resume_coach_route", "resume_coach_edits", "resume_working_copy_review", "resume_grade", "resume_coach_read_only",
                "resume_rewrite", "resume_tailor", "resume_intake", "resume_chat_title", "complete_document_coach", "resume_paste_import", "resume_quality"}
    assert expected <= names, f"Flows not reached: {expected - names}"
    for body in bodies:
        text = json.dumps(body, ensure_ascii=False).casefold()
        leaked = [secret for secret in SECRETS if secret.casefold() in text]
        assert not leaked, f"{body['text']['format']['name']} sent contact details: {leaked}"
        for part in body["input"][0]["content"]:
            if part["type"] == "input_image":
                assert part["image_url"] in images, "A page image must come from the redacted render path"
    quality = next(body for body in bodies if body["text"]["format"]["name"] == "resume_quality")
    assert "atsReadBack" in quality["input"][0]["content"][0]["text"], "The quality review must see the ATS read-back"
    with_findings = [json.loads(body["input"][0]["content"][0]["text"]) for body in bodies
                     if body["text"]["format"]["name"] == "resume_coach_edits" and "resume_findings" in body["input"][0]["content"][0]["text"]]
    assert with_findings and [f["source"] for f in with_findings[0]["resume_findings"]] == ["ats", "quality"], "The Coach must see the findings (less the contact one)"
    assert any("Quincy, MA" in json.dumps(body, ensure_ascii=False) for body in bodies), "Entry locations are evidence, not contact details"
    assert rendered and all(not any(s.casefold() in json.dumps(page).casefold() for s in SECRETS) for page in rendered), "Rendered a page with contact details"
    assert any(part["type"] == "input_image" for body in bodies for part in body["input"][0]["content"]), "Coach still sees the page"
    assert not any(part["type"] == "input_image" for body in bodies if body["text"]["format"]["name"] == "complete_document_coach"
                   for part in body["input"][0]["content"]), "A DOCX page image shows contact details"

    # Contact fields are never AI targets: a direct request is answered locally, a proposed edit is refused.
    before = len(bodies)
    reply = ai.coach_reply({"resume": resume, "messages": [{"role": "user", "content": "Change my email to new@example.org"}], "mode": "auto", "permission": "auto"})
    assert len(bodies) == before and "Personal information" in reply["reply"]
    for apply in (lambda: ai._apply_intake_changes(resume, [{"kind": "replace-field", "targetId": personal["id"], "field": "email", "value": "x@example.org"}]),
                  lambda: coach_edits.exact_user_field(resume, {"kind": "replace_field", "target_id": personal["id"], "field": "email", "value": "x@example.org",
                                                                "evidence_ids": ["source-notes"], "rationale": "User asked."}, "set my email to x@example.org", None, set())):
        try:
            apply()
            raise AssertionError("An AI edit changed a contact field")
        except ai.AIError as error:
            assert error.code == "AI_CONTACT_PROTECTED"
    assert find_node(resume, personal["id"])[0]["email"] == CONTACT["email"]

# Year ranges, amounts and identifiers are not contact details (AI-12); every written contact form is.
with ai_privacy.scope({"sections": [{"type": "personal", "name": "Grace Park"}]}):
    for kept in ["Analyst (2025 - 2026), 2019-2020", "$2,500,000 and $1.2B", "CUSIP 037833100", "ISBN 978-0-306-40615-7",
                 "10-K filings", "Built 3 DCF models", "the park cleanup in the grace period"]:
        assert ai_privacy.scrub(kept) == kept, kept
    for hidden in ["+1 212 555 0147", "+44 20 7946 0958", "(212) 555 - 0148", "github.com/gpark", "LinkedIn: in/gpark",
                   "grace [at] example [dot] org", "41 Elm Street", "Address: Hoboken, NJ", "NJ 07030", "Grace", "grace-park.dev"]:
        assert set(ai_privacy.scrub(hidden)) <= set("xX0 .,:/[]()+-"), hidden
    # A response that keeps a mask gets the hidden value back, so a rewrite never writes "Xxxxx" into the resume.
    assert ai_privacy.restore(ai_privacy.scrub("Grace led the team")) == "Grace led the team"
# A one-word name is masked as a word, never inside another word, and the reply restores.
with ai_privacy.scope({"sections": [{"type": "personal", "name": "Ana", "phone": "(555) 014-2290"}]}):
    scrubbed = ai_privacy.scrub("Ana Analyzed the banana market; call(555) 014-2290")
    assert scrubbed == "Xxx Analyzed the banana market; call(000) 000-0000", scrubbed
    assert ai_privacy.restore("Xxx Analyzed the market") == "Ana Analyzed the market"
print(f"ok: {len(bodies)} AI requests and {len(rendered)} page renders carried no contact details")
