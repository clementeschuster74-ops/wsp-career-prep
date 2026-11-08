"""Catch whole-asset buffering and repeated readiness subprocesses."""
import subprocess
import tempfile
from pathlib import Path
from unittest.mock import patch

import resume_vision
import server
import job_catalog
import ssl
from threading import Lock
import time

with patch.object(job_catalog._OPENER, 'open') as request:
    request.return_value.__enter__.return_value.read.return_value = b'{}'
    for _ in range(2):
        job_catalog.fetch_json('https://feeds.example/jobs')
    assert request.call_count == 2  # one opener, built once, for every feed
https = next(handler for handler in job_catalog._OPENER.handlers if isinstance(handler, job_catalog.HTTPSHandler))
context = https._context
assert context is job_catalog._TLS_CONTEXT, 'Concurrent feeds must reuse verified TLS trust data'
assert context.check_hostname and context.verify_mode == ssl.CERT_REQUIRED

with tempfile.TemporaryDirectory() as directory:
    catalog = job_catalog.JobCatalog(Path(directory) / 'jobs.sqlite3')
    lock, active, peak, fetched = Lock(), 0, 0, []
    def source_jobs(source):
        global active, peak
        with lock:
            active += 1
            peak = max(peak, active)
        time.sleep(.05)
        with lock:
            fetched.append(source[0]); active -= 1
        return []
    with patch.object(catalog, 'fetch_source', source_jobs):
        catalog.listing()
    assert peak <= 2, 'Dozens of concurrent feed buffers leave no room for native documents'
    assert sorted(fetched) == sorted(source[0] for source in job_catalog.SOURCES), 'Bounded refresh must not omit firms'

with patch.object(resume_vision.shutil, "which", return_value="node"), patch.object(
        resume_vision.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)):
    assert resume_vision.renderer_status()["available"]

resume_vision._renderer_ready = None
with patch.object(resume_vision.shutil, "which", return_value="node"), patch.object(
        resume_vision.subprocess, "run", side_effect=[subprocess.CompletedProcess([], 2), subprocess.CompletedProcess([], 0)]):
    assert not resume_vision.renderer_status()["available"]
    assert resume_vision.renderer_status()["available"], "Installing missing dependencies must recover"
with patch.object(resume_vision.subprocess, "run", side_effect=AssertionError("Readiness must not launch another Node during a render")):
    assert resume_vision.renderer_status()["available"]


class Sink:
    def __init__(self):
        self.size = self.largest = 0
    def write(self, chunk):
        self.size += len(chunk)
        self.largest = max(self.largest, len(chunk))


with tempfile.TemporaryDirectory() as directory:
    asset = Path(directory) / "engine.js"
    with asset.open("wb") as output:
        for _ in range(200):
            output.write(b"x" * 65536)
    handler = object.__new__(server.Handler)
    handler.command = "GET"
    handler.wfile = Sink()
    handler.send_response = lambda *args: None
    handler.send_header = lambda *args: None
    handler.end_headers = lambda: None
    handler._security_headers = lambda: None
    stream = getattr(handler, "_send_file", None)
    assert callable(stream), "Static assets need bounded file streaming, not read_bytes"
    stream(asset, "text/javascript", cache="no-cache")
    assert handler.wfile.size == 200 * 65536, "Every asset byte must be retained"
    assert handler.wfile.largest <= 65536, "An engine transfer must not allocate a full asset buffer"
print("Cached renderer readiness and bounded full-content asset streaming passed.")
