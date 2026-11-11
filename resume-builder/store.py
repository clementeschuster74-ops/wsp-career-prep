"""The owner's data: problem reports and usage events, in Postgres where DATABASE_URL points (hosted)
or a SQLite file on this computer. Both take the same SQL, written to the subset they share, with
:name parameters (sqlite3 and pg8000.native both read them).

Usage events carry a random browser ID (the same one reports carry), never a note, answer or chat:
which page, which question, active seconds, and what the student did there (revealed, marked, a
drill's score and which key points it hit or missed, a study concept understood or shaky, an AI
turn, a study session or mock interview). Each browser's name (what the student asked to be called),
role and device class ride along. The command center reads it all back through summary() (everyone,
with each question's learning metrics and each student's at-risk reasons) and visitor() (one student,
with when each question comes due for review), and set_account() changes a student's name or role:
their app takes the change with the reply to its next batch.
"""
from collections import defaultdict
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from statistics import fmean
from threading import Lock
from urllib.parse import unquote, urlsplit
import re
import sqlite3
import ssl
import time

SCHEMA = [
    'CREATE TABLE IF NOT EXISTS reports (id TEXT PRIMARY KEY, received_at TEXT NOT NULL, type TEXT NOT NULL, '
    'target TEXT NOT NULL, reason TEXT NOT NULL, details TEXT NOT NULL, visitor TEXT, catalog TEXT, user_agent TEXT)',
    'CREATE TABLE IF NOT EXISTS events (id TEXT PRIMARY KEY, at TEXT NOT NULL, day TEXT NOT NULL, hour INTEGER NOT NULL, '
    'weekday INTEGER NOT NULL, visitor TEXT NOT NULL, session TEXT NOT NULL, name TEXT NOT NULL, page TEXT NOT NULL, '
    'target TEXT, value INTEGER, detail TEXT, points TEXT, label TEXT)',
    'CREATE INDEX IF NOT EXISTS events_day ON events (day)',
    'CREATE INDEX IF NOT EXISTS events_visitor ON events (visitor, at)',
    'CREATE TABLE IF NOT EXISTS visitors (visitor TEXT PRIMARY KEY, first_at TEXT NOT NULL, last_at TEXT NOT NULL, '
    'role TEXT, device TEXT, name TEXT, changed_at TEXT)',
    # Every change the owner makes to a student's name or role, with what it was before. Only added to.
    'CREATE TABLE IF NOT EXISTS account_changes (at TEXT NOT NULL, visitor TEXT NOT NULL, name_before TEXT, '
    'role_before TEXT, name TEXT, role TEXT)',
]

BANDS = ('Shaky', 'Almost There', 'Nailed It')
QUESTION = r'[A-Z]{2,3}-[0-9]{1,4}'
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
STAMP = re.compile(r'[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}[.][0-9]{3}Z')


# What counts as practicing (not only reading a page): a reveal, a drill, a study concept or session,
# a mock interview or an AI turn.
PRACTICE = "('reveal', 'drill', 'concept', 'session', 'mock', 'ai')"
WEEKS = 12  # Weeks of growth and retention, this one last; cohorts are the last 8 of them.


def monday(day):
    d = date.fromisoformat(day[:10])
    return d - timedelta(days=d.weekday())


