"""Serve the gateway and supervise three private services; stop if any child fails."""
from http.client import HTTPConnection
from pathlib import Path
import json
import os
import signal
import secrets
from threading import Event, Thread
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'resume-builder'))
from server import credentials, public_origin, Handler, WorkspaceHTTPServer


# Each child gets only the provider keys it uses; any other credential-shaped variable stays with the gateway.
CHILD_SECRETS = {'Resume Builder': {'DEEPSEEK_API_KEY', 'GEMINI_API_KEY'},
                 'Coach': {'DEEPSEEK_API_KEY', 'BRAVE_SEARCH_API_KEY'},
                 'Interview API': {'DEEPSEEK_API_KEY'}}


def child_environment(name, environment):
    secret = lambda key: key.endswith(('_API_KEY', '_SECRET', '_TOKEN', '_PASSWORD'))
    return {key: value for key, value in environment.items() if not secret(key) or key in CHILD_SECRETS[name]}


def configuration(environment):
    origin = public_origin(environment.get('WSP_PUBLIC_ORIGIN') or environment.get('RENDER_EXTERNAL_URL', ''))
    auth = credentials(environment)
    if not origin:
        raise ValueError('Set WSP_PUBLIC_ORIGIN or RENDER_EXTERNAL_URL to the hosted HTTPS origin.')
    if not auth and environment.get('WORKSPACE_PUBLIC_ACCESS') != 'true' and any(value for name, value in environment.items() if name.endswith('_API_KEY')):
        raise ValueError('Provider credentials require workspace login or explicit WORKSPACE_PUBLIC_ACCESS=true before hosting.')
    port = int(environment.get('PORT', '10000'))
    if not 1 <= port <= 65535 or port in {18895, 18896, 4194}:
        raise ValueError('PORT must be a valid public port distinct from the private service ports.')
    return origin, port


def healthy(port, path, key):
    connection = HTTPConnection('127.0.0.1', port, timeout=2)
    try:
        connection.request('GET', path)
        response = connection.getresponse()
        if response.status != 200:
            return False
        if key == 'X-WSP-Release':
            return response.getheader(key) in {'dist', 'standalone'}
        data = json.loads(response.read(2 * 1024 * 1024))
        return isinstance(data, dict) and key in data
    except (OSError, ValueError):
        return False
    finally:
        connection.close()


def check_children(children):
    for name, process in children:
        if process.poll() is not None:
            raise RuntimeError(f'{name} exited with status {process.returncode}.')


def await_ready(children, checks, timeout=90, readiness=None):
    deadline = time.monotonic() + timeout
    pending = list(checks)
    while pending:
        check_children(children)
        for check in pending[:]:
            if healthy(*check):
                pending.remove(check)
                if readiness is not None:
                    readiness[check[0]].set()
        if not pending:
            check_children(children)
            return
        if time.monotonic() >= deadline:
            raise RuntimeError('Workspace services did not become ready before the startup timeout.')
        time.sleep(.25)


def stop_children(children):
    # Each child owns a fresh process group, including its rendering workers.
    for _, process in reversed(children):
        try:
            os.killpg(process.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    deadline = time.monotonic() + 10
    for _, process in reversed(children):
        try:
            process.wait(timeout=max(0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            pass
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.wait()


def main():
    children = []
    gateway = listener = None
    previous_handlers = {}
    try:
        origin, port = configuration(os.environ)
        environment = dict(os.environ, WSP_PUBLIC_ORIGIN=origin, PYTHONUNBUFFERED='1',
                           WSP_INTERNAL_AI_TOKEN=secrets.token_urlsafe(32))
        private_environment = {key: value for key, value in environment.items() if key not in {'WORKSPACE_USERNAME', 'WORKSPACE_PASSWORD', 'OPENAI_API_KEY', 'WSP_OWNER_KEY', 'WSP_OWNER_PASSWORD', 'DATABASE_URL',
                                                                                         'WSP_INTERNAL_AI_TOKEN', 'WSP_INTERNAL_GATEWAY_ORIGIN'}}
        def stop(signum, _frame):
            raise SystemExit(128 + signum)
        for signum in (signal.SIGTERM, signal.SIGINT):
            previous_handlers[signum] = signal.signal(signum, stop)
        # Serve static files before child startup without another Python process. APIs hold
        # on their child's readiness event; the main thread still supervises startup and exit.
        gateway = WorkspaceHTTPServer(('0.0.0.0', port), Handler, environment=environment)
        gateway.public_origin, gateway.credentials = origin, credentials(environment)
        gateway.backend_port, gateway.coach_port, gateway.interview_port = 18895, 4194, 18896
        gateway.readiness = {private: Event() for private in (18895, 4194, 18896)}
        listener = Thread(target=gateway.serve_forever, name='workspace-gateway', daemon=True)
        listener.start()
        def start(name, command, cwd, extra):
            children.append((name, subprocess.Popen(command, cwd=cwd, env=dict(child_environment(name, private_environment), **extra), start_new_session=True)))
        start('Resume Builder', [sys.executable, 'server.py'], ROOT / 'runtime/resume',
              dict(PORT='18895', RESUME_APP_PORT='18895', RESUME_BIND_HOST='127.0.0.1', RESUME_PUBLIC_ORIGIN=origin,
                   WSP_INTERNAL_AI_TOKEN=environment['WSP_INTERNAL_AI_TOKEN'], WSP_INTERNAL_GATEWAY_ORIGIN=f'http://127.0.0.1:{port}'))
        start('Coach', ['node', '--max-old-space-size=64', '--max-semi-space-size=4', 'scripts/serve-dist.mjs', '--host', '127.0.0.1', '--port', '4194'], ROOT / 'runtime/coach',
              dict(PORT='4194'))
        start('Interview API', ['node', '--max-old-space-size=64', '--max-semi-space-size=4', 'dist-api/server.mjs'], ROOT,
              dict(PORT='18896'))
        await_ready(children, [(18895, '/api/bootstrap', 'canonicalResume'), (4194, '/coach-config.js', 'X-WSP-Release'), (18896, '/healthz', 'service')], readiness=gateway.readiness)
        if not listener.is_alive():
            raise RuntimeError('Workspace gateway exited.')
        print('WSP Career Prep is ready.', flush=True)
        while True:
            if not listener.is_alive():
                raise RuntimeError('Workspace gateway exited.')
            check_children(children)
            time.sleep(.5)
    except (OSError, ValueError, RuntimeError) as error:
        print(f'Workspace startup failed: {error}', file=sys.stderr)
        return 1
    finally:
        for signum in previous_handlers:
            signal.signal(signum, signal.SIG_IGN)
        if gateway is not None:
            gateway.drain()
            if listener is not None and listener.is_alive():
                gateway.shutdown()
                listener.join()
            gateway.server_close()
        stop_children(children)
        for signum, handler in previous_handlers.items():
            signal.signal(signum, handler)


if __name__ == '__main__':
    sys.exit(main())
