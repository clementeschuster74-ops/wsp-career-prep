"""Local gateway boundaries and malformed voice issuer responses; no token mint."""
from http.client import HTTPConnection
from importlib.util import module_from_spec, spec_from_file_location
from io import BytesIO
from contextlib import closing
from pathlib import Path
from types import SimpleNamespace
import json
import os
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
ORIGIN = urlsplit(os.environ.get('WSP_WORKSPACE_ORIGIN', 'http://127.0.0.1:18897'))
spec = spec_from_file_location('gateway', ROOT.parent / 'resume-builder/server.py')
gateway = module_from_spec(spec)
spec.loader.exec_module(gateway)


def request(path, headers=None, body=None):
    with closing(HTTPConnection(ORIGIN.hostname, ORIGIN.port, timeout=15)) as connection:
        connection.request('POST' if body is not None else 'GET', path, body, headers or {})
        response = connection.getresponse()
        return response.status, dict(response.getheaders()), response.read()


class FakeConnection:
    responses = []
    closes = 0
    def __init__(self, *_args, **_kwargs): pass
    def request(self, *_args, **_kwargs): pass
    def getresponse(self):
        value = self.responses.pop(0)
        return SimpleNamespace(status=200, read=lambda: json.dumps(value).encode())
    def close(self): type(self).closes += 1


if __name__ == '__main__':
    status, headers, html = request('/coach/')
    assert status == 200 and b'/coach/voice-bridge.js' in html
    assert "frame-ancestors 'self'" in headers['Content-Security-Policy']
    assert request('/coach-api/books/%2e%2e/coach')[0] == 403
    assert request('/coach-api/unknown')[0] == 404
    for headers in [{'Origin': 'https://untrusted.example'}, {'Host': 'untrusted.example'}]:
        assert request('/coach-api/voice-token', {**headers, 'Content-Type': 'application/json'}, '{}')[0] == 403
    assert request('/coach-api/voice-token', {'Content-Type': 'application/json'}, '{"resume":"private"}')[0] == 400
    gateway.HTTPConnection = FakeConnection
    for values in [[None], [[]], [{'blankResume': None}], [{'blankResume': []}], [{'blankResume': {}}, None], [{'blankResume': {}}, []]]:
        FakeConnection.responses = list(values)
        FakeConnection.closes = 0
        handler = object.__new__(gateway.Handler)
        handler.command = 'POST'
        handler.headers = {'Content-Type': 'application/json', 'Content-Length': '2'}
        handler.rfile = BytesIO(b'{}')
        handler.server = SimpleNamespace(backend_port=18895)
        outcomes = []
        handler.error = lambda status, _message: outcomes.append(status)
        handler.coach_voice_token()
        assert outcomes == [503], values
        assert FakeConnection.closes == len(values)
    print('PASS: Coach framing, namespaced endpoint rejection, encoded traversal, Host/Origin and private-input rejection; malformed issuer shapes return503 and always close connections. No provider requests.')
