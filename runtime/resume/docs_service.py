"""Complete-document local rendering and evidence-bound mapped Coach edits."""
from __future__ import annotations

import base64
from collections import OrderedDict
from copy import deepcopy
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from threading import Lock
from resume_vision import _RENDER_SLOTS as SLOTS
from render_process import renderer_env, run_renderer
from zipfile import BadZipFile, ZipFile

from resume_core import validate_resume, find_node
from deployment import app_port

ROOT = Path(__file__).resolve().parent
MAX_DOCX_BYTES = 15 * 1024 * 1024


def context_hash(resume, mappings):
    # Saving Coach messages advances the local snapshot reference without editing
    # evidence. Native content is separately bound by DOCX SHA and engine revision.
    # Keep every other field, including unknown metadata, in the authorization seal.
    semantic_resume = {key: value for key, value in resume.items()
                       if key not in {'documentRef', 'revision', 'createdAt', 'updatedAt'}}
    return hashlib.sha256(json.dumps({'resume': semantic_resume, 'mappings': mappings}, sort_keys=True, separators=(',', ':'), ensure_ascii=False).encode()).hexdigest()


def document_bytes(document):
    if not isinstance(document, dict) or not isinstance(document.get('data'), str):
        raise ValueError('A complete document snapshot is required.')
    revision = document.get('revision')
    if not isinstance(revision, str) or not re.fullmatch(r'\d{1,20}', revision):
        raise ValueError('The document revision is invalid.')
    if len(document['data']) > 4 * ((MAX_DOCX_BYTES + 2) // 3):
        raise ValueError('The document exceeds the 15 MB local render limit.')
    try:
        raw = base64.b64decode(document['data'], validate=True)
        if not raw or len(raw) > MAX_DOCX_BYTES:
            raise ValueError('The document is empty or too large.')
        with ZipFile(io.BytesIO(raw)) as archive:
            items = archive.infolist()
            names = [item.filename for item in items]
            if len(items) > 5000 or len(names) != len(set(names)) or sum(item.file_size for item in items) > 100 * 1024 * 1024:
                raise ValueError('The document archive exceeds safe limits.')
            if any(item.flag_bits & 1 for item in items) or '[Content_Types].xml' not in names or 'word/document.xml' not in names:
                raise ValueError('Use an unencrypted DOCX document.')
    except (BadZipFile, ValueError) as error:
        raise ValueError('The complete DOCX snapshot is invalid or exceeds safe limits.') from error
    digest = hashlib.sha256(raw).hexdigest()
    if document.get('sha256') != digest:
        raise ValueError('The document snapshot changed. Capture it again.')
    return raw, digest


def finish_text_edit(data):
    """Return edited text to the resume layout; the caller keeps the full DOCX."""
    from docx import Document
    from document_io import build_docx, import_docx, _docx_source_text, preserve_unmapped_text
    from resume_core import iter_nodes, EDITABLE_FIELDS

    original = deepcopy(validate_resume(data.get('original')))
    if original.get('documentRef'):
        raise ValueError('Open this complete document in Docs to edit it.')
    raw, _ = document_bytes(data.get('document'))
    doc = Document(io.BytesIO(raw))
    # The structured resume has no representation for embedded objects. Never
    # flatten them silently: the native document remains saved and editable.
    if doc.tables or doc.inline_shapes or any(part.partname.startswith('/word/media/') for part in doc.part.package.parts):
        raise ValueError('Remove tables and images before returning to the resume layout, or download the edited DOCX.')
    text = _docx_source_text(doc)
    if len(text) > 100_000:
        raise ValueError('The text exceeds the resume size limit. Download the edited DOCX to keep it.')
    baseline = Document(io.BytesIO(build_docx(original, check_fit=False)))
    baseline_text = _docx_source_text(baseline)
    if any(p.text.strip() for section in doc.sections for part in (section.header, section.footer) for p in part.paragraphs):
        raise ValueError('Move header and footer text into the document before returning to the resume layout, or download the edited DOCX.')
    if text == baseline_text:
        return {'resume': original}

    parsed = import_docx(raw, 'Edited resume.docx') if text.strip() else {'sections': [], 'reviewFlags': []}
    # Retain source lines even after arbitrary paragraph merges/pastes lose the
    # export styles. Their placement can be adjusted in the usual Resume view.
    coverage_text = '\n'.join(re.sub(r'^(?:▪\s*|o\s+)', '', p.text) if 'Bullet' in p.style.name else p.text for p in doc.paragraphs)
    preserve_unmapped_text(parsed, coverage_text, heading_lines=[p.text.strip() for p in doc.paragraphs if p.style.name == 'Resume Section'])
    order = [p.text.strip().casefold() for p in doc.paragraphs if p.style.name == 'Resume Section']
    parsed['sections'].sort(key=lambda section: -1 if section['type'] == 'personal' else order.index(section['title'].casefold()) if section['title'].casefold() in order else len(order))

    def restore_metadata(before, after):
        remaining = list(before)
        pairs = []
        # Exact labels/text anchor unchanged siblings before positional matches.
        for node in after:
            key = next((field for field in ('title', 'organization', 'name', 'text', 'label') if node.get(field)), None)
            match = next((old for old in remaining if not old.get('hidden') and old['type'] == node['type']
                          and key and old.get(key, '').casefold() == node[key].casefold()), None)
            pairs.append([node, match])
            if match is not None:
                remaining.remove(match)
        unmatched = [pair for pair in pairs if pair[1] is None]
        visible = [old for old in remaining if not old.get('hidden')]
        if len(unmatched) == len(visible):
            for pair, old in zip(unmatched, visible):
                if pair[0]['type'] == old['type']:
                    pair[1] = old
                    remaining.remove(old)
        result = []
        for node, old in pairs:
            if old is None:
                result.append(node)
                continue
            merged = {**deepcopy(old), **node, 'id': old['id']}
            for field in EDITABLE_FIELDS.get(node['type'], ()):
                if field not in node and old.get(field) and old[field] in baseline_text:
                    merged[field] = ''
            for key in ('entries', 'details', 'bullets'):
                if key in node:
                    merged[key] = restore_metadata(old.get(key, []), node[key])
            if old.get('text') != node.get('text'):
                merged.pop('formatting', None)
            result.append(merged)
        for old in remaining:
            if old.get('hidden'):
                result.insert(min(before.index(old), len(result)), deepcopy(old))
            elif any(node.get('hidden') for node, _ in iter_nodes({'sections': [old]})):
                # A deleted visible parent can still own hidden user content.
                kept = deepcopy(old)
                kept['hidden'] = True
                result.append(kept)
        return result

    original['sections'] = restore_metadata(original['sections'], parsed['sections'])
    placement_flags = [flag for flag in parsed['reviewFlags'] if 'Text to review' in flag.get('message', '')]
    original['reviewFlags'].extend(placement_flags)
    if placement_flags:
        original['source']['needsReview'] = True
    validate_resume(original)
    return {'resume': original}


# Fixed limits snapshot_document.mjs reports as {"error": CODE}: retrying cannot help.
RENDER_LIMITS = {
    'PAGE_LIMIT': 'This document is longer than the 20 pages the renderer supports. Your complete document is kept unchanged.',
    'MIXED_PAGE_SIZES': 'This document mixes page sizes or orientations, which the renderer cannot print as one PDF. Your complete document is kept unchanged.',
    'IMAGE_TOO_LARGE': 'This document is too large for Coach to review as one image. Your complete document is kept unchanged.',
}


def render_document(document, *, pdf=False, image=False, edits=None):
    digest = document_bytes(document)[1]
    node = os.environ.get('RESUME_NODE') or shutil.which('node')
    if not node:
        raise ValueError('The existing Node.js renderer is unavailable.')
    if not SLOTS.acquire(timeout=5):
        raise ValueError('The renderer is busy. Keep your draft and retry.')
    try:
        process = run_renderer([node, '--max-old-space-size=64', '--max-semi-space-size=4', str(ROOT / 'snapshot_document.mjs')],
                                 input=json.dumps({'data': document['data'], 'revision': document['revision'],
                                                  'port': app_port(),
                                                  'pdf': pdf, 'image': image, 'edits': edits or []}),
                                 timeout=80, env=renderer_env(), cwd=ROOT)
        if process.returncode:
            # Do not return worker logs or document text through an exception.
            try:
                refusal = json.loads(process.stdout or 'null')
            except json.JSONDecodeError:
                refusal = None
            code = refusal.get('error') if isinstance(refusal, dict) else None
            raise ValueError(isinstance(code, str) and RENDER_LIMITS.get(code)
                             or 'The complete document could not be rendered. Keep your draft and retry; no content was truncated.')
        result = json.loads(process.stdout)
        if result.get('documentHash') != digest or result.get('revision') != document['revision']:
            raise ValueError('The renderer returned a different document revision.')
        return result
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError, RuntimeError) as error:
        raise ValueError('The complete document renderer is unavailable. Keep your draft and retry.') from error
    finally:
        SLOTS.release()


