"""A renderer leader dying must not leave its detached, TERM-ignoring child."""
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
from unittest.mock import patch

try:
    import render_process
    from render_process import run_renderer, CANCELLED, healthy
except ImportError:
    raise AssertionError('Render jobs need shared whole-tree cleanup') from None

# DOCX payloads exceed a pipe buffer; polling must not abandon partially sent stdin.
result = run_renderer([sys.executable, '-c', 'import sys,time; time.sleep(.3); print(len(sys.stdin.read()))'],
                      input='x' * 1_000_000, timeout=2, env=os.environ)
assert result.stdout.strip() == '1000000', 'The complete document input must reach the worker'

for mode in ('success', 'failure', 'timeout', 'cancel'):
    with tempfile.TemporaryDirectory() as directory:
        pidfile = Path(directory) / 'pid'
        profilefile = Path(directory) / 'profile'
        child = f'import os,signal,time; from pathlib import Path; signal.signal(signal.SIGTERM,signal.SIG_IGN); Path({str(pidfile)!r}).write_text(str(os.getpid())); time.sleep(60)'
        leader = f'import subprocess,sys,time,tempfile; from pathlib import Path; profile=Path(tempfile.mkdtemp(prefix="wsp-chromium-")); (profile/"worker-cache").write_bytes(b"render buffer"); Path({str(profilefile)!r}).write_text(str(profile)); subprocess.Popen([sys.executable,"-c",{child!r}],start_new_session=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)\nwhile not Path({str(pidfile)!r}).exists(): time.sleep(.01)\ntime.sleep({.2 if mode in {"success", "failure"} else 60}); sys.exit({3 if mode == "failure" else 0})'
        token = CANCELLED.set(lambda: mode == 'cancel' and pidfile.exists())
        try:
            result = run_renderer([sys.executable, '-c', leader], input='', timeout=3, env=os.environ, cwd=directory)
            assert mode in {'success', 'failure'} and result.returncode == (3 if mode == 'failure' else 0)
        except (subprocess.TimeoutExpired, InterruptedError):
            assert mode in {'timeout', 'cancel'}
        finally:
            CANCELLED.reset(token)
        assert pidfile.exists(), 'The test must actually start a detached descendant'
        assert not Path(profilefile.read_text()).exists(), f'{mode}: private browser buffers must be removed after whole-tree cleanup'
        pid = int(pidfile.read_text())
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            pass
        else:
            os.kill(pid, signal.SIGKILL)
            raise AssertionError(f'{mode}: detached render descendant {pid} was not killed and reaped')
print('Success, failure, timeout and cancellation kill and reap detached render descendants.')

# A descendant that outlived teardown blocks rendering only while it is alive.
leftover = subprocess.Popen(['sleep', '60'])
try:
    row = render_process._processes()[leftover.pid]
    render_process._leftovers[leftover.pid] = (*row[:2], 'reused pid')
    assert healthy() and not render_process._leftovers and leftover.poll() is None, 'A reused PID must never be killed'
    render_process._leftovers[leftover.pid] = row
    with patch.object(render_process.os, 'kill', lambda pid, sig: None):  # A descendant that will not die.
        assert not healthy(), 'Health must report a live leftover'
        try:
            run_renderer([sys.executable, '-c', 'pass'], input='', timeout=2, env=os.environ)
        except RuntimeError:
            pass
        else:
            raise AssertionError('Rendering must wait while a leftover is still alive')
    assert run_renderer([sys.executable, '-c', 'print("ok")'], input='', timeout=2, env=os.environ).stdout.strip() == 'ok', \
        'The next render must kill the leftover and recover'
    assert healthy() and not render_process._leftovers
    try:
        os.kill(leftover.pid, 0)
    except ProcessLookupError:
        pass
    else:
        raise AssertionError('Recovery must kill and reap the leftover')
finally:
    if leftover.poll() is None:
        leftover.kill()
print('A leftover descendant is identity-checked, reported unhealthy, then killed and recovered by the next render.')