def growth(rows, firsts, last_seen, today):
    """Week by week (Monday, UTC) for WEEKS weeks: students active, practicing, new and back from an
    earlier week, with their drills, AI turns and active seconds; each first week's cohort and how many
    of it were active each week after; and who is active today, this week and this month, against
    everyone, by when they were last seen. `rows` are (visitor, day, practiced, drills, ai, seconds)."""
    weeks = [monday(today.isoformat()) - timedelta(weeks=i) for i in range(WEEKS - 1, -1, -1)]
    index = {w: i for i, w in enumerate(weeks)}
    active, practicing = [set() for _ in weeks], [set() for _ in weeks]
    sums = [[0, 0, 0] for _ in weeks]
    seen = defaultdict(set)
    days, practiced_days = defaultdict(set), defaultdict(set)
    for visitor, day, practiced, drills, ai, seconds in rows:
        i = index.get(monday(day))
        if i is None:
            continue
        active[i].add(visitor)
        seen[visitor].add(i)
        days[day].add(visitor)
        if practiced:
            practicing[i].add(visitor)
            practiced_days[day].add(visitor)
        for k, value in enumerate((drills, ai, seconds)):
            sums[i][k] += n(value)
    first_week = {v: index.get(monday(first)) for v, first in firsts.items()}
    weekly = [{'week': w.isoformat(), 'students': len(active[i]), 'practicing': len(practicing[i]),
               'new': sum(1 for f in first_week.values() if f == i),
               'returning': sum(1 for v in active[i] if first_week.get(v) is None or first_week[v] < i),
               'drills': sums[i][0], 'ai': sums[i][1], 'seconds': sums[i][2]} for i, w in enumerate(weeks)]
    cohorts = defaultdict(list)
    for v, i in first_week.items():
        if i is not None and i >= WEEKS - 8:
            cohorts[i].append(v)
    retention = [{'week': weeks[i].isoformat(), 'students': len(vs),
                  'active': [sum(1 for v in vs if i + k in seen[v]) for k in range(WEEKS - i)]}
                 for i, vs in sorted(cohorts.items())]
    back = lambda span, by: len(set().union(*(by.get((today - timedelta(days=k)).isoformat(), set()) for k in range(span))))
    month_daily = [len(days.get((today - timedelta(days=k)).isoformat(), ())) for k in range(30)]
    ages = [(today - date.fromisoformat(last[:10])).days for last in last_seen]
    return weekly, retention, {
        'today': back(1, days), 'week': back(7, days), 'month': back(30, days),
        'practicingWeek': back(7, practiced_days), 'practicingMonth': back(30, practiced_days),
        'averageDaily': round(sum(month_daily) / 30, 1),
        # Everyone ever seen, by how long since: this week, earlier this month, longer ago.
        'everyone': len(ages), 'seenWeek': sum(a < 7 for a in ages), 'seenMonth': sum(7 <= a < 30 for a in ages),
        'dormant': sum(a >= 30 for a in ages)}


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
    if not isinstance(value, str):
        return False
    return re.fullmatch(rule[field], value) is not None if isinstance(rule[field], str) else value in rule[field]


def clean_name(value):
    """What the student asked to be called, on one line, or None. The welcome screen allows 24 characters
    as people see them, which can be several code points each (an emoji, an accent)."""
    if not isinstance(value, str):
        return None
    value = ' '.join(re.sub(r'[\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2066-\u2069\ufeff]', ' ', value).split())
    try:
        value.encode()
    except UnicodeEncodeError:  # A lone surrogate, which neither database stores.
        return None
    return value[:100] or None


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
        rule = EVENTS.get(event.get('name')) if isinstance(event, dict) and isinstance(event.get('name'), str) else None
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
               'role': data['role'] if isinstance(data.get('role'), str) and data['role'] in ROLES else None,
               'device': data['device'] if isinstance(data.get('device'), str) and data['device'] in DEVICES else None,
               'name': clean_name(data.get('name')),
               # The owner's last change this browser has taken (set_account), so a newer one goes back.
               'applied': data['account'] if isinstance(data.get('account'), str) and STAMP.fullmatch(data['account']) else ''}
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


def moment(stamp):
    return datetime.fromisoformat(stamp.replace('Z', '+00:00'))


def pearson(pairs):
    """Pearson's r for (x, y) pairs, or None when either side never varies. statistics.correlation is
    Python 3.10+, and the local launcher runs the gateway on the system Python 3.9."""
    xs, ys = zip(*pairs)
    mx, my = fmean(xs), fmean(ys)
    sx, sy = sum((x - mx) ** 2 for x in xs), sum((y - my) ** 2 for y in ys)
    return sum((x - mx) * (y - my) for x, y in pairs) / (sx * sy) ** 0.5 if sx and sy else None


