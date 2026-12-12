"""Gateway trust-boundary regression checks; no application services required."""
import base64
import gzip
import importlib.util
import json
from contextlib import contextmanager, ExitStack
from http.client import HTTPConnection
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Event, Thread
from unittest.mock import Mock, patch
import subprocess
import signal
import socket
import tempfile
import sys
import os
import time
import unittest
from email.utils import formatdate

from server import Handler, WorkspaceHTTPServer, credentials, public_origin, resume_version

spec = importlib.util.spec_from_file_location('start_workspace', Path(__file__).resolve().parents[1] / 'scripts/start-workspace.py')
supervisor = importlib.util.module_from_spec(spec)
spec.loader.exec_module(supervisor)


@contextmanager
def gateway(origin='', credentials=None, handler=Handler):
    server = WorkspaceHTTPServer(('127.0.0.1', 0), handler, environment={})
    server.public_origin = origin
    server.credentials = credentials
    server.backend_port, server.coach_port, server.interview_port = 1, 2, 3  # Never a real service.
    thread = Thread(target=server.serve_forever, args=(.01,), daemon=True)
    thread.start()
    try:
        yield server.server_port
    finally:
        server.shutdown()
        server.server_close()
        thread.join()


def request(port, path='/healthz', headers=None, method='GET'):
    connection = HTTPConnection('127.0.0.1', port, timeout=3)
    try:
        connection.request(method, path, headers=headers or {})
        response = connection.getresponse()
        return response.status, dict(response.getheaders()), response.read()
    finally:
        connection.close()


