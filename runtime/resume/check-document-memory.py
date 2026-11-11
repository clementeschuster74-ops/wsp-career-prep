"""Unused decoded DOCX buffers must not overlap the browser's memory budget.

Run in the packaged Resume runtime (with its assets); --baseline reports the old
retention without requiring the improvement. Only the external renderer is fake.
"""
import base64
from copy import deepcopy
import hashlib
from io import BytesIO
import json
import subprocess
import sys
import tracemalloc
from unittest.mock import patch
from zipfile import ZipFile, ZIP_STORED

import ai_service as ai
import docs_service as docs
import render_process
from resume_core import canonical_resume, find_node, iter_nodes


archive = BytesIO()
with ZipFile(archive, 'w', ZIP_STORED) as zipped:
    zipped.writestr('[Content_Types].xml', '<Types/>')
    zipped.writestr('word/document.xml', '<document>Synthetic Candidate</document>')
    zipped.writestr('word/media/synthetic.bin', b'x' * (4 * 1024 * 1024))
raw = archive.getvalue()
document = {'data': base64.b64encode(raw).decode(), 'sha256': hashlib.sha256(raw).hexdigest(), 'revision': '7'}
raw_size = len(raw)
del raw, archive
resume = canonical_resume()
row = next(node for node, _ in iter_nodes(resume) if node.get('type') == 'labeled')  # Contact fields are never AI targets.
row['value'] = 'Synthetic Candidate'
mappings = {'revision': '7', 'fields': [{'nodeId': row['id'], 'field': 'value', 'blockId': 'p1',
    'from': 0, 'to': 19, 'expectedText': 'Synthetic Candidate', 'status': 'mapped'}]}
change = {'kind': 'replace-field', 'targetId': row['id'], 'field': 'value',
          'originalValue': 'Synthetic Candidate', 'value': 'Updated Candidate'}
proposal = {'schemaVersion': 'docs-coach-1', 'documentHash': document['sha256'], 'documentRevision': '7',
            'resumeId': resume['id'], 'contextHash': docs.context_hash(resume, mappings), 'changes': [change], 'pageCount': 1}
proposal['proposalHash'] = ai._intake_proposal_attestation(proposal, ai._INTAKE_ATTESTATION_KEY)
data = {'document': document, 'resume': resume, 'mappings': mappings, 'proposal': proposal, 'permission': 'ask'}
unchanged = deepcopy(data)
measurements = []
payloads = []
outcome = 'success'


def renderer(command, **options):
    # Capture allocations while the real caller still holds its locals and slot.
    held = sum(stat.size for stat in tracemalloc.take_snapshot().statistics('filename')
               if stat.traceback[0].filename == base64.__file__)
    measurements.append(held)
    assert not docs.SLOTS.acquire(blocking=False), 'Render admission must remain exclusive'
    payload = json.loads(options['input'])
    assert payload['data'] == document['data'] and payload['revision'] == '7'
    assert options['timeout'] == 80
    assert not {'OPENAI_API_KEY', 'DEEPSEEK_API_KEY', 'GEMINI_API_KEY'}.intersection(options['env'])
    assert set(options['env']) <= set(render_process._RENDERER_ENV), 'The unsandboxed browser gets only allowlisted variables'
    payloads.append(payload)
    if outcome == 'cancel':
        raise InterruptedError('Render request cancelled')
    if outcome == 'timeout':
        raise subprocess.TimeoutExpired(command, 80)
    if outcome == 'poisoned':
        raise RuntimeError('Render descendants did not exit; browser budget cannot be safely reused')
    if outcome in {'limit', 'unknown-code'}:
        return subprocess.CompletedProcess(command, 1, json.dumps({'error': 'PAGE_LIMIT' if outcome == 'limit' else 'SOMETHING_ELSE'}), 'Synthetic Candidate stack')
    result = {'documentHash': document['sha256'], 'revision': '7', 'pageCount': 1,
              'width': 816, 'height': 1056, 'inspection': {'blocks': [{'id': 'p1', 'text': 'Synthetic Candidate'}]}}
    if outcome == 'revision':
        result['revision'] = '8'
    return subprocess.CompletedProcess(command, 1 if outcome == 'exit' else 0, json.dumps(result), '')


