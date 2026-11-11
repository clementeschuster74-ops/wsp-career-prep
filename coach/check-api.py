"""Running gateway: Coach framing and endpoint boundaries, including GPT-Live voice; no provider request."""
from http.client import HTTPConnection
from contextlib import closing
import os
import sys
from urllib.parse import urlsplit

ORIGIN = urlsplit(os.environ.get('WSP_WORKSPACE_ORIGIN', ''))
if ORIGIN.hostname not in ('localhost', '127.0.0.1', '::1'):
    sys.exit('Set WSP_WORKSPACE_ORIGIN to a running local workspace, e.g. http://127.0.0.1:<spare port>')


def request(path, headers=None, body=None):
    with closing(HTTPConnection(ORIGIN.hostname, ORIGIN.port, timeout=15)) as connection:
        connection.request('POST' if body is not None else 'GET', path, body, headers or {})
        response = connection.getresponse()
        return response.status, dict(response.getheaders()), response.read()


if __name__ == '__main__':
    status, headers, html = request('/coach/')
    assert status == 200
    assert "frame-ancestors 'self'" in headers['Content-Security-Policy']
    assert request('/coach-api/books/%2e%2e/coach')[0] == 403
    assert request('/coach-api/unknown')[0] == 404
    assert request('/coach-api/voice-token', {'Content-Type': 'application/json'}, '{}')[0] == 404
    for path in ('/coach-api/live/session', '/coach-api/live/delegate'):
        for headers in [{'Origin': 'https://untrusted.example'}, {'Host': 'untrusted.example'}]:
            assert request(path, {**headers, 'Content-Type': 'application/json'}, '{}')[0] == 403
        assert request(path, {'Content-Type': 'application/json'}, '[]')[0] == 400
    assert request('/coach-api/live/delegate', {'Content-Type': 'application/json'}, '{"transcript":[{"role":"system","text":"x"}]}')[0] == 400
    print('PASS: Coach framing, namespaced endpoint rejection, encoded traversal, retired Gemini token route, and GPT-Live Host/Origin and input rejection. No provider requests.')
