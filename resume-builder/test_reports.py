"""Problem reports: the gateway keeps them in the reports file and only the owner reads them back."""
from http.client import HTTPConnection
from pathlib import Path
import json
import tempfile
import unittest

from reports import ReportStore
from test_gateway_controls import call, listener


def report(**fields):
    body = {'clientSubmissionId': 'b6f1c9a2-0000-4000-8000-000000000001', 'targetType': 'question',
            'targetId': 'ACC-3', 'reason': 'unclear', 'details': 'Second sentence is confusing',
            'deliveryPseudonym': 'c0ffee00-0000-4000-8000-000000000002', **fields}
    return json.dumps({'protocolVersion': 1, 'report': body}).encode()


def get(server, headers=None):
    connection = HTTPConnection('127.0.0.1', server.server_port, timeout=3)
    try:
        connection.request('GET', '/api/reports', headers={'Host': 'career.example', **(headers or {})})
        response = connection.getresponse()
        return response.status, json.loads(response.read())
    finally:
        connection.close()


class ReportTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.file = Path(self.folder.name, 'reports.jsonl')

    def tearDown(self):
        self.folder.cleanup()

    def serve(self):
        server = listener({'WSP_OWNER_KEY': 'synthetic-owner'})
        running = server.__enter__()
        running.reports = ReportStore(self.file)
        self.addCleanup(server.__exit__, None, None, None)
        return running

    def test_question_and_app_reports_land_in_the_file_once(self):
        server = self.serve()
        status, _, body = call(server, '/api/reports', report())
        self.assertEqual((status, json.loads(body)['status']), (201, 'accepted'))
        # A retry of the same report (same ID) is not counted twice.
        status, _, body = call(server, '/api/reports', report())
        self.assertEqual((status, json.loads(body)['status']), (409, 'duplicate'))
        # The Coach's own Flag posts the same shape to its own path.
        self.assertEqual(call(server, '/coach-api/question-reports', report(clientSubmissionId='coach-flag-0001', reason='typo'))[0], 201)
        app = report(clientSubmissionId='app-report-0001', targetType='app', targetId='/questions/acc-3',
                     reason='bug', details='Next does nothing')
        self.assertEqual(call(server, '/api/reports', app, {'User-Agent': 'Synthetic/1.0'})[0], 201)
        saved = [json.loads(line) for line in self.file.read_text().splitlines()]
        self.assertEqual([(r['type'], r['target'], r['reason']) for r in saved],
                         [('question', 'ACC-3', 'unclear'), ('question', 'ACC-3', 'typo'), ('app', '/questions/acc-3', 'bug')])
        self.assertEqual(saved[2]['userAgent'], 'Synthetic/1.0')
        self.assertNotIn('ip', json.dumps(saved))

    def test_invalid_or_oversized_reports_are_refused(self):
        server = self.serve()
        for body in [b'not json', b'[]', report(reason='spam'), report(targetId='../etc'),
                     report(details='x' * 1001), report(details='bell\x07'), report(clientSubmissionId='short'),
                     report(targetType='app', targetId='/home', reason='bug', details='  ')]:
            with self.subTest(body=body[:60]):
                self.assertEqual(call(server, '/api/reports', body)[0], 400)
        self.assertEqual(call(server, '/api/reports', report(details='x' * 17000))[0], 413)
        self.assertEqual(call(server, '/api/reports', report(), {'Content-Type': 'text/plain'})[0], 405)
        self.assertFalse(self.file.exists())

    def test_hosted_without_a_reports_file_says_unavailable(self):
        with listener() as server:
            self.assertEqual(call(server, '/api/reports', report())[0], 503)

    def test_only_the_owner_reads_reports_when_hosted(self):
        server = self.serve()
        call(server, '/api/reports', report())
        self.assertEqual(get(server)[0], 403)
        self.assertEqual(get(server, {'X-WSP-Owner': 'wrong'})[0], 403)
        status, body = get(server, {'X-WSP-Owner': 'synthetic-owner'})
        self.assertEqual((status, [r['target'] for r in body['reports']]), (200, ['ACC-3']))


if __name__ == '__main__':
    unittest.main()
