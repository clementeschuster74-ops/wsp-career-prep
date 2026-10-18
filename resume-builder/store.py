"""The owner's data: problem reports and usage events, in Postgres where DATABASE_URL points (hosted)
or a SQLite file on this computer. Both take the same SQL, written to the subset they share, with
:name parameters (sqlite3 and pg8000.native both read them).

Usage events carry a random browser ID (the same one reports carry), never a name, note or answer:
which page, which question, active seconds, and what the student did there (revealed, marked, a
drill's score and which key points it hit or missed, a study concept understood or shaky, an AI
turn, a study session or mock interview). Each browser's role and device class ride along. The
command center reads it all back through summary() (everyone) and visitor() (one student).
"""
from collections import defaultdict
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
    'CREATE TABLE IF NOT EXISTS events (id TEXT PRIMARY KEY, at TEXT NOT NULL, day TEXT NOT NULL, hour INTEGER NOT NULL, '
    'weekday INTEGER NOT NULL, visitor TEXT NOT NULL, session TEXT NOT NULL, name TEXT NOT NULL, page TEXT NOT NULL, '
    'target TEXT, value INTEGER, detail TEXT, points TEXT, label TEXT)',
    'CREATE INDEX IF NOT EXISTS events_day ON events (day)',
    'CREATE INDEX IF NOT EXISTS events_visitor ON events (visitor, at)',
    'CREATE TABLE IF NOT EXISTS visitors (visitor TEXT PRIMARY KEY, first_at TEXT NOT NULL, last_at TEXT NOT NULL, '
    'role TEXT, device TEXT)',
]

BANDS = ('Shaky', 'Almost There', 'Nailed It')
QUESTION = r'[A-Z]{2,3}-\d{1,4}'
# Each event name and what it may carry: a pattern, a set of allowed words, or (value) a maximum.
EVENTS = {
    'view': {'target': QUESTION, 'value': 3600},  # Active seconds on a page or question.
    'reveal': {'target': QUESTION},
    'mark': {'target': QUESTION, 'detail': {'mastered', 'weak', 'starred'}, 'value': 1},
    # Score out of 10, band, and each key point in order: hit, partial or missed.
    'drill': {'target': QUESTION, 'detail': set(BANDS), 'value': 10, 'points': r'[hpm]{1,12}'},
    'concept': {'target': r'[a-z0-9-]{1,60}', 'detail': {'understood', 'shaky'}, 'label': r'[a-z0-9-]{1,80}'},
    'ai': {'detail': {'ask', 'coach', 'study', 'mock', 'resume'}},
    'session': {'target': r'[a-z0-9-]{1,60}', 'detail': {'start', 'finish'}},
    'mock': {'detail': {'start', 'finish'}, 'value': 100},  # A finished mock's average, out of 100.
}
FIELDS = ('target', 'detail', 'value', 'points', 'label')
ROLES = {'Investment Banking', 'Private Equity', 'Restructuring', 'Hedge Fund / Equity Research',
         'Corporate FP&A', 'Sales & Trading'}
DEVICES = {'phone', 'tablet', 'desktop'}
ID = re.compile(r'[A-Za-z0-9-]{8,64}')
PAGE = re.compile(r'[a-z-]{1,40}')
MAX_EVENTS = 50


class Unavailable(Exception):
    """The database can't be reached or refused the statement."""


def now():
    return datetime.now(timezone.utc)


def iso(moment):
    return moment.isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def allowed(rule, field, value):
    if value is None:
        return True
    if field not in rule:
        return False
    if field == 'value':
        return type(value) is int and 0 <= value <= rule['value']
    if isinstance(rule[field], str):
        return isinstance(value, str) and re.fullmatch(rule[field], value) is not None
    return value in rule[field]


