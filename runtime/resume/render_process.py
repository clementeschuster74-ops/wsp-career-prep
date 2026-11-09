"""Own a disposable render tree, including Chromium's detached process group."""
from contextvars import ContextVar
import ctypes
import os
from pathlib import Path
import select
import signal
import socket
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Event, Thread
import time

CANCELLED = ContextVar('render_cancelled', default=lambda: False)
_cleanup_failed = False

if sys.platform == 'linux':
    # Reap Chromium if its Node leader dies before browser.close(). The browser
    # detaches into another group, so killing only the Node group is insufficient.
    if ctypes.CDLL(None, use_errno=True).prctl(36, 1, 0, 0, 0) != 0:  # PR_SET_CHILD_SUBREAPER
        raise OSError(ctypes.get_errno(), 'Cannot own render descendants')


def disconnected(connection):
    try:
        return bool(select.select([connection], [], [], 0)[0]) and not connection.recv(1, socket.MSG_PEEK)
    except OSError:
        return True


def _processes():
    if sys.platform != 'linux':
        rows = subprocess.check_output(['ps', '-axo', 'pid=,ppid=,pgid=,lstart='], text=True)
        return {int(pid): (int(parent), int(group), start) for pid, parent, group, start in (line.split(maxsplit=3) for line in rows.splitlines())}
    result = {}
    for folder in Path('/proc').glob('[0-9]*'):
        try:
            fields = (folder / 'stat').read_text().rsplit(')', 1)[1].split()
            result[int(folder.name)] = (int(fields[1]), int(fields[2]), fields[19])
        except (OSError, ValueError, IndexError):
            pass
    return result


# The renderer drives Chromium on user documents: it gets what a browser needs and no server secret (provider
# keys, the internal gateway token, owner password, database URL, search key), however callers build `env`.
RENDERER_ENV = ('PATH', 'HOME', 'LANG', 'LC_ALL', 'TZ', 'LD_LIBRARY_PATH', 'FONTCONFIG_PATH', 'FONTCONFIG_FILE',
                'XDG_CACHE_HOME', 'XDG_CONFIG_HOME', 'XDG_RUNTIME_DIR', 'PLAYWRIGHT_BROWSERS_PATH')


def run_renderer(command, *, input, timeout, env, cwd=None):
    # Own disk buffers too: a killed Node process cannot close its Chrome profile.
    with TemporaryDirectory(prefix='wsp-render-') as directory:
        env = {key: env[key] for key in RENDERER_ENV if key in env}
        return _run_renderer(command, input=input, timeout=timeout,
                             env={**env, 'TMPDIR': directory, 'TMP': directory, 'TEMP': directory}, cwd=cwd)


def _run_renderer(command, *, input, timeout, env, cwd=None):
    global _cleanup_failed
    if _cleanup_failed:
        raise RuntimeError('Render cleanup failed; restart the service before rendering again')
    # Callers hold the shared render slot until this entire tree is released.
    before = _processes()
    process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE, text=True, start_new_session=True,
                               env=env, cwd=cwd)
    owned = {}
    deadline = time.monotonic() + timeout
    complete, output = Event(), {}

    def communicate():
        try:
            output['result'] = process.communicate(input=input)
        except BaseException as error:
            output['error'] = error
        finally:
            complete.set()

    # One communicate call drains all input/output. Restarting timed communicate
    # calls can abandon a DOCX payload larger than the OS pipe buffer.
    worker = Thread(target=communicate, daemon=True)
    worker.start()

    def collect():
        current = _processes()
        parents = {process.pid, *owned}
        while True:
            added = {pid: row for pid, row in current.items() if pid not in owned and
                     (pid == process.pid or row[0] in parents or
                      # New adopted detached children, not unrelated readiness
                      # probes (which retain this server's own process group).
                      (sys.platform == 'linux' and pid not in before and row[0] == os.getpid() and row[1] != os.getpgrp()))}
            if not added:
                break
            owned.update(added)
            parents.update(added)
        return {pid: current[pid] for pid, row in owned.items()
                if pid in current and current[pid][2] == row[2]}

    try:
        while True:
            collect()
            if CANCELLED.get()():
                raise InterruptedError('Render request cancelled')
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise subprocess.TimeoutExpired(command, timeout)
            if complete.wait(min(.1, remaining)):
                if 'error' in output:
                    raise output['error']
                stdout, stderr = output['result']
                return subprocess.CompletedProcess(command, process.returncode, stdout, stderr)
    finally:
        # TERM permits graceful browser close; KILL also covers a
        # crashed leader or a worker ignoring TERM. Identity checks prevent PID reuse.
        for sig, grace in ((signal.SIGTERM, .3), (signal.SIGKILL, 2)):
            until = time.monotonic() + grace
            while live := collect():
                for pid in live:
                    try:
                        os.kill(pid, sig)
                    except ProcessLookupError:
                        pass
                for pid in live:
                    if pid != process.pid:
                        try:
                            os.waitpid(pid, os.WNOHANG)
                        except ChildProcessError:
                            pass
                process.poll()
                if time.monotonic() >= until:
                    break
                time.sleep(.02)
        process.wait()
        worker.join(timeout=2)
        for stream in (process.stdin, process.stdout, process.stderr):
            stream.close()
        if collect():
            _cleanup_failed = True
            raise RuntimeError('Render descendants did not exit; browser budget cannot be safely reused')
