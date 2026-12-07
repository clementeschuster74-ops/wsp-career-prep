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
    thread = Thread(target=server.serve_forever, args=(.01,), daemon=True)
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
        except BrokenPipeError:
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
        # A visitor writes the entries before the proxy's own: junk or bulk there changes nothing.
        self.assertEqual(trusted_ip('10.0.0.2', 'garbage, 203.0.113.7', networks), '203.0.113.7')
        self.assertEqual(trusted_ip('10.0.0.2', 'x,' * 40000 + '203.0.113.7, 10.0.0.1', networks), '203.0.113.7')

    def test_a_visitor_behind_a_trusted_proxy_cannot_drop_or_split_their_own_count(self):
        environment = {'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32', 'AI_IP_DAILY_UNITS': '2'}
        def post(server, lines):
            with socket.create_connection(('127.0.0.1', server.server_port), timeout=3) as connection:
                connection.sendall(('POST /api/drill HTTP/1.1\r\nHost: career.example\r\nOrigin: https://career.example\r\n'
                                    'Content-Type: application/json\r\nContent-Length: 2\r\nConnection: close\r\n'
                                    + ''.join(f'X-Forwarded-For: {line}\r\n' for line in lines) + '\r\n{}').encode())
                return int(connection.makefile('rb').readline().split()[1])
        with listener(environment, EchoHandler) as server:
            self.assertEqual([post(server, ['203.0.113.7']) for _ in range(2)], [200, 200])
            # Junk before the proxy's entry, or the visitor's own header line ahead of the proxy's: still them.
            self.assertEqual(post(server, ['not-an-address, 203.0.113.7']), 429)
            self.assertEqual(post(server, ['198.51.100.9', '203.0.113.7']), 429)
            self.assertEqual(post(server, ['203.0.113.7:51234']), 429)  # Some proxies add the visitor's port.
            self.assertEqual(post(server, ['203.0.113.8']), 200)
        with listener(environment, EchoHandler) as server:  # Addresses in one IPv6 /64 are one visitor here too.
            self.assertEqual([post(server, [f'2001:db8:1:2::{n}']) for n in (1, 2, 3)], [200, 200, 429])
            self.assertEqual(post(server, ['[2001:db8:1:2::4]:51234']), 429)
            self.assertEqual(post(server, ['2001:db8:1:3::1']), 200)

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
        # Building a study session is the same path as a tutor's turn, weighed as the heavier call it is.
        self.assertEqual(paid_route('/api/session', b'{"kind":"build","topic":"LBO debt"}'), (12, 'deepseek'))
        self.assertEqual(paid_route('/api/session', b'{"text":"build"}'), (4, 'deepseek'))
        self.assertEqual(paid_route('/api/session', b'not json'), (4, 'deepseek'))

    def test_a_browser_builds_five_sessions_in_ten_minutes_and_tutor_turns_are_not_counted(self):
        browser = lambda n: {'Cookie': f'wsp_visitor={n:032x}'}
        with listener({'AI_IP_DAILY_UNITS': '10000', 'AI_DAILY_BUDGET': '10000'}, EchoHandler) as server:
            build = [call(server, '/api/session', b'{"kind":"build","topic":"LBO debt"}', browser(1))[0] for _ in range(6)]
            self.assertEqual(build, [200] * 5 + [429])
            self.assertEqual(call(server, '/api/session', b'{"text":"hello"}', browser(1))[0], 200)
            self.assertEqual(call(server, '/api/session', b'{"kind":"build","topic":"LBO debt"}', browser(2))[0], 200)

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
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            one, refresh = {'X-Forwarded-For': '203.0.113.7'}, b'{"refresh":true}'
            self.assertEqual([call(server, '/api/jobs', refresh, one)[0] for _ in range(7)], [200] * 6 + [429])
            self.assertEqual(call(server, '/api/jobs', b'{"refresh":false}', one)[0], 200)  # Reading the cache stays free.
            self.assertEqual(call(server, '/api/jobs', refresh, {'X-Forwarded-For': '203.0.113.8'})[0], 200)
            self.assertEqual(call(server, '/api/job-watch', b'{"action":"status"}', one)[0], 200)
            for action in (b'{"action":"acknowledge"}', b'{"action":"configure","enabled":false}', b'not json'):
                self.assertEqual(call(server, '/api/job-watch', action, one)[0], 403)

    def test_the_resume_engine_gets_a_hashed_visitor_never_one_the_browser_sends(self):
        from unittest.mock import Mock
        upstream = Mock()
        response = upstream.getresponse.return_value
        response.status, response.getheaders.return_value = 200, [('Content-Type', 'application/json')]
        response.read1.side_effect = [b'{}', b'', b'{}', b'']
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}) as server, patch('server.HTTPConnection', return_value=upstream):
            call(server, '/api/coach-run/cancel', headers={'X-Forwarded-For': '203.0.113.7', 'X-WSP-Visitor': 'f' * 32})
            sent = upstream.request.call_args.kwargs['headers']
            self.assertRegex(sent['X-WSP-Visitor'], r'^[0-9a-f]{32}$')
            self.assertNotEqual(sent['X-WSP-Visitor'], 'f' * 32)
            self.assertNotIn('203.0.113.7', json.dumps(sent))
            call(server, '/api/coach-run/cancel', headers={'X-WSP-Visitor': 'f' * 32})  # No visitor address: none sent.
            self.assertNotIn('X-WSP-Visitor', upstream.request.call_args.kwargs['headers'])
            # An address stays one visitor there whatever cookies it sends, so made-up ones can't each hold run
            # slots; only without an address is the browser's cookie the visitor, and it is never sent on.
            sent = []
            for n, address in ((1, {'X-Forwarded-For': '203.0.113.7'}), (2, {'X-Forwarded-For': '203.0.113.7'}), (1, {}), (2, {})):
                response.read1.side_effect = [b'{}', b'']
                call(server, '/api/coach-run/cancel', headers={**address, 'Cookie': f'theme=dark; wsp_visitor={n:032x}'})
                sent.append(upstream.request.call_args.kwargs['headers']['X-WSP-Visitor'])
            self.assertEqual((sent[0] == sent[1], len(set(sent))), (True, 3))
            self.assertNotIn(f'{1:032x}', sent)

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

    def assert_upload_slot_free(self, server):
        self.assertTrue(server.controls.upload_slot.acquire(timeout=2))  # The last handler may still be finishing.
        server.controls.upload_slot.release()

    def test_only_the_api_takes_large_bodies(self):
        self.assertEqual(body_limit('/resume-builder/anything'), 1024 * 1024)
        self.assertEqual(body_limit('/api/validate-backup'), 32 * 1024 * 1024)
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            large = {'Content-Length': str(1024 * 1024 + 1), 'X-Forwarded-For': '203.0.113.7'}
            self.assertEqual(call(server, '/resume-builder/anything', headers=large)[0], 413)
            self.assertEqual(server.windows.get('upload-seconds'), None)  # Refused before the budget or the slot.
            self.assert_upload_slot_free(server)

    def slow_upload(self, server, address, parts, length=None):
        """Sends a large body to /api/validate-backup a part every 0.1 s; the gateway's status line."""
        with socket.create_connection(('127.0.0.1', server.server_port), timeout=3) as slow:
            slow.sendall(b'POST /api/validate-backup HTTP/1.1\r\nHost: career.example\r\nOrigin: https://career.example\r\n'
                         b'X-Forwarded-For: %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n'
                         % (address.encode(), length or sum(map(len, parts))))
            try:
                for part in parts:
                    slow.sendall(part)
                    time.sleep(.1)
            except OSError:
                pass  # The gateway answered and closed before the trickle ended.
            return slow.recv(200).split(b'\r\n')[0]

    def test_quick_large_uploads_fit_the_time_budget(self):
        body = b'{"backup":"' + b'x' * (1024 * 1024) + b'"}'
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            for _ in range(8):  # A DOCX with a photo goes with every render and check.
                self.assertEqual(call(server, '/api/validate-backup', body, {'X-Forwarded-For': '203.0.113.7'})[0], 200)
                self.assert_upload_slot_free(server)
            charged = server.windows['upload-seconds']['203.0.113.7'][1]
            self.assertGreater(charged, 0)  # Each hold of the slot is charged, and quick ones cost next to nothing.
            self.assertLess(charged, 2)

    def test_a_slow_upstream_call_is_charged_to_the_address(self):
        class SlowEngine(Handler):
            def proxy(self, port=None, path=None):
                time.sleep(.5)  # The Resume engine rendering while the slot is held.
                self.respond(200, b'{"ok":true}')
        body = b'{"backup":"' + b'x' * (1024 * 1024) + b'"}'
        one = {'X-Forwarded-For': '203.0.113.7'}
        with patch('server.UPLOAD_SECONDS', .25), listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, SlowEngine) as server:
            self.assertEqual(call(server, '/api/validate-backup', body, one)[0], 200)  # A quick body, a slow upstream.
            self.assert_upload_slot_free(server)
            self.assertGreaterEqual(server.windows['upload-seconds']['203.0.113.7'][1], .5)
            self.assertEqual(call(server, '/api/validate-backup', headers={**one, 'Content-Length': str(len(body))})[0], 429)

    def test_an_address_that_held_the_slot_its_seconds_waits(self):
        body = b'{"backup":"' + b'x' * (2 * 1024 * 1024 - 14) + b'"}'
        refused = {'Content-Length': str(len(body))}  # Refused before the body is read, so only its length is declared.
        with patch('server.UPLOAD_SECONDS', .25), listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            # A complete upload whose body took longer than the budget to send.
            parts = [body[:1024], body[1024:2048], body[2048:3072], body[3072:]]
            self.assertIn(b' 200 ', self.slow_upload(server, '203.0.113.7', parts))
            self.assert_upload_slot_free(server)
            self.assertEqual(call(server, '/api/validate-backup', headers={**refused, 'X-Forwarded-For': '203.0.113.7'})[0], 429)
            # One that arrived too slowly is charged its hold the same.
            with patch('server.BODY_GRACE', .3), patch('server.BODY_RATE', 10 ** 9):
                self.assertIn(b' 408 ', self.slow_upload(server, '203.0.113.9', [b' '] * 8, 2 * 1024 * 1024))
            self.assert_upload_slot_free(server)
            self.assertEqual(call(server, '/api/validate-backup', headers={**refused, 'X-Forwarded-For': '203.0.113.9'})[0], 429)
            self.assertEqual(call(server, '/api/validate-backup', body, {'X-Forwarded-For': '203.0.113.8'})[0], 200)
            self.assert_upload_slot_free(server)

    def test_a_large_request_that_meets_a_busy_slot_spends_nothing(self):
        body = b'{"backup":"' + b'x' * (1024 * 1024) + b'"}'
        one = {'X-Forwarded-For': '203.0.113.7'}
        with patch('server.UPLOAD_SECONDS', 1e-9), listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            self.assertTrue(server.controls.upload_slot.acquire(blocking=False))
            try:  # A student retrying while someone else's upload runs.
                for _ in range(6):
                    self.assertEqual(call(server, '/api/validate-backup', headers={**one, 'Content-Length': str(len(body))})[0], 503)
            finally:
                server.controls.upload_slot.release()
            self.assertNotIn('203.0.113.7', server.windows['upload-seconds'])  # Checked, never charged.
            self.assertEqual(call(server, '/api/validate-backup', body, one)[0], 200)
            self.assert_upload_slot_free(server)

    def test_one_address_cannot_lock_everyone_out_of_sign_in(self):
        password = 'synthetic-owner-password'
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32', 'WSP_OWNER_PASSWORD': password}, EchoHandler) as server:
            wrong, one = b'{"password":"wrong"}', {'X-Forwarded-For': '203.0.113.7'}
            statuses = [call(server, '/api/owner/sign-in', wrong, one)[0] for _ in range(100)]
            self.assertEqual(statuses, [401] * 5 + [429] * 95)  # The 6th try on is refused.
            right = json.dumps({'password': password}).encode()
            self.assertEqual(call(server, '/api/owner/sign-in', right, {'X-Forwarded-For': '203.0.113.8'})[0], 200)
            self.assertEqual(call(server, '/api/owner/sign-in', right, one)[0], 429)

    def test_wrong_workspace_passwords_are_throttled_by_address(self):
        secret = b'test-user:test-password'
        basic = lambda value: 'Basic ' + base64.b64encode(value).decode()
        def page(server, authorization=None, address='203.0.113.7', path='/', cookie=None, cookies=False):
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            try:
                connection.request('GET', path, headers={'Host': 'career.example', 'X-Forwarded-For': address,
                                                         **({'Authorization': authorization} if authorization else {}),
                                                         **({'Cookie': cookie} if cookie else {})})
                response = connection.getresponse()
                response.read()
                return '; '.join(value.partition(';')[0] for value in response.headers.get_all('Set-Cookie', [])) if cookies else response.status
            finally:
                connection.close()
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}) as server:
            server.credentials = secret
            self.assertEqual(page(server, basic(secret)), 200)
            self.assertEqual(server.windows.get('workspace-login', {}), {})  # A right password leaves no record of its address.
            statuses = [page(server, basic(b'test-user:wrong%d' % n)) for n in range(32)]
            self.assertEqual(statuses, [401] * 30 + [429] * 2)  # The 31st wrong password on is refused.
            self.assertEqual(page(server, basic(secret)), 429)  # So is a right guess, until the 10 minutes pass.
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            connection.request('GET', '/', headers={'Host': 'career.example', 'X-Forwarded-For': '203.0.113.7', 'Authorization': basic(secret)})
            refusal = connection.getresponse()
            self.assertEqual((refusal.getheader('Retry-After'), json.loads(refusal.read())['error']['code']), ('600', 'LOGIN_LOCKED'))
            connection.close()
            # A request without a password is only asked for one, health stays open, and others still sign in.
            self.assertEqual([page(server) for _ in range(32)], [401] * 32)
            self.assertEqual(page(server, basic(b'test-user:wrong'), path='/healthz'), 200)
            self.assertEqual(page(server, basic(secret), '203.0.113.8'), 200)
            # The lock ends with its 10 minutes.
            server.windows['workspace-login'] = {key: (start - 601, count) for key, (start, count) in server.windows['workspace-login'].items()}
            self.assertEqual(page(server, basic(secret)), 200)
        # Only new sign-ins wait out a lock: a browser that signed in before it, from that address or any, carries on.
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}) as server:
            server.credentials = secret
            self.assertEqual(page(server, basic(b'test-user:wrong'), cookies=True), '')  # A wrong password earns no cookie.
            known = page(server, basic(secret), cookies=True)
            self.assertRegex(known, r'wsp_known=[0-9a-f]{64}')
            self.assertNotIn('wsp_known', page(server, basic(secret), cookie=known, cookies=True))  # Given once.
            self.assertEqual([page(server, basic(b'test-user:wrong%d' % n)) for n in range(31)][-1], 429)
            self.assertEqual(page(server, basic(secret)), 429)
            self.assertEqual(page(server, basic(secret), cookie=known), 200)
            self.assertEqual(page(server, basic(b'test-user:wrong'), cookie=known), 429)  # Still only with the right password.
            self.assertEqual(page(server, basic(secret), cookie='wsp_known=' + 'a' * 64), 429)  # Not one this gateway made.
            with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}) as other:  # Nor one another process made (a restart ends them).
                other.credentials = secret
                other.windows['workspace-login'] = {'203.0.113.7': (time.monotonic(), 31)}
                self.assertEqual(page(other, basic(secret), cookie=known), 429)
        # The same wrong password again (a saved one that is out of date) tells a guesser nothing: it counts once.
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}) as server:
            server.credentials = secret
            self.assertEqual([page(server, basic(b'test-user:old')) for _ in range(40)], [401] * 40)
            self.assertEqual(page(server, basic(secret)), 200)
            self.assertEqual(server.windows['workspace-login']['203.0.113.7'][1], 1)
        # Tries sent at the same moment are counted one by one: never more than thirty answers.
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}) as server:
            server.credentials = secret
            with ThreadPoolExecutor(max_workers=16) as workers:
                statuses = list(workers.map(lambda n: page(server, basic(b'test-user:wrong%d' % n)), range(64)))
            self.assertEqual((statuses.count(401), statuses.count(429)), (30, 34))
        # A flood of addresses with wrong passwords fills the table; someone new with the right one still gets in.
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}) as server:
            server.credentials = secret
            server.windows['workspace-login'] = {f'198.51.100.{n}': (time.monotonic(), 1) for n in range(20000)}
            self.assertEqual(page(server, basic(secret)), 200)
            self.assertEqual(page(server, basic(b'test-user:wrong')), 429)
        # Where every visitor arrives from one proxy address, wrong tries by one must not lock everyone out.
        with listener() as server:
            server.credentials = secret
            self.assertEqual([page(server, basic(b'test-user:wrong')) for _ in range(40)], [401] * 40)
            self.assertEqual(page(server, basic(secret)), 200)

    def test_students_behind_one_address_each_get_their_own_ai_allowance(self):
        browser = lambda n: {'Cookie': f'wsp_visitor={n:032x}'}
        # Every student arrives from one proxy address: each browser has its own calls, not a share of 60.
        with listener({}, EchoHandler) as server:
            statuses = [call(server, headers=browser(n % 30))[0] for n in range(90)]
            self.assertEqual(statuses, [200] * 90)
            statuses = [call(server, headers=browser(99))[0] for _ in range(61)]
            self.assertEqual(statuses, [200] * 60 + [429])  # One browser's own allowance still ends.
            self.assertEqual(call(server, headers=browser(1))[0], 200)
            # Another cookie on the site that a cookie parser can't read does not hide the browser's own.
            odd = {'Cookie': 'consent={"a":1,"b":2}; name=Jane Doe; wsp_visitor=' + 'c' * 32}
            self.assertEqual([call(server, headers=odd)[0] for _ in range(61)], [200] * 60 + [429])
            # A cookie that isn't one of ours counts as none: those browsers share the address's allowance.
            statuses = [call(server, headers={'Cookie': f'wsp_visitor=made-up-{n}'})[0] for n in range(61)]
            self.assertEqual(statuses, [200] * 60 + [429])
        # A campus behind one address of its own: each browser has its allowance, and the address three of them,
        # so made-up cookies don't each get a fresh one.
        campus = lambda n: {**browser(n), 'X-Forwarded-For': '203.0.113.7'}
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            statuses = [call(server, headers=campus(n))[0] for n in range(200)]
            self.assertEqual((statuses[:180], set(statuses[180:])), ([200] * 180, {429}))
            self.assertEqual(call(server, headers={'X-Forwarded-For': '203.0.113.7'})[0], 429)  # Without a cookie too.
            self.assertEqual(call(server, headers={**browser(1), 'X-Forwarded-For': '203.0.113.8'})[0], 200)
        # The day's units go by browser the same way.
        with listener({'AI_IP_DAILY_UNITS': '2'}, EchoHandler) as server:
            self.assertEqual([call(server, headers=browser(1))[0] for _ in range(3)], [200, 200, 429])
            self.assertEqual([call(server, headers=browser(2))[0] for _ in range(3)], [200, 200, 429])
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32', 'AI_IP_DAILY_UNITS': '2'}, EchoHandler) as server:
            statuses = [call(server, headers=campus(n))[0] for n in range(8)]
            self.assertEqual(statuses, [200] * 6 + [429] * 2)

    def test_a_flood_of_made_up_browsers_leaves_new_ones_the_shared_allowance(self):
        controls = GatewayControls({'AI_IP_CALLS_PER_10MIN': '2'}, clock=lambda: 0, wall=lambda: 0)
        # Behind one proxy address, made-up cookies end at the proxy's pool: ten browsers' worth, not one each.
        statuses = [controls.admit('proxy', 0, hosted=True, visitor=f'{n:032x}')[0] for n in range(30)]
        self.assertEqual((statuses, len(controls.browsers)), ([200] * 20 + [429] * 10, 20))
        # No room to count another browser by itself: it counts with those that have no cookie, never refused outright.
        controls = GatewayControls({'AI_IP_CALLS_PER_10MIN': '2'}, clock=lambda: 0, wall=lambda: 0)
        controls.browsers = {f'{n:032x}': (2, 0) for n in range(controls.MAX_BUCKETS)}
        self.assertEqual([controls.admit('proxy', 0, hosted=True, visitor='new')[0] for _ in range(3)], [200, 200, 429])
        self.assertEqual((len(controls.browsers), list(controls.buckets)), (controls.MAX_BUCKETS, ['proxy']))
        controls = GatewayControls({'AI_IP_DAILY_UNITS': '2'}, clock=lambda: 0, wall=lambda: 0)
        controls.spent_browsers = {f'{n:032x}': 1 for n in range(controls.MAX_BUCKETS)}
        self.assertEqual([controls.admit('203.0.113.7', 1, hosted=True, known=True, visitor='new')[0] for _ in range(3)], [200, 200, 429])
        self.assertEqual((controls.spent_by, controls.browsers), ({'203.0.113.7': 2}, {}))  # Counted one way throughout.

    def test_a_refused_browser_spends_none_of_its_address_and_no_cookie_keeps_its_turn(self):
        controls = GatewayControls({'AI_IP_CALLS_PER_10MIN': '2'}, clock=lambda: 0, wall=lambda: 0)
        at = lambda visitor=None: controls.admit('203.0.113.7', 0, hosted=True, known=True, visitor=visitor)[0]
        self.assertEqual([at('one') for _ in range(8)], [200, 200] + [429] * 6)  # A browser that keeps asking...
        self.assertEqual([at('two'), at('two'), at(), at()], [200] * 4)  # ...leaves the address's other four calls alone,
        self.assertEqual([at('three'), at()], [429, 429])  # and a client without a cookie had its own two of them.
        # One address never spends more than half the day's budget, whatever cookies it makes up.
        controls = GatewayControls({'AI_DAILY_BUDGET': '10', 'AI_IP_DAILY_UNITS': '4'}, clock=lambda: 0, wall=lambda: 0)
        statuses = [controls.admit('203.0.113.7', 1, hosted=True, known=True, visitor=str(n))[0] for n in range(8)]
        self.assertEqual((statuses, controls.spent), ([200] * 5 + [429] * 3, 5))
        self.assertEqual(GatewayControls({'WSP_BROWSERS_PER_ADDRESS': '30'}).address_share, 30)
        # A browser whose day is spent, and keeps asking, takes no calls out of its address's pool.
        controls = GatewayControls({'AI_IP_CALLS_PER_10MIN': '4', 'AI_IP_DAILY_UNITS': '1', 'WSP_BROWSERS_PER_ADDRESS': '2'}, clock=lambda: 0, wall=lambda: 0)
        for visitor in ('one', 'two'):
            statuses = [controls.admit('203.0.113.7', 1, hosted=True, known=True, visitor=visitor)[0] for _ in range(4)]
            self.assertEqual(statuses, [200, 429, 429, 429])
        self.assertEqual(controls.pools['203.0.113.7'][0], 6)
        # Someone who came straight here, where proxies are named and their address isn't one, is one browser
        # whatever cookies they send, not a proxy with ten browsers behind it.
        controls = GatewayControls({'AI_IP_CALLS_PER_10MIN': '2', 'WSP_TRUSTED_PROXY_CIDRS': '10.0.0.0/8'}, clock=lambda: 0, wall=lambda: 0)
        statuses = [controls.admit('198.51.100.9', 0, hosted=True, visitor=str(n))[0] for n in range(5)]
        self.assertEqual(statuses, [200, 200, 429, 429, 429])

    def test_a_new_day_and_ten_idle_minutes_give_browsers_their_counts_back(self):
        now = [0]
        controls = GatewayControls({'AI_IP_DAILY_UNITS': '1', 'WSP_BROWSERS_PER_ADDRESS': '2'}, clock=lambda: now[0], wall=lambda: now[0])
        at = lambda visitor: controls.admit('203.0.113.7', 1, hosted=True, known=True, visitor=visitor)[0]
        self.assertEqual([at('one'), at('one'), at('two'), at('three')], [200, 429, 200, 429])  # Its own unit, then the address's two.
        now[0] = 86400
        self.assertEqual([at('one'), at('one'), at('three'), at('two')], [200, 429, 200, 429])
        self.assertEqual((controls.spent, controls.spent_browsers, controls.spent_pools), (2, {'one': 1, 'three': 1}, {'203.0.113.7': 2}))
        # A full table sheds browsers idle for ten minutes, so a new one is counted by itself again.
        controls = GatewayControls({'AI_IP_CALLS_PER_10MIN': '2'}, clock=lambda: now[0], wall=lambda: 0)
        now[0] = 0
        controls.browsers = {f'{n:032x}': (0, 0) for n in range(controls.MAX_BUCKETS)}
        self.assertEqual(controls.admit('proxy', 0, hosted=True, visitor='new')[0], 200)
        self.assertEqual((len(controls.browsers), list(controls.buckets)), (controls.MAX_BUCKETS, ['proxy']))
        now[0] = 600
        self.assertEqual(controls.admit('proxy', 0, hosted=True, visitor='new')[0], 200)
        self.assertEqual(list(controls.browsers), ['new'])

    def test_the_app_page_gives_a_hosted_browser_its_cookie_once(self):
        def page(server, cookie=None):
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            try:
                connection.request('GET', '/', headers={'Host': 'career.example', **({'Cookie': cookie} if cookie else {})})
                response = connection.getresponse()
                response.read()
                return response.status, response.getheader('Set-Cookie') or ''
            finally:
                connection.close()
        with listener() as server:
            status, cookie = page(server)
            self.assertEqual(status, 200)
            self.assertRegex(cookie, r'^wsp_visitor=[0-9a-f]{32}; Path=/; HttpOnly; SameSite=Lax; Secure$')
            self.assertNotEqual(cookie, page(server)[1])  # Random each time.
            self.assertEqual(page(server, cookie.partition(';')[0])[1], '')  # A browser that has one keeps it.
            self.assertIn('wsp_visitor=', page(server, 'wsp_visitor=made-up')[1])
            # A page the browser already has (304) still brings the cookie: it ended with the last session.
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            connection.request('GET', '/', headers={'Host': 'career.example'})
            first = connection.getresponse()
            first.read()
            connection.request('GET', '/', headers={'Host': 'career.example', 'If-None-Match': first.getheader('ETag')})
            again = connection.getresponse()
            again.read()
            connection.close()
            self.assertEqual(again.status, 304)
            self.assertIn('wsp_visitor=', again.getheader('Set-Cookie'))
        with listener(origin='') as server:  # On the student's own computer nothing is counted, so no cookie.
            connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
            connection.request('GET', '/')
            response = connection.getresponse()
            response.read()
            connection.close()
            self.assertEqual((response.status, response.getheader('Set-Cookie')), (200, None))

    def test_one_address_cannot_spend_everyones_renders_or_anonymous_reports(self):
        from unittest.mock import Mock
        one, two = {'X-Forwarded-For': '203.0.113.7'}, {'X-Forwarded-For': '203.0.113.8'}
        browser = lambda n: {'Cookie': f'wsp_visitor={n:032x}'}
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            statuses = [call(server, '/api/docs/pdf', b'{}', one)[0] for _ in range(600)]
            self.assertEqual((statuses.count(200), statuses[-1]), (60, 429))
            self.assertEqual(call(server, '/api/docs/pdf', b'{}', two)[0], 200)
        # Each browser has its own renders, and its address three browsers' worth between them.
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            statuses = [call(server, '/api/docs/pdf', b'{}', {**one, **browser(1)})[0] for _ in range(61)]
            self.assertEqual(statuses, [200] * 60 + [429])
            statuses = [call(server, '/api/docs/pdf', b'{}', {**one, **browser(100 + n)})[0] for n in range(125)]
            self.assertEqual(statuses, [200] * 120 + [429] * 5)  # The address's 180, less browser 1's 60: its refused call spent none.
            self.assertEqual(len(server.windows['render-browser']), 122)  # A refused made-up cookie starts no count (121, and everyone's).
            self.assertEqual(call(server, '/api/docs/pdf', b'{}', {**two, **browser(1)})[0], 429)  # Browser 1 stays spent elsewhere.
            self.assertEqual(call(server, '/api/docs/pdf', b'{}', {**two, **browser(2)})[0], 200)
        # A share the size of a class never lets one address take more than half of everyone's.
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32', 'WSP_BROWSERS_PER_ADDRESS': '30'}, EchoHandler) as server:
            refresh = [call(server, '/api/jobs', b'{"refresh":true}', {**one, **browser(n)})[0] for n in range(40)]
            self.assertEqual(refresh, [200] * 30 + [429] * 10)
            self.assertEqual(call(server, '/api/jobs', b'{"refresh":true}', {**two, **browser(1)})[0], 200)
        with listener({}, EchoHandler, origin='') as server:  # On the student's own computer a stray cookie counts for nothing.
            statuses = [call(server, '/api/docs/pdf', b'{}', {**browser(1), 'Host': f'127.0.0.1:{server.server_port}', 'Origin': f'http://127.0.0.1:{server.server_port}'})[0] for _ in range(61)]
            self.assertEqual(statuses, [200] * 61)
        with listener({}, EchoHandler) as server:  # Behind one proxy address the browser's own count still applies.
            statuses = [call(server, '/api/docs/pdf', b'{}', browser(1))[0] for _ in range(61)]
            self.assertEqual(statuses, [200] * 60 + [429])
            self.assertEqual(call(server, '/api/docs/pdf', b'{}', browser(2))[0], 200)
            refresh = [call(server, '/api/jobs', b'{"refresh":true}', browser(3))[0] for _ in range(7)]
            self.assertEqual(refresh, [200] * 6 + [429])
            self.assertEqual(call(server, '/api/jobs', b'{"refresh":true}', browser(4))[0], 200)
        # Everyone's share still ends, and a browser it refuses starts no count of its own.
        with listener({}, EchoHandler) as server:
            refresh = [call(server, '/api/jobs', b'{"refresh":true}', browser(n % 10))[0] for n in range(60)]
            self.assertEqual(refresh, [200] * 60)
            self.assertEqual([call(server, '/api/jobs', b'{"refresh":true}', browser(50 + n))[0] for n in range(3)], [429] * 3)
            self.assertEqual(len(server.windows['jobs-refresh-browser']), 11)  # Ten browsers, and everyone's.
        # A client without a cookie spends its address's share too.
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            statuses = [call(server, '/api/docs/pdf', b'{}', one)[0] for _ in range(61)]
            self.assertEqual(statuses, [200] * 60 + [429])
            statuses = [call(server, '/api/docs/pdf', b'{}', {**one, **browser(n)})[0] for n in range(125)]
            self.assertEqual(statuses, [200] * 120 + [429] * 5)
        with listener({'WSP_TRUSTED_PROXY_CIDRS': '127.0.0.1/32'}, EchoHandler) as server:
            server.store = Mock()
            server.store.add_report.return_value = ('accepted', 'synthetic-time')
            def report(n):
                return json.dumps({'protocolVersion': 1, 'report': {
                    'clientSubmissionId': f'b6f1c9a2-0000-4000-8000-{n:012d}', 'targetType': 'question',
                    'targetId': 'ACC-3', 'reason': 'unclear', 'details': 'Synthetic'}}).encode()
            statuses = [call(server, '/api/reports', report(n), one)[0] for n in range(21)]
            self.assertEqual(statuses, [201] * 20 + [429])
            self.assertEqual(call(server, '/api/reports', report(99), two)[0], 201)

    def test_unbounded_length_and_deep_json_are_client_errors(self):
        with listener({}, EchoHandler) as server:
            self.assertEqual(call(server, headers={'Content-Length': '1' * 5000})[0], 400)
            body = b'{"text":' + b'[' * 10000 + b'0' + b']' * 10000 + b'}'
            self.assertEqual(call(server, '/api/import', body)[0], 400)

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
            wait = server.slots.acquire  # The gateway waits a second for a slot; here a moment says the same.
            server.slots.acquire = lambda timeout=None: wait(timeout=.05)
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
                finish.wait(2)
                self.respond(200, b'{}')
        with listener({}, Waiting) as server, ThreadPoolExecutor(max_workers=2) as workers:
            pending = workers.submit(call, server)
            self.assertTrue(entered.wait(1))
            drain = workers.submit(server.drain, 2)
            self.assertTrue(server.draining.wait(1))
            self.assertEqual(call(server)[0], 503)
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
                        except TimeoutError:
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
            except TimeoutError:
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
                time.sleep(1)
                self.send_response(200)
                self.send_header('Content-Length', '2')
                self.end_headers()
                self.wfile.write(b'{}')
            def log_message(self, *_):
                pass
        upstream = ThreadingHTTPServer(('127.0.0.1', 0), Slow)
        Thread(target=upstream.serve_forever, args=(.01,), daemon=True).start()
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