# ponytail: in-process LRU of finished renders (library thumbnails), bounded by count and bytes.
_RENDERS = OrderedDict()
_RENDERS_LOCK = Lock()
RENDER_CACHE_ITEMS, RENDER_CACHE_BYTES = 32, 12 * 1024 * 1024


def render_request(data):
    """A document revision renders once: repeat library visits reuse it instead of a Chromium run."""
    document, image = data.get('document'), bool(data.get('image'))
    key = (document_bytes(document)[1], document['revision'], image)  # Validated before it is trusted as a key.
    with _RENDERS_LOCK:
        if key in _RENDERS:
            _RENDERS.move_to_end(key)
            return _RENDERS[key]
    result = render_document(document, image=image)
    result.pop('inspection', None)
    with _RENDERS_LOCK:
        _RENDERS[key] = result
        while len(_RENDERS) > RENDER_CACHE_ITEMS or sum(len(item.get('image', '')) for item in _RENDERS.values()) > RENDER_CACHE_BYTES:
            _RENDERS.popitem(last=False)
    return result


def pdf_request(data):
    result = render_document(data.get('document'), pdf=True)
    if result['pageCount'] > 1 and data.get('allowMultipage') is not True:
        raise ValueError(f"This document has {result['pageCount']} pages. Choose multipage export or shorten it; nothing was truncated.")
    return base64.b64decode(result['pdf'], validate=True)


