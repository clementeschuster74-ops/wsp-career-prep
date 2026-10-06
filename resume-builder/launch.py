"""Start missing local services without replacing any running process."""
from pathlib import Path
from urllib.request import urlopen
import json
import os
import socket
import subprocess
import sys
import tempfile
import time

from server import WORKSPACE_ID

ROOT = Path(__file__).resolve().parent
PORT_FILE = ROOT.parent / '.workspace-port'
SOURCE = Path(os.environ.get('WSP_RESUME_SOURCE', str(Path.home() / 'Desktop/render-deploy-wsp')))
COACH_SOURCE = Path(os.environ.get('WSP_COACH_SOURCE', str(Path.home() / '.codex/worktrees/4ae7/WSP - HTML')))
RUNTIME = Path(os.environ.get('RESUME_PYTHON', str(Path.home() / '.cache/codex-runtimes/codex-primary-runtime/dependencies/python/bin/python3.12')))


def healthy(port, path, key, expected=None):
    try:
        with urlopen(f'http://127.0.0.1:{port}{path}', timeout=3) as response:
            if key == 'X-WSP-Release':
                return response.headers.get(key) in {'dist', 'standalone'}
            result = json.load(response)
            if not isinstance(result, dict):
                return False
            return result.get(key) == expected if expected is not None else key in result
    except (OSError, ValueError):
        return False


def port_in_use(port):
    with socket.socket() as probe:
        return probe.connect_ex(('127.0.0.1', port)) == 0


def choose_workspace_port(first=18897, end=18907):
    try:
        preferred = int(PORT_FILE.read_text().strip())
    except (OSError, ValueError):
        preferred = None
    if preferred is not None and first <= preferred < end:
        if healthy(preferred, '/healthz', 'workspace', WORKSPACE_ID) or not port_in_use(preferred):
            return preferred
        raise RuntimeError(f'Saved workspace port {preferred} is busy. Its process was left unchanged; free that port to preserve access to this origin\'s saved work.')
    free_port = None
    for port in range(first, end):
        if healthy(port, '/healthz', 'workspace', WORKSPACE_ID):
            PORT_FILE.write_text(str(port))
            return port
        if free_port is None and not port_in_use(port):
            free_port = port
    if free_port is not None:
        PORT_FILE.write_text(str(free_port))
        return free_port
    raise RuntimeError(f'No free local workspace port in {first}–{end - 1}.')


def start_if_missing(port, path, key, command, cwd, environment=None, expected=None):
    if healthy(port, path, key, expected):
        return
    if port_in_use(port):
        raise RuntimeError(f'Port {port} is occupied by a different or unhealthy service. Its process was left unchanged.')
    log_path = Path(tempfile.gettempdir()) / f'wsp-workspace-{port}.log'
    with log_path.open('ab') as log:
        process = subprocess.Popen(command, cwd=cwd, env=environment, stdin=subprocess.DEVNULL, stdout=log, stderr=log, start_new_session=True)
    for _ in range(40):
        if healthy(port, path, key, expected):
            return
        if process.poll() is not None:
            break
        time.sleep(.25)
    raise RuntimeError(f'Local service {port} could not start. Check {log_path}.')


if __name__ == '__main__':
    try:
        environment = dict(os.environ, RESUME_APP_PORT='18895')
        environment.pop('PORT', None)
        node = RUNTIME.parents[2] / 'node/bin/node'
        if node.is_file():
            environment.setdefault('RESUME_NODE', str(node))
        # Resume credentials stay in its environment; Coach's supported launcher owns Keychain access.
        # Neither path copies credentials into files, browser code, or logs.
        start_if_missing(18895, '/api/bootstrap', 'canonicalResume', [str(RUNTIME), str(SOURCE / 'server.py')], SOURCE, environment)
        if (ROOT.parent / 'coach/index.html').is_file():
            try:
                start_if_missing(4194, '/coach-config.js', 'X-WSP-Release', [str(node), 'scripts/serve-with-deepseek.mjs', '--standalone', '--host', '127.0.0.1', '--port', '4194'], COACH_SOURCE)
            except RuntimeError:
                # If Keychain access is unavailable, preserve the original app's honest offline state.
                start_if_missing(4194, '/coach-config.js', 'X-WSP-Release', [str(node), 'scripts/serve-dist.mjs', '--standalone', '--host', '127.0.0.1', '--port', '4194'], COACH_SOURCE)
        if (ROOT.parent / 'dist-api/server.mjs').is_file():
            start_if_missing(18896, '/healthz', 'service', [str(node), 'dist-api/server.mjs'], ROOT.parent,
                             dict(os.environ, PORT='18896'), expected='wsp-interview-api')
        workspace_port = choose_workspace_port()
        start_if_missing(
            workspace_port,
            '/healthz',
            'workspace',
            [sys.executable, str(ROOT / 'server.py'), '--port', str(workspace_port)],
            ROOT.parent,
            expected=WORKSPACE_ID,
        )
        subprocess.run(['open', f'http://127.0.0.1:{workspace_port}/questions?topic=accounting'], check=True)
    except (OSError, RuntimeError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
