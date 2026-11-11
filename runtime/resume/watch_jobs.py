"""Refresh official EB/BB feeds and persist a deduplicated new-opening baseline.

Owned by the local HTML app and API; no Codex task is involved.
Google Search supplements the official recruiting feeds.
"""
import fcntl
import json
import os
import re
from pathlib import Path
import time
from threading import Event, RLock, Thread
from concurrent.futures import ThreadPoolExecutor

from job_catalog import CATALOG, FIRMS

STATE_PATH = Path(__file__).resolve().parent / "tmp" / "eb-bb-watch.json"


def update_watch(catalog, state):
    previous = set(state.get("seen", []))
    initialized = set(state.get("initialized", []))
    sources = [source for source in catalog["sources"] if source.get("group") in {"eb", "bb"}]
    healthy = {source["company"] for source in sources if source.get("coverage") == "live" and not source.get("error") and not source.get("stale")}
    # Keep unusual advisory titles, but do not alert on obvious support/technology jobs.
    support = re.compile(r"administrative|administrator|team assistant|executive assistant|compliance|conformité|contrôleur|controller|accounting|technology|software|network engineer|human resources|facilities", re.I)
    jobs = [job for job in catalog["jobs"] if job["company"] in healthy and not support.search(job.get("role", ""))]
    new = [job for job in jobs if job["company"] in initialized and job["id"] not in previous]
    failures = sorted({source["company"] for source in sources if source.get("error") or source.get("stale")})
    # Keep browser-discovered roles alongside the feed baseline without overwriting them.
    next_state = {**state, "version": 1, "seen": sorted(previous | {job["id"] for job in jobs}), "initialized": sorted(initialized | healthy), "failures": failures, "checkedAt": time.time()}
    return next_state, {
        "newJobs": new, "newFailures": sorted(set(failures) - set(state.get("failures", []))),
        "recovered": sorted(set(state.get("failures", [])) - set(failures)),
        "baselineCompanies": sorted(healthy - initialized), "currentJobs": len(jobs),
        "websiteChecks": [source for source in sources if source.get("coverage") == "website"],
        "failedSources": [source for source in sources if source.get("error") or source.get("stale")],
    }



