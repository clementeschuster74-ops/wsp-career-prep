"""Start missing local services without replacing any running process."""
from hashlib import sha256
from pathlib import Path
from shutil import copyfile, copytree, ignore_patterns, which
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
COACH_SOURCE = ROOT.parent / 'runtime/coach'
COACH_PORT = 4195  # Keep the original, Books-enabled 4194 app independent.
# Ignored local copy of the bundled Resume engine plus its installed dependencies.
STAGE = ROOT.parent / '.workspace-runtime'
RESUME = STAGE / 'resume'
PYTHON = STAGE / 'python/bin/python'
# Each started service's log and stamp ({pid, root, build}), so a later launch can tell a stale engine.
RUN_DIR = Path(tempfile.gettempdir())


def tool(name):
    path = which(name)
    if not path:
        raise RuntimeError(f'{name} was not found on PATH; install it to run the local workspace.')
    return path


def install_once(stamp, inputs, commands, cwd):
    # The stamp is written only after success, so an interrupted install retries.
    if stamp.is_file() and stamp.read_bytes() == inputs:
        return
    print(f'Installing {cwd.name} dependencies (first run, or after they change)...', flush=True)
    for command in commands:
        subprocess.run(command, cwd=cwd, check=True)
    stamp.write_bytes(inputs)


def prepare_resume():
    """Assemble the bundled engine and packaged frontend exactly as the Dockerfile does."""
    source = ROOT.parent / 'runtime/resume'
    copytree(source, RESUME, dirs_exist_ok=True, ignore=ignore_patterns('__pycache__', 'tmp'))
    copytree(ROOT / 'app', RESUME, dirs_exist_ok=True)
    for name in ('embedded.css', 'embedded.mjs'):
        copyfile(ROOT / name, RESUME / name)
    uv = tool('uv')
    install_once(STAGE / 'python.ready', (source / 'requirements.txt').read_bytes(), [
        [uv, 'venv', '--allow-existing', '--python', '3.12', str(STAGE / 'python')],
        [uv, 'pip', 'install', '--python', str(PYTHON), '-r', 'requirements.txt'],
    ], RESUME)
    install_once(STAGE / 'node.ready', (source / 'package-lock.json').read_bytes(), [
        [tool('npm'), 'ci', '--include=dev'],
        [tool('npx'), 'playwright', 'install', 'chromium'],
    ], RESUME)


def coach_environment(environment):
    result = dict(environment)
    result.pop('OPENAI_API_KEY', None)  # The gateway alone holds the voice key.
    for name, service in [('DEEPSEEK_API_KEY', 'DeepSeek API Key (WSP - HTML)'),
                          ('BRAVE_SEARCH_API_KEY', 'Brave Search API Key (WSP - HTML)')]:
        if result.get(name) or sys.platform != 'darwin':
            continue
        try:
            key = subprocess.check_output(
                ['/usr/bin/security', 'find-generic-password', '-w', '-s', service, '-a', 'codex-wsp-html'],
                text=True, stderr=subprocess.DEVNULL, timeout=10,
            ).strip()
            if key:
                result[name] = key
        except (OSError, subprocess.SubprocessError):
            pass  # Keep the existing unconfigured/offline state; never log credentials.
    return result


def resume_environment(environment):
    """The Resume engine gets the Coach's DeepSeek key (environment, else Keychain); never logged."""
    result = dict(environment, RESUME_APP_PORT='18895')
    result.pop('PORT', None)
    key = coach_environment(environment).get('DEEPSEEK_API_KEY')
    if key:
        result['DEEPSEEK_API_KEY'] = key
    return result


