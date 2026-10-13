"""GPT-Live voice for the AI Coach: session start, and client delegation answered by DeepSeek.

GPT-Live only listens and speaks. In chat, delegated turns are answered here through the Coach's
DeepSeek path. In a study session, mock interview or the Resume Builder's Coach the browser runs each
turn through the same /api/session, /api/interview or Resume Coach call as a typed message, so the
session only needs that mode's instructions: relay every candidate turn and say the reply as written.

OPENAI_API_KEY stays in this process. The browser receives only the session ID and the SDP answer
(https://developers.openai.com/api/docs/guides/voice-webrtc?api=live).
"""
from collections import deque
from contextlib import closing
from http.client import HTTPConnection, HTTPSConnection
from pathlib import Path
from threading import BoundedSemaphore, Event, Lock, Thread
from uuid import uuid4
import json
import os
import re
import socket
import time
import urllib.error
import urllib.request

PROJECT = Path(__file__).resolve().parent.parent
LIVE_SESSIONS_URL = 'https://api.openai.com/v1/live/sessions'
MAX_SDP = 64 * 1024
# Only for callers without gateway admission; the gateway passes quota_checked=True.
STARTS_PER_WINDOW, WINDOW_SECONDS = 6, 600
MAX_SPOKEN = 900  # well inside the 500-token limit for session.commentary.append

# Structure from https://developers.openai.com/api/docs/guides/live-prompting
INSTRUCTIONS = """# Role and personality
You are the voice of the Wall Street Prep AI Coach, helping a candidate prepare for investment banking interviews. Be warm, calm and brief: one to three short sentences per turn, then let the candidate talk. Say finance acronyms such as DCF, EV, EBITDA, LBO, WACC and M&A letter by letter. If the candidate sounds unsure, slow down and offer one small next step.

# Backchannel policy
Use light backchannels. Acknowledge naturally without competing with the candidate.

# Interruption policy
When the candidate interrupts, stop speaking and listen.

# Delegation policy
Backend tools: the Wall Street Prep Coach, which answers finance and interview questions using the Wall Street Prep question bank.
Delegate to the backend when: the candidate asks any finance, accounting, valuation, modeling, deal or interview question, asks for a practice question, or asks you to check an answer.
Do not delegate to the backend when: the candidate greets you, thanks you, asks you to repeat or slow down, or makes small talk.
Wait for the backend result before answering. Never guess or invent questions, answers, numbers or sources while waiting. Say the backend's answer in your own words, briefly. If the backend says it cannot answer, tell the candidate so honestly."""

VOICE_NOTE = ('\n\n[Live voice: the request above is a speech transcript and may contain recognition mistakes. '
              'Reply in at most three short spoken sentences of plain text, with no markdown, lists, tables or links. '
              'Keep finance acronyms such as DCF, EV, EBITDA, LBO, WACC and M&A in capitals. '
              'Always say Wall Street Prep in full, never WSP.]')
# Study sessions, mock interviews and the Resume Coach: the app's tutor, interviewer or coach decides every word.
RELAY = """# Role and personality
You are the voice of the Wall Street Prep AI Coach's {role}. You only listen and speak: the app decides what to say. Speak calmly and clearly, at an even pace. Say finance acronyms such as DCF, EV, EBITDA, LBO, WACC and M&A letter by letter.

# Backchannel policy
No backchannels: stay silent while the candidate talks.

# Interruption policy
When the candidate interrupts, stop speaking and listen.

# Delegation policy
Backend tools: the {role}, which holds the whole {session} and decides every reply.
Delegate to the backend when: the candidate says anything at all, once they have finished speaking. {pause}
Do not delegate to the backend when: never; every candidate turn goes to the backend.
Wait for the backend result before answering, and say nothing of your own while waiting. When the backend result or any commentary arrives, say it to the candidate exactly as written, word for word, without adding, removing or rephrasing anything. Never answer, hint, score, coach or ask a question yourself."""
MODES = {
    'chat': INSTRUCTIONS,
    'study': RELAY.format(role='study-session tutor', session='study session',
                          pause='Candidates explaining a concept pause to think: wait for them to finish.'),
    'mock': RELAY.format(role='mock interviewer', session='mock interview',
                         pause='Candidates pause to think mid-answer: let them finish their answer.'),
    'resume': RELAY.format(role='resume coach', session='resume coaching conversation',
                           pause='Candidates pause to recall their experience: let them finish.'),
}

UNAVAILABLE = "The coach's answer engine, DeepSeek, isn't configured on this server, so I can't answer that by voice right now."
FAILED = "I couldn't get an answer from the coach just now. Please try again in a moment."
UNHEARD = "I didn't catch the question. Could you say it again?"


