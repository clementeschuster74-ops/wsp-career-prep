"""Official bank job feeds with complete refreshes and verified posting details."""
from hashlib import sha256
from html.parser import HTMLParser
import json
import time
from urllib.request import Request
import re
from urllib.parse import urlsplit


SOURCES = {
    "goldman-sachs": {"company": "Goldman Sachs", "firmType": "ib", "url": "https://higher.gs.com/results"},
    "morgan-stanley-campus": {
        "company": "Morgan Stanley", "firmType": "ib",
        "url": "https://www.morganstanley.com/careers/career-opportunities-search?opportunity=sg",
    },
}
_FEED = "https://www.morganstanley.com/web/career_services/webapp/service/careerservice/resultset.json?opportunity=sg&lang=en"


def _normalize(source_id, row):
    from job_catalog import description_text
    if not isinstance(row, dict):
        raise ValueError("Morgan Stanley returned an unreadable opening.")
    title, division = row.get("jobTitle"), row.get("division") or ""
    if not isinstance(title, str) or not isinstance(division, str):
        raise ValueError("Morgan Stanley returned an unreadable opening.")
    # The bank's own division classification includes capital-markets internships.
    if not re.search(r"investment banking|global capital markets", title + " " + division, re.I):
        return None
    if not 1 <= len(title.strip()) <= 200:
        raise ValueError("Morgan Stanley returned an unreadable title.")
    url, number = row.get("url"), row.get("jobNumber")
    if not isinstance(url, str) or not isinstance(number, str) or not re.fullmatch(r"\d+", number):
        raise ValueError("Morgan Stanley returned an unreadable posting link.")
    parsed = urlsplit(url)
    if (parsed.scheme != "https" or parsed.netloc != "morganstanley.tal.net"
            or not re.fullmatch(r"/vx/candidate/so/pm/1/pl/1/opp/" + re.escape(number), parsed.path)
            or parsed.query or parsed.fragment):
        raise ValueError("Morgan Stanley returned an unexpected posting link.")
    source = SOURCES[source_id]
    return {
        "id": sha256((source_id + number).encode()).hexdigest()[:24],
        "role": title.strip(), "company": source["company"], "firmType": source["firmType"],
        "location": str(row.get("location", ""))[:300], "posted": "", "url": url,
        "jobText": description_text(row.get("jobDescription")),
    }


def fetch_source(source_id, fetch):
    if source_id not in SOURCES:
        raise ValueError("Unknown job source.")
    if source_id == "goldman-sachs":
        return _goldman_jobs(fetch)
    data = fetch(_FEED)
    rows = data.get("resultSet") if isinstance(data, dict) else None
    total = data.get("totalResults") if isinstance(data, dict) else None
    if (not isinstance(data, dict) or data.get("status") != 200 or not isinstance(rows, list)
            or not isinstance(total, int) or isinstance(total, bool) or total < 0 or len(rows) != total):
        raise ValueError("Morgan Stanley did not return its complete openings list.")
    jobs = {}
    for row in rows:
        job = _normalize(source_id, row)
        if job is not None:
            if job["id"] in jobs:
                raise ValueError("Morgan Stanley returned duplicate openings.")
            jobs[job["id"]] = job
    return list(jobs.values())


def detail(source_id, job, fetch):
    if source_id == "goldman-sachs":
        return _goldman_detail(job)
    # This small official feed includes descriptions, so re-fetching also verifies availability.
    job_id = job.get("id") if isinstance(job, dict) else None
    for current in fetch_source(source_id, fetch):
        if current["id"] == job_id:
            return current
    raise ValueError("This opening is no longer available. Refresh and choose another role.")


_GOLDMAN_QUERY = """query GetRoles($searchQueryInput: RoleSearchQueryInput!) {
  roleSearch(searchQueryInput: $searchQueryInput) {
    totalCount items { roleId jobTitle locations { city country } status division externalSource { sourceId } }
  }
}"""