def gateway_environment(environment):
    """GPT-Live voice needs OPENAI_API_KEY in the gateway only: the environment, else the local .env."""
    result = dict(environment)
    if not result.get('OPENAI_API_KEY'):
        try:
            for line in (ROOT.parent / '.env').read_text().splitlines():
                name, _, value = line.partition('=')
                if name.strip() == 'OPENAI_API_KEY' and value.strip():
                    result['OPENAI_API_KEY'] = value.strip().strip('"\'')
        except OSError:
            pass  # Voice then reports that it isn't set up; never log credentials.
    return result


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


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def confirm_reuse(port, name, build):
    """A healthy service this launcher started from another checkout or build stops the launch; never the process."""
    try:
        stamp = json.loads((RUN_DIR / f'wsp-workspace-{port}.json').read_text())
        pid = stamp['pid']
        if not isinstance(pid, int) or pid <= 0:
            raise ValueError
        try:
            os.kill(pid, 0)
        except PermissionError:
            pass  # Alive, under another user.
    except (OSError, ValueError, KeyError, TypeError):
        print(f"Port {port}: reusing a running service this launcher can't confirm is this build.", file=sys.stderr)
        return
    if stamp.get('root') != str(ROOT.parent) or stamp.get('build') != build:
        raise RuntimeError(f"Port {port} runs the {name} from another checkout or an older build "
                           f"(pid {pid}, {stamp.get('root')}). Stop it, then start again to use this checkout.")


def start_if_missing(port, path, key, command, cwd, environment=None, expected=None, *, name, build):
    if healthy(port, path, key, expected):
        return confirm_reuse(port, name, build)
    if port_in_use(port):
        raise RuntimeError(f'Port {port} is occupied by a different or unhealthy service. Its process was left unchanged.')
    log_path = RUN_DIR / f'wsp-workspace-{port}.log'
    with log_path.open('ab') as log:
        process = subprocess.Popen(command, cwd=cwd, env=environment, stdin=subprocess.DEVNULL, stdout=log, stderr=log, start_new_session=True)
    (RUN_DIR / f'wsp-workspace-{port}.json').write_text(json.dumps({'pid': process.pid, 'root': str(ROOT.parent), 'build': build}))
    for _ in range(40):
        if healthy(port, path, key, expected):
            return
        if process.poll() is not None:
            break
        time.sleep(.25)
    raise RuntimeError(f'Local service {port} could not start. Check {log_path}.')


if __name__ == '__main__':
    try:
        # The Keychain DeepSeek key serves Resume AI, the Coach and the study planner (README); keys
        # come from the environment or Keychain, never client files or logs.
        keyed = coach_environment(os.environ)
        node = tool('node')
        # A healthy engine skips the copy; start_if_missing then refuses it when it is another checkout's or build's.
        if not healthy(18895, '/api/bootstrap', 'canonicalResume'):
            prepare_resume()
        start_if_missing(18895, '/api/bootstrap', 'canonicalResume', [str(PYTHON), 'server.py'], RESUME,
                         resume_environment(keyed), name='Resume engine', build=digest(ROOT.parent / 'runtime/manifest.json'))
        # The Coach runs from its packaged page; the built one fills it in when it's missing
        if (ROOT.parent / 'coach/index.html').is_file() and not (COACH_SOURCE / 'dist/index.html').is_file():
            (COACH_SOURCE / 'dist').mkdir(exist_ok=True)
            copyfile(ROOT.parent / 'coach/index.html', COACH_SOURCE / 'dist/index.html')
        if (COACH_SOURCE / 'dist/index.html').is_file():
            start_if_missing(COACH_PORT, '/api/books', 'books',
                             [node, '--max-old-space-size=64', '--max-semi-space-size=4', 'scripts/serve-dist.mjs',
                              '--host', '127.0.0.1', '--port', str(COACH_PORT)],
                             COACH_SOURCE, keyed, expected=[], name='Coach', build=digest(COACH_SOURCE / 'dist/index.html'))
        if (ROOT.parent / 'dist-api/server.mjs').is_file():
            start_if_missing(18896, '/healthz', 'service', [node, 'dist-api/server.mjs'], ROOT.parent,
                             dict(keyed, PORT='18896'), expected='wsp-interview-api',
                             name='Interview API', build=digest(ROOT.parent / 'dist-api/server.mjs'))
        workspace_port = choose_workspace_port()
        start_if_missing(
            workspace_port,
            '/healthz',
            'coachPort',
            [sys.executable, str(ROOT / 'server.py'), '--port', str(workspace_port), '--backend-port', '18895',
             '--coach-port', str(COACH_PORT), '--interview-port', '18896'],
            ROOT.parent,
            gateway_environment(os.environ),
            expected=COACH_PORT,
            name='workspace gateway',
            build=digest(ROOT / 'server.py'),
        )
        subprocess.run(['open', f'http://127.0.0.1:{workspace_port}/home'], check=True)
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