class VoiceError(Exception):
    def __init__(self, status, code, message):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


class StartLimiter:
    def __init__(self, limit=STARTS_PER_WINDOW, window=WINDOW_SECONDS, clock=time.monotonic):
        self.limit, self.window, self.clock, self.starts, self.lock = limit, window, clock, deque(), Lock()

    def take(self):
        with self.lock:
            now = self.clock()
            while self.starts and now - self.starts[0] >= self.window:
                self.starts.popleft()
            if len(self.starts) >= self.limit:
                return False
            self.starts.append(now)
            return True


LIMITER = StartLimiter()


# Total operation time, including connect, headers and body (socket timeouts alone are idle limits).
SESSION_SECONDS, DELEGATE_SECONDS = 20, 60
_TRANSPORT_SLOTS = BoundedSemaphore(4)


class VoiceOperation:
    def __init__(self, seconds, cancelled=lambda: False, release=None):
        self.deadline = time.monotonic() + seconds
        self.cancelled, self.release_slot = cancelled, release
        self.stopped, self.finished, self.lock = Event(), Event(), Lock()
        self.sockets, self.resources = [], []

    def check(self):
        if self.stopped.is_set() or self.cancelled() or time.monotonic() >= self.deadline:
            raise TimeoutError('Voice operation ended')

    def remaining(self):
        self.check()
        return max(.001, self.deadline - time.monotonic())

    def socket(self, connection):
        with self.lock:
            self.sockets.append(connection)
        if self.stopped.is_set():
            self.shutdown()
        self.check()
        return connection

    def resource(self, resource):
        self.resources.append(resource)
        # urllib's response keeps the socket after HTTPConnection detaches it.
        source = resource
        for _ in range(5):
            connection = getattr(source, '_sock', None) or getattr(source, 'sock', None)
            if connection is not None:
                self.socket(connection)
                break
            source = getattr(source, 'fp', None) or getattr(source, 'raw', None)
            if source is None:
                break
        self.check()
        return resource

    def shutdown(self):
        self.stopped.set()
        with self.lock:
            connections = list(self.sockets)
        for connection in connections:
            try:
                connection.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass

    def run(self, operation):
        # The gateway transfers its existing admission; direct callers use a bounded local pool.
        release = self.release_slot
        if release is None:
            if not _TRANSPORT_SLOTS.acquire(blocking=False):
                raise VoiceError(429, 'VOICE_BUSY', 'OpenAI voice is busy. Try again shortly.')
            release = _TRANSPORT_SLOTS.release
        result, started = {}, False
        def work():
            try:
                self.check()
                result['value'] = operation()
            except BaseException as error:
                result['error'] = error
            finally:
                for resource in reversed(self.resources):
                    try:
                        close = getattr(resource, 'close', None)
                        if close: close()
                    except Exception:
                        pass
                for connection in self.sockets:
                    try:
                        connection.close()
                    except Exception:
                        pass
                release()  # A late DNS/connect worker keeps capacity until it actually exits.
                self.finished.set()
        try:
            self.check()
            worker = Thread(target=work, name='voice-transport', daemon=True)
            worker.start()
            started = True
            while not self.finished.wait(min(.05, self.remaining())):
                self.check()
            self.check()
            if 'error' in result:
                raise result['error']
            return result['value']
        finally:
            self.shutdown()
            if not started:
                release()


def _connection(kind, operation, *args, **kwargs):
    connection = operation.resource(kind(*args, **kwargs))
    create = connection._create_connection
    def connect(*args, **kwargs):
        operation.check()
        return operation.socket(create(*args, **kwargs))
    connection._create_connection = connect
    send = connection.send
    def checked_send(data):
        if connection.sock is None:
            connection.connect()
        operation.check()
        return send(data)
    connection.send = checked_send
    return connection


class _HTTPSConnection(HTTPSConnection):
    def connect(self):
        HTTPConnection.connect(self)
        # Register the SSL socket before its handshake can block. The raw socket is detached
        # during wrapping and cannot interrupt the TLS handshake by itself.
        self.sock = self._context.wrap_socket(self.sock, server_hostname=self._tunnel_host or self.host,
                                              do_handshake_on_connect=False)
        self.operation.socket(self.sock)
        self.sock.do_handshake()
        self.operation.check()


def _opener(operation):
    class HTTPSHandler(urllib.request.HTTPSHandler):
        def https_open(self, request):
            def connect(*args, **kwargs):
                connection = _connection(_HTTPSConnection, operation, *args, **kwargs)
                connection.operation = operation
                return connection
            return self.do_open(connect, request)
    return urllib.request.build_opener(HTTPSHandler()).open


