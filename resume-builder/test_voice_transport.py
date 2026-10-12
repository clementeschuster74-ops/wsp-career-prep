"""Synthetic transport only: no provider connections or secret environment reads."""
from io import BytesIO
from threading import BoundedSemaphore, Event, Thread
from unittest.mock import patch
import json
import time
import unittest
import urllib.error
import live_voice

KEY = {'OPENAI_API_KEY': 'synthetic-key'}
GOOD = b'{"session":{"id":"s"},"transport":{"sdp":"answer"}}'

class TransportTests(unittest.TestCase):
    def test_configuration_errors_do_not_expose_environment_names(self):
        for status in (None, 401, 403):
            def opener(request, timeout):
                raise urllib.error.HTTPError(request.full_url, status, '', {}, BytesIO(b'{}'))
            with self.assertRaises(live_voice.VoiceError) as caught:
                live_voice.start_session('offer', {} if status is None else KEY, opener, live_voice.StartLimiter())
            self.assertEqual(caught.exception.code, 'VOICE_NOT_CONFIGURED' if status is None else 'VOICE_ACCESS')
            self.assertNotIn('OPENAI_API_KEY', caught.exception.message)

    def test_http_error_always_closes_body_and_retains_quota_mapping(self):
        body = BytesIO(b'{"error":{"code":"insufficient_quota"}}')
        def opener(request, timeout):
            raise urllib.error.HTTPError(request.full_url, 429, '', {}, body)
        with self.assertRaises(live_voice.VoiceError) as caught:
            live_voice.start_session('offer', KEY, opener, live_voice.StartLimiter())
        self.assertEqual(caught.exception.code, 'VOICE_QUOTA')
        self.assertTrue(body.closed)

    def test_trickling_success_and_error_have_one_total_deadline(self):
        for error in (False, True):
            class Trickle(BytesIO):
                def read(self, size=-1):
                    time.sleep(.015)
                    return b' '
                read1 = read
            body = Trickle()
            def opener(request, timeout):
                if error:
                    raise urllib.error.HTTPError(request.full_url, 429, '', {}, body)
                return body
            with patch.object(live_voice, 'SESSION_SECONDS', .06, create=True):
                start = time.monotonic()
                with self.assertRaises(live_voice.VoiceError):
                    live_voice.start_session('offer', KEY, opener, live_voice.StartLimiter())
                self.assertLess(time.monotonic() - start, .4)
            for _ in range(30):
                if body.closed: break
                time.sleep(.01)
            self.assertTrue(body.closed)

    def test_early_cancel_never_opens_provider(self):
        stopped = Event(); stopped.set()
        def forbidden(*args, **kwargs): self.fail('cancelled call reached transport')
        with self.assertRaises(live_voice.VoiceError):
            live_voice.start_session('offer', KEY, forbidden, live_voice.StartLimiter(), cancelled=stopped.is_set)

    def test_late_connect_retains_capacity_until_worker_finishes(self):
        entered, finish = Event(), Event()
        slots = BoundedSemaphore(1)
        def opener(request, timeout):
            entered.set(); finish.wait(2)
            return BytesIO(GOOD)
        with patch.object(live_voice, '_TRANSPORT_SLOTS', slots, create=True), patch.object(live_voice, 'SESSION_SECONDS', .05, create=True):
            try:
                with self.assertRaises(live_voice.VoiceError):
                    live_voice.start_session('offer', KEY, opener, live_voice.StartLimiter())
                self.assertTrue(entered.is_set())
                self.assertFalse(slots.acquire(blocking=False), 'late worker must retain admission')
            finally: finish.set()
            self.assertTrue(slots.acquire(timeout=1)); slots.release()