def _goldman_job(row):
    if not isinstance(row, dict) or not isinstance(row.get("jobTitle"), str):
        raise ValueError("Goldman Sachs returned an unreadable opening.")
    title = row["jobTitle"].strip()
    if row.get("status") != "POSTED":
        return None
    if not re.search(r"investment bank(?:ing)?|m&a|mergers? (?:and|&) acquisitions?|financial advisory", title, re.I):
        return None
    if re.search(r"operations?|controllers?|compliance|engineer|technology|software|internal audit|risk management|executive assistant|administrative|business intelligence", title, re.I):
        return None
    source = row.get("externalSource")
    number = source.get("sourceId") if isinstance(source, dict) else None
    locations = row.get("locations")
    if (not isinstance(number, str) or not re.fullmatch(r"\d+", number)
            or not 1 <= len(title) <= 200 or not isinstance(locations, list)
            or any(not isinstance(location, dict) for location in locations)):
        raise ValueError("Goldman Sachs returned an unreadable posting.")
    location = "; ".join(", ".join(str(place[key]) for key in ("city", "country") if place.get(key)) for place in locations)
    return {"id": sha256(("goldman-sachs" + number).encode()).hexdigest()[:24],
            "role": title, "company": "Goldman Sachs", "firmType": "ib",
            "location": location[:300], "posted": "", "url": "https://higher.gs.com/roles/" + number}


def _goldman_jobs(fetch):
    jobs, seen, expected, offset = [], set(), None, 0
    deadline = time.monotonic() + 30
    for page in range(100):
        # fetch_json has an eight-second network timeout; leave that time in the budget.
        if time.monotonic() > deadline - 8:
            raise ValueError("Goldman Sachs did not finish returning its openings.")
        payload = {"query": _GOLDMAN_QUERY, "variables": {"searchQueryInput": {
            "page": {"pageSize": 100, "pageNumber": page}, "filters": [],
            "sort": {"sortStrategy": "POSTED_DATE", "sortOrder": "DESC"},
            "experiences": ["EARLY_CAREER", "PROFESSIONAL", "CAMPUS"], "searchTerm": "investment banking"}}}
        response = fetch("https://api-higher.gs.com/gateway/api/v1/graphql", payload)
        data = response.get("data") if isinstance(response, dict) else None
        results = data.get("roleSearch") if isinstance(data, dict) else None
        if not isinstance(response, dict) or response.get("errors") or not isinstance(results, dict):
            raise ValueError("Goldman Sachs returned an unreadable openings list.")
        rows, total = results.get("items"), results.get("totalCount")
        if (not isinstance(rows, list) or not isinstance(total, int) or isinstance(total, bool) or total < 0
                or (not rows and offset < total)):
            raise ValueError("Goldman Sachs did not return its complete openings list.")
        expected = total
        for row in rows:
            identity = row.get("roleId") if isinstance(row, dict) else None
            if not isinstance(identity, str) or not identity or identity in seen:
                raise ValueError("Goldman Sachs returned duplicate or unreadable openings.")
            seen.add(identity)
            job = _goldman_job(row)
            if job is not None:
                jobs.append(job)
        offset += len(rows)
        if offset == expected:
            if len({job["id"] for job in jobs}) != len(jobs):
                raise ValueError("Goldman Sachs returned duplicate posting links.")
            return jobs
        if offset > expected:
            break
    raise ValueError("Goldman Sachs did not return its complete openings list.")


class _NextData(HTMLParser):
    def __init__(self):
        super().__init__()
        self.inside = False
        self.parts = []

    def handle_starttag(self, tag, attrs):
        if tag == "script" and dict(attrs).get("id") == "__NEXT_DATA__":
            self.inside = True

    def handle_endtag(self, tag):
        if tag == "script":
            self.inside = False

    def handle_data(self, data):
        if self.inside:
            self.parts.append(data)


def _goldman_detail(job):
    from job_catalog import _OPENER, description_text
    url = job.get("url", "") if isinstance(job, dict) else ""
    if not re.fullmatch(r"https://higher\.gs\.com/roles/\d+", url):
        raise ValueError("Choose a Goldman Sachs opening from the list.")
    request = Request(url, headers={"User-Agent": "Mozilla/5.0", "Accept": "text/html"})
    # The catalog's opener follows only same-host HTTPS redirects.
    with _OPENER.open(request, timeout=8) as response:
        if urlsplit(response.url).netloc != "higher.gs.com" or urlsplit(response.url).scheme != "https":
            raise ValueError("Unexpected job posting redirect.")
        body = response.read(4_000_001)
    if len(body) > 4_000_000:
        raise ValueError("Job posting response is too large.")
    parser = _NextData()
    parser.feed(body.decode("utf-8"))
    try:
        role = json.loads("".join(parser.parts))["props"]["pageProps"]["role"]
    except (ValueError, KeyError, TypeError) as exc:
        raise ValueError("This opening is no longer available. Refresh and choose another role.") from exc
    current = _goldman_job(role)
    if current is None or current["id"] != job.get("id") or current["url"] != url or role.get("applyActive") is not True:
        raise ValueError("This opening is no longer available. Refresh and choose another role.")
    current["jobText"] = description_text(role.get("descriptionHtml"))
    return current