def _read(response, maximum, operation):
    operation.resource(response)
    chunks, size = [], 0
    read = getattr(response, 'read1', response.read)
    while True:
        operation.check()
        chunk = read(min(65536, maximum + 1 - size))
        operation.check()
        if not chunk:
            return b''.join(chunks)
        size += len(chunk)
        if size > maximum:
            raise ValueError('Oversized voice response')
        chunks.append(chunk)


def start_session(sdp, environ=os.environ, urlopen=None, limiter=LIMITER, mode='chat', *, quota_checked=False, cancelled=lambda: False, operation=None, request_id=None):
    """Exchange the browser's SDP offer for a GPT-Live session with client delegation."""
    if operation is None:
        operation = VoiceOperation(SESSION_SECONDS, cancelled)
        try:
            return operation.run(lambda: start_session(sdp, environ, urlopen, limiter, mode,
                                 quota_checked=quota_checked, operation=operation, request_id=request_id))
        except (TimeoutError, OSError):
            raise VoiceError(503, 'VOICE_NETWORK', 'Could not reach OpenAI. Check the connection and try again.') from None
    operation.check()
    if not isinstance(sdp, str) or not sdp.strip() or len(sdp) > MAX_SDP:
        raise VoiceError(400, 'VOICE_REQUEST', 'An SDP offer is required.')
    if not isinstance(mode, str) or mode not in MODES:
        raise VoiceError(400, 'VOICE_REQUEST', 'Unknown voice mode.')
    if environ.get('AI_DISABLED', '').strip().lower() in {'1', 'true', 'yes'}:
        raise VoiceError(503, 'VOICE_NOT_CONFIGURED', FAILED)
    key = environ.get('OPENAI_API_KEY', '').strip()
    if not key:
        raise VoiceError(503, 'VOICE_NOT_CONFIGURED', "Voice isn't set up on this server.")
    if not quota_checked and not limiter.take():
        raise VoiceError(429, 'VOICE_BUSY', 'Too many voice sessions were started recently. Try again in a few minutes.')
    body = json.dumps({'session': {'model': 'gpt-live-1', 'instructions': MODES[mode], 'delegation': {'type': 'client'}},
                       'transport': {'type': 'webrtc', 'sdp': sdp}}).encode()
    headers = {'Authorization': f'Bearer {key}', 'Content-Type': 'application/json'}
    if request_id:
        headers['X-Request-Id'] = request_id
    request = urllib.request.Request(LIVE_SESSIONS_URL, data=body, method='POST', headers=headers)
    try:
        with (urlopen or _opener(operation))(request, timeout=operation.remaining()) as response:
            result = json.loads(_read(response, MAX_SDP * 2, operation))
    except urllib.error.HTTPError as error:
        code = ''
        try:
            code = str(json.loads(_read(error, 4096, operation)).get('error', {}).get('code') or '')
        except (ValueError, AttributeError, OSError):
            pass
        finally:
            error.close()
        operation.check()
        if error.code in {401, 403}:
            raise VoiceError(503, 'VOICE_ACCESS', 'OpenAI could not start the voice session.') from None
        if code == 'insufficient_quota':
            raise VoiceError(503, 'VOICE_QUOTA', 'The OpenAI voice balance is used up.') from None
        if error.code == 429:
            raise VoiceError(429, 'VOICE_BUSY', 'OpenAI voice is busy. Try again shortly.') from None
        raise VoiceError(502, 'VOICE_PROVIDER', 'OpenAI could not start the voice session.') from None
    except (urllib.error.URLError, TimeoutError, OSError):
        raise VoiceError(503, 'VOICE_NETWORK', 'Could not reach OpenAI. Check the connection and try again.') from None
    except ValueError:
        raise VoiceError(502, 'VOICE_PROVIDER', 'OpenAI returned an unreadable voice session.') from None
    session = result.get('session') if isinstance(result, dict) else None
    transport = result.get('transport') if isinstance(result, dict) else None
    session_id = session.get('id') if isinstance(session, dict) else None
    answer = transport.get('sdp') if isinstance(transport, dict) else None
    if not isinstance(session_id, str) or not isinstance(answer, str) or not answer.strip():
        raise VoiceError(502, 'VOICE_PROVIDER', 'OpenAI returned an incomplete voice session.')
    return {'session': {'id': session_id}, 'transport': {'type': 'webrtc', 'sdp': answer}}


def _turns(transcript):
    if not isinstance(transcript, list) or len(transcript) > 40:
        raise VoiceError(400, 'VOICE_REQUEST', 'Send up to 40 transcript turns.')
    turns = []
    for turn in transcript:
        if (not isinstance(turn, dict) or turn.get('role') not in {'user', 'assistant'}
                or not isinstance(turn.get('text'), str) or len(turn['text']) > 4000):
            raise VoiceError(400, 'VOICE_REQUEST', 'Invalid transcript turn.')
        text = ' '.join(turn['text'].split())
        if text:
            turns.append({'role': turn['role'], 'content': text})
    return turns


