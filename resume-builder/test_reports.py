"""Reports and usage events reach the owner's store, and only the owner, signed in, reads them back or
changes a student's name and role. Runs on a SQLite
file; set WSP_TEST_DATABASE_URL to a disposable Postgres database to run the same checks there."""
from datetime import datetime, timedelta, timezone
from http.client import HTTPConnection
from pathlib import Path
from unittest import mock
import json
import os
import tempfile
import time
import unittest
import uuid

from server import owner_session
from store import Store
from test_gateway_controls import call, listener


def report(**fields):
    body = {'clientSubmissionId': 'b6f1c9a2-0000-4000-8000-000000000001', 'targetType': 'question',
            'targetId': 'ACC-3', 'reason': 'unclear', 'details': 'Second sentence is confusing',
            'deliveryPseudonym': 'c0ffee00-0000-4000-8000-000000000002', **fields}
    return json.dumps({'protocolVersion': 1, 'report': body}).encode()


def batch(*events, visitor='c0ffee00-0000-4000-8000-000000000002', **browser):
    return json.dumps({'visitor': visitor, 'session': 'session-0001', **browser,
                       'events': [{'id': str(uuid.uuid4()), 'page': 'question-bank', **e} for e in events]}).encode()


def get(server, path, headers=None):
    connection = HTTPConnection('127.0.0.1', server.server_port, timeout=5)
    try:
        connection.request('GET', path, headers={'Host': 'career.example', **(headers or {})})
        response = connection.getresponse()
        return response.status, json.loads(response.read())
    finally:
        connection.close()


PASSWORD = 'synthetic-owner-password'


def days_ago(days):
    """While open, the store dates what it receives this many days back."""
    return mock.patch('store.now', return_value=datetime.now(timezone.utc) - timedelta(days=days))


def drill(target, score, points='', band=None):
    band = band or ('Nailed It' if score == 10 else 'Almost There' if score >= 7 else 'Shaky')
    return {'name': 'drill', 'target': target, 'detail': band, 'value': score, **({'points': points} if points else {})}


def sign_in(server, password=PASSWORD):
    status, headers, _ = call(server, '/api/owner/sign-in', json.dumps({'password': password}).encode())
    return status, headers.get('Set-Cookie', '')


