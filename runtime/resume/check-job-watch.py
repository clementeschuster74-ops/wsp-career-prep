"""The Gemini openings watch never runs unless the server opts in, and then starts paused."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory

from watch_jobs import JobWatch


def never(*args):
    raise AssertionError('The watch searched or read feeds while off')


class Catalog:
    listing = never


with TemporaryDirectory() as folder:
    path = Path(folder) / 'watch.json'
    path.write_text(json.dumps({'enabled': True, 'webResults': {'X': {'jobs': [{'id': 'a'}], 'checkedAt': 9e9}}}))
    off = JobWatch(path, Catalog(), never, allowed=False)
    off.start()
    off.run_once()
    assert off.thread is None
    assert off.status()['enabled'] is False and off.status()['webJobs'] == []
    assert off.request_check()['running'] is False
    try:
        off.configure(True)
        raise AssertionError('The watch was turned on without the opt-in')
    except ValueError:
        pass
    assert json.loads(path.read_text())['enabled'] is True  # Off in memory only; the file is kept.
    path.unlink()
    assert JobWatch(path, Catalog(), never, allowed=True).status()['enabled'] is False
print('Openings watch stays off without RESUME_JOB_WATCH=1 and starts paused.')