class SocketTests(unittest.TestCase):
    def pair(self, status=200):
        import socket
        from http.client import HTTPResponse
        left, right = socket.socketpair()
        self.addCleanup(left.close); self.addCleanup(right.close)
        right.sendall(f'HTTP/1.1 {status} Synthetic\r\nContent-Length: 10000\r\n\r\n'.encode())
        response = HTTPResponse(left); response.begin()
        return left, right, response

    def test_cancel_closes_blocked_session_read_and_error_read(self):
        for error in (False, True):
            left, right, response = self.pair(429 if error else 200)
            cancelled, entered, done = Event(), Event(), Event()
            def opener(request, timeout):
                entered.set()
                if error: raise urllib.error.HTTPError(request.full_url, 429, '', {}, response)
                return response
            result = []
            def call():
                try: live_voice.start_session('offer', KEY, opener, live_voice.StartLimiter(), cancelled=cancelled.is_set)
                except live_voice.VoiceError as exc: result.append(exc.code)
                finally: done.set()
            thread = Thread(target=call); thread.start()
            self.assertTrue(entered.wait(1)); cancelled.set()
            self.assertTrue(done.wait(1)); thread.join()
            right.settimeout(1)
            self.assertEqual(right.recv(1), b'', 'actual upstream socket must observe EOF')
            self.assertEqual(result, ['VOICE_NETWORK'])
            left.close(); right.close()

    def test_delegate_disconnect_aborts_socket_and_forwards_request_id(self):
        left, right, response = self.pair()
        cancelled, entered, done = Event(), Event(), Event()
        sent, result = {}, []
        class Connection:
            sock = left
            def __init__(self, *args, **kwargs): pass
            def request(self, method, path, body, headers): sent.update(headers); entered.set()
            def getresponse(self): return response
            def close(self): left.close()
        def call():
            result.append(live_voice.answer([{'role': 'user', 'text': 'Synthetic'}], 1, Connection,
                          cancelled=cancelled.is_set, request_id='synthetic-request-id'))
            done.set()
        thread = Thread(target=call); thread.start()
        self.assertTrue(entered.wait(1)); cancelled.set()
        self.assertTrue(done.wait(1)); thread.join()
        right.settimeout(1)
        self.assertEqual(right.recv(1), b'')
        self.assertEqual(sent['X-Request-Id'], 'synthetic-request-id')
        self.assertEqual(result, [{'status': 'error', 'content': live_voice.FAILED}])

    def test_delegate_trickle_is_total_time_bounded(self):
        class Response:
            status = 200
            def __iter__(self):
                while True:
                    time.sleep(.01)
                    yield b'{"type":"start"}\n'
            def close(self): pass
        class Connection:
            def __init__(self,*args,**kwargs): pass
            def request(self,*args,**kwargs): pass
            def getresponse(self): return Response()
            def close(self): pass
        with patch.object(live_voice, 'DELEGATE_SECONDS', .05):
            start = time.monotonic()
            result = live_voice.answer([{'role':'user','text':'Synthetic'}], 1, Connection)
            self.assertLess(time.monotonic()-start, .4)
            self.assertEqual(result['status'], 'error')

    def test_transferred_admission_releases_exactly_once_on_every_exit(self):
        for path in ('invalid', 'already-cancelled', 'thread-failure', 'success'):
            slots = BoundedSemaphore(1); slots.acquire()
            operation = live_voice.VoiceOperation(.1, cancelled=lambda: path == 'already-cancelled', release=slots.release)
            with self.subTest(path=path):
                try:
                    if path == 'thread-failure':
                        with patch('live_voice.Thread.start', side_effect=RuntimeError('synthetic')):
                            operation.run(lambda: None)
                    elif path == 'invalid':
                        operation.run(lambda: live_voice.start_session('', KEY, operation=operation))
                    else:
                        operation.run(lambda: 1)
                except (TimeoutError, RuntimeError, live_voice.VoiceError): pass
                self.assertTrue(slots.acquire(timeout=1))
                self.assertFalse(slots.acquire(blocking=False))
                slots.release()

    def test_cancel_during_connect_closes_late_socket_before_any_bytes_are_sent(self):
        import socket
        from http.client import HTTPConnection
        left, right = socket.socketpair()
        entered, connected = Event(), Event()
        slots = BoundedSemaphore(1); slots.acquire()
        operation = live_voice.VoiceOperation(.05, release=slots.release)
        def connect(*args, **kwargs):
            entered.set(); connected.wait(1)
            return left
        try:
            with patch('live_voice.socket.create_connection', side_effect=connect):
                with self.assertRaises(TimeoutError):
                    operation.run(lambda: live_voice._connection(HTTPConnection, operation, 'synthetic.invalid', 1).request('POST', '/', body=b'synthetic'))
                self.assertTrue(entered.is_set())
                self.assertFalse(slots.acquire(blocking=False))
                connected.set()
                self.assertTrue(slots.acquire(timeout=1)); slots.release()
            right.settimeout(1)
            self.assertEqual(right.recv(1), b'')
            self.assertEqual(left.fileno(), -1)
        finally:
            connected.set(); left.close(); right.close()

    def test_tls_handshake_is_cancelled_without_sending_request(self):
        import socket
        from types import SimpleNamespace
        left, right = socket.socketpair()
        entered = Event()
        slots = BoundedSemaphore(1); slots.acquire()
        operation = live_voice.VoiceOperation(.05, release=slots.release)
        class RawSocket:
            def setsockopt(self, *args): pass  # AF_UNIX has no TCP_NODELAY.
            def shutdown(self, how): left.shutdown(how)
            def close(self): left.close()
        class TLS:
            def do_handshake(self): entered.set(); left.recv(1)
            def shutdown(self, how): left.shutdown(how)
            def close(self): left.close()
        def call():
            connection = live_voice._connection(live_voice._HTTPSConnection, operation, 'synthetic.invalid')
            connection.operation = operation
            connection._context = SimpleNamespace(wrap_socket=lambda *args, **kwargs: TLS())
            connection.request('POST', '/', body=b'synthetic')
        try:
            with patch('live_voice.socket.create_connection', return_value=RawSocket()):
                with self.assertRaises(TimeoutError): operation.run(call)
                self.assertTrue(entered.is_set())
                self.assertTrue(slots.acquire(timeout=1)); slots.release()
            right.settimeout(1)
            self.assertEqual(right.recv(1), b'')
        finally: left.close(); right.close()

    def test_cleanup_failure_still_releases_admission_and_finishes(self):
        slots = BoundedSemaphore(1); slots.acquire()
        operation = live_voice.VoiceOperation(.05, release=slots.release)
        class BrokenClose:
            def close(self): raise ValueError('synthetic cleanup failure')
        operation.resources.append(BrokenClose())
        try: operation.run(lambda: 1)
        except TimeoutError: pass
        self.assertTrue(slots.acquire(timeout=1))
        self.assertTrue(operation.finished.is_set())
        slots.release()

