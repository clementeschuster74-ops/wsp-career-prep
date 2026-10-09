"""Local combined WSP preview. Existing Resume Builder remains the API owner."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from http.client import HTTPConnection
from pathlib import Path
from urllib.parse import urlsplit, unquote
from contextlib import closing
from hashlib import sha256
import argparse
import base64
import binascii
import hmac
import json
import mimetypes
import os
import re
import select
import socket
from threading import Event, Thread

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT.parent
WORKSPACE_ID = sha256(str(PROJECT.resolve()).encode()).hexdigest()[:16]
MAX_BODY = 160 * 1024 * 1024
RESUME_CSP = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src 'self' data: blob:; connect-src 'self' blob: wss://generativelanguage.googleapis.com; object-src 'none'; base-uri 'none'; frame-ancestors 'self'"


def public_origin(value):
    if not value:
        return ''
    parsed = urlsplit(value)
    if (parsed.scheme != 'https' or not parsed.hostname or parsed.username is not None
            or parsed.password is not None or parsed.path or parsed.query or parsed.fragment
            or not re.fullmatch(r'[a-z0-9.-]+(?::[0-9]+)?', parsed.netloc)
            or value != f'https://{parsed.netloc}' or parsed.port == 0):
        raise ValueError('Public origin must be a canonical HTTPS origin without credentials, path, query, or fragment.')
    return value


def credentials(environment):
    username, password = environment.get('WORKSPACE_USERNAME', ''), environment.get('WORKSPACE_PASSWORD', '')
    if bool(username) != bool(password) or ':' in username or any(c in username + password for c in '\r\n\x00'):
        raise ValueError('Set both WORKSPACE_USERNAME and WORKSPACE_PASSWORD; username must not contain a colon.')
    return (username + ':' + password).encode() if username and environment.get('WORKSPACE_PUBLIC_ACCESS') != 'true' else None


class WorkspaceHTTPServer(ThreadingHTTPServer):
    # Match the existing private listener: queue proxy asset bursts, not five SYNs.
    request_queue_size = 128


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass  # Request bodies, queries and user documents never enter the log.

    def allowed(self):
        host = self.headers.get('Host', '')
        origin = self.server.public_origin
        local = host in {f'127.0.0.1:{self.server.server_port}', f'localhost:{self.server.server_port}'}
        health = self.command == 'GET' and self.path == '/healthz'
        expected = origin if origin and host == urlsplit(origin).netloc else f'http://{host}'
        # Shared links are cross-site top-level navigations. Permit public page
        # loads while retaining the origin/fetch restrictions on API requests.
        public_navigation = (bool(origin) and self.command in {'GET', 'HEAD'}
                             and self.headers.get('Sec-Fetch-Mode') == 'navigate'
                             and self.headers.get('Sec-Fetch-Dest') == 'document'
                             and not unquote(urlsplit(self.path).path).startswith(('/api/', '/coach-api/', '/fonts/')))
        return (len(self.headers.get_all('Host', [])) == 1
                and len(self.headers.get_all('Origin', [])) <= 1
                and ((origin and host == urlsplit(origin).netloc) or (local and (not origin or health)))
                and self.headers.get('Origin', expected) == expected
                and (self.headers.get('Sec-Fetch-Site') != 'cross-site' or public_navigation))

    def authenticated(self):
        if not self.server.credentials or (self.command == 'GET' and self.path == '/healthz'):
            return True
        authorization = self.headers.get('Authorization', '')
        if len(self.headers.get_all('Authorization', [])) != 1 or len(authorization) > 8192:
            return False
        scheme, _, encoded = authorization.partition(' ')
        try:
            supplied = base64.b64decode(encoded, validate=True) if scheme.lower() == 'basic' else b''
            return hmac.compare_digest(sha256(supplied).digest(), sha256(self.server.credentials).digest())
        except (binascii.Error, ValueError):
            return False

    def respond(self, status, body, content_type='application/json', *, embedded=False, coach=False, authenticate=False, source=None):
        self.send_response(status)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(os.fstat(source.fileno()).st_size if source else len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('Referrer-Policy', 'same-origin')
        if authenticate:
            self.send_header('WWW-Authenticate', 'Basic realm="WSP Career Prep", charset="UTF-8"')
        if embedded:
            self.send_header('Content-Security-Policy', RESUME_CSP)
        elif coach and content_type == 'text/html':
            if source:
                body = source.read(8192)
                source.seek(0)
            policy = re.search(rb'http-equiv="Content-Security-Policy"\s+content="([^"]+)"', body)
            if policy:
                self.send_header('Content-Security-Policy', policy[1].decode() + "; frame-ancestors 'self'")
        self.end_headers()
        try:
            if self.command != 'HEAD':
                if source:
                    while chunk := source.read(65536):
                        self.wfile.write(chunk)
                else:
                    self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True

    def error(self, status, message):
        self.respond(status, json.dumps({'error': {'code': 'LOCAL_SERVICE', 'message': message}}).encode())

    def coach_voice_token(self):
        length = self.headers.get('Content-Length', '')
        if self.command != 'POST' or self.headers.get('Content-Type', '').split(';')[0] != 'application/json' or not length.isdigit() or not 0 < int(length) <= 64:
            return self.error(400, 'Voice session request is invalid.')
        try:
            if json.loads(self.rfile.read(int(length))) != {}:
                return self.error(400, 'Voice session accepts no document or credential input.')
            with closing(HTTPConnection('127.0.0.1', self.server.backend_port, timeout=50)) as backend:
                backend.request('GET', '/api/bootstrap')
                response = backend.getresponse()
                bootstrap = json.loads(response.read())
                if response.status != 200:
                    raise ValueError('Backend unavailable')
            if not isinstance(bootstrap, dict) or not isinstance(bootstrap.get('blankResume'), dict):
                raise ValueError('Invalid bootstrap response')
            # The existing issuer validates a blank template; no private resume is read.
            body = json.dumps({'resume': bootstrap['blankResume'], 'messages': []}).encode()
            with closing(HTTPConnection('127.0.0.1', self.server.backend_port, timeout=50)) as backend:
                backend.request('POST', '/api/voice/live', body=body, headers={'Content-Type': 'application/json', 'Origin': f'http://127.0.0.1:{self.server.backend_port}'})
                response = backend.getresponse()
                result = json.loads(response.read())
            if not isinstance(result, dict):
                raise ValueError('Invalid voice response')
            token = result.get('token')
            if response.status != 200 or not isinstance(token, str) or not token.startswith('auth_tokens/') or len(token) > 8192:
                return self.error(503, 'Voice is unavailable. Check the existing Gemini service connection and try again.')
            self.respond(200, json.dumps({'token': token}).encode())
        except (OSError, ValueError, KeyError):
            self.error(503, 'Voice service could not connect. Try again.')

    def proxy(self, port=None, path=None):
        length = self.headers.get('Content-Length', '0')
        if not length.isdigit() or int(length) > MAX_BODY:
            return self.error(413, 'Request exceeds the local service limit.')
        body = self.rfile.read(int(length)) if int(length) else None
        port = port or self.server.backend_port
        upstream = HTTPConnection('127.0.0.1', port, timeout=600)
        headers = {key: self.headers[key] for key in ['Content-Type', 'Accept', 'X-CRM-Request', 'X-WSP-Deep-Think', 'X-WSP-Web-Search'] if key in self.headers}
        headers['Origin'] = f'http://127.0.0.1:{port}'
        headers['Sec-Fetch-Site'] = 'same-origin'  # The gateway already validated the browser's origin and access.
        started = False
        stop_watch = Event()
        watcher = None
        try:
            upstream.request(self.command, path or self.path, body=body, headers=headers)
            if self.command == 'POST':
                def watch_disconnect():
                    while not stop_watch.wait(.1):
                        try:
                            if select.select([self.connection], [], [], 0)[0] and not self.connection.recv(1, socket.MSG_PEEK):
                                # Wake getresponse/read, not merely close our handle.
                                # The Resume backend then observes EOF and cancels
                                # its owned render tree through the shared runner.
                                if upstream.sock is not None:
                                    upstream.sock.shutdown(socket.SHUT_RDWR)
                                return
                        except OSError:
                            return
                watcher = Thread(target=watch_disconnect, daemon=True)
                watcher.start()
            response = upstream.getresponse()
            self.send_response(response.status)
            for name, value in response.getheaders():
                if name.lower() not in {'connection', 'transfer-encoding', 'server', 'date'}:
                    self.send_header(name, value)
            self.send_header('Connection', 'close')
            self.end_headers()
            started = True
            self.close_connection = True
            if self.command != 'HEAD':
                while chunk := response.read1(65536):
                    self.wfile.write(chunk)
                    self.wfile.flush()  # Preserve Coach's event stream.
        except (OSError, TimeoutError):
            if not started:
                service = 'Coach' if port == self.server.coach_port else 'Interview' if port == self.server.interview_port else 'Resume Builder'
                self.error(503, f'{service} service is unavailable. Start the workspace and retry. Saved browser data is unchanged.')
        finally:
            stop_watch.set()
            if watcher is not None:
                watcher.join(timeout=.3)
            upstream.close()

    def dispatch(self):
        if not self.allowed():
            return self.error(403, 'Only this workspace may access the service.')
        if not self.authenticated():
            return self.respond(401, b'{"error":{"code":"AUTH_REQUIRED","message":"Sign in to this workspace."}}', authenticate=True)
        path = unquote(urlsplit(self.path).path)
        if any(segment in {'.', '..'} for segment in path.split('/')):
            return self.error(403, 'Invalid asset or endpoint path.')
        if path == '/coach-api/voice-token':
            return self.coach_voice_token()
        if path.startswith('/coach-api/'):
            if not re.fullmatch(r'/coach-api/(?:coach(?:/[a-z-]+)?|books(?:/[A-Za-z0-9:._/-]+)?|study-playlists/(?:status|generate)|question-reports)', path):
                return self.error(404, 'Unknown Coach endpoint.')
            return self.proxy(self.server.coach_port, self.path.replace('/coach-api/', '/api/', 1))
        if re.fullmatch(r'/api/(?:drill(?:/status)?|session|interview|plan|voice(?:/status)?)', path):
            return self.proxy(self.server.interview_port)
        if path.startswith(('/api/', '/fonts/')):
            return self.proxy()
        if self.command not in {'GET', 'HEAD'}:
            return self.error(405, 'Method not allowed.')
        if path == '/healthz':
            health = {'ok': True, 'service': 'wsp-workspace', 'workspace': WORKSPACE_ID}
            if not self.server.public_origin:
                health['coachPort'] = self.server.coach_port
            return self.respond(200, json.dumps(health).encode())
        embedded = path.startswith('/resume-builder/')
        coach = path.startswith('/coach/')
        if coach:
            base, name = PROJECT / 'coach', path.removeprefix('/coach/') or 'index.html'
            if name not in {'index.html', 'embedded.js', 'embedded.css', 'voice-bridge.js'}:
                return self.error(404, 'Unknown Coach asset.')
        elif path in {'/resume-builder/embedded.css', '/resume-builder/embedded.mjs'}:
            base, name = ROOT, path.rsplit('/', 1)[1]
        elif embedded:
            base, name = ROOT / 'app', path.removeprefix('/resume-builder/') or 'index.html'
        else:
            base, name = PROJECT / 'dist', path.lstrip('/') or 'index.html'
            if name == 'WSP Interview Prep.html':
                base = PROJECT
        target = (base / name).resolve()
        if not target.is_relative_to(base.resolve()):
            return self.error(403, 'Invalid asset path.')
        if not target.is_file() and not embedded and '.' not in name.rsplit('/', 1)[-1]:
            target = base / 'index.html'
        if not target.is_file():
            return self.error(404, 'Build the WSP app and Resume Builder assets before opening this page.')
        mime = 'text/javascript' if target.suffix in {'.js', '.mjs'} else mimetypes.guess_type(target.name)[0] or 'application/octet-stream'
        with target.open('rb') as source:
            self.respond(200, None, mime, embedded=embedded, coach=coach, source=source)

    do_GET = dispatch
    do_POST = dispatch
    do_HEAD = dispatch


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', default='127.0.0.1')
    parser.add_argument('--port', type=int, default=int(os.environ.get('PORT', '18897')))
    parser.add_argument('--backend-port', type=int, default=18895)
    parser.add_argument('--coach-port', type=int, default=4195)
    parser.add_argument('--interview-port', type=int, default=18896)
    args = parser.parse_args()
    try:
        origin = public_origin(os.environ.get('WSP_PUBLIC_ORIGIN') or os.environ.get('RENDER_EXTERNAL_URL', ''))
        auth = credentials(os.environ)
    except ValueError as error:
        parser.error(str(error))
    server = WorkspaceHTTPServer((args.host, args.port), Handler)
    server.public_origin = origin
    server.credentials = auth
    server.backend_port = args.backend_port
    server.coach_port = args.coach_port
    server.interview_port = args.interview_port
    print(f'WSP workspace: {origin or f"http://{args.host}:{args.port}"}/', flush=True)
    server.serve_forever()
