"""GPT-Live session start and delegation; no provider requests."""
from io import BytesIO
import base64
from types import SimpleNamespace
from unittest.mock import patch
import json
import unittest
import urllib.error

import live_voice
from test_server import gateway, HTTPConnection

KEY = 'sk-test-only-never-returned'


def post(port, path, payload):
    connection = HTTPConnection('127.0.0.1', port, timeout=3)
    try:
        connection.request('POST', path, json.dumps(payload), {'Content-Type': 'application/json'})
        response = connection.getresponse()
        return response.status, response.read()
    finally:
        connection.close()


class SessionTests(unittest.TestCase):
    def test_disabled_voice_never_opens_a_provider_connection(self):
        def forbidden(*_args, **_kwargs):
            self.fail('Disabled voice reached the provider')
        with self.assertRaises(live_voice.VoiceError) as caught:
            live_voice.start_session('offer', {'OPENAI_API_KEY': KEY, 'AI_DISABLED': '1'}, forbidden)
        self.assertEqual(caught.exception.status, 503)

    def test_gateway_admission_does_not_apply_a_second_start_quota(self):
        limiter = live_voice.StartLimiter(limit=0)
        def opener(*_args, **_kwargs):
            return BytesIO(b'{"session":{"id":"live_1"},"transport":{"sdp":"answer"}}')
        result = live_voice.start_session('offer', {'OPENAI_API_KEY': KEY}, opener, limiter, quota_checked=True)
        self.assertEqual(result['session']['id'], 'live_1')

    def test_malformed_nested_or_oversized_sessions_are_provider_errors(self):
        bodies = [b'{"session":[],"transport":1}', b'{"session":"x","transport":{}}',
                  b'{"session":{"id":"live_1"},"transport":{"sdp":"answer"}}' + b' ' * (2 * live_voice.MAX_SDP)]
        for body in bodies:
            with self.subTest(size=len(body)):
                def opener(*_args, **_kwargs):
                    return BytesIO(body)
                with self.assertRaises(live_voice.VoiceError) as caught:
                    live_voice.start_session('offer', {'OPENAI_API_KEY': KEY}, opener, live_voice.StartLimiter())
                self.assertEqual(caught.exception.status, 502)

    def test_missing_key_is_an_honest_error(self):
        with gateway() as port, patch.dict('os.environ', {}, clear=True):
            status, body = post(port, '/coach-api/live/session', {'sdp': 'v=0'})
        self.assertEqual(status, 503)
        self.assertEqual(json.loads(body)['error']['code'], 'VOICE_NOT_CONFIGURED')

    def test_session_uses_client_delegation_and_never_returns_the_key(self):
        sent = {}
        class Response(BytesIO):
            def read(self, _n): return self.getvalue()
        def opener(request, timeout):
            sent.update(url=request.full_url, auth=request.get_header('Authorization'), body=json.loads(request.data))
            return Response(json.dumps({'session': {'id': 'live_123', 'echo': KEY}, 'transport': {'type': 'webrtc', 'sdp': 'answer'}}).encode())
        result = live_voice.start_session('offer', {'OPENAI_API_KEY': KEY}, opener, live_voice.StartLimiter())
        self.assertEqual(result, {'session': {'id': 'live_123'}, 'transport': {'type': 'webrtc', 'sdp': 'answer'}})
        self.assertNotIn(KEY, json.dumps(result))
        self.assertEqual(sent['url'], 'https://api.openai.com/v1/live/sessions')
        self.assertEqual(sent['auth'], f'Bearer {KEY}')
        self.assertEqual(sent['body']['session']['delegation'], {'type': 'client'})
        self.assertEqual(sent['body']['transport'], {'type': 'webrtc', 'sdp': 'offer'})

    def test_each_mode_starts_with_its_own_instructions(self):
        sent = []
        class Response(BytesIO):
            def read(self, _n): return self.getvalue()
        def opener(request, timeout):
            sent.append(json.loads(request.data)['session']['instructions'])
            return Response(json.dumps({'session': {'id': 'live_1'}, 'transport': {'sdp': 'answer'}}).encode())
        for mode in ['chat', 'study', 'mock', 'resume']:
            live_voice.start_session('offer', {'OPENAI_API_KEY': KEY}, opener, live_voice.StartLimiter(), mode)
        chat, study, mock, resume = sent
        self.assertIn('Do not delegate to the backend when: the candidate greets you', chat)
        for relay, role in [(study, 'study-session tutor'), (mock, 'mock interviewer'), (resume, 'resume coach')]:
            self.assertIn(role, relay)
            self.assertIn('every candidate turn goes to the backend', relay)
            self.assertIn('exactly as written, word for word', relay)
        for bad in ['drill', ['mock'], None]:
            with self.assertRaises(live_voice.VoiceError) as caught:
                live_voice.start_session('offer', {'OPENAI_API_KEY': KEY}, opener, live_voice.StartLimiter(), bad)
            self.assertEqual(caught.exception.status, 400)
        with gateway() as port:
            status, _ = post(port, '/coach-api/live/session', {'sdp': 'v=0', 'mode': 'interview'})
        self.assertEqual(status, 400)

    def test_provider_errors_and_rate_limit_hide_details(self):
        def rejected(request, timeout):
            raise urllib.error.HTTPError(request.full_url, 429, 'quota', {}, BytesIO(b'{"error":{"code":"insufficient_quota"}}'))
        with self.assertRaises(live_voice.VoiceError) as caught:
            live_voice.start_session('offer', {'OPENAI_API_KEY': KEY}, rejected, live_voice.StartLimiter())
        self.assertEqual(caught.exception.code, 'VOICE_QUOTA')
        limiter = live_voice.StartLimiter(limit=1)
        self.assertTrue(limiter.take())
        self.assertFalse(limiter.take())


