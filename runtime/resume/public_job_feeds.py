"""Small public ATS feeds linked to verified boutique recruiting boards."""
from datetime import datetime, timezone
from hashlib import sha256
from html import escape, unescape
import re


SOURCES = {
    "ft-partners": {"company": "FT Partners", "firmType": "ib", "url": "https://ftpartners.com/careers", "provider": "greenhouse", "board": "financialtechnologypartners"},
    "liontree": {"company": "LionTree", "firmType": "ib", "url": "https://job-boards.greenhouse.io/liontree", "provider": "greenhouse", "board": "liontree"},
    "raine": {"company": "Raine Group", "firmType": "ib", "url": "https://jobs.lever.co/raine/", "provider": "lever", "board": "raine"},
    "ardea": {"company": "Ardea Partners", "firmType": "ib", "url": "https://www.ardeapartners.com/careers", "provider": "ashby", "board": "ardea-partners"},
    "william-blair": {"company": "William Blair", "firmType": "ib", "url": "https://job-boards.greenhouse.io/embed/job_board?for=williamblair", "provider": "greenhouse", "board": "williamblair"},
    "solomon": {"company": "Solomon Partners", "firmType": "ib", "url": "https://job-boards.greenhouse.io/solomonpartnersstudentsgraduates", "provider": "greenhouse", "board": "solomonpartnersstudentsgraduates"},
}
UUID = r"[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}"
EVENT = re.compile(r"\b(insights? day|insights? event|information session|networking event|recruiting event|talent community)\b", re.I)


def _text(value, limit, allow_empty=False):
    if not isinstance(value, str) or len(value) > limit or (not allow_empty and not value.strip()):
        raise ValueError("The firm's job feed changed format.")
    return value.strip()


def fetch_source(source_id, fetch):
    # Imported lazily because JobCatalog owns these adapters and its shared parser.
    from job_catalog import description_text

    source = SOURCES[source_id]
    provider, board = source["provider"], source["board"]
    if provider == "greenhouse":
        data = fetch(f"https://boards-api.greenhouse.io/v1/boards/{board}/jobs?content=true")
    elif provider == "lever":
        data = fetch(f"https://api.lever.co/v0/postings/{board}?mode=json")
    else:
        data = fetch(f"https://api.ashbyhq.com/posting-api/job-board/{board}")
    rows = data if provider == "lever" else data.get("jobs") if isinstance(data, dict) else None
    if not isinstance(rows, list) or len(rows) > 2000:
        raise ValueError("The firm's job feed changed format.")
    jobs, seen = [], set()
    for row in rows:
        if not isinstance(row, dict):
            raise ValueError("The firm returned an unreadable posting.")
        raw_id = row.get("id")
        identifier = str(raw_id) if isinstance(raw_id, (str, int)) and not isinstance(raw_id, bool) else ""
        pattern = r"[0-9]+" if provider == "greenhouse" else UUID
        if len(identifier) > 80 or not re.fullmatch(pattern, identifier) or identifier in seen:
            raise ValueError("The firm returned an invalid or repeated posting.")
        seen.add(identifier)
        title = _text(row.get("text" if provider == "lever" else "title"), 200)
        if source_id == "william-blair":
            departments = row.get("departments")
            if not isinstance(departments, list) or not departments or any(not isinstance(item, dict) or not isinstance(item.get("name"), str) for item in departments):
                raise ValueError("The firm's job categories changed format.")
            if not any(re.search(r"investment banking|private capital advisory", item["name"], re.I) for item in departments):
                continue
        if provider == "greenhouse":
            url = row.get("absolute_url")
            expected = f"https://job-boards.greenhouse.io/{board}/jobs/{identifier}"
            if source_id == "william-blair":
                expected = f"https://www.williamblair.com/Careers/job-description?gh_jid={identifier}"
            location = row.get("location")
            location = location.get("name") if isinstance(location, dict) else None
            content = unescape(_text(row.get("content"), 200_000))
            posted = _text(row.get("updated_at", ""), 80, True)
        elif provider == "lever":
            url, expected = row.get("hostedUrl"), f"https://jobs.lever.co/{board}/{identifier}"
            categories = row.get("categories")
            location = categories.get("location") if isinstance(categories, dict) else None
            content = escape(_text(row.get("descriptionPlain"), 200_000))
            sections = row.get("lists", [])
            if not isinstance(sections, list):
                raise ValueError("The firm's job description changed format.")
            for section in sections:
                if not isinstance(section, dict):
                    raise ValueError("The firm's job description changed format.")
                content += "<p>" + escape(_text(section.get("text", ""), 1000, True)) + "</p>" + _text(section.get("content"), 200_000)
            content += "<p>" + escape(_text(row.get("additionalPlain", ""), 200_000, True)) + "</p>"
            created = row.get("createdAt")
            if not isinstance(created, (int, float)) or isinstance(created, bool):
                raise ValueError("The firm's posting date could not be read.")
            try:
                posted = datetime.fromtimestamp(created / 1000, timezone.utc).isoformat()
            except (ValueError, OverflowError, OSError) as exc:
                raise ValueError("The firm's posting date could not be read.") from exc
        else:
            url, expected = row.get("jobUrl"), f"https://jobs.ashbyhq.com/{board}/{identifier}"
            location = row.get("location")
            if not isinstance(row.get("isListed"), bool):
                raise ValueError("The firm's posting availability could not be read.")
            if not row["isListed"] or EVENT.search(title):
                continue
            content = escape(_text(row.get("descriptionPlain"), 200_000))
            posted = _text(row.get("publishedAt", ""), 80, True)
        # Exact matches prevent imported links from leaving the approved board.
        if url != expected:
            raise ValueError("The firm returned an unexpected job link.")
        jobs.append({
            "id": sha256((source_id + ":" + identifier).encode()).hexdigest()[:24],
            "role": title, "company": source["company"], "firmType": source["firmType"],
            "location": _text(location, 300, True), "posted": posted,
            "url": url, "jobText": _description_or_none(content),
        })
    return jobs


def _description_or_none(content):
    # One posting with a short or odd description must not fail the firm's whole list;
    # picking it says why it can't be imported (detail below).
    from job_catalog import description_text
    try:
        return description_text(content)
    except ValueError:
        return None


def detail(source_id, job, fetch):
    """Recheck the live board before returning a cached job for import."""
    for current in fetch_source(source_id, fetch):
        if current["id"] == job.get("id") and current["url"] == job.get("url"):
            if current["jobText"] is None:
                raise ValueError("This posting's description cannot be imported. Paste its responsibilities and requirements into Create new job.")
            return current
    raise ValueError("This opening is no longer accepting applications. Refresh and choose another role.")