def parse_events(data):
    """The batch's valid events as rows (one malformed event doesn't cost the rest) and its browser's
    details, or ValueError when there are none. Each event's age (ms ago) dates it by this server's clock."""
    if not isinstance(data, dict) or not all(isinstance(data.get(k), str) and ID.fullmatch(data[k]) for k in ('visitor', 'session')):
        raise ValueError('not an event batch')
    events = data.get('events')
    if not isinstance(events, list) or not 0 < len(events) <= MAX_EVENTS:
        raise ValueError('not an event batch')
    received, rows = now(), []
    for event in events:
        rule = EVENTS.get(event.get('name')) if isinstance(event, dict) else None
        if (rule is None or not isinstance(event.get('id'), str) or not ID.fullmatch(event['id'])
                or not isinstance(event.get('page'), str) or not PAGE.fullmatch(event['page'])
                or not all(allowed(rule, field, event.get(field)) for field in FIELDS)
                or type(event.get('age', 0)) is not int or not 0 <= event.get('age', 0) <= 86_400_000):
            continue
        at = received - timedelta(milliseconds=event.get('age', 0))
        rows.append({'id': event['id'], 'at': iso(at), 'day': at.date().isoformat(), 'hour': at.hour,
                     'weekday': at.weekday(), 'visitor': data['visitor'], 'session': data['session'],
                     'name': event['name'], 'page': event['page'], **{field: event.get(field) for field in FIELDS}})
    if not rows:
        raise ValueError('no valid events')
    browser = {'visitor': data['visitor'], 'at': iso(received),
               'role': data.get('role') if data.get('role') in ROLES else None,
               'device': data.get('device') if data.get('device') in DEVICES else None}
    return rows, browser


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


def n(value):
    return int(value or 0)