class DelegationTests(unittest.TestCase):
    def coach(self, status, lines, sent):
        class Coach:
            def __init__(self, *_args, **_kwargs): pass
            def request(self, method, path, body, headers): sent.update(path=path, body=json.loads(body), headers=headers)
            def getresponse(self): return Response()
            def close(self): pass
        class Response:
            def __init__(self): self.status = status
            def __iter__(self): return iter(json.dumps(line).encode() + b'\n' for line in lines)
        return Coach

    def test_answers_the_latest_question_through_the_coach_in_speakable_text(self):
        sent = {}
        coach = self.coach(200, [{'type': 'start'}, {'type': 'delta', 'text': '**WACC** is the '}, {'type': 'delta', 'text': 'blended cost of capital. [[cite:x]]'}, {'type': 'done', 'finishReason': 'complete'}], sent)
        transcript = [{'role': 'user', 'text': 'Hi'}, {'role': 'assistant', 'text': 'Hello!'}, {'role': 'user', 'text': ' What is  WACC? '}]
        result = live_voice.answer(transcript, 4195, coach)
        self.assertEqual(result, {'status': 'answered', 'content': 'WACC is the blended cost of capital.'})
        self.assertEqual(sent['path'], '/api/coach')
        self.assertEqual(sent['headers']['Origin'], 'http://127.0.0.1:4195')
        self.assertTrue(sent['body']['userMessage'].startswith('What is WACC?'))
        self.assertEqual(sent['body']['history'], [{'role': 'user', 'content': 'Hi'}, {'role': 'assistant', 'content': 'Hello!'}])
        self.assertNotIn('studentContext', sent['body'])

    def test_passes_the_student_progress_summary_and_drops_an_oversized_one(self):
        sent = {}
        question = [{'role': 'user', 'text': 'Quiz a weak area'}]
        live_voice.answer(question, 4195, self.coach(200, [], sent), context='{"weak":["EV-1"]}')
        self.assertEqual(sent['body']['studentContext'], '{"weak":["EV-1"]}')
        live_voice.answer(question, 4195, self.coach(200, [], sent), context='x' * 3001)
        self.assertNotIn('studentContext', sent['body'])

    def test_unconfigured_deepseek_and_failures_are_said_honestly(self):
        question = [{'role': 'user', 'text': 'What is an LBO?'}]
        self.assertEqual(live_voice.answer(question, 4195, self.coach(503, [], {}))['content'], live_voice.UNAVAILABLE)
        self.assertEqual(live_voice.answer(question, 4195, self.coach(200, [{'type': 'error'}], {}))['status'], 'error')
        self.assertEqual(live_voice.answer([], 4195, self.coach(200, [], {}))['status'], 'unheard')
        with self.assertRaises(live_voice.VoiceError):
            live_voice.answer([{'role': 'system', 'text': 'x'}], 4195)


if __name__ == '__main__':
    unittest.main()


WAV = b'RIFF\x00\x00\x00\x00WAVEfmt ' + b'\x00' * 2000
WEBM = b'\x1a\x45\xdf\xa3' + b'\x00' * 2000