def learning(drills):
    """Per question, from each student's drills on it ({question: {student: [(score, band, points)]}},
    oldest first, for questions each first drilled in the range): the first try's score and share of key
    points hit (difficulty), the tries it took to reach Nailed It, and discrimination, each with its n.

    Discrimination is the first-try score's correlation with the same student's average first try on
    their other questions (a corrected item-rest correlation; point-biserial when scores are 0 or 1).
    Below 30 drills from 15 such students it's too noisy to show, so it's None."""
    first = defaultdict(dict)
    for target, students in drills.items():
        for visitor, tries in students.items():
            if tries[0][0] is not None:
                first[visitor][target] = tries[0][0]
    metrics = {}
    for target, students in drills.items():
        scores = [first[v][target] for v in students if target in first[v]]
        nailed = [next(i for i, t in enumerate(tries, 1) if t[1] == 'Nailed It')
                  for tries in students.values() if any(t[1] == 'Nailed It' for t in tries)]
        points = [tries[0][2] for tries in students.values() if tries[0][2]]
        pairs = [(first[v][target], fmean(s for t, s in first[v].items() if t != target))
                 for v in students if target in first[v] and len(first[v]) > 1]
        r = pearson(pairs) if sum(map(len, students.values())) >= 30 and len(pairs) >= 15 else None
        r = round(r, 2) if r is not None else None  # None too when every score is the same.
        metrics[target] = {
            'students': len(students),
            'firstScore': {'value': mean(scores), 'n': len(scores)},
            'pointsHit': {'value': round(sum(p.count('h') for p in points) / sum(map(len, points)), 2) if points else None,
                          'n': len(points)},
            'toNailedIt': {'value': mean(nailed), 'n': len(nailed)},
            'discrimination': {'value': r, 'n': len(pairs)},
        }
    return metrics


# SM-2 grades for the bands; Shaky is 2, or 3 from half marks (5/10) up.
GRADES = {'Almost There': 4, 'Nailed It': 5}


def review(drills):
    """When a question comes due for review, by SM-2 (https://super-memory.com/english/ol/sm2.htm), from
    its drills [(at, day, score, band)], oldest first. One review a day, graded by that day's last drill.
    A pass (3 or more) sets the next interval to 1 day, then 6, then the last one times the easiness,
    which starts at 2.5 and moves with each grade (never below 1.3); a fail starts over at 1 day."""
    reps, interval, easiness = 0, 0, 2.5
    for at, score, band in {day: (at, score, band) for at, day, score, band in drills}.values():
        grade = GRADES.get(band) or (3 if (score or 0) >= 5 else 2)
        if grade >= 3:
            interval = 1 if reps == 0 else 6 if reps == 1 else round(interval * easiness)
            reps += 1
        else:
            reps, interval = 0, 1
        easiness = max(1.3, easiness + 0.1 - (5 - grade) * (0.08 + (5 - grade) * 0.02))
    return {'at': at, 'interval': interval, 'easiness': round(easiness, 2), 'dueAt': iso(moment(at) + timedelta(days=interval))}


def risk(first_seen, last_seen, days, recent_days, scores):
    """Plain reasons a student who came back another day may be slipping, or none: away a week or more;
    active on only 1 or 2 of the last 14 days, once they've had 14; their last 5 scored drills averaging
    1.5 or more below the 5 before (scores newest first)."""
    if days < 2:
        return []
    today = now()
    away, known = (today - moment(last_seen)).days, (today - moment(first_seen)).days
    reasons = [f'Last seen {away} days ago'] if away >= 7 else []
    if known >= 14 and 0 < recent_days <= 2:
        reasons.append(f'Active on {recent_days} of the last 14 days')
    if len(scores) >= 10 and (sum(scores[5:10]) - sum(scores[:5])) / 5 >= 1.5:
        reasons.append(f'Scores falling: {mean(scores[:5])}/10 over the last 5 drills, from {mean(scores[5:10])}/10 over the 5 before')
    return reasons


