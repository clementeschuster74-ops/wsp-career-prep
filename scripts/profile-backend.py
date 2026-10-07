"""Local, key-free Resume baseline. Copies sources/data; never uses existing listeners.

Run with the same Python, Node, dependencies and browser for both revisions:
python scripts/profile-backend.py ROOT NODE_MODULES OUTPUT [--runs 3]
RSS is sampled process-tree RSS (not Linux cgroup memory) every 100 ms.
"""
import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import hashlib
from http.client import HTTPConnection
import json
import os
from pathlib import Path
import shutil
import signal
import socket
import statistics
import subprocess
import sys
import tempfile
import threading
import time


def tree_rss(pid):
    rows = [list(map(int, line.split())) for line in subprocess.check_output(
        ['ps', '-axo', 'pid=,ppid=,rss='], text=True).splitlines()]
    owned = {pid}
    while True:
        more = {p for p, parent, _ in rows if parent in owned} - owned
        if not more:
            return sum(rss for p, _, rss in rows if p in owned) * 1024
        owned |= more


def request(port, path, data=None, headers=None):
    connection = HTTPConnection('127.0.0.1', port, timeout=90)
    start = time.perf_counter()
    try:
        connection.request('GET' if data is None else 'POST', path,
                           None if data is None else json.dumps(data),
                           headers or {'Content-Type': 'application/json', 'Origin': f'http://127.0.0.1:{port}'})
        response = connection.getresponse()
        body = response.read()
        return response.status, body, (time.perf_counter() - start) * 1000
    finally:
        connection.close()


def profile(root, modules, output, runs):
    output.mkdir(parents=True, exist_ok=True)
    results = []
    for run in range(runs):
        with tempfile.TemporaryDirectory(prefix='wsp-backend-profile-') as temporary:
            directory = Path(temporary)
            shutil.copytree(root / 'runtime/resume', directory, dirs_exist_ok=True,
                            ignore=shutil.ignore_patterns('node_modules', '__pycache__', 'tmp', '.private', '.env*', '*.log'))
            shutil.copytree(root / 'resume-builder/app', directory, dirs_exist_ok=True)
            (directory / 'node_modules').symlink_to(modules, target_is_directory=True)
            # No live feed calls or saved data: a disabled synthetic watch.
            (directory / 'tmp').mkdir(exist_ok=True)
            (directory / 'tmp/eb-bb-watch.json').write_text('{"enabled":false,"version":1}')
            with socket.socket() as probe:
                probe.bind(('127.0.0.1', 0))
                port = probe.getsockname()[1]
            environment = {key: os.environ[key] for key in ('PATH', 'HOME', 'TMPDIR', 'PLAYWRIGHT_BROWSERS_PATH') if key in os.environ}
            environment.update(PORT=str(port), RESUME_BIND_HOST='127.0.0.1',
                               RESUME_PUBLIC_ORIGIN='https://profile.invalid',
                               RESUME_NODE=shutil.which('node'), PYTHONDONTWRITEBYTECODE='1')
            stop = threading.Event()
            samples = []
            def sample():
                while not stop.is_set():
                    samples.append(tree_rss(child.pid))
                    stop.wait(.1)
            with (output / f'server-{run}.log').open('w') as log:
                start = time.perf_counter()
                child = subprocess.Popen([sys.executable, 'server.py'], cwd=directory, env=environment,
                                         stdout=log, stderr=log, start_new_session=True)
                sampler = threading.Thread(target=sample)
                sampler.start()
                try:
                    deadline = time.monotonic() + 30
                    while True:
                        assert child.poll() is None, 'Private server exited; see log'
                        try:
                            status, body, _ = request(port, '/api/bootstrap')
                            assert status == 200
                            bootstrap = json.loads(body)
                            break
                        except OSError:
                            if time.monotonic() > deadline:
                                raise
                            time.sleep(.01)
                    result = {'ready_ms': (time.perf_counter() - start) * 1000,
                              'idle_rss_bytes': tree_rss(child.pid), 'latency_ms': {}}
                    resume = bootstrap['canonicalResume']
                    docx = None
                    for name, path, payload, count in [
                        ('bootstrap', '/api/bootstrap', None, 15),
                        ('docx', '/api/docx', {'resume': resume}, 5),
                        ('pdf', '/api/pdf', {'resume': resume}, 5),
                    ]:
                        timings = []
                        for index in range(count):
                            status, body, elapsed = request(port, path, payload)
                            assert status == 200, (path, status, body[:200])
                            timings.append(elapsed)
                            if name == 'docx':
                                docx = body
                        result['latency_ms'][name] = timings
                        (output / f'{name}-{run}.bin').write_bytes(body)
                    upload = {'filename': 'synthetic.docx', 'mime': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                              'contentBase64': base64.b64encode(docx).decode()}
                    result['latency_ms']['import'] = []
                    for _ in range(5):
                        status, body, elapsed = request(port, '/api/import', upload)
                        assert status == 200, body[:200]
                        result['latency_ms']['import'].append(elapsed)
                    (output / f'import-{run}.json').write_bytes(body)
                    start = time.perf_counter()
                    with ThreadPoolExecutor(max_workers=4) as workers:
                        concurrent = list(workers.map(lambda _: request(port, '/api/validate', {'resume': resume}), range(40)))
                    assert all(status == 200 for status, _, _ in concurrent)
                    result['validate_requests_per_second'] = 40 / (time.perf_counter() - start)
                    # The native renderer uses the same packaged document/font/engine.
                    document = {'data': upload['contentBase64'], 'revision': '1', 'sha256': hashlib.sha256(docx).hexdigest()}
                    result['latency_ms']['native_pdf'] = []
                    for _ in range(2):
                        status, body, elapsed = request(port, '/api/docs/pdf', {'document': document, 'allowMultipage': True})
                        assert status == 200 and body.startswith(b'%PDF-'), (status, body[:200])
                        result['latency_ms']['native_pdf'].append(elapsed)
                    (output / f'native-{run}.pdf').write_bytes(body)
                    result['errors'] = []
                    for path, payload, headers in [
                        ('/api/docs/render', {'document': {**document, 'sha256': 'bad'}}, None),
                        ('/api/import', {**upload, 'contentBase64': 'invalid'}, None),
                        ('/api/validate', {'resume': resume}, {'Origin': 'https://foreign.invalid', 'Content-Type': 'application/json'}),
                    ]:
                        status, body, _ = request(port, path, payload, headers)
                        result['errors'].append([status, json.loads(body)])
                    assert [item[0] for item in result['errors']] == [400, 422, 403], result['errors']
                    result['warm_rss_bytes'] = tree_rss(child.pid)
                    result['peak_tree_rss_bytes'] = max(samples)
                    results.append(result)
                    print(json.dumps({'run': run, **result}), flush=True)
                finally:
                    stop.set()
                    sampler.join()
                    if child.poll() is None:
                        os.killpg(child.pid, signal.SIGTERM)
                        child.wait(timeout=10)
    (output / 'measurements.json').write_text(json.dumps(results, indent=2) + '\n')
    summary = {key: statistics.median(row[key] for row in results) for key in
               ('ready_ms', 'idle_rss_bytes', 'warm_rss_bytes', 'peak_tree_rss_bytes', 'validate_requests_per_second')}
    summary['latency_median_ms'] = {name: statistics.median(value for row in results for value in row['latency_ms'][name])
                                  for name in results[0]['latency_ms']}
    (output / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path)
    parser.add_argument('node_modules', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--runs', type=int, default=3)
    args = parser.parse_args()
    profile(args.root.resolve(), args.node_modules.resolve(), args.output.resolve(), args.runs)
