"""Reports and usage events reach the owner's store, and only the owner, signed in, reads them back or
changes a student's name and role. Runs on a SQLite
file; set WSP_TEST_DATABASE_URL to a disposable Postgres database to run the same checks there."""
from http.client import HTTPConnection
from pathlib import Path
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
                                             'questions': 1, 'drills': 2, 'aiMessages': 1, 'mocks': 1, 'averageScore': 7.0})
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