class JobWatch:
    """One bounded daily worker for this local server, with a durable baseline.

    It searches the web with Gemini, and app AI is DeepSeek only, so it is off unless the server
    is started with RESUME_JOB_WATCH=1; even then it starts paused until it is turned on."""
    def __init__(self, path=STATE_PATH, catalog=CATALOG, search=None, allowed=None):
        self.path, self.catalog, self.search = Path(path), catalog, search
        self.allowed = os.environ.get("RESUME_JOB_WATCH") == "1" if allowed is None else allowed
        self.lock, self.wake, self.stop = RLock(), Event(), Event()
        self.running, self.thread, self.requested = False, None, False
        self.storage_error = ""
        try:
            self.state = json.loads(self.path.read_text()) if self.path.exists() else {}
            if (not isinstance(self.state, dict) or self.state.get("version", 1) != 1
                    or not isinstance(self.state.get("webResults", {}), dict)
                    or not isinstance(self.state.get("newJobs", []), list)):
                raise ValueError()
        except (OSError, ValueError):
            self.state = {"enabled": False}
            self.storage_error = "The saved watch could not be read. Its file has been kept."
        self.state.setdefault("enabled", False)
        if not self.allowed:
            self.state["enabled"] = False
        self.state.setdefault("webResults", {})
        self.state.setdefault("newJobs", [])

    def save(self):
        if self.storage_error:
            raise ValueError(self.storage_error)
        self.path.parent.mkdir(parents=True, exist_ok=True)
        temporary = self.path.with_suffix(".next")
        temporary.write_text(json.dumps(self.state, indent=2) + "\n")
        os.replace(temporary, self.path)

    def status(self):
        if not self.allowed:
            return {"enabled": False, "running": False, "checkAvailableAt": 0, "lastChecked": 0, "nextCheck": 0,
                    "error": "", "progress": "", "newIds": [], "webJobs": [], "searchSources": []}
        with self.lock:
            results = self.state.get("webResults", {})
            fresh = [value for value in results.values() if not value.get("error") and time.time() - value.get("checkedAt", 0) < 7 * 86400]
            return {"enabled": self.state["enabled"], "running": self.running or self.requested,
                    "checkAvailableAt": self.state.get("attemptedAt", 0) + 3600,
                    "lastChecked": self.state.get("completedAt", 0), "nextCheck": self.state.get("nextCheck", 0),
                    "error": self.storage_error or self.state.get("error", ""),
                    "progress": self.state.get("progress", ""),
                    "newIds": [job["id"] for job in self.state.get("newJobs", [])],
                    "webJobs": [job for value in fresh for job in value.get("jobs", [])],
                    # Polled every 10 s: the search page's suggestion markup (up to 200 KB a firm) isn't shown, so it stays here.
                    "searchSources": [{"company": name, **{key: item for key, item in value.items() if key != "suggestionsHtml"}, "jobs": None}
                                      for name, value in results.items()]}

    def configure(self, enabled):
        if type(enabled) is not bool:
            raise ValueError("Watch enabled must be true or false.")
        if not self.allowed:
            raise ValueError("The openings watch is off on this workspace.")
        with self.lock:
            self.state["enabled"] = enabled
            self.save()
        self.wake.set()
        return self.status()

    def request_check(self):
        if not self.allowed:
            return self.status()
        with self.lock:
            if time.time() - self.state.get("attemptedAt", 0) < 3600 or self.running:
                return self.status()
            self.requested = True
        self.wake.set()
        return self.status()

    def acknowledge(self):
        if not self.allowed:
            return self.status()
        with self.lock:
            self.state["newJobs"] = []
            self.save()
        return self.status()

    def start(self):
        if self.allowed and self.thread is None:
            self.thread = Thread(target=self._loop, name="job-watch", daemon=True)
            self.thread.start()

    def _loop(self):
        while not self.stop.is_set():
            with self.lock:
                due = not self.storage_error and (self.requested or self.state["enabled"] and time.time() >= self.state.get("nextCheck", 0))
            if due:
                self.run_once()
            self.wake.wait(60)
            self.wake.clear()

    def run_once(self):
        with self.lock:
            if not self.allowed or self.running or self.storage_error:
                return
            manual = self.requested
            self.running, self.requested = True, False
            self.state.update(attemptedAt=time.time(), nextCheck=time.time() + 86400, error="", progress="Refreshing official feeds")
            try:
                self.save()
            except OSError:
                self.running = False
                self.storage_error = "The watch could not save its schedule. Check the app folder permissions."
                return
        # ponytail: one local server owns this state; use a database lease for multi-process hosting.
        # The file lock prevents overlapping search batches from a manual CLI run.
        try:
            with self.path.with_suffix(".lock").open("a") as file_lock:
                try:
                    fcntl.flock(file_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    return
                catalog = self.catalog.listing(refresh=True, wait=None)
                with self.lock:
                    self.state, report = update_watch(catalog, self.state)
                    pending = {job["id"]: job for job in self.state.get("newJobs", [])}
                    pending.update({job["id"]: job for job in report["newJobs"]})
                    self.state["newJobs"] = list(pending.values())
                    self.state["feedFailures"] = report["failedSources"]
                    self.save()
                search = self.search
                if search is None:
                    from job_web_search import search_firm
                    search = search_firm
                # Two searches at a time; pause stops the next batch, not an in-flight API call.
                with ThreadPoolExecutor(max_workers=2) as workers:
                    for offset in range(0, len(FIRMS), 2):
                        with self.lock:
                            if (not manual and not self.state["enabled"]) or self.stop.is_set():
                                break
                            self.state["progress"] = f"Searching firms {offset + 1}–{min(offset + 2, len(FIRMS))} of {len(FIRMS)}"
                        batch = FIRMS[offset:offset + 2]
                        futures = [(firm, workers.submit(search, firm[0], firm[2])) for firm in batch]
                        for (name, group, _), future in futures:
                            try:
                                result = future.result()
                                with self.lock:
                                    seen = set(self.state.get("webSeen", []))
                                    initialized = set(self.state.get("webInitialized", []))
                                    feed_urls = {job["url"] for job in catalog["jobs"]}
                                    pending = {job["id"]: job for job in self.state.get("newJobs", [])}
                                    for job in result["jobs"]:
                                        if name in initialized and job["id"] not in seen and job["url"] not in seen and job["url"] not in feed_urls:
                                            pending[job["id"]] = job
                                        seen.add(job["id"])
                                    self.state["newJobs"] = list(pending.values())
                                    self.state["webSeen"] = sorted(seen)
                                    self.state["webInitialized"] = sorted(initialized | {name})
                                    self.state["webResults"][name] = {**result, "error": ""}
                                    self.save()
                            except Exception as exc:
                                with self.lock:
                                    old = self.state["webResults"].get(name, {})
                                    self.state["webResults"][name] = {**old, "error": str(exc) if isinstance(exc, ValueError) else "Web search could not check this firm.", "attemptedAt": time.time()}
                                    self.save()
                with self.lock:
                    self.state.update(completedAt=time.time(), progress="")
                    self.save()
        except Exception:
            with self.lock:
                self.state["error"] = "The watch could not finish. Previously found jobs have been kept."
                self.state["progress"] = ""
                try:
                    self.save()
                except OSError:
                    self.storage_error = "The watch could not save its results. Check the app folder permissions."
        finally:
            with self.lock:
                self.running = False


WATCH = JobWatch()

if __name__ == "__main__":
    WATCH.run_once()
    print(json.dumps(WATCH.status(), indent=2))
