"""Problem reports: about one question (the question card's Report a problem, and the Coach's own Flag,
both in the Coach's protocol-v1 shape) or about anything else in the app (Report a problem in the
profile menu, targetType "app"). The gateway keeps each in the owner's store (store.py); no IP address is
kept: the browser's random pseudonym tells repeat reporters apart, and links a report to that browser's
usage.
"""
import json
import re

REASONS = {
    'question': {'incorrect', 'unclear', 'typo', 'classification', 'other'},
    'app': {'bug', 'confusing', 'suggestion', 'other'},
}
MAX_DETAILS = 1000
ID = re.compile(r'[A-Za-z0-9-]{8,64}')
QUESTION = re.compile(r'[A-Z]{2,3}-[0-9]{1,4}')
PAGE = re.compile(r'/[A-Za-z0-9/._%-]{0,199}')
CONTROL = re.compile(r'[\x00-\x08\x0b-\x1f\x7f]')


def parse(body, user_agent=''):
    """The report to keep, or ValueError when the body isn't one."""
    data = json.loads(body)
    report = data.get('report') if isinstance(data, dict) and data.get('protocolVersion') == 1 else None
    if not isinstance(report, dict):
        raise ValueError('not a report')
    kind, target, reason = report.get('targetType'), report.get('targetId'), report.get('reason')
    details = report.get('details', '')
    if not all(isinstance(x, str) for x in (kind, target, reason, details)):
        raise ValueError('invalid report')
    details.encode()  # A lone surrogate raises here (a 400), not in the database.
    pseudonym, catalog = report.get('deliveryPseudonym'), report.get('reportCatalogVersion')
    if (kind not in REASONS or reason not in REASONS[kind] or not isinstance(target, str)
            or not (QUESTION if kind == 'question' else PAGE).fullmatch(target)
            or not isinstance(report.get('clientSubmissionId'), str) or not ID.fullmatch(report['clientSubmissionId'])
            or not isinstance(details, str) or len(details) > MAX_DETAILS or CONTROL.search(details)
            or (kind == 'app' and not details.strip())
            or (pseudonym is not None and not (isinstance(pseudonym, str) and ID.fullmatch(pseudonym)))
            # A one-line label: a control character or lone surrogate would fail the insert, so it's a 400.
            or (catalog is not None and not (isinstance(catalog, str) and len(catalog) <= 80 and catalog.isprintable()))):
        raise ValueError('invalid report')
    return {'id': report['clientSubmissionId'], 'type': kind, 'target': target, 'reason': reason,
            'details': details.strip(), 'pseudonym': pseudonym, 'catalog': catalog,
            'userAgent': CONTROL.sub('', user_agent)[:300]}