def slot_released():
    assert docs.SLOTS.acquire(blocking=False), 'Success/failure must release the shared browser budget'
    docs.SLOTS.release()


def rejected(call, message):
    count = len(payloads)
    try:
        call()
    except ValueError as error:
        assert str(error) == message, (str(error), message)
    else:
        raise AssertionError('Invalid document/proposal accepted')
    assert len(payloads) == count, 'Invalid input reached the renderer'


tracemalloc.start()
with patch.object(docs, 'run_renderer', renderer), patch.object(docs.shutil, 'which', return_value='node'):
    result = docs.render_document(document, pdf=True)
    assert result == {'documentHash': document['sha256'], 'revision': '7', 'pageCount': 1,
                      'width': 816, 'height': 1056, 'inspection': {'blocks': [{'id': 'p1', 'text': 'Synthetic Candidate'}]}}
    assert payloads[-1] == {'data': document['data'], 'revision': '7', 'port': docs.app_port(),
                            'pdf': True, 'image': False, 'edits': []}
    slot_released()
    result = docs.validate_proposal(data)
    expected = deepcopy(resume)
    find_node(expected, row['id'])[0]['value'] = 'Updated Candidate'
    assert result == {'valid': True, 'candidate': expected, 'documentHash': document['sha256'], 'revision': '7', 'pageCount': 1}
    assert payloads[-1]['edits'] == [{'blockId': 'p1', 'from': 0, 'to': 19,
                                    'expectedText': 'Synthetic Candidate', 'text': 'Updated Candidate'}]
    assert not payloads[-1]['pdf'] and not payloads[-1]['image']
    assert data == unchanged, 'Validation must not mutate the saved document or proposal'
    slot_released()
    rejected(lambda: docs.render_document({**document, 'sha256': '0' * 64}), 'The document snapshot changed. Capture it again.')
    rejected(lambda: docs.render_document({**document, 'data': '!'}), 'The complete DOCX snapshot is invalid or exceeds safe limits.')
    rejected(lambda: docs.validate_proposal({**data, 'permission': 'read-only'}), 'Read-only Coach cannot apply changes.')
    rejected(lambda: docs.validate_proposal({**data, 'proposal': {**proposal, 'proposalHash': 'invalid'}}),
             'The proposal expired or changed. Ask Coach for a fresh proposal.')
    for outcome, message in [('cancel', 'The complete document renderer is unavailable. Keep your draft and retry.'),
                             ('timeout', 'The complete document renderer is unavailable. Keep your draft and retry.'),
                             ('exit', 'The complete document could not be rendered. Keep your draft and retry; no content was truncated.'),
                             ('poisoned', 'The complete document renderer is unavailable. Keep your draft and retry.'),
                             ('limit', docs.RENDER_LIMITS['PAGE_LIMIT']),
                             ('unknown-code', 'The complete document could not be rendered. Keep your draft and retry; no content was truncated.'),
                             ('revision', 'The renderer returned a different document revision.')]:
        try:
            docs.render_document(document)
        except ValueError as error:
            assert str(error) == message
        else:
            raise AssertionError('Renderer failure was swallowed')
        slot_released()
    # Library thumbnails: one render per document revision, then the cached result.
    outcome = 'success'
    count = len(payloads)
    first = docs.render_request({'document': document, 'image': True})
    assert docs.render_request({'document': document, 'image': True}) is first and len(payloads) == count + 1, 'A repeat render must be cached'
    rejected(lambda: docs.render_request({'document': {**document, 'sha256': '0' * 64}, 'image': True}), 'The document snapshot changed. Capture it again.')
tracemalloc.stop()
print(json.dumps({'documentBytes': raw_size, 'liveDecodedBytesDuringWorker': measurements,
                  'contracts': 'output, validation, signature, mapping, cancellation, timeout, slots, privacy unchanged'}))
if '--baseline' not in sys.argv:
    assert max(measurements) < 1024, 'Unused decoded DOCX bytes overlap the browser render budget'