class GatewayCancellationTests(unittest.TestCase):
    pair = SocketTests.pair
    def test_gateway_disconnect_cancels_session_and_delegate_upstream(self):
        from http.client import HTTPConnection
        from test_gateway_controls import listener
        for action in ('session', 'delegate'):
            left, right, response = self.pair()
            entered = Event()
            class Connection:
                sock = left
                def __init__(self, *args, **kwargs): pass
                def request(self, *args, **kwargs): entered.set()
                def getresponse(self): return response
                def close(self): left.close()
            def opener(request, timeout): entered.set(); return response
            start, answer = live_voice.start_session, live_voice.answer
            def session(sdp, **kwargs): return start(sdp, KEY, opener, **kwargs)
            def delegate(transcript, port, **kwargs): return answer(transcript, port, Connection, **kwargs)
            with listener({'WSP_MAX_AI_REQUESTS': '1'}, origin='') as server, patch('live_voice.start_session', side_effect=session), patch('live_voice.answer', side_effect=delegate):
                client = HTTPConnection('127.0.0.1', server.server_port, timeout=2)
                client.request('POST', '/coach-api/live/' + action, body=json.dumps({'sdp':'offer','transcript':[{'role':'user','text':'Synthetic'}]}), headers={'Content-Type':'application/json'})
                self.assertTrue(entered.wait(1))
                client.close()
                right.settimeout(1)
                self.assertEqual(right.recv(1), b'')
                self.assertTrue(server.controls.ai_slots.acquire(timeout=1)); server.controls.ai_slots.release()

    def test_gateway_early_disconnect_never_reaches_provider(self):
        from http.client import HTTPConnection
        from server import Handler
        from test_gateway_controls import listener
        entered, proceed = Event(), Event()
        class HeldHandler(Handler):
            def live(self, action):
                entered.set(); proceed.wait(1)
                return super().live(action)
        with listener({'WSP_MAX_AI_REQUESTS':'1'}, handler=HeldHandler, origin='') as server, patch('live_voice.start_session') as provider:
            client=HTTPConnection('127.0.0.1',server.server_port,timeout=2)
            client.request('POST','/coach-api/live/session',body=b'{"sdp":"offer"}',headers={'Content-Type':'application/json'})
            self.assertTrue(entered.wait(1)); client.close(); proceed.set()
            self.assertTrue(server.controls.ai_slots.acquire(timeout=1)); server.controls.ai_slots.release()
            provider.assert_not_called()


if __name__ == '__main__':
    unittest.main()