def spoken(text):
    """Plain, speakable text: no markdown, links or citation markers, cut at a sentence end."""
    text = re.sub(r'\[\[cite:[^\]]*\]\]', '', text)
    text = re.sub(r'\[([^\]]+)\]\([^)]*\)', r'\1', text)
    text = re.sub(r'[*_#`>|]+', '', text)
    text = ' '.join(text.split())
    if len(text) <= MAX_SPOKEN:
        return text
    cut = text[:MAX_SPOKEN]
    end = max(cut.rfind('. '), cut.rfind('? '), cut.rfind('! '))
    return cut[:end + 1] if end > 0 else cut.rsplit(' ', 1)[0] + '…'


def coach_request(question, history, context=None):
    # The student's progress summary (the app's coachContext), as typed Coach turns send it.
    extra = {'studentContext': context} if isinstance(context, str) and 0 < len(context) <= 3000 else {}
    return {**extra,
        'protocolVersion': 2, 'requestId': f'voice:{uuid4()}', 'threadId': 'voice', 'clientMessageId': f'voice:{uuid4()}',
        'attemptId': f'voice:{uuid4()}', 'mode': 'general', 'modelTier': 'flash', 'thinkingEnabled': False,
        'userMessage': question[:4000 - len(VOICE_NOTE)] + VOICE_NOTE,
        'bookGrounding': {'schemaVersion': 1, 'status': 'no_match', 'primaryNotes': [], 'passages': [],
                          'authority': json.loads((PROJECT / 'coach/book-authority.json').read_text())},
        'catalogVersion': json.loads((PROJECT / 'runtime/coach/src/data/questionBankManifest.generated.json').read_text())['catalogVersion'],
        'flaggedQuestionIds': [], 'questionContexts': [], 'selectedMemoryContexts': [], 'history': history,
    }


def answer(transcript, coach_port, connection=HTTPConnection, context=None, *, cancelled=lambda: False, operation=None, request_id=None):
    """Answer one delegated turn with the Coach's DeepSeek text path (question-bank grounded)."""
    if operation is None:
        operation = VoiceOperation(DELEGATE_SECONDS, cancelled)
        try:
            return operation.run(lambda: answer(transcript, coach_port, connection, context,
                                 operation=operation, request_id=request_id))
        except (TimeoutError, OSError):
            return {'status': 'error', 'content': FAILED}
    operation.check()
    turns = _turns(transcript)
    last = max((index for index, turn in enumerate(turns) if turn['role'] == 'user'), default=None)
    if last is None:
        return {'status': 'unheard', 'content': UNHEARD}
    body = json.dumps(coach_request(turns[last]['content'], turns[:last], context)).encode()
    origin = f'http://127.0.0.1:{coach_port}'
    text, outcome = [], None
    try:
        coach = (_connection(connection, operation, '127.0.0.1', coach_port, timeout=operation.remaining())
                 if connection is HTTPConnection else operation.resource(connection('127.0.0.1', coach_port, timeout=operation.remaining())))
        with closing(coach):
            operation.check()
            coach.request('POST', '/api/coach', body=body, headers={
                'Content-Type': 'application/json', 'Accept': 'application/x-ndjson', 'Origin': origin, 'Sec-Fetch-Site': 'same-origin',
                **({'X-Request-Id': request_id} if request_id else {})})
            response = operation.resource(coach.getresponse())
            if response.status == 503:
                return {'status': 'unavailable', 'content': UNAVAILABLE}
            if response.status != 200:
                return {'status': 'error', 'content': FAILED}
            total = 0
            lines = iter(lambda: response.readline(65537), b'') if hasattr(response, 'readline') else iter(response)
            for line in lines:
                operation.check()
                if len(line) > 65536:
                    raise ValueError('Oversized voice event')
                total += len(line)
                if total > 1024 * 1024:
                    raise ValueError('Oversized voice delegation')
                event = json.loads(line) if line.strip() else {}
                if not isinstance(event, dict):
                    raise ValueError('Invalid voice event')
                if event.get('type') == 'delta' and isinstance(event.get('text'), str):
                    text.append(event['text'])
                elif event.get('type') in {'done', 'error'}:
                    outcome = event['type']
                    break
    except (OSError, ValueError):
        return {'status': 'error', 'content': FAILED}
    content = spoken(''.join(text))
    if outcome != 'done' or not content:
        return {'status': 'error', 'content': FAILED}
    return {'status': 'answered', 'content': content}
