"""Shared-state limits: job-feed redirects and refresh locking, removed sources, Coach runs per visitor, and
plain 400 messages. Offline: no network, no AI. Run from a staged runtime: `cd <stage>/resume && python check-shared-limits.py`."""
from threading import Event, Thread
from unittest import mock
from urllib.request import Request
import tempfile
import time

import coach_run
import job_catalog
from job_catalog import JobCatalog, JobGone, SameHostRedirect
import server

# A redirect is checked before it's followed: same HTTPS host only.
hop = SameHostRedirect()
request = Request("https://bank.wd1.myworkdayjobs.com/wday/cxs/bank/site/jobs")
for target in ("https://evil.example/jobs", "http://bank.wd1.myworkdayjobs.com/jobs"):
    try:
        hop.redirect_request(request, None, 302, "Found", {}, target)
        raise AssertionError(target)
    except ValueError:
        pass
assert hop.redirect_request(request, None, 302, "Found", {}, "https://bank.wd1.myworkdayjobs.com/other") is not None

# A refresh claims its sources and fetches outside the lock: a second request reads the cache at once.
with tempfile.TemporaryDirectory() as folder:
    started, release = Event(), Event()

    def slow(source):
        started.set()
        release.wait(5)
        return []

    catalog = JobCatalog(f"{folder}/jobs.sqlite3", fetch=lambda *args: {})
    with mock.patch.object(job_catalog, "SOURCES", job_catalog.SOURCES[:1]), mock.patch.object(catalog, "fetch_source", slow):
        first = Thread(target=catalog.listing)
        first.start()
        assert started.wait(5)
        moment = time.monotonic()
        catalog.listing()
        assert time.monotonic() - moment < 1, "a refresh held the lock while fetching"
        release.set()
        first.join(5)
    # An opening whose firm left the source list is gone (404), not a server error.
    with catalog.connect() as db:
        db.execute("INSERT INTO jobs VALUES (?, ?, ?)", ("a" * 24, "removed-firm", "{}"))
    for job_id in ("a" * 24, "b" * 24):
        try:
            catalog.detail(job_id)
            raise AssertionError(job_id)
        except JobGone:
            pass

# One visitor holds at most MAX_RUNS_PER_VISITOR busy Coach runs; others still get theirs.
resume = coach_run.validate_resume
with mock.patch.object(coach_run, "validate_resume", lambda value: value), mock.patch.object(coach_run.edits, "permission_mode", lambda data: "edit"):
    coach_run._RUNS.clear()
    for _ in range(coach_run.MAX_RUNS_PER_VISITOR):
        coach_run._RUNS[coach_run.create({"resume": {}}, "v" * 32)["runId"]]["busy"] = True
    try:
        coach_run.create({"resume": {}}, "v" * 32)
        raise AssertionError("a visitor took more than their runs")
    except Exception as error:
        assert "busy" in str(error), error
    coach_run.create({"resume": {}}, "w" * 32)
    coach_run._RUNS.clear()

# A 400 shows our own sentences; anything else gets a plain message.
handler = server.Handler.__new__(server.Handler)
handler.headers = {}
assert handler._request_error(ValueError("Choose a job from the list.")) == "Choose a job from the list."
for raw in (KeyError("resume"), TypeError("unsupported operand type(s)"), ValueError("invalid literal for int() with base 10: 'x'")):
    assert handler._request_error(raw) == "This request couldn't be read. Reload the page and try again.", raw
print("shared limit checks passed")