class SqliteStoreTests(unittest.TestCase):
    def store_url(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        return str(Path(folder.name, 'owner.db'))

    def serve(self):
        server = listener({'WSP_OWNER_PASSWORD': PASSWORD})
        running = server.__enter__()
        running.store = store = Store(self.store_url())
        self.addCleanup(server.__exit__, None, None, None)
        self.addCleanup(store.close)
        self.owner = {'Cookie': sign_in(running)[1].split(';')[0]}
        return running

    def test_question_and_app_reports_are_kept_once(self):
        server = self.serve()
        status, _, body = call(server, '/api/reports', report())
        self.assertEqual((status, json.loads(body)['status']), (201, 'accepted'))
        # A retry of the same report (same ID) is not counted twice.
        status, _, body = call(server, '/api/reports', report())
        self.assertEqual((status, json.loads(body)['status']), (409, 'duplicate'))
        # The Coach's own Flag posts the same shape to its own path.
        self.assertEqual(call(server, '/coach-api/question-reports', report(clientSubmissionId='coach-flag-0001', reason='typo'))[0], 201)
        app = report(clientSubmissionId='app-report-0001', targetType='app', targetId='/questions/ACC-3',
                     reason='suggestion', details='A timer would help')
        self.assertEqual(call(server, '/api/reports', app, {'User-Agent': 'Synthetic/1.0'})[0], 201)
        saved = get(server, '/api/reports', self.owner)[1]['reports']
        self.assertEqual(sorted((r['type'], r['target'], r['reason']) for r in saved),
                         [('app', '/questions/ACC-3', 'suggestion'), ('question', 'ACC-3', 'typo'), ('question', 'ACC-3', 'unclear')])
        self.assertEqual([r['userAgent'] for r in saved if r['type'] == 'app'], ['Synthetic/1.0'])

    def test_invalid_reports_and_events_are_refused(self):
        server = self.serve()
        for body in [b'not json', b'[]', report(reason='spam'), report(targetId='../etc'),
                     report(details='x' * 1001), report(details='bell\x07'), report(clientSubmissionId='short'),
                     report(targetType='app', targetId='/home', reason='bug', details='  ')]:
            with self.subTest(body=body[:60]):
                self.assertEqual(call(server, '/api/reports', body)[0], 400)
        self.assertEqual(call(server, '/api/reports', report(details='x' * 17000))[0], 413)
        self.assertEqual(call(server, '/api/reports', report(), {'Content-Type': 'text/plain'})[0], 405)
        for body in [batch({'name': 'view', 'value': 4000}), batch({'name': 'typed', 'value': 1}),
                     batch({'name': 'drill', 'target': 'ACC-3', 'detail': 'Perfect'}),
                     batch({'name': 'view', 'target': 'A note with words', 'value': 5}),
                     batch({'name': 'reveal', 'target': 'ACC-3'}, visitor='x'),
                     batch(*[{'name': 'reveal', 'target': 'ACC-3'}] * 51)]:
            with self.subTest(body=body[:80]):
                self.assertEqual(call(server, '/api/events', body)[0], 400)
        self.assertEqual(get(server, '/api/owner/summary', self.owner)[1]['totals']['students'], 0)
        # One malformed event doesn't cost the rest of its batch.
        self.assertEqual(call(server, '/api/events', batch({'name': 'view', 'target': 'MY NOTE', 'value': 5},
                                                           {'name': 'view', 'target': 'ACC-3', 'value': 5}))[0], 202)
        self.assertEqual(get(server, '/api/owner/summary', self.owner)[1]['totals']['activeSeconds'], 5)

    def test_usage_adds_up_in_the_summary_and_the_student_timeline(self):
        server = self.serve()
        first, second = 'c0ffee00-0000-4000-8000-000000000002', 'feed0000-0000-4000-8000-000000000003'
        self.assertEqual(call(server, '/api/events', batch(
            {'name': 'view', 'target': 'ACC-3', 'value': 90}, {'name': 'reveal', 'target': 'ACC-3'},
            {'name': 'drill', 'target': 'ACC-3', 'detail': 'Nailed It', 'value': 10, 'points': 'hhhh'},
            {'name': 'mark', 'target': 'ACC-3', 'detail': 'weak', 'value': 1},
            {'name': 'view', 'page': 'report-card', 'value': 30}, {'name': 'ai', 'page': 'ask', 'detail': 'ask'},
            visitor=first, role='Private Equity', device='phone'))[0], 202)
        self.assertEqual(call(server, '/api/events', batch(
            {'name': 'view', 'target': 'ACC-3', 'value': 45}, {'name': 'drill', 'target': 'ACC-3', 'detail': 'Shaky', 'value': 4, 'points': 'hmpm'},
            {'name': 'mock', 'page': 'mock-interviews', 'detail': 'finish', 'value': 72}, visitor=second,
            role='Investment Banking', device='desktop'))[0], 202)
        call(server, '/api/reports', report())
        summary = get(server, '/api/owner/summary?days=7', self.owner)[1]
        self.assertEqual(summary['totals'], {'students': 2, 'newStudents': 2, 'returning': 0, 'activeSeconds': 165,
                                             'questions': 1, 'drills': 2, 'aiMessages': 1, 'mocks': 1, 'averageScore': 7.0,
                                             'practicing': 2})
        # Growth: this week's two students are new and practicing; the week before had none.
        self.assertEqual({k: summary['weekly'][-1][k] for k in ('students', 'practicing', 'new', 'returning', 'drills', 'ai')},
                         {'students': 2, 'practicing': 2, 'new': 2, 'returning': 0, 'drills': 2, 'ai': 1})
        self.assertEqual((len(summary['weekly']), summary['previous']['students']), (12, 0))
        self.assertEqual(summary['retention'][-1], {'week': summary['weekly'][-1]['week'], 'students': 2, 'active': [2]})
        self.assertEqual({k: summary['audience'][k] for k in ('today', 'week', 'month', 'everyone', 'seenWeek', 'dormant')},
                         {'today': 2, 'week': 2, 'month': 2, 'everyone': 2, 'seenWeek': 2, 'dormant': 0})
        self.assertEqual(sum(h['students'] for h in summary['hours']), 2)
        self.assertEqual(summary['ai'], [{'surface': 'ask', 'turns': 1}])
        self.assertEqual(sorted((r['role'], r['students']) for r in summary['roles']), [('Investment Banking', 1), ('Private Equity', 1)])
        self.assertEqual(sum(h['seconds'] for h in summary['hours']), 165)
        self.assertEqual([s['students'] for s in summary['journey']], [2, 1, 2, 1, 1])
        self.assertEqual(len(summary['daily']), 7)
        self.assertEqual(summary['daily'][-1], {'day': summary['daily'][-1]['day'], 'students': 2, 'seconds': 165})
        self.assertEqual([(p['page'], p['seconds']) for p in summary['pages']], [('question-bank', 135), ('report-card', 30)])
        question = summary['questions'][0]
        self.assertEqual((question['target'], question['seconds'], question['views'], question['reveals'], question['markedWeak']),
                         ('ACC-3', 135, 2, 1, 1))
        self.assertEqual(question['bands'], {'Shaky': 1, 'Almost There': 0, 'Nailed It': 1})
        self.assertEqual(summary['bands'], {'Shaky': 1, 'Almost There': 0, 'Nailed It': 1})
        self.assertEqual({s['visitor']: (s['seconds'], s['averageScore'], s['role']) for s in summary['students']},
                         {first: (120, 10.0, 'Private Equity'), second: (45, 4.0, 'Investment Banking')})
        # A role narrows every count to its students.
        narrowed = get(server, '/api/owner/summary?days=7&role=Private%20Equity', self.owner)[1]
        self.assertEqual((narrowed['totals']['students'], narrowed['totals']['activeSeconds'], len(narrowed['students'])), (1, 120, 1))
        self.assertEqual(len(summary['reports']), 1)
        timeline = get(server, f'/api/owner/visitor?id={first}', self.owner)[1]
        self.assertEqual(sorted(e['name'] for e in timeline['events']), ['ai', 'drill', 'mark', 'reveal', 'view', 'view'])
        self.assertEqual([r['target'] for r in timeline['reports']], ['ACC-3'])

    def test_growth_counts_returning_students_by_week_and_keeps_each_cohort(self):
        server = self.serve()
        with days_ago(8):
            call(server, '/api/events', batch(drill('ACC-3', 6)))
        call(server, '/api/events', batch(drill('ACC-3', 9)))
        summary = get(server, '/api/owner/summary?days=7', self.owner)[1]
        self.assertEqual((summary['weekly'][-1]['returning'], summary['weekly'][-1]['new']), (1, 0))
        cohort = summary['retention'][-1]
        self.assertEqual((cohort['students'], cohort['active'][0], cohort['active'][-1]), (1, 1, 1))
        self.assertEqual((summary['previous']['students'], summary['previous']['drills']), (1, 1))
        self.assertEqual({k: summary['audience'][k] for k in ('today', 'week', 'month', 'practicingWeek')},
                         {'today': 1, 'week': 1, 'month': 1, 'practicingWeek': 1})

    def test_one_students_profile_says_where_they_are_strong_and_what_they_miss(self):
        server = self.serve()
        call(server, '/api/events', batch(
            {'name': 'view', 'target': 'VAL-7', 'value': 240}, {'name': 'reveal', 'target': 'VAL-7'},
            {'name': 'drill', 'target': 'VAL-7', 'detail': 'Shaky', 'value': 3, 'points': 'hmmp'},
            {'name': 'drill', 'target': 'VAL-7', 'detail': 'Almost There', 'value': 8, 'points': 'hhmh'},
            {'name': 'view', 'target': 'ACC-3', 'value': 60}, {'name': 'drill', 'target': 'ACC-3', 'detail': 'Nailed It', 'value': 10, 'points': 'hhh'},
            {'name': 'mark', 'target': 'VAL-7', 'detail': 'weak', 'value': 1}, {'name': 'mark', 'target': 'ACC-3', 'detail': 'starred', 'value': 1},
            {'name': 'mark', 'target': 'ACC-3', 'detail': 'starred', 'value': 0},
            {'name': 'concept', 'page': 'coaching', 'target': 'acc-fs-1', 'detail': 'shaky', 'label': 'accrual-basics'},
            {'name': 'concept', 'page': 'coaching', 'target': 'acc-fs-1', 'detail': 'understood', 'label': 'accrual-basics'},
            {'name': 'mock', 'page': 'mock-interviews', 'detail': 'finish', 'value': 64},
            role='Restructuring', device='tablet'))
        profile = get(server, '/api/owner/visitor?id=c0ffee00-0000-4000-8000-000000000002', self.owner)[1]
        self.assertEqual((profile['role'], profile['device']), ('Restructuring', 'tablet'))
        self.assertEqual(profile['totals'], {'activeSeconds': 300, 'days': 1, 'questions': 2, 'drills': 3, 'averageScore': 7.0,
                                             'mocks': 1, 'mockAverage': 64.0, 'sessionsStarted': 0, 'sessionsFinished': 0})
        val = next(q for q in profile['questions'] if q['target'] == 'VAL-7')
        self.assertEqual((val['seconds'], val['drills'], val['firstScore'], val['latestScore'], val['latestBand'], val['marks']),
                         (240, 2, 3, 8, 'Almost There', ['weak']))
        self.assertEqual((val['missed'], val['partial']), ([0, 1, 2, 0], [0, 0, 0, 1]))  # The third key point is the gap.
        self.assertEqual(next(q for q in profile['questions'] if q['target'] == 'ACC-3')['marks'], [])
        self.assertEqual(profile['concepts'], [{'lesson': 'acc-fs-1', 'concept': 'accrual-basics', 'status': 'understood',
                                                'at': profile['concepts'][0]['at']}])
        self.assertEqual(profile['daily'][-1]['seconds'], 300)

    def test_each_question_has_a_first_try_score_tries_to_nailed_it_and_key_points_hit(self):
        server = self.serve()
        a, b, c = (f'{x}0000000-0000-4000-8000-00000000000{i}' for i, x in enumerate('abc', 1))
        with days_ago(10):  # First drilled before the 7-day range, so not a first try there.
            call(server, '/api/events', batch(drill('ACC-3', 2), visitor=a))
        call(server, '/api/events', batch(drill('VAL-7', 4, 'hmm'), drill('VAL-7', 8, 'hhm'), drill('VAL-7', 10, 'hhh'),
                                          drill('ACC-3', 10), visitor=a))
        call(server, '/api/events', batch(drill('VAL-7', 10, 'hhh'), visitor=b))
        call(server, '/api/events', batch(drill('VAL-7', 2, 'mmm'), drill('VAL-7', 5, 'hmm'), visitor=c))
        questions = {q['target']: q for q in get(server, '/api/owner/summary?days=7', self.owner)[1]['questions']}
        self.assertEqual(questions['VAL-7']['learning'], {
            'students': 3,
            'firstScore': {'value': 5.3, 'n': 3},  # 4, 10 and 2
            'pointsHit': {'value': 0.44, 'n': 3},  # 4 of 9 key points on first tries
            'toNailedIt': {'value': 2.0, 'n': 2},  # 3 tries and 1; the third student hasn't yet
            'discrimination': {'value': None, 'n': 0},
        })
        self.assertIsNone(questions['ACC-3']['learning'])
        # Over 30 days it was: 2/10 first, Nailed It on the second try.
        month = next(q for q in get(server, '/api/owner/summary?days=30', self.owner)[1]['questions'] if q['target'] == 'ACC-3')
        self.assertEqual((month['learning']['firstScore'], month['learning']['toNailedIt']), ({'value': 2.0, 'n': 1}, {'value': 2.0, 'n': 1}))

    def test_discrimination_shows_from_30_drills_by_15_students(self):
        server = self.serve()
        learning = lambda: next(q for q in get(server, '/api/owner/summary', self.owner)[1]['questions'] if q['target'] == 'VAL-7')['learning']
        students = [f'feed{i:04d}-0000-4000-8000-000000000000' for i in range(15)]
        # Whoever does better on ACC-3 does worse on VAL-7: a perfect negative correlation.
        for i, visitor in enumerate(students):
            call(server, '/api/events', batch(drill('VAL-7', i % 11), drill('ACC-3', 10 - i % 11), visitor=visitor))
        self.assertEqual(learning()['discrimination'], {'value': None, 'n': 15})  # 15 drills
        for visitor in students[:14]:
            call(server, '/api/events', batch(drill('VAL-7', 9), visitor=visitor))
        self.assertEqual(learning()['discrimination'], {'value': None, 'n': 15})  # 29 drills
        call(server, '/api/events', batch(drill('VAL-7', 9), visitor=students[14]))
        self.assertEqual(learning()['discrimination'], {'value': -1.0, 'n': 15})

    def test_questions_come_due_for_review_by_sm2(self):
        server = self.serve()
        for ago, events in [(20, [drill('EV-2', 10)]), (19, [drill('EV-2', 10)]), (13, [drill('EV-2', 10)]),
                            (10, [drill('VAL-7', 10)]), (9, [drill('VAL-7', 10)]),
                            (3, [drill('LBO-1', 5)]), (2, [drill('EV-2', 2)]),
                            (0, [drill('ACC-3', 3), drill('ACC-3', 8)])]:
            with days_ago(ago):
                call(server, '/api/events', batch(*events))
        profile = get(server, '/api/owner/visitor?id=c0ffee00-0000-4000-8000-000000000002', self.owner)[1]
        reviews = {q['target']: q['review'] for q in profile['questions']}
        now = datetime.now(timezone.utc)
        due = lambda r: datetime.fromisoformat(r['dueAt'].replace('Z', '+00:00')) - now
        # Nailed It twice: 1 day, then 6, easier each time; due 3 days ago.
        self.assertEqual((reviews['VAL-7']['interval'], reviews['VAL-7']['easiness'], round(due(reviews['VAL-7']).days)), (6, 2.7, -4))
        # Nailed It three times (1, 6, then 6 x 2.7 = 16 days), then Shaky at 2/10 starts over at 1 day.
        self.assertEqual((reviews['EV-2']['interval'], reviews['EV-2']['easiness']), (1, 2.48))
        self.assertLess(due(reviews['EV-2']), timedelta(0))
        self.assertEqual((reviews['LBO-1']['interval'], reviews['LBO-1']['easiness']), (1, 2.36))  # Shaky at half marks is a 3.
        # Two drills today count once, as the day's last (Almost There): due tomorrow.
        self.assertEqual((reviews['ACC-3']['interval'], reviews['ACC-3']['easiness']), (1, 2.5))
        self.assertGreater(due(reviews['ACC-3']), timedelta(hours=23))

    def test_students_who_may_be_slipping_are_at_risk_with_plain_reasons(self):
        server = self.serve()
        slipping, new, steady = (f'{x}0000000-0000-4000-8000-000000000001' for x in 'abc')
        with days_ago(20):
            call(server, '/api/events', batch(*[drill('VAL-7', 8)] * 5, visitor=slipping))
        with days_ago(9):
            call(server, '/api/events', batch(*[drill('ACC-3', 4)] * 5, visitor=slipping))
        call(server, '/api/events', batch(*[drill('ACC-3', 2)] * 10, visitor=new))
        for ago in (20, 6, 4, 2, 0):
            with days_ago(ago):
                call(server, '/api/events', batch(drill('ACC-3', 7), visitor=steady))
        reasons = ['Last seen 9 days ago', 'Active on 1 of the last 14 days',
                   'Scores falling: Shaky over the last 5 drills, from Almost There over the 5 before']
        students = {s['visitor']: s['atRisk'] for s in get(server, '/api/owner/summary', self.owner)[1]['students']}
        self.assertEqual(students, {slipping: reasons, new: [], steady: []})
        self.assertEqual(get(server, f'/api/owner/visitor?id={slipping}', self.owner)[1]['atRisk'], reasons)
        self.assertEqual(get(server, f'/api/owner/visitor?id={new}', self.owner)[1]['atRisk'], [])

    def test_a_fall_within_one_band_says_so(self):
        from store import risk
        seen = datetime.now(timezone.utc).isoformat()
        self.assertEqual(risk(seen, seen, 3, 3, [3] * 5 + [5] * 5), ['Scores falling within Shaky over the last 10 drills'])

    def test_the_command_center_needs_the_owner_password(self):
        server = self.serve()
        status, cookie = sign_in(server)
        self.assertEqual(status, 200)
        self.assertIn('HttpOnly', cookie)
        self.assertIn('SameSite=Strict', cookie)
        self.assertIn('Secure', cookie)
        self.assertIn('Path=/api;', cookie)
        expired = owner_session(PASSWORD, 1000)
        for path in ['/api/reports', '/api/owner/summary', '/api/owner/visitor?id=c0ffee00-0000-4000-8000-000000000002']:
            with self.subTest(path=path):
                self.assertEqual(get(server, path)[0], 403)
                self.assertEqual(get(server, path, {'X-WSP-Owner': 'synthetic-owner'})[0], 403)  # The old header opens nothing.
                self.assertEqual(get(server, path, {'Cookie': 'wsp_owner=4102444800.forged'})[0], 403)
                self.assertEqual(get(server, path, {'Cookie': f'wsp_owner={expired}'})[0], 403)
                self.assertEqual(get(server, path, {'Cookie': 'wsp_owner=' + '9' * 5000})[0], 403)
                self.assertEqual(get(server, path, self.owner)[0], 200)
        # Signing out clears the cookie.
        status, headers, _ = call(server, '/api/owner/sign-out')
        self.assertEqual((status, 'Max-Age=0' in headers['Set-Cookie']), (200, True))

    def test_sign_out_ends_the_session_for_a_copied_cookie(self):
        server = self.serve()
        self.assertEqual(get(server, '/api/reports', self.owner)[0], 200)
        self.assertEqual(call(server, '/api/owner/sign-out', b'{}', self.owner)[0], 200)
        self.assertEqual(get(server, '/api/reports', self.owner)[0], 403)
        self.owner = {'Cookie': sign_in(server)[1].split(';')[0]}  # Signing in again opens a new session.
        self.assertEqual(get(server, '/api/reports', self.owner)[0], 200)

    def test_each_sign_in_is_its_own_session_and_a_restart_ends_them(self):
        server = self.serve()
        first, second = self.owner, {'Cookie': sign_in(server)[1].split(';')[0]}
        self.assertNotEqual(first, second)  # Even in the same second.
        self.assertEqual(call(server, '/api/owner/sign-out', b'{}', first)[0], 200)
        self.assertEqual((get(server, '/api/reports', first)[0], get(server, '/api/reports', second)[0]), (403, 200))
        with mock.patch('server.SESSION_SECRET', b'another process'):  # The signing key is made per process.
            self.assertEqual(get(server, '/api/reports', second)[0], 403)

    def test_wrong_passwords_are_refused_then_slowed(self):
        server = self.serve()  # Its own sign-in was the first try from this address.
        self.assertEqual([sign_in(server, 'wrong')[0] for _ in range(4)], [401] * 4)
        self.assertEqual(call(server, '/api/owner/sign-in', b'{"password": ["list"]}')[0], 429)
        self.assertEqual(sign_in(server)[0], 429)  # Even the right one, until 10 minutes pass.

    def test_without_a_password_the_command_center_is_closed_hosted_and_open_locally(self):
        for origin, read in (('https://career.example', 403), (None, 200)):
            with self.subTest(origin=origin), listener({'WSP_OWNER_PASSWORD': 'short'}, origin=origin) as server:
                server.store = Store(self.store_url())
                self.addCleanup(server.store.close)
                self.assertEqual(server.owner_password, '')  # Under 15 characters counts as none.
                host = {} if origin else {'Host': f'127.0.0.1:{server.server_port}', 'Origin': f'http://127.0.0.1:{server.server_port}'}
                self.assertEqual(call(server, '/api/owner/sign-in', b'{"password": "short"}', host)[0], 503)
                self.assertEqual(get(server, '/api/owner/summary', host)[0], read)

    def test_names_show_and_the_owner_can_change_a_students_name_and_role(self):
        server = self.serve()
        visitor = 'c0ffee00-0000-4000-8000-000000000002'
        status, _, body = call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'}, name='  Ada \u200b Lovelace\n',
                                                            role='Private Equity'))
        self.assertEqual((status, json.loads(body)), (202, {'status': 'accepted'}))
        call(server, '/api/reports', report())
        summary = get(server, '/api/owner/summary', self.owner)[1]
        self.assertEqual(([s['name'] for s in summary['students']], summary['reports'][0]['name']), (['Ada Lovelace'], 'Ada Lovelace'))

        change = lambda body, headers=None: call(server, '/api/owner/student', json.dumps(body).encode(),
                                                 self.owner if headers is None else headers)[0]
        self.assertEqual(change({'visitor': visitor, 'name': 'Ada L.', 'role': 'Sales & Trading'}, {}), 403)
        self.assertEqual(change({'visitor': visitor, 'name': 'Ada L.', 'role': 'Astronaut'}), 400)
        self.assertEqual(change({'visitor': 'feed0000-0000-4000-8000-000000000003', 'name': 'Nobody'}), 404)
        self.assertEqual(change({'visitor': visitor, 'name': 'Ada L.', 'role': 'Sales & Trading'}), 200)
        # The student's next batch, still with the old name, gets the change back; the owner's stands meanwhile.
        status, _, body = call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'}, name='Ada Lovelace'))
        account = json.loads(body)['account']
        self.assertEqual((account['name'], account['role']), ('Ada L.', 'Sales & Trading'))
        profile = get(server, f'/api/owner/visitor?id={visitor}', self.owner)[1]
        self.assertEqual((profile['name'], profile['role'], profile['changedAt']), ('Ada L.', 'Sales & Trading', account['at']))
        self.assertEqual(profile['changes'], [{'at': account['at'], 'nameBefore': 'Ada Lovelace', 'roleBefore': 'Private Equity',
                                               'name': 'Ada L.', 'role': 'Sales & Trading'}])
        # Once taken, nothing goes back, and the student's own later change counts.
        status, _, body = call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'}, name='Ada', account=account['at']))
        self.assertNotIn('account', json.loads(body))
        self.assertEqual(get(server, f'/api/owner/visitor?id={visitor}', self.owner)[1]['name'], 'Ada')

    def test_hosted_without_a_database_says_unavailable(self):
        server = self.serve()
        server.store = None
        self.assertEqual(call(server, '/api/reports', report())[0], 503)
        self.assertEqual(call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'}))[0], 503)
        self.assertEqual(get(server, '/api/owner/summary', self.owner)[0], 503)

    def test_old_usage_is_deleted_once_a_day(self):
        server = self.serve()
        old, new = 'c0ffee00-0000-4000-8000-0000000000aa', 'c0ffee00-0000-4000-8000-0000000000bb'
        with days_ago(500):
            self.assertEqual(call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'}, visitor=old))[0], 202)
        count = lambda table: server.store.run(f'SELECT COUNT(*) FROM {table}')[0][0]
        self.assertEqual((count('events'), count('visitors')), (1, 1))  # Not old when it arrived.
        self.assertEqual(call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'}, visitor=new))[0], 202)
        self.assertEqual((count('events'), count('visitors')), (1, 1))  # Today's batch deleted the 500-day-old rows, kept its own.
        self.assertEqual(server.store.run('SELECT visitor FROM visitors')[0][0], new)

    def test_csp_reports_are_logged_without_urls_and_are_limited(self):
        server = self.serve()
        report = json.dumps({'csp-report': {'effective-directive': 'script-src-elem',
                                            'blocked-uri': 'https://evil.example/x.js?token=secret', 'document-uri': 'https://career.example/home?q=secret'}}).encode()
        headers = {'Content-Type': 'application/csp-report'}
        with mock.patch('builtins.print') as log:
            self.assertEqual(call(server, '/api/csp-report', report, headers)[0], 204)
        self.assertEqual(json.loads(log.call_args_list[0][0][0]), {'csp': 'script-src-elem', 'blocked': 'https://evil.example'})
        self.assertNotIn('secret', str(log.call_args_list))
        statuses = [call(server, '/api/csp-report', report, headers)[0] for _ in range(30)]
        self.assertEqual(statuses[-1], 204)  # Over the limit it is still answered, just not logged.

    def test_one_browser_cannot_flood_events(self):
        server = self.serve()
        statuses = [call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'}))[0] for _ in range(61)]
        self.assertEqual((statuses.count(202), statuses[-1]), (60, 429))
        # Another browser still gets through: the limit is per browser, not per address.
        self.assertEqual(call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'},
                                                           visitor='feed0000-0000-4000-8000-000000000003'))[0], 202)

    def test_a_flood_of_made_up_browsers_never_resets_the_sign_in_count(self):
        server = self.serve()  # Its own sign-in counted once for this address.
        server.windows['events'] = {f'browser-{i}': (time.monotonic(), 1) for i in range(20000)}
        self.assertEqual(call(server, '/api/events', batch({'name': 'reveal', 'target': 'ACC-3'},
                                                           visitor='feed0000-0000-4000-8000-000000000009'))[0], 429)
        self.assertEqual([sign_in(server, 'wrong')[0] for _ in range(5)], [401] * 4 + [429])

    def test_odd_values_are_refused_not_stored(self):
        server = self.serve()
        for body in [report(reason=['unclear']), report(details=['x']), report(targetId='ACC-\uff13'),
                     b'{"protocolVersion": 1, "report": {"clientSubmissionId": "b6f1c9a2-0000-4000-8000-000000000009", '
                     b'"targetType": "question", "targetId": "ACC-3", "reason": "other", "details": "\\ud800"}}']:
            with self.subTest(body=body[:80]):
                self.assertEqual(call(server, '/api/reports', body)[0], 400)
        for event in [{'name': 'reveal', 'target': 'ACC-\u0663'}, {'name': 'mark', 'target': 'ACC-3', 'detail': ['weak']},
                      {'name': 'view', 'value': True}]:
            with self.subTest(event=event):
                self.assertEqual(call(server, '/api/events', batch(event))[0], 400)
        # A name that can't be stored (a lone surrogate) is dropped, not the batch.
        status = call(server, '/api/events', b'{"visitor": "c0ffee00-0000-4000-8000-000000000002", "session": "session-0001", '
                                             b'"name": "\\ud800", "events": [{"id": "e-00000001", "page": "report-card", "name": "reveal", "target": "ACC-3"}]}')[0]
        self.assertEqual(status, 202)
        self.assertEqual(get(server, '/api/owner/summary', self.owner)[1]['students'][0]['name'], None)


@unittest.skipUnless(os.environ.get('WSP_TEST_DATABASE_URL'), 'set WSP_TEST_DATABASE_URL to a disposable Postgres database')
class PostgresStoreTests(SqliteStoreTests):
    def store_url(self):
        url = os.environ['WSP_TEST_DATABASE_URL']
        store = Store(url)
        for table in ('events', 'reports', 'visitors', 'account_changes'):
            store.run(f'DROP TABLE IF EXISTS {table}')
        store.close()
        return url


if __name__ == '__main__':
    unittest.main()
