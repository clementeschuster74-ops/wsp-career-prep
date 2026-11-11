"""The Resume job list: one odd posting never fails its firm, a slow board never outlasts the
browser, and a firm that can't be reached gets a plain message."""
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Event
import time
from unittest import mock
from urllib.error import URLError

import job_catalog
import public_job_feeds
from job_catalog import JobCatalog

body = "<p>" + "Analysts build models and support live deals across sectors. " * 3 + "</p>"
board = {"jobs": [
    {"id": 1, "title": "2027 Summer Analyst", "absolute_url": "https://job-boards.greenhouse.io/liontree/jobs/1", "location": {"name": "New York"}, "content": body, "updated_at": ""},
    {"id": 2, "title": "General interest", "absolute_url": "https://job-boards.greenhouse.io/liontree/jobs/2", "location": {"name": "New York"}, "content": "Apply.", "updated_at": ""},
]}
jobs = public_job_feeds.fetch_source("liontree", lambda url: board)
assert [job["jobText"] is None for job in jobs] == [False, True], "a short description failed the whole firm"
try:
    public_job_feeds.detail("liontree", jobs[1], lambda url: board)
    raise AssertionError("an unreadable description was imported")
except ValueError as error:
    assert "cannot be imported" in str(error)

with TemporaryDirectory() as folder:
    catalog = JobCatalog(Path(folder) / "jobs.sqlite3", fetch=lambda *args: {})
    release = Event()

    def slow(source):
        release.wait(5)
        return [{"id": "c" * 24, "role": "Analyst", "company": source[1], "firmType": "ib", "location": "", "posted": "", "url": "https://x.example/", "jobText": body}]

    with mock.patch.object(job_catalog, "SOURCES", (job_catalog.SOURCES[0],)), mock.patch.object(catalog, "fetch_source", slow):
        moment = time.monotonic()
        assert catalog.listing(wait=0.2)["jobs"] == []
        assert time.monotonic() - moment < 1, "the listing waited on a slow board"
        release.set()
        for _ in range(50):
            if catalog.listing()["jobs"]:
                break
            time.sleep(0.05)
        assert catalog.listing()["jobs"], "the refresh did not carry on after the reply"

    # A boutique board that times out while a student picks a role: a plain message, not a 500.
    with catalog.connect() as db:
        db.execute("INSERT INTO jobs VALUES (?, ?, ?)", ("d" * 24, "liontree", '{"id": "x", "url": "y"}'))
    with mock.patch.object(public_job_feeds, "detail", side_effect=URLError("timed out")):
        try:
            catalog.detail("d" * 24)
            raise AssertionError("a network error escaped")
        except ValueError as error:
            assert "could not return this job description" in str(error)
print("Job list: odd postings, slow boards and unreachable firms are handled.")