def mapped_context(data, rendered):
    resume = validate_resume(data.get('resume'))
    mappings = data.get('mappings')
    if not isinstance(mappings, dict) or mappings.get('revision') != data['document']['revision'] or not isinstance(mappings.get('fields'), list) or len(mappings['fields']) > 1000:
        raise ValueError('The mapped fields no longer match the document revision.')
    blocks = {}
    for block in rendered['inspection']['blocks']:
        blocks.setdefault(block['id'], []).append(block)
    allowed = {}
    for field in mappings['fields']:
        if not isinstance(field, dict) or field.get('status') != 'mapped' or field.get('hidden'):
            continue
        if any(not isinstance(field.get(name), str) or not field[name] for name in ('nodeId', 'field', 'blockId')):
            raise ValueError('Mapped field identifiers must be nonempty text.')
        node, _ = find_node(resume, field.get('nodeId'))
        value = node.get(field.get('field'))
        candidates = blocks.get(field.get('blockId'), [])
        start, end = field.get('from'), field.get('to')
        if len(candidates) != 1 or type(start) is not int or type(end) is not int or not isinstance(value, str):
            raise ValueError('A mapped field is ambiguous. Refresh the AI editor.')
        encoded = candidates[0]['text'].encode('utf-16-le')
        try:
            text = encoded[start * 2:end * 2].decode('utf-16-le')
        except UnicodeDecodeError as error:
            raise ValueError('A mapped field splits a character.') from error
        if not 0 <= start <= end <= len(encoded) // 2 or value != text or field.get('expectedText') != text:
            raise ValueError('A mapped field changed. Refresh the AI editor before continuing.')
        identity = (node['id'], field['field'])
        if identity in allowed:
            raise ValueError('A field has duplicate document mappings.')
        allowed[identity] = field
    return resume, allowed


