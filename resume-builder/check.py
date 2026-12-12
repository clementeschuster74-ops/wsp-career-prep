"""Focused, read-only integration check; start the local services first."""
from http.client import HTTPConnection
from pathlib import Path
import hashlib
import json
import os
import sys
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
ORIGIN = urlsplit(os.environ.get('WSP_WORKSPACE_ORIGIN', ''))
if ORIGIN.hostname not in ('localhost', '127.0.0.1', '::1'):
    sys.exit('Set WSP_WORKSPACE_ORIGIN to a running local workspace, e.g. http://127.0.0.1:<spare port>')


def request(path, headers=None):
    connection = HTTPConnection(ORIGIN.hostname, ORIGIN.port, timeout=20)
    connection.request('GET', path, headers=headers or {})
    response = connection.getresponse()
    result = response.status, dict(response.getheaders()), response.read()
    connection.close()
    return result


if __name__ == '__main__':
    status, headers, _ = request('/resume-builder/')
    assert status == 307  # To the address that names the files as they are now.
    status, headers, html = request(headers['Location'])
    assert status == 200 and b'embedded.mjs' in html
    assert "frame-ancestors 'self'" in headers['Content-Security-Policy']
    assert request('/resume-builder/embedded.mjs')[0] == 200
    assert request('/api/bootstrap', {'Origin': 'https://untrusted.example'})[0] == 403
    assert request('/api/bootstrap', {'Host': 'untrusted.example'})[0] == 403
    assert request('/resume-builder/%2e%2e/server.py')[0] == 403
    status, _, body = request('/api/bootstrap')
    bootstrap = json.loads(body)
    assert status == 200 and len(bootstrap['initialLibrary']['resumes']) == 20
    assert request('/fonts/garamond-regular.ttf')[0] == 200
    manifest = json.loads((ROOT / 'manifest.json').read_text())
    for entry in manifest['files']:
        content = (ROOT / 'app' / entry['path']).read_bytes()
        assert len(content) == entry['bytes'] and hashlib.sha256(content).hexdigest() == entry['sha256'], entry['path']
    print(f"PASS: {len(manifest['files'])} asset hashes, bootstrap, fonts, origin/host/traversal rejection, same-origin framing.")
