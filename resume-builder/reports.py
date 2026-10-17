"""Problem reports: about one question (the question card's Report a problem, and the Coach's own Flag,
both in the Coach's protocol-v1 shape) or about anything else in the app (Report a problem in the
profile menu, targetType "app"). Each accepted report is one JSON line in the reports file, which the
owner reads with GET /api/reports. No IP address is kept: the browser's random pseudonym tells repeat
reporters apart.
"""
from datetime import datetime, timezone
from threading import Lock
import json
import re

REASONS = {
    'question': {'incorrect', 'unclear', 'typo', 'classification', 'other'},
    'app': {'bug', 'confusing', 'suggestion', 'other'},
}
MAX_DETAILS = 1000
MAX_FILE = 5 * 1024 * 1024  # Thousands of reports; past it new ones get 503 until the owner moves the file.
ID = re.compile(r'[A-Za-z0-9-]{8,64}')
QUESTION = re.compile(r'[A-Z]{2,3}-\d{1,4}')
PAGE = re.compile(r'/[A-Za-z0-9/._-]{0,199}')
CONTROL = re.compile(r'[\x00-\x08\x0b-\x1f\x7f]')


def now():
    return datetime.now(timezone.utc).isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def parse(body, user_agent=''):
    """The report to keep, or ValueError when the body isn't one."""
    data = json.loads(body)
    report = data.get('report') if isinstance(data, dict) and data.get('protocolVersion') == 1 else None
    if not isinstance(report, dict):
        raise ValueError('not a report')
    kind, target, reason = report.get('targetType'), report.get('targetId'), report.get('reason')
    details = report.get('details', '')
    pseudonym, catalog = report.get('deliveryPseudonym'), report.get('reportCatalogVersion')
    if (kind not in REASONS or reason not in REASONS[kind] or not isinstance(target, str)
            or not (QUESTION if kind == 'question' else PAGE).fullmatch(target)
            or not isinstance(report.get('clientSubmissionId'), str) or not ID.fullmatch(report['clientSubmissionId'])
            or not isinstance(details, str) or len(details) > MAX_DETAILS or CONTROL.search(details)
            or (kind == 'app' and not details.strip())
            or (pseudonym is not None and not (isinstance(pseudonym, str) and ID.fullmatch(pseudonym)))
            or (catalog is not None and not (isinstance(catalog, str) and len(catalog) <= 80))):
        raise ValueError('invalid report')
    return {'id': report['clientSubmissionId'], 'type': kind, 'target': target, 'reason': reason,
            'details': details.strip(), 'pseudonym': pseudonym, 'catalog': catalog,
            'userAgent': user_agent[:300]}


class ReportStore:
    def __init__(self, path):
        self.path, self.lock, self.seen = path, Lock(), None

    def lines(self):
        try:
            text = self.path.read_text(encoding='utf-8')
        except FileNotFoundError:
            return []
        reports = []
        for line in text.splitlines():
            try:
                reports.append(json.loads(line))
            except ValueError:
                pass  # A line cut short by a crash; the rest still count.
        return reports

    def add(self, report):
        """('accepted' or 'duplicate', when it was received), or ('full', None)."""
        with self.lock:
            if self.seen is None:
                self.seen = {r.get('id'): r.get('receivedAt') for r in self.lines()}
            if report['id'] in self.seen:
                return 'duplicate', self.seen[report['id']]
            if self.path.exists() and self.path.stat().st_size >= MAX_FILE:
                return 'full', None
            report = {'receivedAt': now(), **report}
            self.path.parent.mkdir(parents=True, exist_ok=True)
            with self.path.open('a', encoding='utf-8') as file:
                file.write(json.dumps(report, ensure_ascii=False) + '\n')
            self.seen[report['id']] = report['receivedAt']
            return 'accepted', report['receivedAt']

    def recent(self, limit=500):
        with self.lock:
            return self.lines()[-limit:][::-1]
