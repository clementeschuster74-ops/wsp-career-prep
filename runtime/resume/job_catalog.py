"""Public firm openings, cached locally; no candidate data leaves this module."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from hashlib import sha256
from html import unescape
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import sqlite3
import ssl
from threading import Event, Lock, Thread
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, HTTPSHandler, Request, build_opener

import public_job_feeds
import bb_job_feeds


# Boards linked by each firm's official careers page. Do not accept caller URLs.
SOURCES = (
    ("hl-campus", "Houlihan Lokey", "ib", "hl", "Campus", "https://hl.com/careers/"),
    ("hl-lateral", "Houlihan Lokey", "ib", "hl", "Lateral", "https://hl.com/careers/"),
    ("moelis", "Moelis & Co.", "ib", "moelis", "Experienced-Hires", "https://www.moelis.com/careers/explore-opportunities/"),
    ("blackstone", "Blackstone", "pe", "blackstone", "Blackstone_Careers", "https://www.blackstone.com/careers/careers-blackstone/"),
    ("carlyle", "Carlyle", "pe", "carlyle", "Carlyle", "https://www.carlyle.com/careers/"),
    ("pjt", "PJT Partners", "ib", "pjtpartners", "Careers", "https://www.pjtpartners.com/careers"),
    ("baird", "Baird", "ib", "baird", "careers", "https://www.bairdcareers.com/"),
    ("ares", "Ares Management", "pe", "aresmgmt", "External", "https://www.ares.com/us/careers"),
    ("bain-capital", "Bain Capital", "pe", "baincapital", "External_Public", "https://www.baincapital.com/careers"),
    ("apollo", "Apollo", "pe", "athene", "Apollo_Careers", "https://www.apollo.com/careers", "wd5"),
)
# Keep the requested firms selectable between recruiting cycles.
FIRMS = (
    ("Goldman Sachs", "bb", "https://www.goldmansachs.com/careers"),
    ("UBS", "bb", "https://www.ubs.com/global/en/careers.html"),
    ("Citi", "bb", "https://jobs.citi.com/"),
    ("Bank of America", "bb", "https://careers.bankofamerica.com/en-us/job-search"),
    ("Morgan Stanley", "bb", "https://www.morganstanley.com/careers/career-opportunities-search?opportunity=sg"),
    ("J.P. Morgan", "bb", "https://www.jpmorganchase.com/careers/explore-opportunities"),
    ("Barclays", "bb", "https://search.jobs.barclays/search-jobs/investment%20banking"),
    ("Deutsche Bank", "bb", "https://careers.db.com/"),
    ("Evercore", "eb", "https://www.evercore.com/careers/"),
    ("M. Klein & Company", "eb", "https://mkleinandcompany.com/"),
    ("Greenhill", "eb", "https://www.mizuhogroup.com/americas/careers/campus-recruiting"),
    ("Centerview Partners", "eb", "https://www.centerviewpartners.com/careers.aspx"),
    ("PJT Partners", "eb", "https://www.pjtpartners.com/careers"),
    ("FT Partners", "eb", "https://ftpartners.com/careers"),
    ("Lazard", "eb", "https://www.lazard.com/careers/jobs/"),
    ("Qatalyst Partners", "eb", "https://qatalyst.com/about/"),
    ("Ardea Partners", "eb", "https://www.ardeapartners.com/careers"),
    ("Rothschild & Co.", "eb", "https://www.rothschildandco.com/en/careers/"),
    ("Moelis & Co.", "eb", "https://www.moelis.com/careers/explore-opportunities/"),
    ("Perella Weinberg Partners", "eb", "https://pwpartners.com/careers/"),
    ("LionTree", "eb", "https://job-boards.greenhouse.io/liontree"),
    ("Raine Group", "eb", "https://jobs.lever.co/raine/"),
    ("Houlihan Lokey", "mm", "https://hl.com/careers/"),
    ("Baird", "mm", "https://www.bairdcareers.com/"),
    ("Piper Sandler", "mm", "https://www.pipersandler.com/careers/students"),
    ("Jefferies", "mm", "https://www.jefferies.com/careers/students-and-graduates/"),
    ("William Blair", "mm", "https://job-boards.greenhouse.io/embed/job_board?for=williamblair"),
    ("Lincoln International", "mm", "https://www.lincolninternational.com/careers-and-culture/careers/"),
    ("Harris Williams", "mm", "https://www.harriswilliams.com/careers/summer-associate-program"),
    ("Solomon Partners", "mm", "https://job-boards.greenhouse.io/solomonpartnersstudentsgraduates"),
)
FIRM_GROUPS = {name: group for name, group, _ in FIRMS}

# CRM suggestions are a directory, never user records. Names from the job
# catalog are supplemented by asset managers with official career pages.
ASSET_MANAGERS = (
    ("BlackRock", "https://careers.blackrock.com/"),
    ("Vanguard", "https://www.vanguardjobs.com/"),
    ("Fidelity Investments", "https://jobs.fidelity.com/en/"),
    ("PIMCO", "https://www.pimco.com/us/en/about-us/careers/life"),
)


def firm_directory():
    entries = {}
    for name, _, url in FIRMS:
        entries[name.casefold()] = {"name": name, "type": "Investment banking", "website": url}
    for source in SOURCES:
        name, kind, url = source[1], source[2], source[5]
        entries.setdefault(name.casefold(), {"name": name, "type": "Private equity" if kind == "pe" else "Investment banking", "website": url})
    for name, url in ASSET_MANAGERS:
        entries[name.casefold()] = {"name": name, "type": "Asset management", "website": url}
    return sorted(entries.values(), key=lambda item: (item["type"], item["name"].casefold()))

SOURCES += (
    ("citi", "Citi", "ib", "citi", "2", "https://jobs.citi.com/", "wd5"),
    ("bofa", "Bank of America", "ib", "ghr", "lateral-us", "https://careers.bankofamerica.com/en-us/job-search"),
    ("greenhill", "Greenhill", "ib", "mizuho", "mizuhoamericas", "https://www.mizuhogroup.com/americas/careers/campus-recruiting"),
    ("rothschild", "Rothschild & Co.", "ib", "rothschildandco", "Rothschildandco_Lateral", "https://www.rothschildandco.com/en/careers/", "wd3"),
    ("pwp", "Perella Weinberg Partners", "ib", "pwp", "PWP_Experienced_Opportunities", "https://pwpartners.com/careers/"),
)
EXTERNAL_FEEDS = {**{key: public_job_feeds for key in public_job_feeds.SOURCES}, **{key: bb_job_feeds for key in bb_job_feeds.SOURCES}}
SOURCES += tuple((key, module.SOURCES[key]["company"], "ib", "", "", module.SOURCES[key]["url"]) for key, module in EXTERNAL_FEEDS.items())
# Published Workday categories narrow the feed before pagination; titles alone miss generic Associate roles.
WORKDAY_FILTERS = {
    "citi": {"jobFamilyGroup": ["e32326e1708d01bfd6aaf70c1201e2c0"]},
    "rothschild": {"CF_LRV_Division_For_Job_Posting_Anchor_Extended": ["717bbd35acd601a0c21b47cca3739a1f", "9e3a5eceea5b1000c07d01dd9a660000"]},
    "pwp": {"jobFamilyGroup": ["31dd755576811061d917a08fd6cbe3bf"]},
}
WORKDAY_SEARCH = {"citi": "investment banking", "bofa": "investment banking", "greenhill": "Greenhill"}
TTL = 6 * 60 * 60
RETRY_AFTER = 60
MAX_RESPONSE = 4_000_000
_TLS_CONTEXT = ssl.create_default_context()


class SameHostRedirect(HTTPRedirectHandler):
    """Check every redirect before it's followed: a job feed never leaves its own HTTPS host."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if urlsplit(newurl).scheme != "https" or urlsplit(newurl).hostname != urlsplit(req.full_url).hostname:
            raise ValueError("Unexpected job feed redirect.")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