def change_plan(resume, changes, allowed):
    from coach_edits import apply_changes
    seen = set()
    edits = []
    for change in changes:
        identity = (change.get('targetId'), change.get('field'))
        if change.get('kind') != 'replace-field' or identity not in allowed or identity in seen:
            raise ValueError('This operation cannot be mapped safely. Use Docs for document structure and formatting.')
        seen.add(identity)
        field = allowed[identity]
        if change.get('originalValue') != field['expectedText']:
            raise ValueError('The signed source text no longer matches this mapped field.')
        edits.append({'blockId': field['blockId'], 'from': field['from'], 'to': field['to'],
                      'expectedText': field['expectedText'], 'text': change['value']})
    for index, edit in enumerate(edits):
        if any(other['blockId'] == edit['blockId'] and other['from'] < edit['to'] and edit['from'] < other['to'] for other in edits[:index]):
            raise ValueError('These mapped fields overlap. Apply a different selection.')
    return apply_changes(resume, changes), edits


def coach(data):
    import ai_privacy
    with ai_privacy.scope(data.get('resume') if isinstance(data, dict) else None):
        return _coach(data)


def _coach(data):
    import ai_service as ai
    from coach_edits import permission_mode, conversation_notes, coach_completion, public_prose, reply_limit, POLICY
    permission = permission_mode(data)
    raw_messages = data.get('messages')
    if not isinstance(raw_messages, list) or not 1 <= len(raw_messages) <= 8:
        raise ValueError('Send one to eight recent Coach messages.')
    for message in raw_messages:
        if not isinstance(message, dict) or message.get('role') not in {'user', 'assistant'} or not isinstance(message.get('content'), str) or not 0 < len(message['content'].strip()) <= 8000:
            raise ValueError('Coach messages must contain valid text.')
    if raw_messages[-1]['role'] != 'user':
        raise ValueError('Send a user message to Coach.')
    # No page image: a DOCX page shows contact details, which never reach the AI.
    visual = render_document(data.get('document'))
    resume, allowed = mapped_context(data, visual)
    allowed = {identity: field for identity, field in allowed.items()
               if find_node(resume, identity[0])[0].get('type') != 'personal'}
    notes, _ = conversation_notes(raw_messages)
    allowed_ids = {identity[0] for identity in allowed}
    evidence_ids = {f'resume:{node_id}:{field}' for node_id, field in allowed}
    evidence_records = [record for record in ai._intake_evidence(resume, notes, allowed_ids)
                        if record['id'] == 'source-notes' or record['id'] in evidence_ids]
    evidence = {record['id']: record['text'] for record in evidence_records}
    schema = ai.strict_object({'reply': {'type': 'string', 'maxLength': 6000},
                               'changes': {'type': 'array', 'maxItems': 24, 'items': ai.INTAKE_REPLACE_SCHEMA}})
    request = {'operation': 'document_resume_coach', 'permission': permission, 'latest_user_request': raw_messages[-1]['content'],
               'recent_messages': raw_messages, 'allowed_fields': [{'nodeId': node_id, 'field': field, 'text': allowed[(node_id, field)]['expectedText']} for node_id, field in allowed],
               'evidence': evidence_records, 'analysis': 'Incomplete. Only reliably mapped body fields are available as evidence; do not give a complete-document score.',
               'preview': {key: visual[key] for key in ('documentHash', 'revision', 'pageCount', 'width', 'height')}}
    request['reply_length_target'] = reply_limit(request['latest_user_request'])
    result = coach_completion(schema, request, name='complete_document_coach',
                               instructions=POLICY + '\nThis is the complete-document editor. No page image is attached: judge wording only, never the visual layout. Only replace_field operations on allowed_fields are supported. Structure, formatting, hidden or unmapped content cannot be edited by AI. Explain this limitation if relevant. Analysis is incomplete; do not claim comprehensive coverage or a complete resume score. In read-only permission return changes: []. Never claim edits were applied.',
                               max_output_tokens=6000, request_attempts=1, timeout_seconds=30)
    if not isinstance(result, dict) or not isinstance(result.get('reply'), str) or not 0 < len(result['reply'].strip()) <= 6000 or not isinstance(result.get('changes'), list) or len(result['changes']) > 24:
        raise ValueError('Coach returned an invalid response. Your message is retained.')
    public_prose(result['reply'])
    if permission == 'read-only' and result['changes']:
        raise ValueError('Read-only Coach returned edits; no changes were applied.')
    if not result['changes']:
        return {'reply': result['reply'], 'analysisComplete': False}
    changes, used = [], set()
    for raw in result['changes']:
        change = ai._normalize_intake_change(resume, raw, evidence, allowed_ids, used)
        change['originalValue'] = find_node(resume, change['targetId'])[0].get(change['field'], '')
        changes.append(change)
    _, edits = change_plan(resume, changes, allowed)
    candidate = render_document(data['document'], edits=edits)
    if candidate['pageCount'] > 1 and data.get('allowMultipage') is not True:
        raise ValueError('The proposed document has more than one page. Choose multipage export or request a shorter edit.')
    proposal = {'schemaVersion': 'docs-coach-1', 'documentHash': visual['documentHash'], 'documentRevision': data['document']['revision'],
                'resumeId': resume['id'], 'contextHash': context_hash(resume, data['mappings']), 'changes': changes, 'pageCount': candidate['pageCount']}
    proposal['proposalHash'] = ai._intake_proposal_attestation(proposal, ai._INTAKE_ATTESTATION_KEY)
    return {'reply': result['reply'], 'proposal': proposal, 'analysisComplete': False}