class GatewayTests(unittest.TestCase):
    def test_local_health_reports_routing_without_exposing_hosted_ports(self):
        with gateway() as port:
            self.assertEqual(json.loads(request(port)[2])['coachPort'], 2)
        with gateway('https://career.example') as port:
            self.assertNotIn('coachPort', json.loads(request(port)[2]))

    def test_shared_public_links_open_without_allowing_cross_site_api_requests(self):
        navigation = {'Host': 'career.example', 'Sec-Fetch-Site': 'cross-site',
                      'Sec-Fetch-Mode': 'navigate', 'Sec-Fetch-Dest': 'document'}
        with gateway('https://career.example') as port:
            for path in ('/', '/questions?list=yours&topic=accounting', '/coach', '/resume-builder'):
                self.assertEqual(request(port, path, navigation)[0], 200, path)
            for path in ('/api/bootstrap', '/api/pdf', '/coach-api/coach', '/%61pi/bootstrap', '/fonts/garamond-regular.ttf'):
                self.assertEqual(request(port, path, navigation)[0], 403, path)
            self.assertEqual(request(port, '/', navigation, 'POST')[0], 403)
            self.assertEqual(request(port, '/', dict(navigation, Origin='https://foreign.example'))[0], 403)
            self.assertEqual(request(port, '/', dict(navigation, **{'Sec-Fetch-Dest': 'iframe'}))[0], 403)
            self.assertEqual(request(port, '/', dict(navigation, **{'Sec-Fetch-Mode': 'cors'}))[0], 403)

    def test_gateway_streams_every_asset_byte_with_bounded_buffers(self):
        class Sink:
            def __init__(self): self.size = self.largest = 0
            def write(self, chunk):
                self.size += len(chunk); self.largest = max(self.largest, len(chunk))
        handler = object.__new__(Handler)
        handler.command, handler.wfile, handler.headers = 'GET', Sink(), {}
        headers = {}
        handler.send_response = lambda status: self.assertEqual(status, 200)
        handler.send_header = lambda name, value: headers.update({name: value})
        handler.end_headers = lambda: None
        with tempfile.TemporaryFile() as source:
            for _ in range(200): source.write(b'x' * 65536)
            source.seek(0)
            handler.respond(200, None, 'text/javascript', embedded=True, source=source)
        self.assertEqual(handler.wfile.size, 200 * 65536)
        self.assertLessEqual(handler.wfile.largest, 65536)
        self.assertEqual(headers['Content-Length'], str(200 * 65536))
        self.assertIn("frame-ancestors 'self'", headers['Content-Security-Policy'])

    def test_unchanged_files_revalidate_without_resending(self):
        with gateway() as port:
            status, headers, body = request(port, '/coach/embedded.js')
            self.assertEqual((status, headers['Cache-Control']), (200, 'private, no-cache'))
            self.assertTrue(body)
            tag, modified = headers['ETag'], headers['Last-Modified']
            cases = [
                ({'If-None-Match': tag}, 304),
                ({'If-None-Match': f'W/{tag}'}, 304),  # weakened by a compressing proxy
                ({'If-None-Match': f'"old", W/{tag}'}, 304),
                ({'If-None-Match': '*'}, 304),
                ({'If-None-Match': '"old"', 'If-Modified-Since': modified}, 200),  # the ETag decides
                ({'If-Modified-Since': modified}, 304),
                ({'If-Modified-Since': 'Thu, 01 Jan 1970 00:00:00 GMT'}, 200),
                ({'If-Modified-Since': 'not a date'}, 200),
            ]
            for validator, expected in cases:
                status, _, body = request(port, '/coach/embedded.js', validator)
                self.assertEqual(status, expected, validator)
                self.assertEqual(body == b'', expected == 304, validator)
            self.assertEqual(request(port)[1]['Cache-Control'], 'no-store')

    def test_hashed_bundles_are_immutable_media_waits_a_day_and_code_revalidates(self):
        with gateway() as port:
            for path, policy in [
                ('/resume-builder/assets/superdoc/vue.runtime.esm-bundler-DM-_NiL6.js', 'private, max-age=31536000, immutable'),
                ('/resume-builder/assets/superdoc/engine/docx-engine.es.js', 'private, no-cache'),  # not hashed
                ('/resume-builder/assets/figma/job-refresh.svg', 'private, max-age=86400'),
                ('/resume-builder/assets/fonts/InterVariable.woff2', 'private, max-age=86400'),
                ('/resume-builder/app.js', 'private, no-cache'),
                (f'/resume-builder/v/{resume_version()[0]}/', 'private, no-cache'),
                (f'/resume-builder/v/{resume_version()[0]}/app.js', 'private, max-age=31536000, immutable'),
            ]:
                status, headers, _ = request(port, path)
                self.assertEqual((status, headers['Cache-Control']), (200, policy), path)
                self.assertIn('ETag', headers, path)

    def revalidate_by_date(self, written, since):
        # One file, last modified at `written`, asked for If-Modified-Since `since`.
        handler = object.__new__(Handler)
        handler.command, handler.wfile = 'GET', Mock()
        handler.headers = {'If-Modified-Since': formatdate(since, usegmt=True)}
        sent, headers = [], {}
        handler.send_response = sent.append
        handler.send_header = lambda name, value: headers.update({name: value})
        handler.end_headers = lambda: None
        with tempfile.NamedTemporaryFile() as source:
            source.write(b'x')
            source.flush()
            os.utime(source.name, (written, written))
            handler.respond(200, None, 'text/plain', source=source)
        return sent[0], headers

    def test_a_file_written_this_second_cannot_revalidate_by_date(self):
        # A same-size rewrite later in that second would otherwise get a stale 304.
        written = int(time.time()) + 5  # still within its second when served, without racing the clock
        status, headers = self.revalidate_by_date(written, written)
        self.assertEqual(status, 200)
        self.assertNotIn('Last-Modified', headers)
        self.assertIn('ETag', headers)

    def test_a_file_replaced_by_an_older_copy_is_sent_again(self):
        # cp -p, rsync -a or a restore moves the time backwards; only the exact time is unchanged.
        written = int(time.time()) - 3600
        self.assertEqual(self.revalidate_by_date(written, written)[0], 304)
        self.assertEqual(self.revalidate_by_date(written, written + 600)[0], 200)

    def test_asset_burst_is_queued_before_accepting(self):
        # An HTTP/2 proxy fans out assets before the 0.5-CPU accept loop runs.
        # No accepted handler threads or user data are needed for this regression.
        with ThreadingHTTPServer(('127.0.0.1', 0), Handler) as baseline, ExitStack() as sockets:
            with self.assertRaises(TimeoutError):
                for _ in range(20):
                    sockets.enter_context(socket.create_connection(baseline.server_address, timeout=.1))
        import server
        with server.WorkspaceHTTPServer(('127.0.0.1', 0), Handler) as queued, ExitStack() as sockets:
            for _ in range(20):
                sockets.enter_context(socket.create_connection(queued.server_address, timeout=.1))

    def test_cancelled_download_closes_upstream_before_render_timeout(self):
        received, released = Event(), Event()
        class WaitingBackend(BaseHTTPRequestHandler):
            def do_POST(self):
                self.rfile.read(int(self.headers['Content-Length']))
                self.connection.settimeout(3)
                received.set()
                try:
                    if self.connection.recv(1) == b'':
                        released.set()
                except TimeoutError:
                    pass
        backend = ThreadingHTTPServer(('127.0.0.1', 0), WaitingBackend)
        thread = Thread(target=backend.serve_forever, args=(.01,), daemon=True)
        thread.start()
        class ForwardHandler(Handler):
            def proxy(self, port=None, path=None):
                return super().proxy(backend.server_port, path)
        try:
            with gateway(handler=ForwardHandler) as port:
                connection = HTTPConnection('127.0.0.1', port, timeout=3)
                connection.request('POST', '/api/docs/pdf', body=b'{}', headers={'Content-Type': 'application/json', 'Origin': f'http://127.0.0.1:{port}'})
                self.assertTrue(received.wait(1), 'The upstream must actually receive a request')
                connection.close()
                self.assertTrue(released.wait(1), 'A cancelled export must close upstream before the worker deadline')
        finally:
            backend.shutdown()
            backend.server_close()
            thread.join()

    def test_configured_https_host_and_origin_can_reach_gateway(self):
        with gateway('https://career.example') as port:
            status, _, _ = request(port, headers={'Host': 'career.example', 'Origin': 'https://career.example', 'Sec-Fetch-Site': 'same-origin'})
            self.assertEqual(status, 200)

    def test_local_requests_and_host_origin_boundaries(self):
        with gateway() as port:
            self.assertEqual(request(port)[0], 200)
            for headers in ({'Host': 'foreign.example'}, {'Origin': 'https://foreign.example'}, {'Origin': 'null'}, {'Sec-Fetch-Site': 'cross-site'}, {'Host': 'foreign.example', 'X-Forwarded-Host': f'127.0.0.1:{port}'}):
                with self.subTest(headers=headers):
                    self.assertEqual(request(port, headers=headers)[0], 403)

    def test_https_does_not_trust_forwarded_headers_or_loopback_api(self):
        with gateway('https://career.example') as port:
            for headers in ({'Host': 'foreign.example', 'X-Forwarded-Host': 'career.example'}, {'Host': 'career.example', 'Origin': 'http://career.example'}, {'Host': 'career.example', 'Origin': 'https://evil.example'}, {'Host': 'career.example', 'Sec-Fetch-Site': 'cross-site'}):
                with self.subTest(headers=headers):
                    self.assertEqual(request(port, headers=headers)[0], 403)
            self.assertEqual(request(port)[0], 200, 'Loopback GET health remains available to the supervisor')
            self.assertEqual(request(port, '/api/bootstrap')[0], 403)

    def test_basic_gate_and_exact_get_health_exemption(self):
        secret = b'test-user:test-password'
        valid = {'Host': 'career.example', 'Authorization': 'Basic ' + base64.b64encode(secret).decode()}
        with gateway('https://career.example', secret) as port:
            self.assertEqual(request(port)[0], 200)
            for path, method in (('/api/bootstrap', 'GET'), ('/healthz?bypass=true', 'GET'), ('/healthz', 'POST'), ('/healthz', 'HEAD')):
                status, headers, body = request(port, path, {'Host': 'career.example'}, method)
                self.assertEqual(status, 401)
                self.assertIn('Basic realm=', headers['WWW-Authenticate'])
                if method == 'HEAD':
                    self.assertEqual(body, b'')
            for auth in ('Basic !!!', 'Bearer token', 'Basic ' + base64.b64encode(b'test-user:wrong').decode()):
                self.assertEqual(request(port, '/healthz', {'Host': 'career.example', 'Authorization': auth}, 'HEAD')[0], 401)
            self.assertEqual(request(port, '/healthz', valid, 'HEAD')[0], 200)
            self.assertEqual(request(port, '/healthz', valid, 'HEAD')[2], b'')

    def test_traversal_is_rejected_before_static_or_proxy_dispatch(self):
        with gateway() as port:
            for path in ('/resume-builder/%2e%2e/server.py', '/api/../healthz', '/fonts/%2e%2e/server.py', '/coach-api/books/../coach'):
                with self.subTest(path=path):
                    self.assertEqual(request(port, path)[0], 403)

    def test_explicit_public_access_removes_challenge_but_keeps_origin_checks(self):
        environment = {'WSP_PUBLIC_ORIGIN': 'https://career.example', 'PORT': '10000',
                       'WORKSPACE_PUBLIC_ACCESS': 'true', 'GEMINI_API_KEY': 'test-only',
                       'WORKSPACE_USERNAME': 'test', 'WORKSPACE_PASSWORD': 'test'}
        self.assertIsNone(credentials(environment))
        self.assertEqual(supervisor.configuration(environment), ('https://career.example', 10000))
        self.assertEqual(supervisor.configuration({key: value for key, value in environment.items()
                                                  if key not in {'WORKSPACE_USERNAME', 'WORKSPACE_PASSWORD'}}),
                         ('https://career.example', 10000))
        with gateway('https://career.example', credentials(environment)) as port:
            for path in ('/', '/resume-builder/embedded.css'):
                status, headers, _ = request(port, path, {'Host': 'career.example'})
                self.assertEqual(status, 200)
                self.assertNotIn('WWW-Authenticate', headers)
            self.assertEqual(request(port, '/', {'Host': 'career.example', 'Authorization': 'Basic stale'})[0], 200)
            self.assertEqual(request(port, '/', {'Host': 'career.example', 'Origin': 'https://evil.example'})[0], 403)
        for flag in ('false', 'TRUE', ''):
            self.assertEqual(credentials(dict(environment, WORKSPACE_PUBLIC_ACCESS=flag)), b'test:test')

    def test_api_dispatch_routes_interview_resume_and_coach_backends(self):
        class RoutingHandler(Handler):
            def proxy(self, port=None, path=None):
                self.respond(200, str(port or self.server.backend_port).encode())
        with gateway(handler=RoutingHandler) as port:
            for path in ('/api/drill', '/api/drill/status', '/api/session', '/api/interview', '/api/plan', '/api/plan/next'):
                self.assertEqual(request(port, path)[2], b'3')
            # OpenAI speech and dictation are the gateway's own (live_voice), never a child's.
            with patch.dict('os.environ', {}, clear=True):
                self.assertEqual(json.loads(request(port, '/api/voice/status')[2]), {'voice': False})
            for path in ('/api/bootstrap', '/api/pdf', '/api/import'):
                self.assertEqual(request(port, path)[2], b'1')
            self.assertEqual(request(port, '/coach-api/coach')[2], b'2')

    def test_proxy_supplies_trusted_loopback_metadata_without_basic_credentials(self):
        upstream = Mock()
        response = upstream.getresponse.return_value
        response.status = 200
        response.getheaders.return_value = [('Content-Type', 'text/event-stream')]
        response.read1.side_effect = [b'data: connected\n\n', b'']
        auth = b'test-user:test-password'
        headers = {'Host': 'career.example', 'Origin': 'https://career.example', 'Sec-Fetch-Site': 'same-origin', 'Authorization': 'Basic ' + base64.b64encode(auth).decode()}
        with gateway('https://career.example', auth) as port, patch('server.HTTPConnection', return_value=upstream):
            status, _, body = request(port, '/coach-api/books/resolve-selection', headers, 'POST')
        self.assertEqual(status, 200)
        self.assertEqual(body, b'data: connected\n\n')
        args, kwargs = upstream.request.call_args
        self.assertEqual(args[:2], ('POST', '/api/books/resolve-selection'))
        self.assertEqual(kwargs['headers']['Origin'], 'http://127.0.0.1:2')
        self.assertEqual(kwargs['headers']['Sec-Fetch-Site'], 'same-origin')
        self.assertNotIn('Authorization', kwargs['headers'])

    def test_whole_json_replies_are_gzipped_on_request_and_streams_pass_through(self):
        big = json.dumps({'resume': ['Led the diligence workstream'] * 200}).encode()
        replies = {'/api/bootstrap': ('application/json; charset=utf-8', big, True),
                   '/api/pdf': ('application/pdf', big, True),  # Not text: as it comes.
                   '/fonts/garamond-regular.ttf': ('font/ttf', big, True),  # TrueType shrinks; a resume's three faces are 0.5 MB.
                   '/fonts/garamond-regular.woff2': ('font/woff2', big, True),  # Compressed already: as it comes.
                   '/api/firm-directory': ('application/json', b'{"firms":[]}', True),  # Too small to gain.
                   '/api/jobs': ('application/json', big, False),  # No length, as a stream has none.
                   '/api/analyze': ('application/json', big[:-9], 'short')}  # Cut off upstream.
        class Backend(BaseHTTPRequestHandler):
            def do_GET(self):
                kind, body, length = replies[self.path]
                self.send_response(200)
                self.send_header('Content-Type', kind)
                self.send_header('ETag', '"upstream"')
                if length:
                    self.send_header('Content-Length', str(len(body) + (9 if length == 'short' else 0)))
                self.end_headers()
                if self.command == 'GET':
                    self.wfile.write(body)
            do_HEAD = do_GET
            def log_message(self, *_args):
                pass
        backend = ThreadingHTTPServer(('127.0.0.1', 0), Backend)
        thread = Thread(target=backend.serve_forever, args=(.01,), daemon=True)
        thread.start()
        class ForwardHandler(Handler):
            def proxy(self, port=None, path=None):
                return super().proxy(backend.server_port, path)
        try:
            with gateway(handler=ForwardHandler) as port:
                status, headers, body = request(port, '/api/bootstrap', {'Accept-Encoding': 'gzip, deflate, br'})
                self.assertEqual((status, headers['Content-Encoding'], headers['Vary']), (200, 'gzip', 'Accept-Encoding'))
                self.assertEqual(int(headers['Content-Length']), len(body))
                self.assertLess(len(body), len(big) // 5)
                self.assertEqual(gzip.decompress(body), big)
                self.assertNotIn('ETag', headers)  # Upstream's tag names the bytes it sent, not these.
                status, headers, body = request(port, '/fonts/garamond-regular.ttf', {'Accept-Encoding': 'gzip, br'})
                self.assertEqual((status, headers['Content-Encoding'], headers['Content-Type'], gzip.decompress(body)), (200, 'gzip', 'font/ttf', big))
                with patch('server.gzip.compress', side_effect=AssertionError('a font is compressed once')):
                    again = request(port, '/fonts/garamond-regular.ttf', {'Accept-Encoding': 'gzip'})
                self.assertEqual((again[0], again[2]), (200, body))
                for path, accept in (('/api/bootstrap', ''), ('/api/bootstrap', 'gzip;Q=0, identity'), ('/api/bootstrap', 'gzip; q=0.0;x=1'),
                                     ('/api/pdf', 'gzip'), ('/api/firm-directory', 'gzip'), ('/api/jobs', 'gzip'),
                                     ('/fonts/garamond-regular.ttf', 'br'), ('/fonts/garamond-regular.woff2', 'gzip')):
                    status, headers, body = request(port, path, {'Accept-Encoding': accept})
                    self.assertEqual((status, body, headers['ETag']), (200, replies[path][1], '"upstream"'), (path, accept))
                    self.assertNotIn('Content-Encoding', headers, (path, accept))
                    self.assertEqual(headers.get('Vary'), 'Accept-Encoding' if path in ('/api/bootstrap', '/fonts/garamond-regular.ttf') else None, (path, accept))
                status, headers, body = request(port, '/api/bootstrap', {'Accept-Encoding': 'gzip'}, 'HEAD')
                self.assertEqual((status, body, headers['Content-Length'], headers['Vary']), (200, b'', str(len(big)), 'Accept-Encoding'))
                self.assertEqual(request(port, '/api/analyze', {'Accept-Encoding': 'gzip'})[0], 503)  # Never half a reply.
        finally:
            backend.shutdown()
            backend.server_close()
            thread.join()

    def test_an_ai_reply_reaches_the_browser_as_it_is_written(self):
        """The Interview API sends a reply's words as lines while the provider is still writing
        (server/request.ts); each must leave the gateway when it arrives, not when the reply ends."""
        asked = {}
        class Backend(BaseHTTPRequestHandler):
            def do_POST(self):
                asked['accept'] = self.headers.get('Accept')
                self.rfile.read(int(self.headers['Content-Length']))
                self.send_response(200)
                self.send_header('Content-Type', 'application/x-ndjson')
                self.end_headers()
                self.wfile.write(b'{"text":"Good start."}\n')
                self.wfile.flush()
                time.sleep(.6)  # The provider is still writing.
                self.wfile.write(b'{"done":{"reply":"Good start. Lead with net income."}}\n')
            def log_message(self, *_args):
                pass
        backend = ThreadingHTTPServer(('127.0.0.1', 0), Backend)
        thread = Thread(target=backend.serve_forever, args=(.01,), daemon=True)
        thread.start()
        class ForwardHandler(Handler):
            def proxy(self, port=None, path=None):
                return super().proxy(backend.server_port, path)
        try:
            with gateway(handler=ForwardHandler) as port:
                connection = HTTPConnection('127.0.0.1', port, timeout=3)
                start = time.monotonic()
                connection.request('POST', '/api/drill', body=b'{}', headers={
                    'Content-Type': 'application/json', 'Accept': 'application/x-ndjson, application/json',
                    'Origin': f'http://127.0.0.1:{port}'})
                response = connection.getresponse()
                first = response.readline()
                waited = time.monotonic() - start
                rest = response.read()
                connection.close()
            self.assertEqual((response.status, response.getheader('Content-Type')), (200, 'application/x-ndjson'))
            self.assertEqual(asked['accept'], 'application/x-ndjson, application/json')
            self.assertEqual(first, b'{"text":"Good start."}\n')
            self.assertLess(waited, .4)  # Before the rest existed.
            self.assertEqual(json.loads(rest)['done']['reply'], 'Good start. Lead with net income.')
            self.assertNotIn('Content-Encoding', dict(response.getheaders()))
        finally:
            backend.shutdown()
            backend.server_close()
            thread.join()

    def test_configuration_validation_and_paid_provider_gate(self):
        for value in ('http://career.example', 'https://user:pass@career.example', 'https://career.example/', 'https://career.example?x=1', 'https://career.example#x', 'https://career.example:99999', 'https://career.example\n'):
            with self.subTest(value=value), self.assertRaises(ValueError):
                public_origin(value)
        self.assertEqual(public_origin('https://career.example'), 'https://career.example')
        with self.assertRaises(ValueError):
            credentials({'WORKSPACE_USERNAME': 'test'})
        with self.assertRaises(ValueError):
            credentials({'WORKSPACE_PASSWORD': 'test'})
        self.assertEqual(credentials({}), None)
        environment = {'WSP_PUBLIC_ORIGIN': 'https://career.example', 'PORT': '10000'}
        self.assertEqual(supervisor.configuration(environment), ('https://career.example', 10000))
        with self.assertRaises(ValueError):
            supervisor.configuration(dict(environment, GEMINI_API_KEY='test-only'))
        private = dict(environment, GEMINI_API_KEY='test-only', WORKSPACE_USERNAME='test')
        # A hosted workspace's password is its real defence against guessing: a short one still starts, as
        # the owner chose, and the start-up log says so without repeating it. With the login off (public
        # access) the password is not used, so nothing is said.
        for password, extra, warned in (('synthetic-15-ch', {}, False), ('synthetic-14-c', {}, True),
                                        ('short', {'WORKSPACE_PUBLIC_ACCESS': 'true'}, False)):
            with self.subTest(password=password), patch('builtins.print') as said:
                self.assertEqual(supervisor.configuration(dict(private, WORKSPACE_PASSWORD=password, **extra)), ('https://career.example', 10000))
                lines = [call.args[0] for call in said.call_args_list]
                self.assertEqual(['15 characters' in line for line in lines], [True] * warned)
                self.assertFalse(any(password in line for line in lines))

    def test_supervisor_detects_exit_and_bounds_readiness(self):
        failed = Mock(returncode=2)
        failed.poll.return_value = 2
        with self.assertRaisesRegex(RuntimeError, 'Resume Builder exited'):
            supervisor.await_ready([('Resume Builder', failed)], [(1, '/healthz', 'ok')])
        alive = Mock()
        alive.poll.return_value = None
        with patch.object(supervisor, 'healthy', return_value=False), self.assertRaisesRegex(RuntimeError, 'startup timeout'):
            supervisor.await_ready([('Resume Builder', alive)], [(1, '/healthz', 'ok')], timeout=0)

    def test_supervisor_serves_public_gateway_without_a_duplicate_runtime(self):
        def check(_children):  # The second check receives SIGTERM through the registered handler.
            if checks.call_count > 1:
                dict(entry.args for entry in signals.call_args_list)[signal.SIGTERM](signal.SIGTERM, None)
        with patch.object(supervisor, 'configuration', return_value=('https://career.example', 10000)), \
             patch.object(supervisor, 'await_ready'), patch.object(supervisor, 'check_children', side_effect=check) as checks, \
             patch.object(supervisor.subprocess, 'Popen') as processes, \
             patch.object(supervisor, 'WorkspaceHTTPServer', create=True) as listener, \
             patch.object(supervisor, 'Thread') as listener_thread, \
             patch.object(supervisor.signal, 'signal') as signals, patch.object(supervisor.time, 'sleep'), patch.object(supervisor, 'stop_children') as stopped:
            listener_thread.return_value.is_alive.return_value = True
            order = Mock()
            order.attach_mock(listener.return_value.drain, 'drain')
            order.attach_mock(stopped, 'stop_children')
            with self.assertRaises(SystemExit) as ended:
                supervisor.main()
            self.assertEqual(ended.exception.code, 128 + signal.SIGTERM)
            self.assertEqual([entry[0] for entry in order.mock_calls], ['drain', 'stop_children'], 'Drain the gateway before stopping its children')
            self.assertEqual(processes.call_count, 3, 'Only Resume and the two Node services need child runtimes')
            listener_thread.assert_called_once_with(target=listener.return_value.serve_forever, name='workspace-gateway', daemon=True)
            listener_thread.return_value.start.assert_called_once()
            listener_thread.return_value.join.assert_called_once()
            listener.return_value.shutdown.assert_called_once()
            listener.return_value.server_close.assert_called_once()
            self.assertEqual(listener.return_value.public_origin, 'https://career.example')
            self.assertEqual(len(stopped.call_args.args[0]), 3)
            listener.return_value.drain.assert_called_once()
            environment = listener.call_args.kwargs['environment']
            self.assertTrue(environment['WSP_INTERNAL_AI_TOKEN'])
            resume_env = processes.call_args_list[0].kwargs['env']
            self.assertEqual(resume_env['WSP_INTERNAL_AI_TOKEN'], environment['WSP_INTERNAL_AI_TOKEN'])
            self.assertEqual(resume_env['WSP_INTERNAL_GATEWAY_ORIGIN'], 'http://127.0.0.1:10000')
            for call in processes.call_args_list[1:]:
                self.assertNotIn('WSP_INTERNAL_AI_TOKEN', call.kwargs['env'])


    def test_supervisor_stops_its_owned_child(self):
        process = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'], start_new_session=True)
        try:
            supervisor.stop_children([('Disposable test child', process)])
            self.assertIsNotNone(process.poll())
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()


if __name__ == '__main__':
    unittest.main()