_OPENER = build_opener(SameHostRedirect, HTTPSHandler(context=_TLS_CONTEXT))


class JobGone(ValueError):
    """The opening, or the firm's whole feed, is no longer in the list (the server answers 404)."""


def fetch_json(url, payload=None):
    data = json.dumps(payload).encode() if payload is not None else None
    request = Request(url, data=data, headers={"Content-Type": "application/json", "Accept": "application/json", "User-Agent": "Mozilla/5.0"})
    with _OPENER.open(request, timeout=8) as response:
        body = response.read(MAX_RESPONSE + 1)
    if len(body) > MAX_RESPONSE:
        raise ValueError("Job feed response is too large.")
    result = json.loads(body)
    if not isinstance(result, (dict, list)):
        raise ValueError("Unreadable job feed.")
    return result


class DescriptionText(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts = []
        self.hidden = 0

    def handle_starttag(self, tag, attrs):
        if tag in {"script", "style"}:
            self.hidden += 1
        if not self.hidden and tag in {"p", "div", "br", "li", "h1", "h2", "h3", "tr"}:
            self.parts.append("\n" + ("• " if tag == "li" else ""))

    def handle_endtag(self, tag):
        if tag in {"script", "style"}:
            self.hidden = max(0, self.hidden - 1)
        elif not self.hidden and tag in {"p", "div", "li", "h1", "h2", "h3", "tr"}:
            self.parts.append("\n")

    def handle_data(self, data):
        if not self.hidden:
            self.parts.append(data)


def description_text(value):
    if not isinstance(value, str) or len(value) > 200_000:
        raise ValueError("This posting has no readable job description. Open the original posting or choose another role.")
    parser = DescriptionText()
    parser.feed(value)
    text = unescape("".join(parser.parts))
    text = "\n".join(line for line in (re.sub(r"[^\S\n]+", " ", line).strip() for line in text.splitlines()) if line)
    if not 30 <= len(text) <= 30_000:
        raise ValueError("This posting's description cannot be imported. Paste its responsibilities and requirements into Create new job.")
    return text


def origin(source):
    # Most boards use wd1; Apollo's official careers board is on wd5.
    cluster = source[6] if len(source) > 6 else "wd1"
    return f"https://{source[3]}.{cluster}.myworkdayjobs.com"


def endpoint(source):
    return f"{origin(source)}/wday/cxs/{source[3]}/{source[4]}"


class JobCatalog:
    def __init__(self, path, fetch=fetch_json):
        self.path = Path(path)
        self.fetch = fetch
        self.refresh_lock = Lock()

    def connect(self):
        self.path.parent.mkdir(parents=True, exist_ok=True)
        db = sqlite3.connect(self.path, timeout=10)
        db.row_factory = sqlite3.Row
        db.execute("CREATE TABLE IF NOT EXISTS sources (id TEXT PRIMARY KEY, success REAL NOT NULL DEFAULT 0, attempt REAL NOT NULL DEFAULT 0, error TEXT NOT NULL DEFAULT '')")
        db.execute("CREATE TABLE IF NOT EXISTS jobs (id TEXT PRIMARY KEY, source TEXT NOT NULL, payload TEXT NOT NULL)")
        return db

    def fetch_source(self, source):
        if source[0] in EXTERNAL_FEEDS:
            return EXTERNAL_FEEDS[source[0]].fetch_source(source[0], self.fetch)
        deadline = time.monotonic() + 30
        def page(offset):
            if time.monotonic() > deadline:
                raise ValueError("The firm did not finish returning its openings. Try refreshing later.")
            data = self.fetch(endpoint(source) + "/jobs", {"appliedFacets": WORKDAY_FILTERS.get(source[0], {}), "limit": 20, "offset": offset, "searchText": WORKDAY_SEARCH.get(source[0], "")})
            if not isinstance(data, dict) or not isinstance(data.get("jobPostings"), list) or not isinstance(data.get("total"), int) or data["total"] < 0:
                raise ValueError("The firm's job feed changed format.")
            return data
        first = page(0)
        expected = first["total"]
        if expected > 2000:
            raise ValueError("The firm returned too many openings to refresh completely.")
        # Four requests at a time keep large bank boards within the refresh deadline.
        # Every page must succeed before refresh_source replaces the saved snapshot.
        offsets = range(20, expected, 20)
        if expected > 200:
            with ThreadPoolExecutor(max_workers=2) as workers:
                pages = [first, *workers.map(page, offsets)]
        else:
            pages = [first, *(page(offset) for offset in offsets)]
        jobs = {}
        for index, data in enumerate(pages):
            rows = data["jobPostings"]
            if len(rows) != min(20, max(0, expected - index * 20)):
                raise ValueError("The firm returned an incomplete list of openings.")
            for row in rows:
                path, title = row.get("externalPath", ""), row.get("title", "")
                if not isinstance(path, str) or not re.fullmatch(r"/job/[A-Za-z0-9_.~%/-]+", path) or ".." in path or len(path) > 2000 or not isinstance(title, str) or not 1 <= len(title.strip()) <= 200:
                    raise ValueError("The firm returned an unreadable posting.")
                job_id = sha256((source[0] + path).encode()).hexdigest()[:24]
                if job_id in jobs:
                    raise ValueError("The firm repeated a page of openings. Try refreshing later.")
                jobs[job_id] = {"id": job_id, "role": title.strip(), "company": source[1], "firmType": source[2], "location": str(row.get("locationsText", ""))[:300], "posted": str(row.get("postedOn", ""))[:80], "url": f"{origin(source)}/{source[4]}{path}", "path": path}

        result = list(jobs.values())
        if source[0] == "greenhill":
            result = [job for job in result if re.search(r"greenhill", job["role"], re.I)]
        elif source[0] in {"citi", "bofa"}:
            result = [job for job in result if re.search(r"investment bank|m&a|mergers.*acquisitions|capital markets", job["role"], re.I) and not re.search(r"controller|operations|compliance|audit|software|technology|risk officer|administrative|attorney|legal", job["role"], re.I)]
        return result

    def refresh_source(self, source):
        now = time.time()
        try:
            jobs = self.fetch_source(source)
            with closing(self.connect()) as db, db:
                # Replace a source only after every page succeeds; outages retain its cache.
                db.execute("DELETE FROM jobs WHERE source = ?", (source[0],))
                db.executemany("INSERT INTO jobs VALUES (?, ?, ?)", [(job["id"], source[0], json.dumps(job)) for job in jobs])
                db.execute("INSERT OR REPLACE INTO sources VALUES (?, ?, ?, '')", (source[0], now, now))
        except Exception:
            with closing(self.connect()) as db, db:
                db.execute("INSERT INTO sources (id, attempt, error) VALUES (?, ?, ?) ON CONFLICT(id) DO UPDATE SET attempt=excluded.attempt, error=excluded.error", (source[0], now, "Could not refresh this firm's openings."))

    def listing(self, refresh=False, wait=30):
        """Refreshes due boards, waiting up to `wait` seconds (None: until done) so a slow board can't
        outlast the browser's 45 s; the refresh carries on and the next listing reads it."""
        # The lock only claims due sources (their attempt time), so a slow feed never blocks other requests:
        # they read the cache while this request refreshes.
        with self.refresh_lock:
            with closing(self.connect()) as db, db:
                states = {row["id"]: dict(row) for row in db.execute("SELECT * FROM sources")}
                now = time.time()
                due = [source for source in SOURCES if (now - states.get(source[0], {}).get("success", 0) >= TTL or refresh) and now - states.get(source[0], {}).get("attempt", 0) >= RETRY_AFTER]
                db.executemany("INSERT INTO sources (id, attempt) VALUES (?, ?) ON CONFLICT(id) DO UPDATE SET attempt=excluded.attempt", [(source[0], now) for source in due])
        if due:
            done = Event()

            def run():
                try:
                    # ponytail: bounded feed/TLS buffers on 512 MB; expand only with measured headroom.
                    with ThreadPoolExecutor(max_workers=2) as workers:
                        list(workers.map(self.refresh_source, due))
                finally:
                    done.set()
            Thread(target=run, name="job-refresh", daemon=True).start()
            done.wait(wait)
        with closing(self.connect()) as db:
            states = {row["id"]: dict(row) for row in db.execute("SELECT * FROM sources")}
            jobs = [json.loads(row[0]) for row in db.execute("SELECT payload FROM jobs ORDER BY source, id")]
        for job in jobs:
            job.pop("path", None)
            job.pop("jobText", None)
            job["group"] = FIRM_GROUPS.get(job["company"], job["firmType"])
        metadata = [{"id": source[0], "company": source[1], "firmType": source[2], "url": source[5], "updatedAt": states.get(source[0], {}).get("success", 0), "error": states.get(source[0], {}).get("error", ""), "stale": now - states.get(source[0], {}).get("success", 0) >= TTL} for source in SOURCES]
        for source in metadata:
            source["group"] = FIRM_GROUPS.get(source["company"], source["firmType"])
            source["coverage"] = "live"
        connected = {source["company"] for source in metadata}
        metadata.extend({"id": "directory-" + str(i), "company": name, "group": group, "firmType": "ib", "url": url, "coverage": "website", "stale": False, "error": "", "updatedAt": 0} for i, (name, group, url) in enumerate(FIRMS) if name not in connected)
        return {"jobs": jobs, "sources": metadata}

    def detail(self, job_id):
        if not isinstance(job_id, str) or not re.fullmatch(r"[a-f0-9]{24}", job_id):
            raise ValueError("Choose a job from the list.")
        with closing(self.connect()) as db:
            row = db.execute("SELECT source, payload FROM jobs WHERE id = ?", (job_id,)).fetchone()
        source = row and next((item for item in SOURCES if item[0] == row["source"]), None)
        if source is None:  # closed, or its firm's feed was removed in a release
            raise JobGone("This opening is no longer in the job list. Refresh and choose another role.")
        job = json.loads(row["payload"])
        if source[0] in EXTERNAL_FEEDS:
            try:
                return {"job": EXTERNAL_FEEDS[source[0]].detail(source[0], job, self.fetch)}
            except HTTPError as exc:
                if exc.code in {404, 410}:
                    raise ValueError("This opening has closed. Refresh and choose another role.") from exc
                raise ValueError("The firm could not return this job description. Try again or open the original posting.") from exc
            except OSError as exc:  # URLError and timeouts
                raise ValueError("The firm could not return this job description. Try again or open the original posting.") from exc
        try:
            for attempt in range(2):
                try:
                    info = self.fetch(endpoint(source) + job["path"]).get("jobPostingInfo", {})
                    break
                except (URLError, TimeoutError) as exc:
                    if attempt or (isinstance(exc, HTTPError) and exc.code not in {429, 500, 502, 503, 504}):
                        raise
                    time.sleep(0.5)
        except HTTPError as exc:
            if exc.code in {404, 410}:
                raise ValueError("This opening has closed. Refresh and choose another role.") from exc
            raise ValueError("The firm could not return this job description. Try again or open the original posting.") from exc
        except Exception as exc:
            raise ValueError("The firm could not return this job description. Try again or open the original posting.") from exc
        if info.get("posted") is not True or info.get("canApply") is not True:
            raise ValueError("This opening is no longer accepting applications. Choose another role.")
        title = info.get("title")
        if not isinstance(title, str) or not 1 <= len(title.strip()) <= 200:
            raise ValueError("The firm's job title could not be read. Choose another role.")
        job.update(role=title.strip(), jobText=description_text(info.get("jobDescription")))
        job.pop("path")
        return {"job": job}


CATALOG = JobCatalog(Path(__file__).resolve().parent / "tmp" / "jobs.sqlite3")