def validate_proposal(data):
    import ai_service as ai
    from coach_edits import permission_mode
    if permission_mode(data) == 'read-only':
        raise ValueError('Read-only Coach cannot apply changes.')
    digest = document_bytes(data.get('document'))[1]
    proposal = data.get('proposal')
    if not isinstance(proposal, dict) or proposal.get('schemaVersion') != 'docs-coach-1' or not ai._verify_intake_proposal_attestation(proposal):
        raise ValueError('The proposal expired or changed. Ask Coach for a fresh proposal.')
    if proposal.get('documentHash') != digest or proposal.get('documentRevision') != data['document']['revision'] or proposal.get('resumeId') != data.get('resume', {}).get('id'):
        raise ValueError('The document changed. Ask Coach for a fresh proposal.')
    rendered = render_document(data['document'])
    resume, allowed = mapped_context(data, rendered)
    if proposal.get('contextHash') != context_hash(resume, data.get('mappings')):
        raise ValueError('The mapped fields or evidence changed. Ask Coach for a fresh proposal.')
    candidate, edits = change_plan(resume, proposal['changes'], allowed)
    rendered = render_document(data['document'], edits=edits)
    if rendered['pageCount'] > 1 and data.get('allowMultipage') is not True:
        raise ValueError('The proposed document has more than one page. Choose multipage export or request a shorter edit.')
    return {'valid': True, 'candidate': candidate, 'documentHash': digest, 'revision': data['document']['revision'], 'pageCount': rendered['pageCount']}