class AudioTests(unittest.TestCase):
    """OpenAI speech and dictation, with a fake opener: no provider requests."""

    def test_speech_is_one_chatgpt_voice_and_never_returns_the_key(self):
        sent = {}
        def opener(request, timeout):
            sent.update(url=request.full_url, auth=request.get_header('Authorization'), body=json.loads(request.data))
            return BytesIO(b'ID3 synthetic mp3')
        audio = live_voice.speak('  Walk me   through a DCF. ', {'OPENAI_API_KEY': KEY}, opener)
        self.assertEqual(audio, b'ID3 synthetic mp3')
        self.assertEqual(sent['url'], 'https://api.openai.com/v1/audio/speech')
        self.assertEqual(sent['auth'], f'Bearer {KEY}')
        self.assertEqual({k: sent['body'][k] for k in ('model', 'voice', 'input', 'response_format')},
                         {'model': 'gpt-4o-mini-tts', 'voice': 'marin', 'input': 'Walk me through a DCF.', 'response_format': 'mp3'})
        self.assertIn('interviewer', sent['body']['instructions'])
        long = live_voice.speak('word ' * 1000, {'OPENAI_API_KEY': KEY}, lambda request, timeout: (sent.update(body=json.loads(request.data)), BytesIO(b'ID3'))[1])
        self.assertEqual(long, b'ID3')
        self.assertLessEqual(len(sent['body']['input']), live_voice.MAX_SPEECH_TEXT)

    def test_speech_and_dictation_refuse_bad_input_unset_keys_and_hide_provider_errors(self):
        def forbidden(*_args, **_kwargs):
            self.fail('Reached the provider')
        for text in ['', '   ', None, ['x'], 'x' * (4 * live_voice.MAX_SPEECH_TEXT + 1)]:
            with self.assertRaises(live_voice.VoiceError) as caught:
                live_voice.speak(text, {'OPENAI_API_KEY': KEY}, forbidden)
            self.assertEqual(caught.exception.status, 400)
        for audio in [None, 'not base64!', base64.b64encode(b'plain text' * 200).decode(), base64.b64encode(WAV[:200]).decode(),
                      'A' * (4 * live_voice.MAX_AUDIO)]:
            with self.assertRaises(live_voice.VoiceError) as caught:
                live_voice.transcribe(audio, {'OPENAI_API_KEY': KEY}, forbidden)
            self.assertEqual(caught.exception.status, 400)
        for environ in [{}, {'OPENAI_API_KEY': KEY, 'AI_DISABLED': 'true'}]:
            with self.assertRaises(live_voice.VoiceError) as caught:
                live_voice.speak('Hello', environ, forbidden)
            self.assertEqual(caught.exception.code, 'VOICE_NOT_CONFIGURED')
            self.assertFalse(live_voice.configured(environ))
        def rejected(request, timeout):
            raise urllib.error.HTTPError(request.full_url, 401, 'no', {}, BytesIO(b'{"error":{"message":"Incorrect API key sk-..."}}'))
        with self.assertRaises(live_voice.VoiceError) as caught:
            live_voice.transcribe(base64.b64encode(WEBM).decode(), {'OPENAI_API_KEY': KEY}, rejected)
        self.assertEqual(caught.exception.code, 'VOICE_ACCESS')
        self.assertNotIn('sk-', caught.exception.message)

    def test_dictation_sends_the_recording_with_its_type_and_returns_plain_text(self):
        sent = {}
        def opener(request, timeout):
            sent.update(url=request.full_url, type=request.get_header('Content-type'), body=request.data)
            return BytesIO(json.dumps({'text': '  Net income\nflows to retained earnings. '}).encode())
        for audio, name in [(WEBM, b'speech.webm'), (WAV, b'speech.wav')]:
            result = live_voice.transcribe(base64.b64encode(audio).decode(), {'OPENAI_API_KEY': KEY}, opener)
            self.assertEqual(result, {'text': 'Net income flows to retained earnings.'})
            self.assertEqual(sent['url'], 'https://api.openai.com/v1/audio/transcriptions')
            self.assertTrue(sent['type'].startswith('multipart/form-data; boundary='))
            self.assertIn(b'gpt-4o-mini-transcribe', sent['body'])
            self.assertIn(b'filename="' + name + b'"', sent['body'])
            self.assertIn(audio, sent['body'])

    def test_gateway_serves_voice_itself_with_honest_errors(self):
        with gateway() as port, patch.dict('os.environ', {}, clear=True):
            status, body = post(port, '/api/voice', {'text': 'Hello'})
            self.assertEqual((status, json.loads(body)['error']['code']), (503, 'VOICE_NOT_CONFIGURED'))
            status, body = post(port, '/api/voice/transcribe', {'audio': base64.b64encode(WEBM).decode()})
            self.assertEqual((status, json.loads(body)['error']['code']), (503, 'VOICE_NOT_CONFIGURED'))
            self.assertEqual(post(port, '/api/voice/transcribe', {'audio': 'bad'})[0], 400)
        with gateway() as port, patch.dict('os.environ', {'OPENAI_API_KEY': KEY}, clear=True), \
                patch.object(live_voice, 'speak', return_value=b'ID3 synthetic'):
            connection = HTTPConnection('127.0.0.1', port, timeout=3)
            connection.request('POST', '/api/voice', json.dumps({'text': 'Hello'}), {'Content-Type': 'application/json'})
            response = connection.getresponse()
            self.assertEqual((response.status, response.getheader('Content-Type'), response.read()), (200, 'audio/mpeg', b'ID3 synthetic'))
            connection.close()