def mean(values):
    return round(sum(values) / len(values), 1) if values else None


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

    def add_events(self, rows, browser):
        for row in rows:
            self.run('INSERT INTO events (id, at, day, hour, weekday, visitor, session, name, page, target, value, detail, points, label) '
                     'VALUES (:id, :at, :day, :hour, :weekday, :visitor, :session, :name, :page, :target, :value, :detail, :points, :label) '
                     'ON CONFLICT (id) DO NOTHING', **row)
        self.run('INSERT INTO visitors (visitor, first_at, last_at, role, device) VALUES (:visitor, :at, :at, :role, :device) '
                 'ON CONFLICT (visitor) DO UPDATE SET last_at = excluded.last_at, '
                 'role = COALESCE(excluded.role, visitors.role), device = COALESCE(excluded.device, visitors.device)', **browser)

    def summary(self, days, role=None):
        today = now().date()
        since = (today - timedelta(days=days - 1)).isoformat()
        # A role narrows every count to the students preparing for it.
        scope = ' AND visitor IN (SELECT visitor FROM visitors WHERE role = :role)' if role else ''
        run = lambda sql: self.run(sql.replace(' {scope}', scope), since=since, **({'role': role} if role else {}))
        totals = run(
            "SELECT COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END), "
            "COUNT(DISTINCT CASE WHEN name = 'view' THEN target END), SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), "
            "SUM(CASE WHEN name = 'ai' THEN 1 ELSE 0 END), SUM(CASE WHEN name = 'mock' AND detail = 'finish' THEN 1 ELSE 0 END), "
            "AVG(CASE WHEN name = 'drill' THEN value END), "
            "COUNT(DISTINCT CASE WHEN name = 'view' AND target IS NOT NULL THEN visitor END), "
            "COUNT(DISTINCT CASE WHEN name = 'reveal' THEN visitor END), COUNT(DISTINCT CASE WHEN name = 'drill' THEN visitor END), "
            "COUNT(DISTINCT CASE WHEN name = 'ai' THEN visitor END), COUNT(DISTINCT CASE WHEN name = 'mock' THEN visitor END) "
            'FROM events WHERE day >= :since {scope}')[0]
        returning = run('SELECT COUNT(*) FROM (SELECT visitor FROM events WHERE day >= :since {scope} GROUP BY visitor '
                        'HAVING COUNT(DISTINCT day) > 1) t')[0][0]
        new = run('SELECT COUNT(*) FROM (SELECT visitor FROM events WHERE 1 = 1 {scope} GROUP BY visitor '
                  'HAVING MIN(day) >= :since) t')[0][0]
        daily = {day: (n(students), n(seconds)) for day, students, seconds in run(
            "SELECT day, COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) "
            'FROM events WHERE day >= :since {scope} GROUP BY day')}
        bands = dict(run("SELECT detail, COUNT(*) FROM events WHERE name = 'drill' AND day >= :since {scope} GROUP BY detail"))
        return {
            'days': days, 'since': since, 'role': role, 'generatedAt': iso(now()),
            'roles': [{'role': r, 'students': n(c)} for r, c in self.run(
                'SELECT role, COUNT(*) FROM visitors WHERE role IS NOT NULL GROUP BY role ORDER BY 2 DESC')],
            'totals': {'students': n(totals[0]), 'newStudents': n(new), 'returning': n(returning),
                       'activeSeconds': n(totals[1]), 'questions': n(totals[2]), 'drills': n(totals[3]),
                       'aiMessages': n(totals[4]), 'mocks': n(totals[5]),
                       'averageScore': round(float(totals[6]), 1) if totals[6] is not None else None},
            # Of the students active in the range, how many reached each step at least once.
            'journey': [{'step': step, 'students': n(count)} for step, count in zip(
                ('Opened a question', 'Revealed an answer', 'Drilled a question', 'Asked the AI', 'Mock interview'), totals[7:])],
            'daily': [{'day': day, 'students': daily.get(day, (0, 0))[0], 'seconds': daily.get(day, (0, 0))[1]}
                      for day in ((today - timedelta(days=i)).isoformat() for i in range(days - 1, -1, -1))],
            # Active seconds by weekday (Monday 0) and hour, UTC: when students practice.
            'hours': [{'weekday': n(w), 'hour': n(h), 'seconds': n(s)} for w, h, s in run(
                "SELECT weekday, hour, SUM(value) FROM events WHERE name = 'view' AND day >= :since {scope} GROUP BY weekday, hour")],
            'pages': [{'page': page, 'seconds': n(seconds), 'views': n(views), 'students': n(students)} for page, seconds, views, students in run(
                "SELECT page, SUM(value), COUNT(*), COUNT(DISTINCT visitor) FROM events WHERE name = 'view' AND day >= :since {scope} "
                'GROUP BY page ORDER BY 2 DESC')],
            # Every question practiced in the range; the command center groups them by topic.
            'questions': [{'target': t, 'seconds': n(s), 'views': n(v), 'students': n(st), 'reveals': n(r), 'drills': n(d),
                           'averageScore': round(float(a), 1) if a is not None else None,
                           'bands': {'Shaky': n(b0), 'Almost There': n(b1), 'Nailed It': n(b2)}, 'markedWeak': n(w)}
                          for t, s, v, st, r, d, a, b0, b1, b2, w in run(
                "SELECT target, SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) AS seconds, "
                "SUM(CASE WHEN name = 'view' THEN 1 ELSE 0 END), COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'reveal' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), AVG(CASE WHEN name = 'drill' THEN value END), "
                "SUM(CASE WHEN detail = 'Shaky' THEN 1 ELSE 0 END), SUM(CASE WHEN detail = 'Almost There' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN detail = 'Nailed It' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN name = 'mark' AND detail = 'weak' AND value = 1 THEN 1 ELSE 0 END) "
                "FROM events WHERE day >= :since {scope} AND name IN ('view', 'reveal', 'drill', 'mark') AND target IS NOT NULL "
                'GROUP BY target ORDER BY seconds DESC LIMIT 1000')],
            'bands': {band: n(bands.get(band)) for band in BANDS},
            'students': [{'visitor': v, 'firstSeen': first, 'lastSeen': last, 'days': n(d), 'seconds': n(s), 'questions': n(q),
                          'drills': n(dr), 'averageScore': round(float(a), 1) if a is not None else None, 'role': r, 'device': dv}
                         for v, first, last, d, s, q, dr, a, r, dv in run(
                "SELECT e.visitor, MIN(e.at), MAX(e.at), COUNT(DISTINCT CASE WHEN e.day >= :since THEN e.day END), "
                "SUM(CASE WHEN e.name = 'view' AND e.day >= :since THEN e.value ELSE 0 END), "
                "COUNT(DISTINCT CASE WHEN e.name = 'view' AND e.day >= :since THEN e.target END), "
                "SUM(CASE WHEN e.name = 'drill' AND e.day >= :since THEN 1 ELSE 0 END), "
                "AVG(CASE WHEN e.name = 'drill' AND e.day >= :since THEN e.value END), v.role, v.device "
                'FROM events e LEFT JOIN visitors v ON v.visitor = e.visitor WHERE 1 = 1'
                + (' AND v.role = :role' if role else '') +
                ' GROUP BY e.visitor, v.role, v.device HAVING MAX(e.day) >= :since ORDER BY MAX(e.at) DESC LIMIT 200')],
            'reports': self.reports(limit=50),
        }

    def visitor(self, visitor):
        """One student: when and how much they practice, and per question and topic what they did and
        how it went (scores, bands, key points missed), their study concepts, mocks and reports."""
        browser = self.run('SELECT first_at, last_at, role, device FROM visitors WHERE visitor = :visitor', visitor=visitor)
        rows = self.run('SELECT at, day, name, page, target, value, detail, points, label FROM events WHERE visitor = :visitor '
                        'ORDER BY at LIMIT 20000', visitor=visitor)
        questions = defaultdict(lambda: {'seconds': 0, 'views': 0, 'reveals': 0, 'scores': [], 'bands': [], 'points': [], 'marks': {}})
        concepts, mocks, days, sessions = {}, [], defaultdict(int), {'start': 0, 'finish': 0}
        for at, day, name, page, target, value, detail, points, label in rows:
            q = questions[target] if target and name in ('view', 'reveal', 'drill', 'mark') else None
            if q is None and name in ('reveal', 'drill', 'mark'):
                continue
            if name == 'view':
                days[day] += value or 0
                if q is not None:
                    q['seconds'] += value or 0
                    q['views'] += 1
            elif name == 'reveal':
                q['reveals'] += 1
            elif name == 'drill':
                q['scores'].append(value)
                q['bands'].append(detail)
                q['points'].append(points or '')
                q['last'] = {'at': at, 'page': page}
            elif name == 'mark':
                q['marks'][detail] = bool(value)
            elif name == 'concept':
                concepts[(target, label)] = {'lesson': target, 'concept': label, 'status': detail, 'at': at}
            elif name == 'mock' and detail == 'finish':
                mocks.append({'at': at, 'average': value})
            elif name == 'session' and detail in sessions:
                sessions[detail] += 1

        def summary(target, q):
            scores = [s for s in q['scores'] if s is not None]
            width = max((len(p) for p in q['points']), default=0)
            # How often each key point (in the question's order) was missed or only partly made.
            missed = [sum(1 for p in q['points'] if len(p) > i and p[i] == 'm') for i in range(width)]
            partial = [sum(1 for p in q['points'] if len(p) > i and p[i] == 'p') for i in range(width)]
            return {'target': target, 'seconds': q['seconds'], 'views': q['views'], 'reveals': q['reveals'],
                    'drills': len(q['bands']), 'averageScore': mean(scores),
                    'firstScore': scores[0] if scores else None, 'latestScore': scores[-1] if scores else None,
                    'bestScore': max(scores) if scores else None, 'latestBand': q['bands'][-1] if q['bands'] else None,
                    'bands': {band: q['bands'].count(band) for band in BANDS}, 'missed': missed, 'partial': partial,
                    'marks': sorted(tag for tag, on in q['marks'].items() if on)}

        drills = [s for q in questions.values() for s in q['scores'] if s is not None]
        start = (now().date() - timedelta(days=29))
        return {
            'visitor': visitor,
            'firstSeen': browser[0][0] if browser else (rows[0][0] if rows else None),
            'lastSeen': browser[0][1] if browser else (rows[-1][0] if rows else None),
            'role': browser[0][2] if browser else None, 'device': browser[0][3] if browser else None,
            'totals': {'activeSeconds': sum(days.values()), 'days': len(days),
                       'questions': sum(1 for q in questions.values() if q['views']),
                       'drills': len(drills), 'averageScore': mean(drills),
                       'mocks': len(mocks), 'mockAverage': mean([m['average'] for m in mocks if m['average'] is not None]),
                       'sessionsStarted': sessions['start'], 'sessionsFinished': sessions['finish']},
            'daily': [{'day': d, 'seconds': days.get(d, 0)}
                      for d in ((start + timedelta(days=i)).isoformat() for i in range(30))],
            'questions': sorted((summary(t, q) for t, q in questions.items()), key=lambda q: -q['seconds']),
            'concepts': sorted(concepts.values(), key=lambda c: c['at'], reverse=True),
            'mocks': mocks[::-1],
            'events': [dict(zip(('at', 'day', 'name', 'page', 'target', 'value', 'detail', 'points', 'label'), row))
                       for row in rows[::-1][:300]],
            'reports': self.reports(limit=50, visitor=visitor),
        }