class Store:
    def __init__(self, url):
        # Any other database URL fails at startup rather than quietly becoming a local file named after it.
        if re.match(r'[A-Za-z][A-Za-z0-9+.-]*://', url) and not url.startswith(('postgres://', 'postgresql://')):
            raise ValueError('DATABASE_URL must start with postgres:// or postgresql://')
        self.url, self.lock, self.db = url, Lock(), None
        self.down_until = 0.0  # After a failed connect, requests fail at once for 30 seconds.

    def run(self, sql, **params):
        return self.transaction([(sql, params)])[0]

    def transaction(self, statements):
        """Each statement's rows, for [(sql, params)]; several run as one transaction, all or none."""
        # Never queue behind a slow database for long: the caller holds one of the gateway's slots.
        if not self.lock.acquire(timeout=2):
            raise Unavailable('busy')
        try:
            for attempt in (1, 2):  # A dropped connection gets one fresh try; every write is idempotent.
                if time.monotonic() < self.down_until:
                    raise Unavailable('unreachable')
                try:
                    if self.db is None:
                        try:
                            self.db = connect(self.url)
                            for statement in SCHEMA:
                                self.db[0](statement, {})
                        except Exception:
                            self.down_until = time.monotonic() + 30
                            raise
                    if len(statements) == 1:
                        return [self.db[0](*statements[0])]
                    self.db[0]('BEGIN', {})
                    try:
                        results = [self.db[0](sql, params) for sql, params in statements]
                        self.db[0]('COMMIT', {})
                    except Exception:
                        try:
                            self.db[0]('ROLLBACK', {})
                        except Exception:
                            pass  # The connection is closed below, which rolls back too.
                        raise
                    return results
                except Exception as error:
                    if self.db is not None:
                        try:
                            self.db[1]()
                        except Exception:
                            pass
                    self.db = None
                    if attempt == 2 or time.monotonic() < self.down_until:
                        print(f'Owner data store unavailable: {type(error).__name__}', flush=True)
                        raise Unavailable from error
        finally:
            self.lock.release()

    def close(self):
        with self.lock:
            if self.db is not None:
                self.db[1]()
                self.db = None

    def add_report(self, report):
        """('accepted' or 'duplicate', when it was received)."""
        received = iso(now())
        if self.run('INSERT INTO reports (id, received_at, type, target, reason, details, visitor, catalog, user_agent) '
                    'VALUES (:id, :received, :type, :target, :reason, :details, :pseudonym, :catalog, :userAgent) '
                    'ON CONFLICT (id) DO NOTHING RETURNING id', received=received, **report):
            return 'accepted', received
        return 'duplicate', self.run('SELECT received_at FROM reports WHERE id = :id', id=report['id'])[0][0]

    def reports(self, limit=500, visitor=None):
        rows = self.run('SELECT r.received_at, r.id, r.type, r.target, r.reason, r.details, r.visitor, r.catalog, r.user_agent, v.name '
                        'FROM reports r LEFT JOIN visitors v ON v.visitor = r.visitor '
                        + ('WHERE r.visitor = :visitor ' if visitor else '') + 'ORDER BY r.received_at DESC LIMIT :limit',
                        limit=limit, **({'visitor': visitor} if visitor else {}))
        keys = ('receivedAt', 'id', 'type', 'target', 'reason', 'details', 'pseudonym', 'catalog', 'userAgent', 'name')
        return [dict(zip(keys, row)) for row in rows]

    def add_events(self, rows, browser):
        """Stores the batch; returns the owner's change to this student's name and role that their app
        hasn't taken yet, or None. The batch is stored whole or not at all."""
        insert = ('INSERT INTO events (id, at, day, hour, weekday, visitor, session, name, page, target, value, detail, points, label) '
                  'VALUES (:id, :at, :day, :hour, :weekday, :visitor, :session, :name, :page, :target, :value, :detail, :points, :label) '
                  'ON CONFLICT (id) DO NOTHING')
        # Until the student's app has taken the owner's change, the owner's name and role stand.
        kept = 'visitors.changed_at > :applied'
        change = self.transaction([(insert, row) for row in rows] + [
            ('INSERT INTO visitors (visitor, first_at, last_at, role, device, name) VALUES (:visitor, :at, :at, :role, :device, :name) '
             'ON CONFLICT (visitor) DO UPDATE SET last_at = excluded.last_at, device = COALESCE(excluded.device, visitors.device), '
             f'role = CASE WHEN {kept} THEN visitors.role ELSE COALESCE(excluded.role, visitors.role) END, '
             f'name = CASE WHEN {kept} THEN visitors.name ELSE COALESCE(excluded.name, visitors.name) END',
             browser),
            ('SELECT name, role, changed_at FROM visitors WHERE visitor = :visitor AND changed_at > :applied',
             {'visitor': browser['visitor'], 'applied': browser['applied']})])[-1]
        return dict(zip(('name', 'role', 'at'), change[0])) if change else None

    def set_account(self, visitor, name, role):
        """The owner's change to a student's name and role, for their app to take on its next batch. False
        for a browser this store hasn't seen."""
        before = self.run('SELECT name, role FROM visitors WHERE visitor = :visitor', visitor=visitor)
        if not before:
            return False
        at = iso(now())
        self.run('INSERT INTO account_changes (at, visitor, name_before, role_before, name, role) '
                 'VALUES (:at, :visitor, :name_before, :role_before, :name, :role)',
                 at=at, visitor=visitor, name_before=before[0][0], role_before=before[0][1], name=name, role=role)
        self.run('UPDATE visitors SET name = :name, role = :role, changed_at = :at WHERE visitor = :visitor',
                 visitor=visitor, name=name, role=role, at=at)
        return True

    def summary(self, days, role=None):
        today = now().date()
        since = (today - timedelta(days=days - 1)).isoformat()
        # A role narrows every count to the students preparing for it.
        scope = ' AND visitor IN (SELECT visitor FROM visitors WHERE role = :role)' if role else ''
        run = lambda sql, **more: self.run(sql.replace(' {scope}', scope), since=since, **({'role': role} if role else {}), **more)
        totals = run(
            "SELECT COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END), "
            "COUNT(DISTINCT CASE WHEN name = 'view' THEN target END), SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), "
            "SUM(CASE WHEN name = 'ai' THEN 1 ELSE 0 END), SUM(CASE WHEN name = 'mock' AND detail = 'finish' THEN 1 ELSE 0 END), "
            "AVG(CASE WHEN name = 'drill' THEN value END), "
            "COUNT(DISTINCT CASE WHEN name = 'view' AND target IS NOT NULL THEN visitor END), "
            "COUNT(DISTINCT CASE WHEN name = 'reveal' THEN visitor END), COUNT(DISTINCT CASE WHEN name = 'drill' THEN visitor END), "
            "COUNT(DISTINCT CASE WHEN name = 'ai' THEN visitor END), COUNT(DISTINCT CASE WHEN name = 'mock' THEN visitor END), "
            f"COUNT(DISTINCT CASE WHEN name IN {PRACTICE} THEN visitor END) "
            'FROM events WHERE day >= :since {scope}')[0]
        # The same range just before, for growth.
        before = (today - timedelta(days=2 * days - 1)).isoformat()
        previous = run(
            "SELECT COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END), "
            "SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), SUM(CASE WHEN name = 'ai' THEN 1 ELSE 0 END), "
            f"SUM(CASE WHEN name = 'mock' AND detail = 'finish' THEN 1 ELSE 0 END), COUNT(DISTINCT CASE WHEN name IN {PRACTICE} THEN visitor END) "
            'FROM events WHERE day >= :before AND day < :since {scope}', before=before)[0]
        previous_new = run('SELECT COUNT(*) FROM visitors WHERE first_at >= :before AND first_at < :since {scope}', before=before)[0][0]
        by_role = ' WHERE role = :role' if role else ''
        people = self.run('SELECT visitor, first_at, last_at FROM visitors' + by_role, **({'role': role} if role else {}))
        weekly, retention, audience = growth(run(
            f"SELECT visitor, day, MAX(CASE WHEN name IN {PRACTICE} THEN 1 ELSE 0 END), SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), "
            "SUM(CASE WHEN name = 'ai' THEN 1 ELSE 0 END), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) "
            'FROM events WHERE day >= :start {scope} GROUP BY visitor, day',
            start=(monday(today.isoformat()) - timedelta(weeks=WEEKS - 1)).isoformat()),
            {v: first for v, first, _ in people}, [last for _, _, last in people], today)
        returning = run('SELECT COUNT(*) FROM (SELECT visitor FROM events WHERE day >= :since {scope} GROUP BY visitor '
                        'HAVING COUNT(DISTINCT day) > 1) t')[0][0]
        new = run('SELECT COUNT(*) FROM visitors WHERE first_at >= :since {scope}')[0][0]
        daily = {day: (n(students), n(seconds)) for day, students, seconds in run(
            "SELECT day, COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) "
            'FROM events WHERE day >= :since {scope} GROUP BY day')}
        bands = dict(run("SELECT detail, COUNT(*) FROM events WHERE name = 'drill' AND day >= :since {scope} GROUP BY detail"))
        # Each student's drills, oldest first, on each question they first drilled in the range.
        drills = defaultdict(lambda: defaultdict(list))
        for visitor, target, value, detail, points in run(
                'SELECT e.visitor, e.target, e.value, e.detail, e.points FROM events e JOIN (SELECT visitor, target FROM events '
                "WHERE name = 'drill' AND target IS NOT NULL {scope} GROUP BY visitor, target HAVING MIN(day) >= :since) f "
                "ON f.visitor = e.visitor AND f.target = e.target WHERE e.name = 'drill' ORDER BY e.at"):
            drills[target][visitor].append((value, detail, points or ''))
        metrics = learning(drills)
        # Per question, the students who have it marked Weak now: their latest Weak mark in the range turned it on.
        weak = dict(run('SELECT target, COUNT(*) FROM (SELECT target, value, ROW_NUMBER() OVER (PARTITION BY visitor, target ORDER BY at DESC, id DESC) AS k '
                        "FROM events WHERE name = 'mark' AND detail = 'weak' AND target IS NOT NULL AND day >= :since {scope}) t "
                        'WHERE k = 1 AND value = 1 GROUP BY target'))
        # For the at-risk reasons: each student's days active, ever and in the last 14, and last 10 scores.
        everyone = 'visitor IN (SELECT visitor FROM events WHERE day >= :since {scope})'
        activity = {v: (n(d), n(r)) for v, d, r in run(
            'SELECT visitor, COUNT(DISTINCT day), COUNT(DISTINCT CASE WHEN day >= :recent THEN day END) FROM events '
            f'WHERE {everyone} GROUP BY visitor', recent=(today - timedelta(days=13)).isoformat())}
        latest = defaultdict(list)
        for v, value in run('SELECT visitor, value FROM (SELECT visitor, value, ROW_NUMBER() OVER (PARTITION BY visitor ORDER BY at DESC) AS k '
                            f"FROM events WHERE name = 'drill' AND value IS NOT NULL AND {everyone}) t WHERE k <= 10 ORDER BY visitor, k"):
            latest[v].append(value)
        return {
            'days': days, 'since': since, 'role': role, 'generatedAt': iso(now()),
            'roles': [{'role': r, 'students': n(c)} for r, c in self.run(
                'SELECT role, COUNT(*) FROM visitors WHERE role IS NOT NULL GROUP BY role ORDER BY 2 DESC')],
            'totals': {'students': n(totals[0]), 'newStudents': n(new), 'returning': n(returning),
                       'activeSeconds': n(totals[1]), 'questions': n(totals[2]), 'drills': n(totals[3]),
                       'aiMessages': n(totals[4]), 'mocks': n(totals[5]),
                       'averageScore': round(float(totals[6]), 1) if totals[6] is not None else None,
                       'practicing': n(totals[12])},
            'previous': {'since': before, 'students': n(previous[0]), 'newStudents': n(previous_new), 'activeSeconds': n(previous[1]),
                         'drills': n(previous[2]), 'aiMessages': n(previous[3]), 'mocks': n(previous[4]), 'practicing': n(previous[5])},
            'weekly': weekly, 'retention': retention, 'audience': audience,
            # AI turns by where they were asked.
            'ai': [{'surface': surface, 'turns': n(turns)} for surface, turns in run(
                "SELECT detail, COUNT(*) FROM events WHERE name = 'ai' AND day >= :since {scope} GROUP BY detail ORDER BY 2 DESC")],
            # Of the students active in the range, how many reached each step at least once.
            'journey': [{'step': step, 'students': n(count)} for step, count in zip(
                ('Opened a question', 'Revealed an answer', 'Drilled a question', 'Asked the AI', 'Mock interview'), totals[7:])],
            'daily': [{'day': day, 'students': daily.get(day, (0, 0))[0], 'seconds': daily.get(day, (0, 0))[1]}
                      for day in ((today - timedelta(days=i)).isoformat() for i in range(days - 1, -1, -1))],
            # By weekday (Monday 0) and hour, UTC: how many students were active then, and their active seconds.
            'hours': [{'weekday': n(w), 'hour': n(h), 'students': n(st), 'seconds': n(s)} for w, h, st, s in run(
                "SELECT weekday, hour, COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) FROM events "
                'WHERE day >= :since {scope} GROUP BY weekday, hour')],
            'pages': [{'page': page, 'seconds': n(seconds), 'views': n(views), 'students': n(students)} for page, seconds, views, students in run(
                "SELECT page, SUM(value), COUNT(*), COUNT(DISTINCT visitor) FROM events WHERE name = 'view' AND day >= :since {scope} "
                'GROUP BY page ORDER BY 2 DESC')],
            # Every question practiced in the range; the command center groups them by topic.
            'questions': [{'target': t, 'seconds': n(s), 'views': n(v), 'students': n(st), 'reveals': n(r), 'drills': n(d),
                           'averageScore': round(float(a), 1) if a is not None else None,
                           'bands': {'Shaky': n(b0), 'Almost There': n(b1), 'Nailed It': n(b2)}, 'markedWeak': n(weak.get(t)),
                           'learning': metrics.get(t)}
                          for t, s, v, st, r, d, a, b0, b1, b2 in run(
                "SELECT target, SUM(CASE WHEN name = 'view' THEN value ELSE 0 END) AS seconds, "
                "SUM(CASE WHEN name = 'view' THEN 1 ELSE 0 END), COUNT(DISTINCT visitor), SUM(CASE WHEN name = 'reveal' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN name = 'drill' THEN 1 ELSE 0 END), AVG(CASE WHEN name = 'drill' THEN value END), "
                "SUM(CASE WHEN detail = 'Shaky' THEN 1 ELSE 0 END), SUM(CASE WHEN detail = 'Almost There' THEN 1 ELSE 0 END), "
                "SUM(CASE WHEN detail = 'Nailed It' THEN 1 ELSE 0 END) "
                "FROM events WHERE day >= :since {scope} AND name IN ('view', 'reveal', 'drill', 'mark') AND target IS NOT NULL "
                'GROUP BY target ORDER BY seconds DESC LIMIT 2000')],
            'bands': {band: n(bands.get(band)) for band in BANDS},
            'students': [{'visitor': v, 'firstSeen': first, 'lastSeen': last, 'days': n(d), 'seconds': n(s), 'questions': n(q),
                          'drills': n(dr), 'averageScore': round(float(a), 1) if a is not None else None, 'role': r, 'device': dv,
                          'name': nm, 'atRisk': risk(first, last, *activity.get(v, (0, 0)), latest[v])}
                         for v, first, last, d, s, q, dr, a, r, dv, nm in run(
                "SELECT e.visitor, MIN(COALESCE(v.first_at, e.at)), MAX(e.at), COUNT(DISTINCT e.day), "
                "SUM(CASE WHEN e.name = 'view' THEN e.value ELSE 0 END), "
                "COUNT(DISTINCT CASE WHEN e.name = 'view' THEN e.target END), "
                "SUM(CASE WHEN e.name = 'drill' THEN 1 ELSE 0 END), "
                "AVG(CASE WHEN e.name = 'drill' THEN e.value END), v.role, v.device, v.name "
                'FROM events e LEFT JOIN visitors v ON v.visitor = e.visitor WHERE e.day >= :since'
                + (' AND v.role = :role' if role else '') +
                ' GROUP BY e.visitor, v.role, v.device, v.name ORDER BY MAX(e.at) DESC LIMIT 200')],
            'reports': self.reports(limit=50),
        }

    def visitor(self, visitor):
        """One student: when and how much they practice, and per question and topic what they did and
        how it went (scores, bands, key points missed, when it's due for review), their study concepts,
        mocks and reports, and why they may be slipping (atRisk)."""
        browser = self.run('SELECT first_at, last_at, role, device, name, changed_at FROM visitors WHERE visitor = :visitor', visitor=visitor)
        # The newest 20,000, oldest first.
        rows = self.run('SELECT at, day, name, page, target, value, detail, points, label FROM events WHERE visitor = :visitor '
                        'ORDER BY at DESC LIMIT 20000', visitor=visitor)[::-1]
        questions = defaultdict(lambda: {'seconds': 0, 'views': 0, 'reveals': 0, 'scores': [], 'bands': [], 'points': [], 'drills': [],
                                         'marks': {}})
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
                q['drills'].append((at, day, value, detail))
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
                    'marks': sorted(tag for tag, on in q['marks'].items() if on),
                    'review': review(q['drills']) if q['drills'] else None}

        drills = [s for q in questions.values() for s in q['scores'] if s is not None]
        start = (now().date() - timedelta(days=29))
        first_seen = browser[0][0] if browser else (rows[0][0] if rows else None)
        last_seen = browser[0][1] if browser else (rows[-1][0] if rows else None)
        active = {row[1] for row in rows}
        recent = (now().date() - timedelta(days=13)).isoformat()
        return {
            'visitor': visitor,
            'firstSeen': first_seen, 'lastSeen': last_seen,
            'atRisk': risk(first_seen, last_seen, len(active), sum(d >= recent for d in active),
                           [row[5] for row in rows[::-1] if row[2] == 'drill' and row[5] is not None][:10]) if rows else [],
            'role': browser[0][2] if browser else None, 'device': browser[0][3] if browser else None,
            'name': browser[0][4] if browser else None, 'changedAt': browser[0][5] if browser else None,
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
            'changes': [dict(zip(('at', 'nameBefore', 'roleBefore', 'name', 'role'), row)) for row in self.run(
                'SELECT at, name_before, role_before, name, role FROM account_changes WHERE visitor = :visitor '
                'ORDER BY at DESC LIMIT 20', visitor=visitor)],
        }
