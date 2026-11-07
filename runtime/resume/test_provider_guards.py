"""Synthetic transports only: no provider, keychain, renderer, or real credentials."""
import io
import json
import os
import socket
import threading
import time
import unittest
from urllib.error import HTTPError
from unittest.mock import patch

import ai_service as ai
import job_web_search as jobs
import voice_service as voice
from render_process import CANCELLED


class ProviderGuards(unittest.TestCase):
    def setUp(self):
        self.env = patch.dict(os.environ, {}, clear=True)
        self.env.start()
        self.addCleanup(self.env.stop)

    def test_resume_ai_is_deepseek_only(self):
        with patch.dict(os.environ, {"OPENAI_API_KEY": "synthetic-openai", "AI_PROVIDER": "openai"}):
            with self.assertRaises(ai.AIError) as caught:
                ai._provider()
            self.assertEqual(caught.exception.code, "AI_NOT_CONFIGURED")
            self.assertFalse(ai.provider_status()["configured"])
        with patch.dict(os.environ, {"DEEPSEEK_API_KEY": "synthetic-deepseek", "OPENAI_API_KEY": "synthetic-openai"}):
            provider, url, _, key = ai._provider()
            self.assertEqual((provider, key), ("deepseek", "synthetic-deepseek"))
            self.assertTrue(url.startswith("https://api.deepseek.com/"))

    def test_kill_switch_blocks_all_transports(self):
        with patch.dict(os.environ, {"AI_DISABLED": "1", "GEMINI_API_KEY": "synthetic-only-key-0000"}), \
             patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
             patch("urllib.request.urlopen", side_effect=AssertionError("provider called")), \
             patch.object(jobs, "build_opener", side_effect=AssertionError("provider called")):
            for call in [lambda: ai.responses_json({}, {}), lambda: voice._request("models/test", {}), lambda: jobs._request({})]:
                with self.subTest(call=call), self.assertRaises((ai.AIError, ValueError)):
                    call()

    def test_total_deadline_cancels_blocked_body(self):
        left, right = socket.socketpair()
        stream = left.makefile("rb")
        class Response:
            fp = type("FP", (), {"raw": type("Raw", (), {"_sock": left})()})()
            def read(self, size):
                return stream.read(size)
            def __enter__(self):
                return self
            def __exit__(self, *_):
                stream.close(); left.close()
        rescue = threading.Timer(.5, lambda: right.shutdown(socket.SHUT_RDWR))
        rescue.start()
        try:
            with patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
                 patch("urllib.request.urlopen", return_value=Response()):
                started = time.monotonic()
                with self.assertRaises(ai.AIError) as error:
                    ai.responses_json({}, {}, timeout_seconds=.06, request_attempts=1)
                self.assertEqual(error.exception.code, "AI_TIMEOUT")
                self.assertLess(time.monotonic() - started, .5)
                right.settimeout(.5)
                self.assertEqual(right.recv(1), b"")
        finally:
            rescue.cancel(); right.close(); left.close()

    def test_caller_abort_prevents_transport(self):
        token = CANCELLED.set(lambda: True)
        try:
            with patch("urllib.request.urlopen", side_effect=AssertionError("provider called")):
                with self.assertRaises(ai.AIError) as error:
                    voice._request("models/test", {}, key="synthetic")
                self.assertEqual(error.exception.code, "AI_CANCELLED")
        finally:
            CANCELLED.reset(token)

    def test_caller_abort_ends_inflight_transport(self):
        import provider_guard
        cancelled, release, entered, finished = [threading.Event() for _ in range(4)]
        slots = threading.BoundedSemaphore(1)
        def transport(*_args, **_kwargs):
            entered.set()
            release.wait(.5)
            finished.set()
            return io.BytesIO(b'{}')
        def disconnect():
            if entered.wait(.5):
                cancelled.set()
        thread = threading.Thread(target=disconnect)
        token = CANCELLED.set(cancelled.is_set)
        thread.start()
        try:
            with patch.object(provider_guard, "_SLOTS", slots), \
                 patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
                 patch("urllib.request.urlopen", side_effect=transport) as opened:
                started = time.monotonic()
                with self.assertRaises(ai.AIError) as error:
                    ai.responses_json({}, {}, timeout_seconds=1)
                self.assertEqual(error.exception.code, "AI_CANCELLED")
                self.assertLess(time.monotonic() - started, .5)
                self.assertEqual(opened.call_count, 1)
                release.set()
                self.assertTrue(finished.wait(.5))
                self.assertTrue(slots.acquire(timeout=.5))
                slots.release()
        finally:
            release.set()
            CANCELLED.reset(token)
            thread.join(.5)

    def test_background_admission_precedes_provider_and_fails_closed(self):
        calls = []
        class Opener:
            def open(self, request, timeout):
                calls.append(request)
                if request.full_url.endswith("/_internal/ai-admission"):
                    return io.BytesIO(b'{"ok":false}')
                raise AssertionError("provider called without admission")
        with patch.dict(os.environ, {"WSP_INTERNAL_AI_TOKEN": "synthetic-token", "WSP_INTERNAL_GATEWAY_ORIGIN": "http://127.0.0.1:12345", "GEMINI_API_KEY": "synthetic-only-key-0000"}), \
             patch.object(jobs, "build_opener", return_value=Opener()):
            with self.assertRaises(ValueError):
                jobs._request({}, background=True)
        self.assertEqual(len(calls), 1)
        self.assertEqual(json.loads(calls[0].data), {"operation": "job-search"})
        self.assertEqual(calls[0].get_header("Origin"), "http://127.0.0.1:12345")
        self.assertEqual(calls[0].get_header("X-wsp-internal"), "synthetic-token")

    def test_hosted_missing_admission_blocks_before_provider(self):
        with patch.dict(os.environ, {"RENDER": "true", "GEMINI_API_KEY": "synthetic-only-key-0000"}), \
             patch.object(jobs, "build_opener", side_effect=AssertionError("provider called")):
            with self.assertRaises(ValueError):
                jobs._request({}, background=True)

    def test_valid_success_and_usage_log_exclude_private_text(self):
        import provider_guard
        payload = {"output": [{"type": "message", "content": [{"type": "output_text", "text": '{"reply":"private answer"}'}]}],
                   "usage": {"input_tokens": 12, "output_tokens": 3, "total_tokens": 15, "secret": "not logged"}}
        with patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
             patch("urllib.request.urlopen", return_value=io.BytesIO(json.dumps(payload).encode())), \
             self.assertLogs("provider_guard", level="INFO") as logs:
            self.assertEqual(ai.responses_json({}, {"private": "prompt"}), {"reply": "private answer"})
        record = json.loads(logs.records[0].message)
        self.assertEqual(record["input_tokens"], 12)
        self.assertNotIn("private", logs.output[0])
        self.assertNotIn("synthetic", logs.output[0])
        self.assertNotIn("provider.invalid", logs.output[0])

    def test_retry_shares_original_deadline(self):
        import urllib.error
        clock = [0.0]
        def backoff(_seconds):
            clock[0] = 11.0
        with patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
             patch("urllib.request.urlopen", side_effect=urllib.error.HTTPError("synthetic", 503, "unavailable", {}, None)) as transport, \
             patch("time.monotonic", side_effect=lambda: clock[0]), patch("time.sleep", side_effect=backoff):
            with self.assertRaises(ai.AIError) as error:
                ai.responses_json({}, {}, timeout_seconds=10)
        self.assertEqual(error.exception.code, "AI_TIMEOUT")
        self.assertEqual(transport.call_count, 1)

    def test_background_success_and_foreground_no_double_admission(self):
        calls = []
        class Opener:
            def open(self, request, timeout):
                calls.append(request.full_url)
                return io.BytesIO(b'{"ok":true}' if request.full_url.endswith("/_internal/ai-admission") else b'{"candidates":[]}')
        with patch.dict(os.environ, {"WSP_INTERNAL_AI_TOKEN": "synthetic-token", "WSP_INTERNAL_GATEWAY_ORIGIN": "http://127.0.0.1:12345", "GEMINI_API_KEY": "synthetic-only-key-0000"}), \
             patch.object(jobs, "build_opener", return_value=Opener()):
            self.assertEqual(jobs._request({}, background=True), {"candidates": []})
            self.assertEqual(jobs._request({}), {"candidates": []})
        self.assertEqual(len(calls), 3)
        self.assertTrue(calls[0].endswith("/_internal/ai-admission"))
        self.assertEqual(calls[1], calls[2])

    def test_local_background_without_credentials_is_unlimited(self):
        class Opener:
            def open(self, request, timeout):
                self.request = request
                return io.BytesIO(b'{"candidates":[]}')
        transport = Opener()
        with patch.dict(os.environ, {"GEMINI_API_KEY": "synthetic-only-key-0000"}), patch.object(jobs, "build_opener", return_value=transport):
            self.assertEqual(jobs._request({}, background=True), {"candidates": []})
        self.assertIn("generateContent", transport.request.full_url)

    def test_body_size_and_invalid_envelope_remain_typed(self):
        for raw in [b"x" * 2_000_001, b"[]", b"not json"]:
            with patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
                 patch("urllib.request.urlopen", return_value=io.BytesIO(raw)), self.assertRaises(ai.AIError) as error:
                ai.responses_json({}, {})
            self.assertEqual(error.exception.code, "AI_MALFORMED")
            if len(raw) > 2_000_000:
                self.assertEqual(str(error.exception), "AI response exceeded the safe size limit.")

    def test_late_connect_retains_capacity_until_worker_exits(self):
        import provider_guard
        slots = threading.BoundedSemaphore(1)
        unblock, done = threading.Event(), threading.Event()
        def transport(*args, **kwargs):
            unblock.wait(1)
            done.set()
            return io.BytesIO(b'{}')
        try:
            with patch.object(provider_guard, "_SLOTS", slots), \
                 patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
                 patch("urllib.request.urlopen", side_effect=transport) as opened:
                with self.assertRaises(ai.AIError) as error:
                    ai.responses_json({}, {}, timeout_seconds=.04)
                self.assertEqual(error.exception.code, "AI_TIMEOUT")
                with self.assertRaises(ai.AIError) as error:
                    ai.responses_json({}, {}, timeout_seconds=.04)
                self.assertEqual(error.exception.code, "AI_UNAVAILABLE")
                self.assertEqual(opened.call_count, 1)
                unblock.set()
                self.assertTrue(done.wait(.5))
                self.assertTrue(slots.acquire(timeout=.5))
                slots.release()
        finally:
            unblock.set()

    def http_error_with_socket(self, status):
        connection, peer = socket.socketpair()
        class ErrorBody(io.BytesIO):
            def read(self, *_args):
                raise AssertionError("Error bodies must never be read")
            def close(self):
                connection.close()
                super().close()
        body = ErrorBody(b"private provider error")
        self.addCleanup(peer.close)
        self.addCleanup(body.close)
        peer.settimeout(.2)
        return HTTPError("https://provider.invalid", status, "synthetic error", {}, body), body, peer

    def test_http_errors_close_without_reading_on_all_terminal_paths(self):
        for name, call in [
            ("text", lambda: ai.responses_json({}, {}, request_attempts=1)),
            ("dictation", lambda: voice._request("models/test", {}, key="synthetic")),
            ("research", lambda: jobs._request({})),
            ("background-admission", lambda: jobs._request({}, background=True)),
        ]:
            error, body, peer = self.http_error_with_socket(403)
            with self.subTest(path=name), \
                 patch.dict(os.environ, {"GEMINI_API_KEY": "synthetic-only-key-0000", "WSP_INTERNAL_AI_TOKEN": "synthetic-token", "WSP_INTERNAL_GATEWAY_ORIGIN": "http://127.0.0.1:12345"}), \
                 patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
                 patch("urllib.request.urlopen", side_effect=error) as transport, \
                 patch.object(jobs, "build_opener") as opener:
                opener.return_value.open.side_effect = error
                with self.assertRaises((ai.AIError, ValueError)):
                    call()
                self.assertTrue(body.closed, name)
                self.assertEqual(peer.recv(1), b"", name)
                self.assertEqual(transport.call_count + opener.return_value.open.call_count, 1)

    def test_http_error_closes_before_text_retry(self):
        error, body, peer = self.http_error_with_socket(503)
        calls = []
        def transport(*_args, **_kwargs):
            calls.append(True)
            if len(calls) == 1:
                raise error
            self.assertTrue(body.closed, "Retry began with its preceding error socket still open")
            self.assertEqual(peer.recv(1), b"")
            return io.BytesIO(b'{"output":[{"type":"message","content":[{"type":"output_text","text":"{\\"reply\\":\\"ok\\"}"}]}]}')
        with patch.object(ai, "_provider", return_value=("deepseek", "https://provider.invalid", "deepseek-flash", "synthetic")), \
             patch("urllib.request.urlopen", side_effect=transport), patch("time.sleep"):
            self.assertEqual(ai.responses_json({}, {}), {"reply": "ok"})
        self.assertEqual(len(calls), 2)

    def test_http_logs_exclude_private_url_body_and_message(self):
        import server
        import provider_guard
        handler = object.__new__(server.Handler)
        handler.command = "POST"
        handler.headers = {"X-Request-Id": "synthetic-request"}
        handler.client_address = ("127.0.0.1", 12345)
        handler.path = "/api/coach?email=private@example.org"
        with self.assertLogs("provider_guard", level="INFO") as logs:
            handler.log_message('"%s" %s %s', "POST " + handler.path + " HTTP/1.1", "200", "123")
            handler.log_message("private body or provider response: %s", "private@example.org")
        self.assertNotIn("private", " ".join(logs.output))
        self.assertNotIn("/api/coach", " ".join(logs.output))
        record = json.loads(logs.records[0].message)
        self.assertEqual(record["requestId"], "synthetic-request")
        self.assertEqual(record["status"], 200)

    def test_malformed_dictation_is_typed(self):
        import base64, wave
        audio = io.BytesIO()
        with wave.open(audio, "wb") as wav:
            wav.setnchannels(1); wav.setsampwidth(2); wav.setframerate(16000); wav.writeframes(b"\0" * 3200)
        with patch.object(voice, "_request", return_value={"candidates": [{"finishReason": "STOP"}]}):
            self.assertEqual(voice.transcribe_audio({"audio": base64.b64encode(audio.getvalue()).decode()}), {"text": ""})
        for payload in [{"candidates": {}}, {"candidates": [None]}, {"candidates": [{"finishReason": "STOP", "content": {"parts": [None]}}]}]:
            with self.subTest(payload=payload), patch.object(voice, "_request", return_value=payload):
                with self.assertRaises(ai.AIError):
                    voice.transcribe_audio({"audio": base64.b64encode(audio.getvalue()).decode()})


if __name__ == "__main__":
    unittest.main()
