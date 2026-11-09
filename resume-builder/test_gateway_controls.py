"""Offline gateway admission and lifecycle regressions; every listener uses port zero."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from http.client import HTTPConnection
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Event, Lock, Thread
from unittest.mock import patch
import base64
import io
import json
import os
import random
import signal
import socket
import subprocess
import sys
import time
import unittest

import live_voice
from server import GatewayControls, Handler, WorkspaceHTTPServer, body_limit, paid_route, trusted_ip


@contextmanager
def listener(environment=None, handler=Handler, origin='https://career.example'):
    server = WorkspaceHTTPServer(('127.0.0.1', 0), handler, environment=environment or {})
    server.public_origin, server.credentials = origin, None
    server.backend_port = server.coach_port = server.interview_port = 1  # Never a real service.
    thread = Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield server
    finally:
        server.shutdown()
        server.server_close()
        thread.join()


def call(server, path='/api/drill', body=b'{}', headers=None):
    connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
    try:
        try:
            connection.request('POST', path, body=body, headers={
                'Host': 'career.example', 'Origin': 'https://career.example',
                'Content-Type': 'application/json', **(headers or {})})
        except (BrokenPipeError, ConnectionResetError):
            pass  # Early admission can reject before the body finishes; still require its response.

        response = connection.getresponse()
        return response.status, dict(response.getheaders()), response.read()
    finally:
        connection.close()


class EchoHandler(Handler):
    def proxy(self, port=None, path=None):
        self.respond(200, b'{"ok":true}')


class AdmissionTests(unittest.TestCase):
    def test_invalid_configuration_does_not_echo_values(self):
        for name in ('AI_DAILY_BUDGET', 'WSP_TRUSTED_PROXY_CIDRS'):
            with self.assertRaises(ValueError) as error:
                GatewayControls({name: 'synthetic-sensitive-value'})
            self.assertNotIn('synthetic-sensitive-value', str(error.exception))

    def test_concurrent_admission_never_overspends_either_limit(self):
        for seed in range(12):
            rng = random.Random(seed)
            budget, cap = rng.randint(1, 50), rng.randint(1, 50)
            controls = GatewayControls({'AI_DAILY_BUDGET': str(budget), 'AI_IP_CALLS_PER_10MIN': str(cap)}, clock=lambda: 0, wall=lambda: 0)
            with ThreadPoolExecutor(max_workers=16) as workers:
                statuses = list(workers.map(lambda _: controls.admit('203.0.113.1', 1, hosted=True)[0], range(80)))
            self.assertEqual(statuses.count(200), min(budget, cap))
            self.assertLessEqual(controls.spent, budget)

    def test_budget_check_and_spend_are_atomic_under_contention(self):
        class SlowWeight(int):  # Runs for `spent + weight` and `spent += weight`, between reading and storing spent.
            def __radd__(self, other):
                time.sleep(.002)  # Forces a thread switch inside the check-and-spend.
                return int(other) + int(self)
        class YieldingLock:  # Switches threads at every release, so a check and a spend under separate locks interleave.
            def __init__(self):
                self.lock = Lock()
            def __enter__(self):
                self.lock.acquire()
            def __exit__(self, *_):
                self.lock.release()
                time.sleep(.001)
        controls = GatewayControls({'AI_DAILY_BUDGET': '5'}, clock=lambda: 0, wall=lambda: 0)
        controls.lock = YieldingLock()
        with ThreadPoolExecutor(max_workers=16) as workers:
            statuses = list(workers.map(lambda i: controls.admit(f'198.51.100.{i}', SlowWeight(1), hosted=True)[0], range(32)))
        self.assertEqual(statuses.count(200), 5)
        self.assertEqual(controls.spent, 5)

    def test_refill_day_rollover_owner_and_local_are_separate_from_kill(self):
        now = [0]
        controls = GatewayControls({'AI_DAILY_BUDGET': '2', 'AI_IP_CALLS_PER_10MIN': '1', 'WSP_OWNER_KEY': 'synthetic-owner'}, clock=lambda: now[0], wall=lambda: now[0])
        self.assertEqual(controls.admit('a', 2, hosted=True)[0], 200)
        self.assertEqual(controls.admit('a', 1, hosted=True)[0], 429)
        self.assertEqual(controls.admit('b', 1, hosted=True)[0], 503)
        self.assertEqual(controls.admit('a', 50, hosted=True, owner='synthetic-owner')[0], 200)
        self.assertEqual(controls.admit('a', 50, hosted=False)[0], 200)
        now[0] = 86400
        self.assertEqual(controls.admit('a', 2, hosted=True)[0], 200)
        controls.disabled = True
        self.assertEqual(controls.admit('a', 1, hosted=True, owner='synthetic-owner')[0], 503)
        self.assertEqual(controls.admit('a', 1, hosted=False)[0], 503)

    def test_kill_switch_accepts_the_provider_guard_values(self):
        for value, disabled in [('1', True), ('true', True), (' YES ', True), (None, False), ('0', False), ('false', False)]:
            environment = {} if value is None else {'AI_DISABLED': value}
            self.assertEqual(GatewayControls(environment).admit('203.0.113.1', 1, hosted=True)[0], 503 if disabled else 200, value)
            with self.assertRaises(live_voice.VoiceError) as caught:
                live_voice.start_session('offer', environment)  # Without a key, only the kill switch answers FAILED.
            self.assertEqual(caught.exception.message == live_voice.FAILED, disabled, value)

    def test_untrusted_and_malformed_forwarding_cannot_choose_the_bucket(self):
        networks = GatewayControls({'WSP_TRUSTED_PROXY_CIDRS': '10.0.0.0/8,127.0.0.1/32'}).trusted_proxies
        self.assertEqual(trusted_ip('203.0.113.7', '1.1.1.1', networks), '203.0.113.7')
        self.assertEqual(trusted_ip('10.0.0.2', '1.1.1.1, 203.0.113.7', networks), '203.0.113.7')
        self.assertEqual(trusted_ip('10.0.0.2', '203.0.113.7, 10.0.0.1', networks), '203.0.113.7')
        self.assertEqual(trusted_ip('10.0.0.2', 'garbage, 10.0.0.1', networks), '10.0.0.2')
        self.assertEqual(trusted_ip('::ffff:203.0.113.7', '', networks), '203.0.113.7')

    def test_render_counts_each_visitor_by_cloudflare_address_which_forwarding_cannot_change(self):
        with listener({'RENDER': 'true', 'AI_IP_DAILY_UNITS': '2'}, EchoHandler) as server:
            one = {'CF-Connecting-IP': '203.0.113.7'}
            self.assertEqual([call(server, headers=one)[0] for _ in range(2)], [200, 200])
            self.assertEqual(call(server, headers={**one, 'X-Forwarded-For': '198.51.100.9'})[0], 429)
            self.assertEqual(call(server, headers={'CF-Connecting-IP': '203.0.113.8'})[0], 200)
            # Addresses in one IPv6 /64 are one visitor.
            six = [call(server, headers={'CF-Connecting-IP': f'2001:db8::{n}'})[0] for n in range(1, 4)]
            self.assertEqual(six, [200, 200, 429])
            # Without Cloudflare's address everyone shares the proxy's, so no per-visitor cap applies.
            self.assertEqual([call(server)[0] for _ in range(3)], [200] * 3)
        with listener({'AI_IP_DAILY_UNITS': '2'}, EchoHandler) as server:  # Off Render the header is anyone's.
            self.assertEqual([call(server, headers=one)[0] for _ in range(3)], [200] * 3)

    def test_bucket_memory_is_bounded_without_refilling_evicted_abusers(self):
        controls = GatewayControls({'AI_IP_CALLS_PER_10MIN': '1'}, clock=lambda: 0, wall=lambda: 0)
        for i in range(controls.MAX_BUCKETS):
            controls.admit(str(i), 0, hosted=True)
        self.assertEqual(controls.admit('new', 0, hosted=True)[0], 503)
        self.assertEqual(controls.admit('0', 0, hosted=True)[0], 429)
        self.assertEqual(len(controls.buckets), controls.MAX_BUCKETS)

    def test_paid_route_inventory_keeps_non_ai_operations_available(self):
        expected = ['/api/drill', '/api/session', '/api/interview', '/api/plan', '/api/plan/next', '/api/voice',
                    '/coach-api/coach', '/coach-api/coach/title', '/coach-api/coach/note-cleanup', '/coach-api/coach/passage-summary',
                    '/coach-api/study-playlists/generate', '/coach-api/live/session', '/coach-api/live/delegate',
                    '/api/coach', '/api/coach-run/start', '/api/coach-run/step', '/api/docs/coach', '/api/chat-title',
                    '/api/quality-review', '/api/tailor', '/api/proposals', '/api/intake-proposals', '/api/ai/connection', '/api/voice/transcribe']
        for route in expected:
            self.assertIsNotNone(paid_route(route, b'{}'), route)
        self.assertIsNotNone(paid_route('/api/import', b'{"text":"synthetic"}'))
        self.assertIsNone(paid_route('/api/import', b'{"file":"synthetic"}'))
        self.assertIsNotNone(paid_route('/api/job-watch', b'{"action":"check"}'))
        for route, body in [('/api/job-watch', b'{"action":"status"}'), ('/api/coach-run/cancel', b'{}'), ('/api/docs/pdf', b'{}')]:
            self.assertIsNone(paid_route(route, body))
        self.assertGreaterEqual(body_limit('/api/docs/coach'), 21 * 1024 * 1024)
        self.assertGreaterEqual(body_limit('/api/voice/transcribe'), 6 * 1024 * 1024)
        self.assertEqual(body_limit('/api/drill'), 1024 * 1024)

    def test_burst_owner_kill_request_id_and_redacted_log(self):
        output = io.StringIO()
        with patch('sys.stdout', output), listener({'AI_IP_CALLS_PER_10MIN': '1', 'WSP_OWNER_KEY': 'synthetic-owner'}, EchoHandler) as server:
            self.assertEqual(call(server)[0], 200)
            status, headers, body = call(server, headers={'X-Forwarded-For': '1.2.3.4', 'X-WSP-Owner': 'wrong'})
            self.assertEqual(status, 429)
            self.assertEqual(json.loads(body)['requestId'], headers['X-Request-Id'])
            self.assertGreater(int(headers['Retry-After']), 0)
            self.assertEqual(call(server, headers={'X-WSP-Owner': 'synthetic-owner'})[0], 200)
            server.controls.disabled = True
            self.assertEqual(call(server, headers={'X-WSP-Owner': 'synthetic-owner'})[0], 503)
        self.assertNotIn('synthetic-owner', output.getvalue())
        self.assertNotIn('wrong', output.getvalue())
        for line in output.getvalue().splitlines():
            self.assertEqual(set(json.loads(line)), {'id', 'route', 'status', 'ms', 'provider', 'inputTokens', 'outputTokens'})

    def test_oversized_request_rejected_without_reading_body_owner_cannot_bypass(self):
        with listener({'WSP_OWNER_KEY': 'synthetic-owner'}, EchoHandler) as server:
            status, _, body = call(server, headers={'Content-Length': str(1024 * 1024 + 1), 'X-WSP-Owner': 'synthetic-owner'})
            self.assertEqual(status, 413)
            self.assertIn('requestId', json.loads(body))
            self.assertEqual(call(server, headers={'Transfer-Encoding': 'chunked'})[0], 400)

    def test_internal_budget_requires_loopback_host_origin_and_private_token(self):
        with listener({'WSP_INTERNAL_AI_TOKEN': 'synthetic-internal', 'AI_DAILY_BUDGET': '2'}, EchoHandler) as server:
            path = '/_internal/ai-admission'
            body = b'{"operation":"job-search"}'
            self.assertEqual(call(server, path, body, {'X-WSP-Internal': 'synthetic-internal'})[0], 403)
            origin = f'http://127.0.0.1:{server.server_port}'
            headers = {'Host': origin.removeprefix('http://'), 'Origin': origin, 'X-WSP-Internal': 'synthetic-internal'}
            self.assertEqual(call(server, path, body, dict(headers, **{'X-WSP-Internal': 'wrong'}))[0], 403)
            self.assertEqual(call(server, path, body, headers)[0], 200)
            self.assertEqual(call(server, path, body, headers)[0], 503)
            self.assertEqual(call(server, path, body, dict(headers, **{'Content-Length': '1025'}))[0], 413)

    def test_job_refreshes_are_limited_per_visitor_and_the_shared_watch_is_read_only_hosted(self):
        with listener({'RENDER': 'true'}, EchoHandler) as server:
            one, refresh = {'CF-Connecting-IP': '203.0.113.7'}, b'{"refresh":true}'
            self.assertEqual([call(server, '/api/jobs', refresh, one)[0] for _ in range(7)], [200] * 6 + [429])
            self.assertEqual(call(server, '/api/jobs', b'{"refresh":false}', one)[0], 200)  # Reading the cache stays free.
            self.assertEqual(call(server, '/api/jobs', refresh, {'CF-Connecting-IP': '203.0.113.8'})[0], 200)
            self.assertEqual(call(server, '/api/job-watch', b'{"action":"status"}', one)[0], 200)
            for action in (b'{"action":"acknowledge"}', b'{"action":"configure","enabled":false}', b'not json'):
                self.assertEqual(call(server, '/api/job-watch', action, one)[0], 403)

    def test_the_resume_engine_gets_a_hashed_visitor_never_one_the_browser_sends(self):
        from unittest.mock import Mock
        upstream = Mock()
        response = upstream.getresponse.return_value
        response.status, response.getheaders.return_value = 200, [('Content-Type', 'application/json')]
        response.read1.side_effect = [b'{}', b'', b'{}', b'']
        with listener({'RENDER': 'true'}) as server, patch('server.HTTPConnection', return_value=upstream):
            call(server, '/api/coach-run/cancel', headers={'CF-Connecting-IP': '203.0.113.7', 'X-WSP-Visitor': 'f' * 32})
            sent = upstream.request.call_args.kwargs['headers']
            self.assertRegex(sent['X-WSP-Visitor'], r'^[0-9a-f]{32}$')
            self.assertNotEqual(sent['X-WSP-Visitor'], 'f' * 32)
            self.assertNotIn('203.0.113.7', json.dumps(sent))
            call(server, '/api/coach-run/cancel', headers={'X-WSP-Visitor': 'f' * 32})  # No visitor address: none sent.
            self.assertNotIn('X-WSP-Visitor', upstream.request.call_args.kwargs['headers'])

    def test_body_caps_preserve_resume_contract_and_proxy_headers(self):
        self.assertGreaterEqual(body_limit('/api/coach'), 26_990_508)
        self.assertGreaterEqual(body_limit('/api/validate-backup'), 26_990_508)
        from unittest.mock import Mock
        upstream = Mock()
        response = upstream.getresponse.return_value
        response.status, response.getheaders.return_value = 200, [('Content-Type', 'application/json')]
        response.read1.side_effect = [b'{}', b'']
        with listener() as server, patch('server.HTTPConnection', return_value=upstream):
            status, headers, _ = call(server, '/coach-api/study-playlists/status', headers={'Idempotency-Key': 'synthetic-id', 'X-WSP-Owner': 'untrusted', 'X-Request-Id': 'untrusted'})
        self.assertEqual(status, 200)
        sent = upstream.request.call_args.kwargs['headers']
        self.assertEqual(sent['Idempotency-Key'], 'synthetic-id')
        self.assertEqual(sent['X-Request-Id'], headers['X-Request-Id'])
        self.assertNotEqual(sent['X-Request-Id'], 'untrusted')
        self.assertNotIn('X-WSP-Owner', sent)

    def test_owner_cannot_bypass_active_ai_limit(self):
        with listener({'WSP_MAX_AI_REQUESTS': '1', 'WSP_OWNER_KEY': 'synthetic-owner'}, EchoHandler) as server:
            self.assertTrue(server.controls.ai_slots.acquire(blocking=False))
            try:
                self.assertEqual(call(server, headers={'X-WSP-Owner': 'synthetic-owner'})[0], 503)
            finally:
                server.controls.ai_slots.release()
            self.assertEqual(call(server, headers={'X-WSP-Owner': 'synthetic-owner'})[0], 200)

    def test_large_body_is_forwarded_without_rebuilding_an_in_memory_copy(self):
        from unittest.mock import Mock
        import hashlib
        body = b'{"backup":"' + b'x' * (2 * 1024 * 1024) + b'"}'
        seen = []
        upstream = Mock()
        def forward(*args, **kwargs):
            source = kwargs['body']
            self.assertTrue(hasattr(source, 'read'))
            digest = hashlib.sha256()
            while chunk := source.read(65536):
                digest.update(chunk)
            seen.append((source, digest.hexdigest(), kwargs['headers']['Content-Length']))
        upstream.request.side_effect = forward
        response = upstream.getresponse.return_value
        response.status, response.getheaders.return_value = 200, [('Content-Type', 'application/json')]
        response.read1.side_effect = [b'{}', b'']
        with listener() as server, patch('server.HTTPConnection', return_value=upstream):
            self.assertEqual(call(server, '/api/validate-backup', body)[0], 200)
        self.assertEqual(seen[0][1:], (hashlib.sha256(body).hexdigest(), str(len(body))))
        self.assertTrue(seen[0][0].closed)

    def test_a_trickled_body_releases_its_slot(self):
        with patch('server.BODY_GRACE', .3), listener({}, EchoHandler) as server:
            with socket.create_connection(('127.0.0.1', server.server_port), timeout=3) as slow:
                slow.sendall(b'POST /api/drill HTTP/1.1\r\nHost: career.example\r\nOrigin: https://career.example\r\n'
                             b'Content-Type: application/json\r\nContent-Length: 100\r\n\r\n')
                started = time.monotonic()
                try:
                    for _ in range(8):  # One byte at a time, each well inside the socket timeout.
                        slow.sendall(b' ')
                        time.sleep(.1)
                except OSError:
                    pass  # The gateway answered and closed before the trickle ended.
                self.assertIn(b' 408 ', slow.recv(200))
                self.assertLess(time.monotonic() - started, 3)
            self.assertEqual(call(server)[0], 200)  # The slot came back.

    def test_unbounded_length_and_deep_json_are_client_errors(self):
        with listener({}, EchoHandler) as server:
            self.assertEqual(call(server, headers={'Content-Length': '1' * 5000})[0], 400)
            body = b'{"text":' + b'[' * 10000 + b'0' + b']' * 10000 + b'}'
            # How deep json.loads goes before RecursionError depends on the Python version (3.12: about 1,000;
            # 3.14: about a million), so the interpreter's error is stood in for; the gateway must turn it into a 400.
            with patch('server.json.loads', side_effect=RecursionError):
                self.assertEqual(call(server, '/api/import', body)[0], 400)
            # Whatever the interpreter allows, a body of nothing but brackets is refused before any parser sees it.
            self.assertEqual(call(server, '/api/import', b'[' * 600_000)[0], 400)

    def test_refused_requests_do_not_spend_the_shared_allowance(self):
        # One address hammering sign-in used to fill the shared 100 and lock the owner out from another one.
        password = 'synthetic-owner-password'
        with listener({'RENDER': 'true', 'WSP_OWNER_PASSWORD': password}, EchoHandler) as server:
            wrong = json.dumps({'password': 'wrong'}).encode()
            codes = [call(server, '/api/owner/sign-in', wrong, {'CF-Connecting-IP': '203.0.113.9'})[0] for _ in range(120)]
            self.assertEqual((codes.count(401), codes.count(429)), (5, 115))
            right = json.dumps({'password': password}).encode()
            self.assertEqual(call(server, '/api/owner/sign-in', right, {'CF-Connecting-IP': '198.51.100.7'})[0], 200)

    def test_a_trickled_upload_releases_the_upload_slot(self):
        body = b'{"a":"' + b'x' * (2 * 1024 * 1024) + b'"}'
        with patch('server.BODY_LARGE_GRACE', .3), listener({}, EchoHandler) as server:
            with socket.create_connection(('127.0.0.1', server.server_port), timeout=3) as slow:
                slow.sendall(b'POST /api/validate-backup HTTP/1.1\r\nHost: career.example\r\nOrigin: https://career.example\r\n'
                             b'Content-Type: application/json\r\nContent-Length: ' + str(len(body)).encode() + b'\r\n\r\n')
                started = time.monotonic()
                try:
                    for _ in range(8):  # A byte every 0.1 s: far under the 16 KiB/s a big upload must keep to.
                        slow.sendall(b' ')
                        time.sleep(.1)
                except OSError:
                    pass
                self.assertIn(b' 408 ', slow.recv(200))
                self.assertLess(time.monotonic() - started, 3)
            self.assertEqual(call(server, '/api/validate-backup', body)[0], 200)  # The one big-upload slot came back.

    def test_an_address_that_keeps_trickling_uploads_waits(self):
        # Reconnecting every grace period would otherwise keep the one big-upload slot from everyone.
        body = b'{"a":"' + b'x' * (2 * 1024 * 1024) + b'"}'
        def trickle(server, address):
            with socket.create_connection(('127.0.0.1', server.server_port), timeout=3) as slow:
                slow.sendall(b'POST /api/validate-backup HTTP/1.1\r\nHost: career.example\r\nOrigin: https://career.example\r\n'
                             b'CF-Connecting-IP: ' + address + b'\r\nContent-Type: application/json\r\n'
                             b'Content-Length: ' + str(len(body)).encode() + b'\r\n\r\n')
                try:
                    for _ in range(8):
                        slow.sendall(b' ')
                        time.sleep(.1)
                except OSError:
                    pass
                return slow.recv(200)
        with patch('server.BODY_LARGE_GRACE', .3), listener({'RENDER': 'true'}, EchoHandler) as server:
            self.assertEqual([b' 408 ' in trickle(server, b'203.0.113.9') for _ in range(2)], [True, True])
            status, headers, _ = call(server, '/api/validate-backup', body, {'CF-Connecting-IP': '203.0.113.9'})
            self.assertEqual((status, headers.get('Retry-After')), (429, '600'))  # The real wait, not a retry each second.
            self.assertEqual(call(server, '/api/validate-backup', body, {'CF-Connecting-IP': '198.51.100.7'})[0], 200)

    def test_a_refused_request_spends_no_share_at_all(self):
        from types import SimpleNamespace
        fake = SimpleNamespace(server=SimpleNamespace(windows={}, controls=SimpleNamespace(lock=Lock())))
        limited = lambda key: Handler.limited(fake, 'kind', key, 5, 1)
        self.assertEqual([limited('a'), limited('b')], [False, True])  # 'a' used the shared one up.
        self.assertNotIn('b', fake.server.windows['kind'])  # 'b' kept all five of its own.

    def test_a_large_import_is_metered_without_costly_parsing(self):
        # Parsing 30 MB of brackets cost the gateway 650 MB, so a large body is parsed only when it is a few fields
        # (a file upload: one base64 string). A pasted text padded past the limit is still metered as AI.
        upload = b'{"name":"resume.pdf","type":"application/pdf","content":"' + b'QUJD' * (80 * 1024) + b'"}'
        padded = b'{"text":"a pasted resume","pad":"' + b'x' * (300 * 1024) + b'"}'
        self.assertIsNone(paid_route('/api/import', upload))
        self.assertEqual(paid_route('/api/import', padded), (8, 'resume-ai'))
        self.assertEqual(paid_route('/api/import', b'{"text":"a pasted resume"}'), (8, 'resume-ai'))
        with patch('server.json.loads', side_effect=AssertionError('parsed')):
            self.assertEqual(paid_route('/api/import', b'{"text":"' + b'x,' * (150 * 1024) + b'"}'), (8, 'resume-ai'))
        with listener({'RENDER': 'true', 'AI_IP_DAILY_UNITS': '7'}, EchoHandler) as server:
            visitor = {'CF-Connecting-IP': '203.0.113.7'}
            self.assertEqual(call(server, '/api/import', padded, visitor)[0], 429)  # 8 units: over this visitor's 7.
            self.assertEqual(call(server, '/api/import', upload, visitor)[0], 200)

    def test_wrong_workspace_passwords_are_slowed_and_the_right_one_waits(self):
        with listener({}, EchoHandler) as server:
            server.credentials = b'owner:synthetic-password'
            wrong = {'Authorization': 'Basic ' + base64.b64encode(b'owner:guess').decode()}
            right = {'Authorization': 'Basic ' + base64.b64encode(b'owner:synthetic-password').decode()}
            self.assertEqual(call(server, headers=right)[0], 200)  # A right password is never counted.
            self.assertEqual([call(server, headers=wrong)[0] for _ in range(10)], [401] * 10)
            self.assertEqual(call(server, headers=wrong)[0], 429)
            self.assertEqual(call(server, headers=right)[0], 429)  # Even the right one, until 10 minutes pass.

    def test_responses_name_no_python_and_children_cannot_set_cookies(self):
        from unittest.mock import Mock
        upstream = Mock()
        response = upstream.getresponse.return_value
        response.status, response.getheaders.return_value = 200, [('Set-Cookie', 'a=b'), ('Content-Type', 'application/json')]
        response.read1.side_effect = [b'{}', b'']
        with listener() as server, patch('server.HTTPConnection', return_value=upstream):
            status, headers, _ = call(server, '/api/validate-backup', b'{}')
        self.assertEqual(status, 200)
        self.assertNotIn('Set-Cookie', headers)
        self.assertNotIn('Python', headers['Server'])

    def test_build_metadata_and_wrong_methods(self):
        with listener({}, EchoHandler, origin='') as server:
            local = {'Host': f'127.0.0.1:{server.server_port}'}
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            try:
                connection.request('GET', '/.vite/manifest.json', headers=local)
                response = connection.getresponse()
                response.read()
                self.assertEqual(response.status, 404)
                connection.close()
                connection.request('GET', '/api/voice', headers=local)
                response = connection.getresponse()
                response.read()
                self.assertEqual(response.status, 405)
            finally:
                connection.close()

    def test_version_reaches_interview_and_missing_chunk_is_404(self):
        with listener({}, EchoHandler, origin='') as server:
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            try:
                connection.request('GET', '/version')
                response = connection.getresponse()
                self.assertEqual((response.status, response.read()), (200, b'{"ok":true}'))
                connection.request('GET', '/assets/not-a-deployed-chunk.js')
                response = connection.getresponse()
                self.assertEqual(response.status, 404)
                response.read()
            finally:
                connection.close()

    def test_proxy_holds_until_its_child_is_ready(self):
        from unittest.mock import Mock
        waiting = Event()
        class Readiness(Event):
            def wait(self, timeout=None):
                waiting.set()
                return super().wait(timeout)
        upstream = Mock()
        response = upstream.getresponse.return_value
        response.status, response.getheaders.return_value = 200, []
        response.read1.side_effect = [b'{}', b'']
        with listener() as server, patch('server.HTTPConnection', return_value=upstream), ThreadPoolExecutor(max_workers=1) as worker:
            server.readiness[1] = ready = Readiness()
            pending = worker.submit(call, server)
            self.assertTrue(waiting.wait(1))
            upstream.request.assert_not_called()
            ready.set()
            self.assertEqual(pending.result()[0], 200)
            upstream.request.assert_called_once()

    def test_thread_cap_rejects_excess_without_spawning_more_handlers(self):
        entered, finish = Event(), Event()
        class Waiting(Handler):
            def proxy(self, port=None, path=None):
                entered.set()
                finish.wait(5)
                self.respond(200, b'{}')
        with patch.object(WorkspaceHTTPServer, 'max_connections', 1), listener({}, Waiting) as server, ThreadPoolExecutor(max_workers=1) as worker:
            pending = worker.submit(call, server)
            self.assertTrue(entered.wait(1))
            self.assertEqual(call(server)[0], 503)
            self.assertEqual(len(server.active_sockets), 1)
            finish.set()
            self.assertEqual(pending.result()[0], 200)

    def test_idle_connections_and_busy_proxies_never_block_static_files(self):
        entered, finish = Event(), Event()
        class Waiting(Handler):
            def proxy(self, port=None, path=None):
                entered.set()
                finish.wait(5)
                self.respond(200, b'{}')
        def get(server, path):
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            try:
                connection.request('GET', path)
                response = connection.getresponse()
                return response.status, response.read()
            finally:
                connection.close()
        with listener({'WSP_MAX_REQUESTS': '1'}, Waiting, origin='') as server, ThreadPoolExecutor(max_workers=1) as worker:
            idle = [socket.create_connection(('127.0.0.1', server.server_port)) for _ in range(3)]
            try:
                self.assertEqual(get(server, '/assets/not-a-deployed-chunk.js')[0], 404)  # Idle sockets hold no slot.
                for path in ('/version', '/fonts/x', '/coach-api/coach'):
                    entered.clear(), finish.clear()
                    pending = worker.submit(get, server, path)
                    self.assertTrue(entered.wait(1), path)
                    self.assertEqual(get(server, '/assets/not-a-deployed-chunk.js')[0], 404)  # A busy proxy blocks no static file.
                    status, body = get(server, '/version')
                    self.assertEqual((status, json.loads(body)['error']), (503, 'ai_unavailable'), path)  # The proxied cap still holds.
                    finish.set()
                    self.assertEqual(pending.result()[0], 200, path)
                # A stalled body on any path holds a slot, so no more than WSP_MAX_REQUESTS bodies are buffered.
                port = server.server_port
                stalled = socket.create_connection(('127.0.0.1', port))
                idle.append(stalled)
                stalled.sendall(f'POST /not-an-endpoint HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nOrigin: http://127.0.0.1:{port}\r\n'
                                'Content-Type: application/json\r\nContent-Length: 100\r\n\r\n{'.encode())
                deadline = time.monotonic() + 2
                while server.slots._value and time.monotonic() < deadline:
                    time.sleep(.01)
                status, body = get(server, '/version')
                self.assertEqual((status, json.loads(body)['error']), (503, 'ai_unavailable'))
                self.assertEqual(get(server, '/assets/not-a-deployed-chunk.js')[0], 404)
                stalled.close()
                self.assertEqual(get(server, '/version')[0], 200)  # Every slot came back.
            finally:
                finish.set()
                for connection in idle:
                    connection.close()

    def test_readiness_wait_and_drain_are_bounded(self):
        with listener({'WSP_READY_TIMEOUT': '0'}, EchoHandler) as server:
            event = Event()
            server.readiness[1] = event
            self.assertEqual(server.wait_ready(1), False)
            event.set()
            self.assertEqual(server.wait_ready(1), True)
            server.drain(timeout=0)
            self.assertEqual(server.wait_ready(1), False)
            self.assertEqual(call(server)[0], 503)

    def test_active_request_finishes_during_drain_new_request_is_rejected(self):
        entered, finish = Event(), Event()
        class Waiting(Handler):
            def proxy(self, port=None, path=None):
                entered.set()
                finish.wait(10)
                self.respond(200, b'{}')
        with listener({}, Waiting) as server, ThreadPoolExecutor(max_workers=2) as workers:
            pending = workers.submit(call, server)
            self.assertTrue(entered.wait(5))
            drain = workers.submit(server.drain, 10)
            self.assertTrue(server.draining.wait(5))
            try:
                self.assertEqual(call(server)[0], 503)
            except ConnectionError:
                pass  # The refusal closes with the client's request unread, which can reset instead of reply.
            finish.set()
            self.assertEqual(pending.result()[0], 200)
            drain.result()
            self.assertFalse(server.active_sockets)

    def test_path_parameters_cannot_dodge_paid_admission(self):
        # The Resume engine routes urlparse(path).path, which drops ';x', so /api/coach;x would run the paid handler.
        with listener({'AI_IP_CALLS_PER_10MIN': '1'}, EchoHandler) as server:
            self.assertEqual(call(server, '/api/coach')[0], 200)
            for path in ('/api/coach;x', '/api/coach%3Bx', '/api/tailor;', '/api/coach-run/start;a', '/coach-api/coach;x'):
                self.assertEqual(call(server, path)[0], 404, path)
            self.assertEqual(call(server, '/api/coach')[0], 429)

    def test_idle_sockets_at_the_cap_yield_to_new_requests(self):
        def get(path):
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            try:
                connection.request('GET', path)
                response = connection.getresponse()
                return response.status, response.read()
            finally:
                connection.close()
        # Silent sockets, and slow ones that send a request line and then trickle headers, both count as idle.
        for sent in (b'', b'GET / HTTP/1.0\r\nX-Slow: 1\r\n'):
            with self.subTest(sent=sent), patch.object(WorkspaceHTTPServer, 'max_connections', 2), listener({}, origin='') as server:
                idle = [socket.create_connection(('127.0.0.1', server.server_port)) for _ in range(2)]
                try:
                    for connection in idle:
                        connection.sendall(sent)
                    deadline = time.monotonic() + 2
                    while len(server.active_sockets) < 2 and time.monotonic() < deadline:
                        time.sleep(.01)
                    self.assertEqual(len(server.active_sockets), 2)
                    time.sleep(.1)  # Let the handlers read what was sent.
                    self.assertEqual(get('/assets/not-a-deployed-chunk.js')[0], 404)  # Not 503: an idle socket made room.
                    closed = 0
                    for connection in idle:
                        connection.settimeout(.5)
                        try:
                            closed += connection.recv(1) == b''
                        except socket.timeout:  # TimeoutError only from 3.10
                            pass  # Still open.
                    self.assertEqual(closed, 1)  # Exactly one idle socket was closed for it.
                finally:
                    for connection in idle:
                        connection.close()

    def test_closing_for_room_takes_the_socket_idle_longest(self):
        # A connection accepted a moment ago, which has not sent its request yet, is not closed while older idle ones remain.
        def accepted(client):
            with server.active:
                return client.getsockname() in {s.getpeername() for s in server.active_sockets}
        def wait(condition):
            deadline = time.monotonic() + 2
            while not condition() and time.monotonic() < deadline:
                time.sleep(.01)
            return condition()
        def closed(client):
            client.settimeout(.3)
            try:
                return client.recv(1) == b''
            except socket.timeout:  # TimeoutError only from 3.10
                return False  # Still open.
        with patch.object(WorkspaceHTTPServer, 'max_connections', 6), listener({}, origin='') as server:
            silent, fresh = [], []
            try:
                for _ in range(6):
                    silent.append(socket.create_connection(('127.0.0.1', server.server_port)))
                    self.assertTrue(wait(lambda: accepted(silent[-1])))
                for _ in range(5):  # Each arrives at the cap while the earlier fresh ones still have sent nothing.
                    fresh.append(socket.create_connection(('127.0.0.1', server.server_port)))
                    self.assertTrue(wait(lambda: accepted(fresh[-1])))
                for client in fresh:
                    client.sendall(f'GET /assets/not-a-deployed-chunk.js HTTP/1.0\r\nHost: 127.0.0.1:{server.server_port}\r\n\r\n'.encode())
                    client.settimeout(3)
                    self.assertTrue(client.recv(64).startswith(b'HTTP/1.0 404'))
                self.assertEqual([closed(client) for client in silent], [True] * 5 + [False])  # Oldest first.
            finally:
                for client in silent + fresh:
                    client.close()

    def test_a_socket_closed_for_room_never_runs_its_request(self):
        routed = []
        class Recording(Handler):
            def route(self, path):
                routed.append(path)
                return super().route(path)
        with patch.object(WorkspaceHTTPServer, 'max_connections', 1), listener({}, Recording, origin='') as server:
            with socket.create_connection(('127.0.0.1', server.server_port)) as partial:
                partial.sendall(b'POST /api/drill HTTP/1.0\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\n')  # Headers unfinished.
                deadline = time.monotonic() + 2
                while len(server.active_sockets) < 1 and time.monotonic() < deadline:
                    time.sleep(.01)
                time.sleep(.1)  # Let its handler start reading the headers.
                connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
                try:
                    connection.request('GET', '/assets/not-a-deployed-chunk.js')
                    self.assertEqual(connection.getresponse().status, 404)
                finally:
                    connection.close()
                partial.settimeout(1)
                self.assertEqual(partial.recv(1), b'')  # Closed for room, with no response.
            deadline = time.monotonic() + 2
            while server.active_sockets and time.monotonic() < deadline:
                time.sleep(.01)
            self.assertEqual(routed, ['/assets/not-a-deployed-chunk.js'])  # The unfinished POST was never routed.

    def test_sigterm_refuses_new_connections_at_once_and_finishes_the_active_request(self):
        # server.py's own entry point (the local launcher's): serve_forever stops at SIGTERM, so a connection that
        # arrives during the drain must be refused now, not held in the listen backlog until the drain ends.
        class Slow(BaseHTTPRequestHandler):
            def do_GET(self):
                time.sleep(1.5)
                self.send_response(200)
                self.send_header('Content-Length', '2')
                self.end_headers()
                self.wfile.write(b'{}')
            def log_message(self, *_):
                pass
        upstream = ThreadingHTTPServer(('127.0.0.1', 0), Slow)
        Thread(target=upstream.serve_forever, daemon=True).start()
        with socket.socket() as probe:
            probe.bind(('127.0.0.1', 0))
            port = probe.getsockname()[1]
        stub = str(upstream.server_port)  # Every child port is the stub, never a real service.
        process = subprocess.Popen([sys.executable, 'server.py', '--port', str(port), '--backend-port', stub, '--coach-port', stub, '--interview-port', stub],
                                   cwd=Path(__file__).parent, env={'PATH': os.environ.get('PATH', ''), 'WSP_DRAIN_TIMEOUT': '5', 'PYTHONDONTWRITEBYTECODE': '1'},
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        def get():
            connection = HTTPConnection('127.0.0.1', port, timeout=10)
            try:
                connection.request('GET', '/api/bootstrap')
                return connection.getresponse().status
            finally:
                connection.close()
        try:
            self.assertIn('WSP workspace:', process.stdout.readline())  # Printed once the listener is bound.
            with ThreadPoolExecutor(max_workers=1) as worker:
                pending = worker.submit(get)
                time.sleep(.3)
                process.send_signal(signal.SIGTERM)
                time.sleep(.3)
                started = time.monotonic()
                with self.assertRaises(ConnectionRefusedError):
                    socket.create_connection(('127.0.0.1', port), timeout=3).close()
                self.assertLess(time.monotonic() - started, 1)
                self.assertEqual(pending.result(), 200)  # The in-flight request still finishes.
            self.assertEqual(process.wait(10), 128 + signal.SIGTERM)
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            process.stdout.close()
            upstream.shutdown()
            upstream.server_close()


if __name__ == '__main__':
    unittest.main()
