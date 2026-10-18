"""The owner's data: problem reports and usage events, in Postgres where DATABASE_URL points (hosted)
or a SQLite file on this computer. Both take the same SQL, written to the subset they share, with
:name parameters (sqlite3 and pg8000.native both read them).

Usage events carry a random browser ID (the same one reports carry), never a name, note or answer:
which page, which question, active seconds, and a few actions (reveal, mark, drill band, AI message,
study session, mock interview). The command center reads them back through summary() and visitor().
"""
from datetime import datetime, timedelta, timezone
from pathlib import Path
from threading import Lock
from urllib.parse import unquote, urlsplit
import re
import sqlite3
import ssl

SCHEMA = [
    'CREATE TABLE IF NOT EXISTS reports (id TEXT PRIMARY KEY, received_at TEXT NOT NULL, type TEXT NOT NULL, '
    'target TEXT NOT NULL, reason TEXT NOT NULL, details TEXT NOT NULL, visitor TEXT, catalog TEXT, user_agent TEXT)',
    'CREATE TABLE IF NOT EXISTS events (id TEXT PRIMARY KEY, at TEXT NOT NULL, day TEXT NOT NULL, visitor TEXT NOT NULL, '
    'session TEXT NOT NULL, name TEXT NOT NULL, page TEXT NOT NULL, target TEXT, value INTEGER, detail TEXT)',
    'CREATE INDEX IF NOT EXISTS events_day ON events (day)',
    'CREATE INDEX IF NOT EXISTS events_visitor ON events (visitor, at)',
]

# Each event name and what it may carry: target (pattern), detail (allowed words), value (maximum).
EVENTS = {
    'view': {'target': r'[A-Z]{2,3}-\d{1,4}', 'value': 3600},  # Active seconds on a page or question.
    'reveal': {'target': r'[A-Z]{2,3}-\d{1,4}'},
    'mark': {'target': r'[A-Z]{2,3}-\d{1,4}', 'detail': {'mastered', 'weak', 'starred'}, 'value': 1},
    'drill': {'target': r'[A-Z]{2,3}-\d{1,4}', 'detail': {'Shaky', 'Almost There', 'Nailed It'}},
    'ai': {'detail': {'ask', 'coach', 'study', 'mock', 'resume'}},
    'session': {'target': r'[a-z0-9-]{1,60}', 'detail': {'start', 'finish'}},
    'mock': {'detail': {'start', 'finish'}, 'value': 100},
}
ID = re.compile(r'[A-Za-z0-9-]{8,64}')
PAGE = re.compile(r'[a-z-]{1,40}')
MAX_EVENTS = 50
BANDS = ('Shaky', 'Almost There', 'Nailed It')


class Unavailable(Exception):
    """The database can't be reached or refused the statement."""


def now():
    return datetime.now(timezone.utc)


def iso(moment):
    return moment.isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def parse_events(data):
    """The batch's valid events as rows (one malformed event doesn't cost the rest), or ValueError when
    there are none. Each event's age (ms ago) dates it by this server's clock."""
    if not isinstance(data, dict) or not all(isinstance(data.get(k), str) and ID.fullmatch(data[k]) for k in ('visitor', 'session')):
        raise ValueError('not an event batch')
    events = data.get('events')
    if not isinstance(events, list) or not 0 < len(events) <= MAX_EVENTS:
        raise ValueError('not an event batch')
    received, rows = now(), []
    for event in events:
        rule = EVENTS.get(event.get('name')) if isinstance(event, dict) else None
        if rule is None:
            continue
        target, detail, value, age = event.get('target'), event.get('detail'), event.get('value'), event.get('age', 0)
        if (not isinstance(event.get('id'), str) or not ID.fullmatch(event['id'])
                or not isinstance(event.get('page'), str) or not PAGE.fullmatch(event['page'])
                or (target is not None and not ('target' in rule and isinstance(target, str) and re.fullmatch(rule['target'], target)))
                or (detail is not None and not ('detail' in rule and detail in rule['detail']))
                or (value is not None and not ('value' in rule and type(value) is int and 0 <= value <= rule['value']))
                or type(age) is not int or not 0 <= age <= 86_400_000):
            continue
        at = received - timedelta(milliseconds=age)
        rows.append({'id': event['id'], 'at': iso(at), 'day': at.date().isoformat(), 'visitor': data['visitor'],
                     'session': data['session'], 'name': event['name'], 'page': event['page'],
                     'target': target, 'value': value, 'detail': detail})
    if not rows:
        raise ValueError('no valid events')
    return rows


def connect(url):
    if not url.startswith(('postgres://', 'postgresql://')):
        Path(url).parent.mkdir(parents=True, exist_ok=True)
        db = sqlite3.connect(url, check_same_thread=False, timeout=5, isolation_level=None)
        return lambda sql, params: db.execute(sql, params).fetchall(), db.close
    import pg8000.native  # Only hosted; the local launcher's Python needn't have it.
    parts = urlsplit(url)
    # Render's internal host (no dots) and this computer talk in the clear; anything else needs TLS.
    local = '.' not in (parts.hostname or '') or parts.hostname in {'localhost', '127.0.0.1'} or 'sslmode=disable' in parts.query
    db = pg8000.native.Connection(unquote(parts.username or ''), host=parts.hostname, port=parts.port or 5432,
                                  database=parts.path.lstrip('/') or None, password=unquote(parts.password or '') or None,
                                  ssl_context=None if local else ssl.create_default_context(), timeout=10)
    return lambda sql, params: db.run(sql, **params) or [], db.close


class Store:
    def __init__(self, url):
        self.url, self.lock, self.db = url, Lock(), None

    def run(self, sql, **params):
        with self.lock:
            for attempt in (1, 2):  # A dropped connection gets one fresh try; every write is idempotent.
                try:
                    if self.db is None:
                        self.db = connect(self.url)
                        for statement in SCHEMA:
                            self.db[0](statement, {})
                    return self.db[0](sql, params)
                except Exception as error:
                    if self.db is not None:
                        try:
                            self.db[1]()
                        except Exception:
                            pass
                    self.db = None
                    if attempt == 2:
                        print(f'Owner data store unavailable: {type(error).__name__}', flush=True)
                        raise Unavailable from error

    def close(self):
        with self.lock:
            if self.db is not None:
                self.db[1]()
                self.db = None

    def add_report(self, report):
        """('accepted' or 'duplicate', when it was received)."""
        received = iso(now())
        self.run('INSERT INTO reports (id, received_at, type, target, reason, details, visitor, catalog, user_agent) '
                 'VALUES (:id, :received, :type, :target, :reason, :details, :pseudonym, :catalog, :userAgent) '
                 'ON CONFLICT (id) DO NOTHING', received=received, **report)
        kept = self.run('SELECT received_at FROM reports WHERE id = :id', id=report['id'])[0][0]
        return ('accepted' if kept == received else 'duplicate'), kept

    def reports(self, limit=500, visitor=None):
        rows = self.run('SELECT received_at, id, type, target, reason, details, visitor, catalog, user_agent FROM reports '
                        + ('WHERE visitor = :visitor ' if visitor else '') + 'ORDER BY received_at DESC LIMIT :limit',
                        limit=limit, **({'visitor': visitor} if visitor else {}))
        keys = ('receivedAt', 'id', 'type', 'target', 'reason', 'details', 'pseudonym', 'catalog', 'userAgent')
        return [dict(zip(keys, row)) for row in rows]

    def add_events(self, rows):
        for row in rows:
            self.run('INSERT INTO events (id, at, day, visitor, session, name, page, target, value, detail) '
                     'VALUES (:id, :at, :day, :visitor, :session, :name, :page, :target, :value, :detail) '
                     'ON CONFLICT (id) DO NOTHING', **row)

    def summary(self, days):
        today = now().date()
        since = (today - timedelta(days=days - 1)).isoformat()
        run = lambda sql: self.run(sql, since=since)
        n = lambda value: int(value or 0)
        totals = run(
            "SELECT COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END), "
            "COUNT(DISTINCT CASE WHEN name = 'view' THEN target END), SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), "
            "SUM(CASE WHEN name = 'ai' THEN 1 ELSE 0 END), SUM(CASE WHEN name = 'mock' AND detail = 'finish' THEN 1 ELSE 0 END), "
            "COUNT(DISTINCT CASE WHEN name = 'view' AND target IS NOT NULL THEN visitor END), "
            "COUNT(DISTINCT CASE WHEN name = 'reveal' THEN visitor END), COUNT(DISTINCT CASE WHEN name = 'drill' THEN visitor END), "
            "COUNT(DISTINCT CASE WHEN name = 'ai' THEN visitor END), COUNT(DISTINCT CASE WHEN name = 'mock' THEN visitor END) "
            "FROM events WHERE day >= :since")[0]
        returning = run('SELECT COUNT(*) FROM (SELECT visitor FROM events WHERE day >= :since GROUP BY visitor '
                        'HAVING COUNT(DISTINCT day) > 1) t')[0][0]
        new = run('SELECT COUNT(*) FROM (SELECT visitor FROM events GROUP BY visitor HAVING MIN(day) >= :since) t')[0][0]
        daily = {day: (n(students), n(seconds)) for day, students, seconds in run(
            "SELECT day, COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) "
            "FROM events WHERE day >= :since GROUP BY day")}
        bands = dict(run("SELECT detail, COUNT(*) FROM events WHERE name = 'drill' AND day >= :since GROUP BY detail"))
        return {
            'days': days, 'since': since, 'generatedAt': iso(now()),
            'totals': {'students': n(totals[0]), 'newStudents': n(new), 'returning': n(returning),
                       'activeSeconds': n(totals[1]), 'questions': n(totals[2]), 'drills': n(totals[3]),
                       'aiMessages': n(totals[4]), 'mocks': n(totals[5])},
            # Of the students active in the range, how many reached each step at least once.
            'journey': [{'step': step, 'students': n(count)} for step, count in zip(
                ('Opened a question', 'Revealed an answer', 'Drilled a question', 'Asked the AI', 'Mock interview'), totals[6:])],
            'daily': [{'day': day, 'students': daily.get(day, (0, 0))[0], 'seconds': daily.get(day, (0, 0))[1]}
                      for day in ((today - timedelta(days=i)).isoformat() for i in range(days - 1, -1, -1))],
            'pages': [{'page': page, 'seconds': n(seconds), 'views': n(views), 'students': n(students)} for page, seconds, views, students in run(
                "SELECT page, SUM(value), COUNT(*), COUNT(DISTINCT visitor) FROM events WHERE name = 'view' AND day >= :since "
                'GROUP BY page ORDER BY 2 DESC')],
            'questions': [{'target': t, 'seconds': n(s), 'views': n(v), 'students': n(st), 'reveals': n(r), 'drills': n(d),
                           'bands': {'Shaky': n(b0), 'Almost There': n(b1), 'Nailed It': n(b2)}, 'markedWeak': n(w)}
                          for t, s, v, st, r, d, b0, b1, b2, w in run(
                "SELECT target, SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) AS seconds, "
                "SUM(CASE WHEN name = 'view' THEN 1 ELSE 0 END), COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'reveal' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), SUM(CASE WHEN detail = 'Shaky' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN detail = 'Almost There' THEN 1 ELSE 0 END), SUM(CASE WHEN detail = 'Nailed It' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN name = 'mark' AND detail = 'weak' AND value = 1 THEN 1 ELSE 0 END) "
                "FROM events WHERE day >= :since AND name IN ('view', 'reveal', 'drill', 'mark') AND target IS NOT NULL "
                'GROUP BY target ORDER BY seconds DESC LIMIT 25')],
            'bands': {band: n(bands.get(band)) for band in BANDS},
            'students': [{'visitor': v, 'firstSeen': first, 'lastSeen': last, 'days': n(d), 'seconds': n(s), 'questions': n(q), 'drills': n(dr)}
                         for v, first, last, d, s, q, dr in run(
                "SELECT visitor, MIN(at), MAX(at), COUNT(DISTINCT CASE WHEN day >= :since THEN day END), "
                "SUM(CASE WHEN name = 'view' AND day >= :since THEN value ELSE 0 END), "
                "COUNT(DISTINCT CASE WHEN name = 'view' AND day >= :since THEN target END), "
                "SUM(CASE WHEN name = 'drill' AND day >= :since THEN 1 ELSE 0 END) "
                'FROM events GROUP BY visitor HAVING MAX(day) >= :since ORDER BY MAX(at) DESC LIMIT 50')],
            'reports': self.reports(limit=50),
        }

    def visitor(self, visitor):
        keys = ('at', 'session', 'name', 'page', 'target', 'value', 'detail')
        rows = self.run('SELECT at, session, name, page, target, value, detail FROM events WHERE visitor = :visitor '
                        'ORDER BY at DESC LIMIT 300', visitor=visitor)
        return {'visitor': visitor, 'events': [dict(zip(keys, row)) for row in rows], 'reports': self.reports(limit=50, visitor=visitor)}
