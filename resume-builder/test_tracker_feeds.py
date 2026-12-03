"""The tracker's job feed, offline: every provider's adapter on a small realistic payload, the title filter,
dedupe across a bank's boards, the history that closes a posting only after a good refresh, and the endpoint."""
from datetime import date, datetime, timezone
from http.client import HTTPConnection
from pathlib import Path
from unittest import mock
import gzip
import json
import re
import tempfile
import unittest

import tracker_feeds as tf
from test_gateway_controls import listener

TODAY = date(2026, 10, 29)
NOW = datetime(2026, 10, 29, 12, 0, tzinfo=timezone.utc).timestamp()
DAY = 86400


class Fake(tf.Client):
    """Serves canned answers: routes maps a piece of the URL to a payload, bytes, text or a function(url, body)."""

    def __init__(self, routes):
        self.routes, self.today, self.requests = routes, TODAY, []

    def raw(self, url, body=None, headers=None):
        self.requests.append((url, body))
        for key, value in self.routes.items():
            if key in url:
                value = value(url, body) if callable(value) else value
                return value if isinstance(value, bytes) else (value if isinstance(value, str) else json.dumps(value)).encode()
        raise AssertionError(f'unexpected request: {url}')


def read(provider, routes, **src):
    source = {'id': 'x-board', 'firm': 'X', 'careers': 'https://x.example/', 'provider': provider, **src}
    return tf.ADAPTERS[provider](source, Fake(routes))


def by_role(rows):
    return {r['role']: r for r in rows}


class DateTests(unittest.TestCase):
    def test_deadlines_and_dates_are_read_the_way_boards_write_them(self):
        self.assertEqual(tf.named_day('Application Deadline:15 Nov 2026 11:55 PM EST'), '2026-11-15')
        self.assertEqual(tf.named_day('5 Jan 2027 11:55 PM EST'), '2027-01-05')
        self.assertEqual(tf.named_day('Dec 31, 2026'), '2026-12-31')
        self.assertEqual(tf.named_day('Tue, 29 Sep 2026 00:00:00 +0000'), '2026-09-29')
        self.assertEqual(tf.named_day('31 Feb 2026'), '')
        self.assertEqual(tf.named_day('Rolling'), '')
        self.assertEqual(tf.iso_day('2026-10-09T15:04:52-04:00'), '2026-10-09')
        self.assertEqual(tf.iso_day('2026-13-09'), '')
        self.assertEqual(tf.iso_day(None), '')
        self.assertEqual(tf.us_day('10/28/2026'), '2026-10-28')
        self.assertEqual(tf.epoch_day(1789501995), '2026-09-15')
        self.assertEqual(tf.epoch_day(1789501995000), '2026-09-15')

    def test_workday_ages_become_dates_only_when_exact(self):
        self.assertEqual(tf.workday_day('Posted Today', TODAY), '2026-10-29')
        self.assertEqual(tf.workday_day('Posted Yesterday', TODAY), '2026-10-28')
        self.assertEqual(tf.workday_day('Posted 3 Days Ago', TODAY), '2026-10-26')
        self.assertEqual(tf.workday_day('Posted 30+ Days Ago', TODAY), '')
        self.assertEqual(tf.workday_day(None, TODAY), '')


class TitleFilterTests(unittest.TestCase):
    def kept(self, title, **src):
        return tf.wanted(src, title)

    def test_campus_and_early_programs_are_kept(self):
        for title in ('2028 Capital Markets Advisory: Ratings Advisory Summer Analyst Program – New York',
                      '2027 Full Time Analyst - PJT Camberview (Governance - San Francisco)',
                      'Investment Banking Analyst, Class of 2027 (Charlotte)', '2027 Analyst I - Corporate Banking',
                      '2028 NY Summer Internship', '2027 Spring Insight Week - Corporate Finance',
                      'Morgan Stanley 2026 Early Insights Program', '2026 Sophomore Job Shadow Program (Chicago)',
                      'Banking Associate Graduate Program 2027 New York City – Mergers and Acquisitions',
                      'Campus Recruiting - Investment Banking Summer Analyst'):
            self.assertTrue(self.kept(title), title)

    def test_experienced_roles_and_other_teams_are_dropped(self):
        for title in ('Vice President - Insurance Services', 'Investment Banking Associate - Technology', 'Senior Sales Trader',
                      '2027 Wealth Management Summer Internship', 'Summer 2027 Retail Banking Internship',
                      '2027 Software Engineer Summer Analyst', 'Financial Manager - Strategic Insights and Analytics',
                      '2027 Operations Summer Analyst Program - Tempe, AZ'):
            self.assertFalse(self.kept(title), title)

    def test_a_boards_scope_and_own_patterns_narrow_it_further(self):
        self.assertFalse(self.kept('2027 Summer Intern - Equity Research', scope='ib'))
        self.assertTrue(self.kept('2027 Summer Intern - Equity Capital Markets', scope='ib'))
        self.assertTrue(self.kept('Spring Insight Week', scope='ib'))
        self.assertTrue(self.kept('Insight Day', scope='early'))
        self.assertFalse(self.kept('Summer Analyst Coffee Chat', scope='early'))
        self.assertFalse(self.kept('2027 Summer Analyst - Fixed Income', drop='fixed income'))
        self.assertFalse(self.kept('2027 Summer Analyst - Healthcare', keep='energy'))


WORKDAY = {'host': 'pjt.wd1.myworkdayjobs.com', 'tenant': 'pjt', 'site': 'Students'}


class AdapterTests(unittest.TestCase):
    def test_workday_pages_ages_and_links(self):
        posts = [{'title': '2027 Summer Analyst - Corporate Rotational Program', 'externalPath': '/job/New-York/XMLNAME-2027-Summer_R3549', 'locationsText': 'New York', 'postedOn': 'Posted 3 Days Ago'},
                 {'title': '2027 Full Time Analyst - Camberview', 'externalPath': '/job/San-Francisco/XMLNAME-2027-Full-Time_R3550', 'locationsText': '2 Locations', 'postedOn': 'Posted 30+ Days Ago'},
                 {'title': '2027 Summer Analyst', 'externalPath': '/job/Houston-TX/Summer_R3551'}]
        def serve(url, body):
            offset = body['offset']  # Workday gives its total on the first page only.
            return {'total': 3 if offset == 0 else 0, 'jobPostings': posts[offset:offset + 2]}
        rows = by_role(read('workday', {'/wday/cxs/pjt/Students/jobs': serve}, **WORKDAY))
        self.assertEqual(len(rows), 3)
        first = rows['2027 Summer Analyst - Corporate Rotational Program']
        self.assertEqual((first['posted'], first['location'], first['url']), ('2026-10-26', 'New York', 'https://pjt.wd1.myworkdayjobs.com/Students/job/New-York/XMLNAME-2027-Summer_R3549'))
        self.assertEqual(rows['2027 Full Time Analyst - Camberview']['posted'], '')
        # A tenant that leaves the location out: the link names it.
        self.assertEqual(rows['2027 Summer Analyst']['location'], 'Houston TX')

    def test_workday_on_myworkdaysite_and_with_facets_and_terms(self):
        calls = []
        def serve(url, body):
            calls.append(body)
            return {'total': 1, 'jobPostings': [{'title': f'2027 {body["searchText"]} Summer Analyst', 'externalPath': f'/job/NEW-YORK-NY/{body["searchText"]}_R1', 'locationsText': 'NEW YORK, NY'}]}
        rows = read('workday', {'/wday/cxs/wf/WellsFargoJobs/jobs': serve}, host='wd1.myworkdaysite.com', tenant='wf', site='WellsFargoJobs',
                    facets={'locationCountry': ['abc']}, search=['ib', 'tmt'])
        self.assertEqual(sorted(r['url'] for r in rows), ['https://wd1.myworkdaysite.com/recruiting/wf/WellsFargoJobs/job/NEW-YORK-NY/ib_R1', 'https://wd1.myworkdaysite.com/recruiting/wf/WellsFargoJobs/job/NEW-YORK-NY/tmt_R1'])
        self.assertEqual(calls[0]['appliedFacets'], {'locationCountry': ['abc']})

    def test_workday_that_changes_or_loses_postings_fails(self):
        src = WORKDAY
        with self.assertRaises(tf.FeedError):
            read('workday', {'/jobs': {'total': 1, 'jobPostings': [{'title': 'x'}]}}, **src)  # No link.
        with self.assertRaises(tf.FeedError):
            read('workday', {'/jobs': {'jobPostings': []}}, **src)  # No total.
        with self.assertRaises(tf.FeedError):
            read('workday', {'/jobs': lambda url, body: {'total': 3, 'jobPostings': [] if body['offset'] else [{'title': 'a', 'externalPath': '/job/a'}]}}, **src)  # Short list.
        with self.assertRaises(tf.FeedError):
            read('workday', {'/jobs': {'total': 5000, 'jobPostings': []}}, **src)  # Too wide to read whole.
        with self.assertRaises(tf.FeedError):
            read('workday', {'/jobs': {'total': 1, 'jobPostings': [{'title': 'a', 'externalPath': '/job/../x'}]}}, **src)

    def test_greenhouse_uses_the_publish_date_never_the_edit_date(self):
        job = {'id': 5250586007, 'title': 'LionTree - 2028 US Advisory Summer Analyst - NY', 'location': {'name': 'New York '},
               'updated_at': '2026-10-20T10:00:00-04:00', 'first_published': '2026-10-09T15:04:52-04:00', 'application_deadline': '2026-12-01'}
        jobs = read('greenhouse', {'/boards/liontree/jobs': {'jobs': [job]}}, board='liontree')
        self.assertEqual(jobs, [{'key': '5250586007', 'role': 'LionTree - 2028 US Advisory Summer Analyst - NY', 'url': 'https://job-boards.greenhouse.io/liontree/jobs/5250586007',
                                 'location': 'New York', 'posted': '2026-10-09', 'deadline': '2026-12-01'}])
        nested = {'departments': [{'id': 1, 'jobs': [job]}, {'id': 2, 'jobs': [job]}]}
        again = read('greenhouse', {'/boards/liontree/departments': nested}, board='liontree', view='departments')
        self.assertEqual(again, jobs)
        with self.assertRaises(tf.FeedError):
            read('greenhouse', {'/jobs': {'jobs': 'x'}}, board='liontree')

    def test_lever_and_ashby(self):
        lever = [{'id': 'e07652af', 'text': '2028 Summer Analyst (New York)', 'hostedUrl': 'https://jobs.lever.co/raine/e07652af', 'categories': {'location': 'New York'}, 'createdAt': 1789501995000}]
        self.assertEqual(read('lever', {'/postings/raine': lever}, board='raine')[0]['posted'], '2026-09-15')
        ashby = {'jobs': [{'id': '4d9a', 'title': '2028 NY Summer Internship', 'location': 'New York City', 'publishedAt': '2026-10-01T10:00:00.000+00:00', 'isListed': True},
                          {'id': 'dd78', 'title': 'Hidden 2028 Summer Analyst', 'location': 'x', 'isListed': False}]}
        rows = read('ashby', {'/posting-api/job-board/ardea-partners': ashby}, board='ardea-partners')
        self.assertEqual([(r['role'], r['posted'], r['url']) for r in rows], [('2028 NY Summer Internship', '2026-10-01', 'https://jobs.ashbyhq.com/ardea-partners/4d9a')])
        graph = {'data': {'jobBoard': {'jobPostings': [{'id': '4d9a', 'title': '2028 NY Summer Internship', 'locationName': 'New York City'}]}}}
        rows = read('ashby', {'/non-user-graphql': graph}, board='ardea-partners', view='graphql')
        self.assertEqual((rows[0]['url'], rows[0]['posted']), ('https://jobs.ashbyhq.com/ardea-partners/4d9a', ''))

    def test_a_posting_without_an_id_fails_the_board_and_is_never_linked_to_none(self):
        ashby = {'jobs': [{'id': None, 'title': '2028 Summer Analyst', 'location': 'New York', 'isListed': True}]}
        with self.assertRaises(tf.FeedError):
            read('ashby', {'/posting-api/job-board/ardea-partners': ashby}, board='ardea-partners')

    def test_entity_encoded_markup_comes_out_as_plain_text(self):
        self.assertEqual(tf.clean('&lt;b&gt;2028 Summer Analyst&lt;/b&gt; &amp;lt;i&amp;gt; M&amp;A'), '2028 Summer Analyst &lt;i&gt; M&A')

    def test_oracle_pages_dates_and_filters(self):
        reqs = [{'Id': str(6700 + n), 'Title': f'2028 Summer Analyst - Team {n}', 'PostedDate': '2026-10-23', 'PostingEndDate': '2026-11-20' if n == 0 else None, 'PrimaryLocation': 'Houston, United States'} for n in range(3)]
        def serve(url, body):
            offset = int(re.search(r'offset=(\d+)', url)[1])
            return {'items': [{'TotalJobsCount': 3, 'Offset': offset, 'requisitionList': reqs[offset:offset + 2]}]}
        routes = {'/recruitingCEJobRequisitions': serve}
        fake = Fake(routes)
        rows = tf.ADAPTERS['oracle']({'id': 'l', 'host': 'icbpjb.fa.ocs.oraclecloud.com', 'site': 'CX_2', 'path': 'LazardStudentCareers', 'search': ['summer analyst'],
                                      'facets': 'selectedLocationsFacet=300000000361862'}, fake)
        self.assertEqual(len(rows), 3)
        self.assertEqual((rows[0]['posted'], rows[0]['deadline'], rows[1]['deadline']), ('2026-10-23', '2026-11-20', ''))
        self.assertEqual(rows[0]['url'], 'https://icbpjb.fa.ocs.oraclecloud.com/hcmUI/CandidateExperience/en/sites/LazardStudentCareers/job/6700')
        self.assertIn('sortBy=POSTING_DATES_DESC,keyword=summer%20analyst,selectedLocationsFacet=300000000361862', fake.requests[0][0])

    def test_oleeo_atom_feed_and_its_application_deadline(self):
        feed = '''<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom"><title>Students</title>
<entry xml:base="https://evercore.tal.net/vx/x/opp/3473-2028-Summer-Analyst/en-GB"><id>1</id>
<link rel="alternate" href="https://evercore.tal.net/vx/x/opp/3473-2028-Summer-Analyst/en-GB?instant=apply" type="text/html"/>
<title>2028 Ratings Advisory Summer Analyst Program – New York</title><published>2026-10-23T13:00:00Z</published>
<content type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml">Title:2028 Ratings Advisory Summer Analyst Program – New York<br/>
Application Deadline:15 Nov 2026 11:55 PM EST<br/></div></content></entry>
<entry><id>2</id><link rel="alternate" href="https://evercore.tal.net/vx/x/opp/487-Open-House/en-GB?instant=apply"/>
<title>Open House</title><published>2026-10-27T17:11:05Z</published>
<content type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml">Title:Open House<br/>Registration Deadline:3 Nov 2026 05:00 PM GMT<br/></div></content></entry></feed>'''
        rows = read('oleeo', {'evercore.tal.net': feed}, feed='https://evercore.tal.net/vx/x/jobboard/vacancy/2/feed')
        self.assertEqual(rows[0], {'key': 'https://evercore.tal.net/vx/x/opp/3473-2028-Summer-Analyst/en-GB', 'role': '2028 Ratings Advisory Summer Analyst Program – New York',
                                   'url': 'https://evercore.tal.net/vx/x/opp/3473-2028-Summer-Analyst/en-GB', 'location': '', 'posted': '2026-10-23', 'deadline': '2026-11-15'})
        self.assertEqual(rows[1]['deadline'], '2026-11-03')
        with self.assertRaises(tf.FeedError):
            read('oleeo', {'tal.net': '<rss version="2.0"><channel/></rss>'}, feed='https://evercore.tal.net/feed')
        with self.assertRaises(tf.FeedError):  # No entity tricks.
            read('oleeo', {'tal.net': '<!DOCTYPE feed [<!ENTITY a "b">]><feed xmlns="http://www.w3.org/2005/Atom"/>'}, feed='https://evercore.tal.net/feed')

    def test_rss_for_cegid_and_avature(self):
        cegid = '''<rss version="2.0"><channel><title>RSS</title>
<item><link>https://jobs.ca-cib.com/Pages/Offre/detailoffre.aspx?idOffre=116767&amp;LCID=2057</link><category>Types of Jobs/Corporate &amp; Investment Banking</category>
<category>Fixed-Term Contract</category><category>NEW YORK</category><title>2026-116767 - Summer Analyst - Energy and Real Assets - Real Estate</title>
<description>long text</description><pubDate>Wed, 21 Oct 2026 21:09:14 Z</pubDate></item></channel></rss>'''
        src = {'feed': 'https://jobs.ca-cib.com/handlers/offerRss.ashx?x=1', 'strip': r'^\d{4}-\d+ - ', 'location': 'category', 'cap': 20}
        rows = read('rss', {'jobs.ca-cib.com': cegid}, **src)
        self.assertEqual((rows[0]['role'], rows[0]['location'], rows[0]['posted']), ('Summer Analyst - Energy and Real Assets - Real Estate', 'NEW YORK', '2026-10-21'))
        full = '<rss version="2.0"><channel>' + '<item><link>https://jobs.ca-cib.com/a</link><title>t</title></item>' * 20 + '</channel></rss>'
        with self.assertRaises(tf.FeedError):  # A feed at its cap may be cut short.
            read('rss', {'jobs.ca-cib.com': full}, **src)
        avature = '<rss version="2.0"><channel><item><title><![CDATA[2027 Technology Summer Internship]]></title><link>https://recruitment.macquarie.com/careers/JobDetail/x/24477</link><pubDate>Tue, 29 Sep 2026 00:00:00 +0000</pubDate></item></channel></rss>'
        self.assertEqual(read('rss', {'macquarie.com': avature}, feed='https://recruitment.macquarie.com/feed')[0]['posted'], '2026-09-29')

    def test_eightfold_apply_and_pcsx(self):
        apply = {'count': 1, 'positions': [{'id': 563774612260766, 'name': 'Summer Analyst', 'location': 'New York, New York, United States', 't_create': 1789501995, 'canonicalPositionUrl': 'https://portal.careers.hsbc.com/careers/job/563774612260766'}]}
        fake = Fake({'/api/apply/v2/jobs': apply})
        rows = tf.ADAPTERS['eightfold']({'host': 'hsbc.eightfold.ai', 'domain': 'hsbc.com', 'params': {'location': 'United States', 'department': 'Investment Banking, Markets, and Research'}}, fake)
        self.assertEqual((rows[0]['url'], rows[0]['posted']), ('https://portal.careers.hsbc.com/careers/job/563774612260766', '2026-09-15'))
        self.assertIn('department=Investment%20Banking%2C%20Markets%2C%20and%20Research', fake.requests[0][0])
        pcsx = {'data': {'count': 1, 'positions': [{'id': 859038185742, 'name': 'Summer Associate', 'locations': ['NEW YORK, New York, United States of America'], 'postedTs': 1792713600, 'positionUrl': '/careers/job/859038185742'}]}}
        rows = read('eightfold', {'/api/pcsx/search': pcsx}, host='citi.eightfold.ai', domain='citi.com', api='pcsx', search=['2027'])
        self.assertEqual((rows[0]['url'], rows[0]['posted'], rows[0]['location']), ('https://citi.eightfold.ai/careers/job/859038185742', '2026-10-23', 'NEW YORK, New York, United States of America'))

    def test_radancy_markup_of_three_boards(self):
        def page(body):
            return {'filters': '', 'results': body, 'hasJobs': True}
        head = '<section id="search-results" data-total-results="{n}" data-total-job-results="{n}" data-total-pages="1" data-current-page="1">'
        ing = head.format(n=1) + '<li class="search-results-item"><a href="/en/job/new-york/summer-analyst/3121/464" data-job-id="464"><h2 class="t">Summer Analyst &amp; Intern</h2></a><span class="job-location">New York, United States</span></li></section>'
        src = {'host': 'careers.ing.com', 'results': '/en/search-jobs/results', 'query': 'CurrentPage={page}&Keywords={kw}'}
        rows = read('radancy', {'/search-jobs/results': page(ing)}, **src)
        self.assertEqual((rows[0]['role'], rows[0]['location'], rows[0]['url']), ('Summer Analyst & Intern', 'New York, United States', 'https://careers.ing.com/en/job/new-york/summer-analyst/3121/464'))
        barclays = head.format(n=2) + ('<div class="list-item"><a href="/job/houston/banking-summer-2027-houston/13015/1001" class="headline-3" data-job-id="1001"><strong>Banking Summer 2027 Houston</strong></a>'
                                       '<div class="job-location">\nHouston, United States</div></div>'
                                       '<div class="list-item"><a href="/job/london/banking-summer-2027-london/13015/1002" class="headline-3" data-job-id="1002"><strong>Banking Summer 2027 London</strong></a>'
                                       '<div class="job-location">London, United Kingdom</div></div></section>')
        rows = read('radancy', {'/search-jobs/results': page(barclays)}, host='search.jobs.barclays', results='/search-jobs/results', query='p={page}&k={kw}', cities=['houston', 'new-york'])
        self.assertEqual([(r['role'], r['location']) for r in rows], [('Banking Summer 2027 Houston', 'Houston, United States')])
        citizens = head.format(n=1) + ('<ul><li class=""><a href="/job/boston/ib-summer-analyst/288/1003" data-job-id="1003"><h2>IB Summer Analyst</h2>'
                                       '<span class="job-info job-location loc">Boston,  Massachusetts</span></a></li></ul></section>')
        rows = read('radancy', {'/search-jobs/results': page(citizens)}, host='jobs.citizensbank.com', results='/search-jobs/results', query='p={page}&k={kw}')
        self.assertEqual((rows[0]['role'], rows[0]['location']), ('IB Summer Analyst', 'Boston, Massachusetts'))
        with self.assertRaises(tf.FeedError):  # The count says 3, the page lists 1.
            read('radancy', {'/search-jobs/results': page(head.format(n=3) + ing.split('</section>')[0].split('>', 1)[1] + '</section>')}, **src)

    def test_phenom_widgets(self):
        job = {'title': 'Investment Banking Analyst, Technology', 'jobSeqNo': 'BOMOGLOBALR260022435EXTERNALENUS', 'postedDate': '2026-09-30T00:00:00.000+0000',
               'cityStateCountry': 'San Francisco, California, United States of America'}
        fake = Fake({'/widgets': {'refineSearch': {'status': 200, 'hits': 1, 'totalHits': 1, 'data': {'jobs': [job]}}}})
        rows = tf.ADAPTERS['phenom']({'host': 'jobs.bmo.com', 'lang': 'en_us', 'country': 'us', 'page': 'us/en', 'facets': {'category': ['Capital Market Sales & Service']}}, fake)
        self.assertEqual((rows[0]['url'], rows[0]['posted']), ('https://jobs.bmo.com/us/en/job/BOMOGLOBALR260022435EXTERNALENUS/Investment-Banking-Analyst-Technology', '2026-09-30'))
        self.assertEqual(fake.requests[0][1]['selected_fields'], {'category': ['Capital Market Sales & Service']})

    def test_bamboohr_adp_ukg_and_jtable(self):
        bamboo = {'meta': {'totalCount': 1}, 'result': [{'id': '167', 'jobOpeningName': '2027 U.S. Analyst Program', 'location': {'city': 'San Francisco', 'state': 'California'}}]}
        rows = read('bamboohr', {'/careers/list': bamboo}, host='eastdilsecured.bamboohr.com')
        self.assertEqual((rows[0]['url'], rows[0]['location']), ('https://eastdilsecured.bamboohr.com/careers/167', 'San Francisco, California'))
        adp = {'meta': {'totalNumber': 1}, 'jobRequisitions': [{'itemID': '9201079825285_1', 'requisitionTitle': 'Summer Analyst', 'postDate': '2026-10-20T02:24:00',
                                                               'customFieldGroup': {'stringFields': [{'nameCode': {'codeValue': 'ExternalJobID'}, 'stringValue': '554255'}]}}]}
        rows = read('adp', {'/job-requisitions': adp}, cid='cf46812f')
        self.assertTrue(rows[0]['url'].endswith('jobId=554255&lang=en_US'))  # ADP links take the external id, not the itemID.
        self.assertEqual(rows[0]['posted'], '2026-10-20')
        ukg = {'totalCount': 1, 'opportunities': [{'Id': '2909bbfe', 'Title': 'Summer Intern 2027 - Capital Markets (Rotational)', 'PostedDate': '2026-10-05T15:00:00.000Z',
                                                  'Locations': [{'Address': {'City': 'Chicago', 'State': {'Code': 'IL'}, 'Country': {'Name': 'United States'}}}]}]}
        rows = read('ukg', {'/LoadSearchResults': ukg}, host='recruiting2.ultipro.com', tenant='MES1003MFAC', board='6945')
        self.assertEqual((rows[0]['url'], rows[0]['location'], rows[0]['posted']), ('https://recruiting2.ultipro.com/MES1003MFAC/JobBoard/6945/OpportunityDetail?opportunityId=2909bbfe', 'Chicago, IL, United States', '2026-10-05'))
        record = {'ID': 'f07f9c8c', 'Title': '<span>Summer 2027 Capital Markets Internship</span>', 'CityStateDataAbbrev': '<span>Atlanta, GA</span><span>Austin, TX</span>',
                  'PostedDateRaw': '2026-10-28T00:00:00', 'ExpirationDate': None}
        double = json.dumps(json.dumps({'Result': 'OK', 'Records': [record], 'TotalRecordCount': 1}))  # A JSON string holding JSON.
        rows = read('jtable', {'/Search/SearchResults': double}, host='huntington-careers.com', family='07eb')
        self.assertEqual((rows[0]['role'], rows[0]['location'], rows[0]['url']), ('Summer 2027 Capital Markets Internship', 'Atlanta, GA Austin, TX', 'https://huntington-careers.com/search/jobdetails/summer-2027-capital-markets-internship/f07f9c8c'))

    def test_ats_ondemand_html_table(self):
        html = ('<html><table id="psjobstable"><thead><tr class="list_pereless"><th>Job Title</th></tr></thead><tbody>'
                '<tr><td><a href="index.cfm?fuseaction=512079.viewjobdetail&CID=512079&JID=915443" title="Investment Banking Summer Analyst 2027" class="joblink">Investment Banking Summer Analyst 2027 <i></i></a></td>'
                '<td class="list_pereless">Investment Banking</td><td class="list_pereless">New York / NY </td><td class="list_pereless">ib</td></tr></tbody></table></html>')
        rows = read('atsondemand', {'atsondemand.com': html}, host='wedbush.atsondemand.com', cid='512079')
        self.assertEqual((rows[0]['role'], rows[0]['location'], rows[0]['key']), ('Investment Banking Summer Analyst 2027', 'New York / NY', '915443'))
        with self.assertRaises(tf.FeedError):
            read('atsondemand', {'atsondemand.com': '<html>moved</html>'}, host='wedbush.atsondemand.com', cid='512079')

    def test_clearcompany_and_natixis(self):
        pages = [{'totalCount': 3, 'results': [{'id': 'a', 'positionTitle': 'Summer Analyst 2027', 'location': 'New York NY', 'postedDate': '2026-10-28T00:00:00', 'applyLink': 'https://opco.clearcompany.com/careers/jobs/a/apply?source=CJB-0'},
                                                  {'id': 'b', 'positionTitle': 'Analyst 2027', 'location': 'Dallas TX', 'postedDate': None, 'applyLink': 'https://opco.clearcompany.com/careers/jobs/b/'}]},
                 {'totalCount': 3, 'results': [{'id': 'c', 'positionTitle': 'Intern 2027', 'location': 'Baltimore MD', 'postedDate': None, 'applyLink': 'https://opco.clearcompany.com/careers/jobs/c/'}]}]
        rows = read('clearcompany', {'/v1/site': lambda url, body: pages[int(re.search(r'pageIndex=(\d+)', url)[1])]}, site='site')
        self.assertEqual([r['key'] for r in rows], ['a', 'b', 'c'])
        self.assertEqual(rows[0]['url'], 'https://opco.clearcompany.com/careers/jobs/a/')
        natixis = {'code': 'all_good', 'data': {'status': 200, 'total': 1, 'items': [{'post_id': '20573', 'title': 'Summer Analyst &amp; Intern', 'date': '2026-10-14',
                                                                                'link': {'url': '/en/job/summer-analyst'}, 'localisation': 'New York'}]}}
        rows = read('natixis', {'/search/jobs': natixis}, host='recrutement.natixis.com', place='united-states-en-en')
        self.assertEqual((rows[0]['role'], rows[0]['url'], rows[0]['posted']), ('Summer Analyst & Intern', 'https://recrutement.natixis.com/en/job/summer-analyst', '2026-10-14'))

    def test_goldman_graphql_keeps_only_posted_roles(self):
        item = {'roleId': '183732_GS_CAMPUS', 'jobTitle': '2027 | Americas | Chicago | Investment Banking | Summer Associate', 'locations': [{'city': 'Chicago', 'country': 'United States'}],
                'status': 'POSTED', 'division': 'Global Banking & Markets', 'externalSource': {'sourceId': '183732'}}
        closed = {**item, 'roleId': 'x', 'status': 'CLOSED', 'externalSource': {'sourceId': '1'}}
        fake = Fake({'/graphql': {'data': {'roleSearch': {'totalCount': 2, 'items': [item, closed]}}}})
        rows = tf.ADAPTERS['goldman']({'experiences': ['CAMPUS']}, fake)
        self.assertEqual([(r['url'], r['location']) for r in rows], [('https://higher.gs.com/roles/183732', 'Chicago, United States')])
        self.assertEqual(fake.requests[0][1]['variables']['searchQueryInput']['experiences'], ['CAMPUS'])
        with self.assertRaises(tf.FeedError):
            read('goldman', {'/graphql': {'errors': [{'message': 'x'}]}}, experiences=['CAMPUS'])

    def test_morgan_stanley_programs_and_early_insight_events(self):
        programs = {'status': '200', 'totalResults': '1', 'resultSet': [{'jobTitle': '2027 Investment Banking Summer Associate Program (New York)', 'jobNumber': '21837',
                                                                          'location': 'New York, United States of America', 'applicationDate': 'Oct 30, 2026', 'url': 'https://morganstanley.tal.net/vx/candidate/so/pm/1/pl/1/opp/'}]}
        rows = read('morganstanley', {'resultset.json': programs})
        self.assertEqual((rows[0]['url'], rows[0]['deadline']), ('https://morganstanley.tal.net/vx/candidate/so/pm/1/pl/1/opp/21837', '2026-10-30'))
        events = {'status': '200', 'totalResults': '1', 'eventResults': [{'eventId': '22166', 'eventTitle': 'Morgan Stanley 2026 Early Insights Program', 'eventCountry': 'United States of America'}]}
        rows = read('morganstanley', {'eventdetails.json': events}, kind='events')
        self.assertEqual(rows[0]['url'], 'https://morganstanley.tal.net/vx/candidate/so/pm/1/pl/2/opp/22166')
        with self.assertRaises(tf.FeedError):  # The count and the list disagree.
            read('morganstanley', {'resultset.json': {**programs, 'totalResults': '5'}})

    def test_bank_of_america_keeps_us_rows_and_the_apply_by_date(self):
        us = {'postingTitle': 'Global Investment Banking Summer Associate Program - 2027', 'jobRequisitionId': '13930', 'city': 'Chicago', 'state': 'Illinois', 'country': 'United States',
              'jcrURL': '/en-us/students/job-detail/13930/global-investment-banking-summer-associate-program-2027-multiple-locations', 'postedDate': '09/01/2026', 'applyByDate': 'Dec 01, 2026'}
        abroad = {**us, 'jobRequisitionId': '15196', 'country': 'France', 'city': 'Paris', 'state': ''}
        rows = read('bankofamerica', {'campusjobssearchservlet': {'totalMatches': 2, 'jobsList': [us, abroad]}})
        self.assertEqual([(r['key'], r['posted'], r['deadline'], r['location']) for r in rows], [('13930', '2026-09-01', '2026-12-01', 'Chicago, Illinois, United States')])

    def test_deutsche_bank_graduate_search(self):
        item = {'MatchedObjectId': '75960', 'MatchedObjectDescriptor': {'PositionTitle': 'Deutsche Bank Summer Associate Program – Investment Bank &amp; Capital Markets – New York 2027',
                                                                         'PositionURI': 'https://db.recsolu.com/external/requisitions/5Ew4', 'PositionLocation': [{'CityName': 'New York', 'CountryName': 'Vereinigte Staaten von Amerika'}],
                                                                         'PublicationStartDate': '2026-09-30'}}
        rows = read('deutschebank', {'graduatesearch': {'SearchResult': {'SearchResultCountAll': 1, 'SearchResultItems': [item]}}})
        self.assertEqual((rows[0]['role'], rows[0]['location'], rows[0]['posted']), ('Deutsche Bank Summer Associate Program – Investment Bank & Capital Markets – New York 2027', 'New York, United States', '2026-09-30'))


class FetchingTests(unittest.TestCase):
    def test_a_redirect_off_the_boards_host_is_refused(self):
        handler = tf.SameHost()
        request = tf.Request('https://a.example/x')
        with self.assertRaises(tf.FeedError):
            handler.redirect_request(request, None, 302, 'Found', {}, 'https://b.example/y')
        with self.assertRaises(tf.FeedError):
            handler.redirect_request(request, None, 302, 'Found', {}, 'http://a.example/y')

    def test_only_https_a_capped_size_and_a_deadline(self):
        client = tf.Client(tf.time.monotonic() + 30)
        with self.assertRaises(tf.FeedError):
            client.raw('http://a.example/x')
        class Response:
            def __init__(self, size):
                self.left = size
            def read(self, n):
                n = min(n, self.left)
                self.left -= n
                return b'x' * n
            def __enter__(self):
                return self
            def __exit__(self, *_):
                return False
        with mock.patch.object(tf.OPENER, 'open', return_value=Response(tf.MAX_BODY + 1)):
            with self.assertRaises(tf.FeedError):
                client.raw('https://a.example/x')
        with mock.patch.object(tf.OPENER, 'open', return_value=Response(10)):
            self.assertEqual(client.raw('https://a.example/x'), b'x' * 10)
        with self.assertRaises(tf.FeedError):
            tf.Client(tf.time.monotonic() - 1).raw('https://a.example/x')


def lever_source(name='raine', **extra):
    return {'id': f'{name}-jobs', 'firm': 'Raine Group', 'careers': 'https://jobs.lever.co/raine/', 'provider': 'lever', 'board': name, **extra}


def lever_post(ident, title, location='New York', **extra):
    return {'id': ident, 'text': title, 'hostedUrl': f'https://jobs.lever.co/raine/{ident}', 'categories': {'location': location}, 'createdAt': 1789501995000, **extra}


class CollectTests(unittest.TestCase):
    def test_only_campus_titles_with_ids_and_links_on_the_boards_host_are_kept(self):
        fake = Fake({'/postings/raine': [lever_post('a', '2028 Summer Analyst (New York)'), lever_post('b', 'Vice President, Capital Markets')]})
        jobs = tf.collect(lever_source(), fake)
        self.assertEqual([j['role'] for j in jobs], ['2028 Summer Analyst (New York)'])
        self.assertRegex(jobs[0]['id'], r'^[0-9a-f]{24}$')
        self.assertEqual(jobs[0]['id'], tf.sha256(b'raine-jobs:a').hexdigest()[:24])
        offsite = lever_post('c', '2028 Summer Analyst (Boston)', hostedUrl='https://evil.example/c')
        with self.assertRaises(tf.FeedError):
            tf.collect(lever_source(), Fake({'/postings/raine': [offsite]}))
        plain = lever_post('c', '2028 Summer Analyst (Boston)', hostedUrl='http://jobs.lever.co/raine/c')
        with self.assertRaises(tf.FeedError):
            tf.collect(lever_source(), Fake({'/postings/raine': [plain]}))


class TrackerTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.directory = folder.name
        self.now = NOW
        self.posts = [lever_post('a', '2028 Summer Analyst (New York)'), lever_post('b', '2027 Full Time Analyst (Chicago)')]
        self.broken = set()

    def serve(self, url, body):
        board = url.split('/postings/')[1].split('?')[0]
        if board in self.broken:
            raise OSError('down')
        return self.posts

    def tracker(self, sources=None, **extra):
        sources = sources or [lever_source()]
        fake = Fake({'/postings/': self.serve})
        return tf.Tracker(sources=sources, directory=self.directory, client=lambda deadline: fake, clock=lambda: self.now, autostart=False, **extra)

    def jobs(self, tracker):
        return {j['role']: j for j in json.loads(tracker.response())['jobs']}

    def test_the_response_has_the_shape_the_app_reads(self):
        tracker = self.tracker()
        self.assertEqual(tracker.refresh(), 1)
        body = json.loads(tracker.response())
        self.assertEqual(body['sources'], [{'id': 'raine-jobs', 'company': 'Raine Group', 'firmType': 'ib', 'coverage': 'live', 'url': 'https://jobs.lever.co/raine/',
                                            'updatedAt': int(NOW), 'error': '', 'stale': False}])
        job = self.jobs(tracker)['2028 Summer Analyst (New York)']
        self.assertEqual(set(job), {'id', 'company', 'firmType', 'role', 'location', 'posted', 'url', 'closes', 'closed'})
        self.assertEqual((job['company'], job['firmType'], job['posted'], job['closes'], job['closed']), ('Raine Group', 'ib', '2026-09-15', '', False))
        self.assertRegex(job['id'], r'^[0-9a-f]{24}$')

    def test_a_request_never_waits_for_a_refresh(self):
        tracker = self.tracker()
        body = json.loads(tracker.response())  # Nothing read yet: sources listed, no jobs.
        self.assertEqual((body['jobs'], body['sources'][0]['updatedAt'], body['sources'][0]['stale'], body['sources'][0]['error']), ([], 0, True, ''))

    def test_a_posting_closes_only_after_a_good_refresh_without_it(self):
        tracker = self.tracker()
        tracker.refresh()
        self.posts = [self.posts[0]]
        self.now += 3 * 3600 + 60
        self.broken.add('raine')  # The board is down: nothing may close.
        tracker.refresh()
        jobs = self.jobs(tracker)
        self.assertFalse(jobs['2027 Full Time Analyst (Chicago)']['closed'])
        self.assertEqual(json.loads(tracker.response())['sources'][0]['error'], '')  # The data is still fresh enough.
        self.now += 2 * DAY
        self.broken.clear()
        tracker.refresh()  # Back up, and the posting is gone.
        job = self.jobs(tracker)['2027 Full Time Analyst (Chicago)']
        self.assertEqual((job['closed'], job['closes']), (True, '2026-10-31'))
        self.assertFalse(self.jobs(tracker)['2028 Summer Analyst (New York)']['closed'])

    def test_a_closed_posting_says_the_day_it_came_down_even_with_a_later_deadline(self):
        tracker = self.tracker()
        self.posts = [lever_post('a', '2028 Summer Analyst (New York)')]
        tracker.refresh()
        with tracker.lock:
            tracker.state['jobs'][next(iter(tracker.state['jobs']))]['deadline'] = '2026-12-01'
            tracker.body = None
        self.assertEqual(self.jobs(tracker)['2028 Summer Analyst (New York)']['closes'], '2026-12-01')
        self.posts = [lever_post('b', '2027 Full Time Analyst (Chicago)')]
        self.now += 4 * 3600
        tracker.refresh()
        job = self.jobs(tracker)['2028 Summer Analyst (New York)']
        self.assertEqual((job['closed'], job['closes']), (True, '2026-10-29'))

    def test_an_empty_board_reply_keeps_its_postings(self):
        tracker = self.tracker()
        tracker.refresh()
        self.posts = []
        self.now += 4 * 3600
        tracker.refresh()
        self.assertEqual(len(self.jobs(tracker)), 2)
        self.assertFalse(any(j['closed'] for j in self.jobs(tracker).values()))
        self.assertEqual(tracker.state['sources']['raine-jobs']['fails'], 1)

    def test_a_board_empty_on_three_reads_in_a_row_closes_its_postings(self):
        tracker = self.tracker()
        tracker.refresh()
        self.posts = []
        for _ in range(3):
            self.now += 4 * 3600
            tracker.refresh()
        self.assertTrue(all(j['closed'] for j in self.jobs(tracker).values()))
        self.assertEqual(tracker.state['sources']['raine-jobs']['fails'], 0)

    def test_a_failing_board_keeps_its_postings_reports_the_error_and_backs_off(self):
        tracker = self.tracker()
        tracker.refresh()
        self.broken.add('raine')
        waits = []
        for _ in range(7):
            self.now += 3 * 3600 + 1 if not waits else waits[-1] + 1
            self.assertEqual(tracker.refresh(), 1)
            waits.append(tracker.state['sources']['raine-jobs']['next'] - self.now)
        self.assertEqual(waits, [300, 600, 1200, 2400, 4800, 7200, 7200])
        self.assertEqual(tracker.refresh(), 0)  # Not due until the wait is over.
        self.assertEqual(len(self.jobs(tracker)), 2)
        source = json.loads(tracker.response())['sources'][0]
        self.assertEqual((source['error'], source['stale']), (tf.ERROR, True))
        self.assertFalse(any(j['closed'] for j in self.jobs(tracker).values()))

    def test_a_board_is_read_again_only_after_three_hours(self):
        tracker = self.tracker()
        self.assertEqual(tracker.refresh(), 1)
        self.now += 3 * 3600 - 60
        self.assertEqual(tracker.refresh(), 0)
        self.now += 120
        self.assertEqual(tracker.refresh(), 1)

    def test_the_same_posting_on_two_boards_of_a_bank_is_one_and_stays_until_both_drop_it(self):
        sources = [lever_source('raine'), lever_source('raine2', id='raine-second')]
        tracker = self.tracker(sources)
        other = lever_post('z', '2028 Summer Analyst (New York)', location='New York, NY, United States')  # Same title, another link and wording.
        other['hostedUrl'] = 'https://jobs.lever.co/raine/z'
        fake = Fake({'/postings/raine2': [other], '/postings/raine?': self.posts})
        tracker.client = lambda deadline: fake
        tracker.refresh()
        jobs = self.jobs(tracker)
        self.assertEqual(len(jobs), 2)  # Not three.
        self.assertEqual(sorted(tracker.state['jobs'][next(j['id'] for j in json.loads(tracker.response())['jobs'] if j['role'].startswith('2028'))]['src']), ['raine-jobs', 'raine-second'])
        # The first board drops it; the second still lists it, so it stays open.
        fake.routes['/postings/raine?'] = [self.posts[1]]
        self.now += 4 * 3600
        tracker.refresh()
        self.assertFalse(self.jobs(tracker)['2028 Summer Analyst (New York)']['closed'])
        fake.routes['/postings/raine2'] = [lever_post('y', '2029 Summer Analyst (Boston)')]  # (an empty reply closes nothing)
        self.now += 4 * 3600
        tracker.refresh()
        self.assertTrue(self.jobs(tracker)['2028 Summer Analyst (New York)']['closed'])

    def test_two_postings_with_one_title_in_different_cities_stay_two(self):
        self.posts = [lever_post('a', 'Summer Analyst 2027', 'Chicago'), lever_post('b', 'Summer Analyst 2027', 'Charlotte')]
        tracker = self.tracker()
        tracker.refresh()
        self.assertEqual(len(json.loads(tracker.response())['jobs']), 2)

    def test_one_title_in_two_cities_of_one_state_stays_two(self):
        self.posts = [lever_post('a', 'Summer Analyst 2027', 'Charlotte, North Carolina'), lever_post('b', 'Summer Analyst 2027', 'Raleigh, North Carolina'),
                      lever_post('c', 'Summer Analyst 2028', 'New York, NY'), lever_post('d', 'Summer Analyst 2028', 'New Jersey')]
        tracker = self.tracker()
        tracker.refresh()
        self.assertEqual(len(json.loads(tracker.response())['jobs']), 4)
        self.assertTrue(tf.same_place('US-NY-New York', 'New York, NY, United States'))

    def test_a_state_spelled_like_a_city_does_not_merge_two_cities(self):
        self.posts = [lever_post('a', 'Summer Analyst 2028', 'New York, NY'), lever_post('b', 'Summer Analyst 2028', 'Albany, New York')]
        tracker = self.tracker()
        tracker.refresh()
        self.assertEqual(len(json.loads(tracker.response())['jobs']), 2)
        self.assertFalse(tf.same_place('Portland, OR', 'Portland, ME'))

    def test_new_york_or_washington_alone_is_the_city_not_the_state(self):
        for other in ('New York, NY', 'New York, New York', 'NEW YORK, New York, United States'):
            self.assertTrue(tf.same_place('New York', other))
        for other in ('Albany, NY', 'Buffalo, New York'):
            self.assertFalse(tf.same_place('New York', other))
        self.assertTrue(tf.same_place('Washington', 'Washington, DC'))
        self.assertFalse(tf.same_place('Washington', 'Seattle, WA'))
        self.assertTrue(tf.same_place('Texas', 'Austin, TX'))  # Other states alone still match any city in them.

    def test_one_city_with_its_state_spelled_two_ways_is_one_place(self):
        self.posts = [lever_post('a', 'Summer Analyst 2028', 'New York, NY'), lever_post('b', 'Summer Analyst 2028', 'New York, New York')]
        tracker = self.tracker()
        tracker.refresh()
        self.assertEqual(len(json.loads(tracker.response())['jobs']), 1)
        self.assertTrue(tf.same_place('Charlotte, North Carolina', 'Charlotte, NC, United States'))
        self.assertTrue(tf.same_place('New Jersey', 'Jersey City, NJ'))

    def test_a_reread_never_blanks_a_kept_date(self):
        tracker = self.tracker()
        tracker.refresh()
        self.posts = [lever_post('a', '2028 Summer Analyst (New York)', createdAt=None), self.posts[1]]
        self.now += 4 * 3600
        tracker.refresh()
        self.assertEqual(self.jobs(tracker)['2028 Summer Analyst (New York)']['posted'], '2026-09-15')

    def test_a_closed_posting_back_on_another_board_takes_its_new_link(self):
        tracker = self.tracker([lever_source('raine'), lever_source('raine2', id='raine-second')])
        fake = Fake({'/postings/raine2': [lever_post('y', '2029 Summer Analyst (Boston)')], '/postings/raine?': self.posts})
        tracker.client = lambda deadline: fake
        tracker.refresh()
        fake.routes['/postings/raine?'] = [self.posts[1]]  # The first board takes it down.
        self.now += 4 * 3600
        tracker.refresh()
        self.assertTrue(self.jobs(tracker)['2028 Summer Analyst (New York)']['closed'])
        back = lever_post('z', '2028 Summer Analyst (New York)', location='New York, NY')
        fake.routes['/postings/raine2'] = [back, lever_post('y', '2029 Summer Analyst (Boston)')]
        self.now += 4 * 3600
        tracker.refresh()
        job = self.jobs(tracker)['2028 Summer Analyst (New York)']
        self.assertEqual((job['closed'], job['url'], len(self.jobs(tracker))), (False, 'https://jobs.lever.co/raine/z', 3))

    def test_a_posting_open_on_two_boards_keeps_one_link_across_refreshes(self):
        tracker = self.tracker([lever_source('raine'), lever_source('raine2', id='raine-second')])
        twin = lever_post('w', '2028 Summer Analyst (New York)', location='New York, NY')
        fake = Fake({'/postings/raine2': [twin], '/postings/raine?': self.posts})
        tracker.client = lambda deadline: fake
        links = []
        for _ in range(3):
            tracker.refresh()
            links.append(self.jobs(tracker)['2028 Summer Analyst (New York)']['url'])
            self.now += 4 * 3600
        self.assertEqual(len(set(links)), 1, links)

    def test_a_mirror_stands_in_for_its_failed_board_in_the_status_and_in_closing(self):
        sources = [lever_source('raine'), lever_source('raine2', id='raine-mirror', mirror='raine-jobs')]
        tracker = self.tracker(sources)
        fake = Fake({'/postings/raine2': self.posts, '/postings/raine?': self.posts})
        tracker.client = lambda deadline: fake
        tracker.refresh()
        # The primary fails for good; the mirror stays up and no longer lists one posting.
        def down(url, body):
            raise OSError('down')
        fake.routes['/postings/raine?'] = down
        fake.routes['/postings/raine2'] = [self.posts[0]]
        self.now += 4 * 3600
        tracker.refresh()
        body = json.loads(tracker.response())
        self.assertEqual([(s['error'], s['updatedAt']) for s in body['sources']], [('', int(self.now)), ('', int(self.now))])
        self.assertTrue({j['role']: j for j in body['jobs']}['2027 Full Time Analyst (Chicago)']['closed'])

    def test_closed_postings_are_kept_400_days(self):
        tracker = self.tracker()
        tracker.refresh()
        self.posts = [lever_post('c', '2029 Summer Analyst (Boston)')]
        self.now += 4 * 3600
        tracker.refresh()
        self.now += 399 * DAY
        tracker.refresh()
        self.assertEqual(len(self.jobs(tracker)), 3)
        self.now += 2 * DAY
        tracker.refresh()
        self.assertEqual(set(self.jobs(tracker)), {'2029 Summer Analyst (Boston)'})

    def test_the_history_survives_a_restart_and_serves_at_once(self):
        tracker = self.tracker()
        tracker.refresh()
        self.posts = [self.posts[0]]
        self.now += 4 * 3600
        tracker.refresh()
        before = tracker.response()
        self.assertTrue((Path(self.directory) / 'tracker.json').exists())
        restarted = self.tracker()
        self.assertEqual(restarted.response(), before)  # No refresh yet: what the last run knew.
        self.assertEqual(restarted.refresh(), 0)  # And the schedule carries on where it was.

    def test_a_damaged_history_is_ignored_and_a_removed_bank_is_dropped(self):
        Path(self.directory, 'tracker.json').write_text('{not json')
        tracker = self.tracker()
        self.assertEqual(json.loads(tracker.response())['jobs'], [])
        tracker.refresh()
        gone = self.tracker([lever_source('other', id='other-jobs', firm='Another Bank')])
        self.assertEqual(json.loads(gone.response())['jobs'], [])

    def test_the_first_request_starts_one_background_refresh(self):
        tracker = tf.Tracker(sources=[lever_source()], directory=self.directory, client=lambda deadline: Fake({}))
        with mock.patch.object(tf.Tracker, 'run') as run:
            tracker.response()
            tracker.response()
            tracker.thread.join(2)
        self.assertEqual(run.call_count, 1)

    def test_the_flags_follow_the_clock_even_when_nothing_is_read(self):
        tracker = self.tracker()
        tracker.refresh()
        self.assertFalse(json.loads(tracker.response())['sources'][0]['stale'])
        self.now += 7 * 3600  # Two missed rounds, and no refresh ran to say so.
        self.assertTrue(json.loads(tracker.response())['sources'][0]['stale'])

    def test_the_cap_keeps_open_postings_first(self):
        tracker = self.tracker()
        with mock.patch.object(tf, 'MAX_JOBS', 1):
            tracker.refresh()
            self.assertEqual(len(json.loads(tracker.response())['jobs']), 1)


class RegistryTests(unittest.TestCase):
    REQUIRED = {'workday': ('host', 'tenant', 'site'), 'greenhouse': ('board',), 'lever': ('board',), 'ashby': ('board',), 'oracle': ('host', 'site'),
                'oleeo': ('feed',), 'rss': ('feed',), 'eightfold': ('host', 'domain'), 'radancy': ('host', 'results', 'query'), 'phenom': ('host', 'lang', 'country', 'page'),
                'bamboohr': ('host',), 'adp': ('cid',), 'ukg': ('host', 'tenant', 'board'), 'jtable': ('host', 'family'), 'atsondemand': ('host', 'cid'),
                'clearcompany': ('site',), 'natixis': ('host', 'place'), 'goldman': ('experiences',), 'morganstanley': (), 'bankofamerica': (), 'deutschebank': ()}

    def test_the_shipped_registry_is_complete_and_names_listed_banks(self):
        sources = tf.load_sources()
        self.assertGreater(len(sources), 50)
        self.assertEqual(set(self.REQUIRED), set(tf.ADAPTERS))
        for s in sources:
            for key in self.REQUIRED[s['provider']]:
                self.assertIn(key, s, s['id'])
            for pattern in (s.get('keep'), s.get('drop'), s.get('strip')):
                if pattern:
                    re.compile(pattern)
            for key in ('feed', 'careers'):
                if key in s:
                    self.assertTrue(s[key].startswith('https://'), s['id'])
            self.assertIn(s.get('scope', 'ib'), {'ib', 'early'})
        firms = Path(__file__).resolve().parent.parent / 'src' / 'data' / 'firms.ts'
        if firms.exists():
            listed = set(re.findall(r"^\s+'([^']+)',$", firms.read_text().split('export const FIRM_GROUPS')[1].split('as const')[0], re.M))
            self.assertEqual({s['firm'] for s in sources} - listed, set())

    def test_a_broken_registry_is_refused(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = Path(folder.name, 's.json')
        for entries in ([{'id': 'a-b', 'firm': 'X', 'careers': 'https://x.example', 'provider': 'nope'}],
                        [{'id': 'a-b', 'firm': 'X', 'careers': 'http://x.example', 'provider': 'lever'}],
                        [lever_source(mirror='missing')],
                        [lever_source(), lever_source()]):
            path.write_text(json.dumps(entries))
            with self.assertRaises(ValueError):
                tf.load_sources(path)

    def test_where_the_history_lives(self):
        self.assertEqual(tf.state_directory({'WSP_TRACKER_DIR': '/data/t'}), Path('/data/t'))
        self.assertEqual(tf.state_directory({'WSP_PUBLIC_ORIGIN': 'https://x.example'}), Path('/tmp/wsp-tracker'))
        self.assertEqual(tf.state_directory({'RENDER_EXTERNAL_URL': 'https://x.example'}), Path('/tmp/wsp-tracker'))
        self.assertEqual(tf.state_directory({}), Path(tf.__file__).resolve().parent.parent / '.private' / 'tracker')


class EndpointTests(unittest.TestCase):
    def get(self, server, method='GET', path='/api/tracker', headers=None):
        connection = HTTPConnection('127.0.0.1', server.server_port, timeout=5)
        try:
            connection.request(method, path, headers={'Host': 'career.example', 'Origin': 'https://career.example', **(headers or {})})
            response = connection.getresponse()
            return response.status, dict(response.getheaders()), response.read()
        finally:
            connection.close()

    def test_the_gateway_serves_the_feed_to_anyone_and_nothing_else_on_that_path(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        posts = [lever_post('a', '2028 Summer Analyst (New York)')]
        tracker = tf.Tracker(sources=[lever_source()], directory=folder.name, client=lambda deadline: Fake({'/postings/': posts}), autostart=False)
        tracker.refresh()
        with mock.patch.object(tf, 'TRACKER', tracker), listener() as server:
            status, headers, body = self.get(server)
            self.assertEqual(status, 200)
            self.assertEqual(headers['Content-Type'], 'application/json')
            self.assertEqual(headers['Cache-Control'], 'private, no-cache')  # Kept by the browser, checked on every use.
            self.assertEqual(headers['Vary'], 'Accept-Encoding')
            self.assertNotIn('Content-Encoding', headers)
            data = json.loads(body)
            self.assertEqual(set(data), {'sources', 'jobs'})
            self.assertEqual(data['jobs'][0]['role'], '2028 Summer Analyst (New York)')
            self.assertEqual(data['sources'][0]['company'], 'Raine Group')
            self.assertEqual(self.get(server, 'HEAD')[0], 200)
            self.assertEqual(self.get(server, 'POST')[0], 405)
            self.assertEqual(self.get(server, 'GET', '/api/tracker', {'Origin': 'https://other.example'})[0], 403)  # Same-origin rules still apply.

    def test_the_feed_is_gzipped_on_request_and_not_sent_again_until_a_board_changes(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        posts = [lever_post('a', '2028 Summer Analyst (New York)')]
        now = [1_800_000_000]
        tracker = tf.Tracker(sources=[lever_source()], directory=folder.name, client=lambda deadline: Fake({'/postings/': posts}),
                             clock=lambda: now[0], autostart=False)
        tracker.refresh()
        with mock.patch.object(tf, 'TRACKER', tracker), listener() as server:
            plain = self.get(server)
            status, headers, body = self.get(server, headers={'Accept-Encoding': 'br, gzip'})
            self.assertEqual((status, headers['Content-Encoding'], headers['Vary']), (200, 'gzip', 'Accept-Encoding'))
            self.assertEqual(int(headers['Content-Length']), len(body))
            self.assertEqual(gzip.decompress(body), plain[2])
            self.assertNotEqual(headers['ETag'], plain[1]['ETag'])  # Two representations, two tags.
            self.assertEqual(self.get(server, headers={'Accept-Encoding': 'gzip;q=0'})[2], plain[2])
            for accept, tag in (('gzip', headers['ETag']), ('', plain[1]['ETag'])):
                status, again, nothing = self.get(server, headers={'Accept-Encoding': accept, 'If-None-Match': tag})
                self.assertEqual((status, nothing, again['ETag']), (304, b'', tag))
            self.assertEqual(self.get(server, headers={'If-None-Match': headers['ETag']})[0], 200)  # The other form's tag.
            now[0] += 120  # Rebuilt after a minute with nothing new: the same tag, and the same gzip object.
            packed = tracker.reply()
            self.assertEqual(self.get(server, headers={'If-None-Match': plain[1]['ETag']})[0], 304)
            self.assertIs(tracker.reply()[1], packed[1])
            posts.append(lever_post('b', '2028 Summer Analyst (Chicago)'))
            now[0] += tf.REFRESH
            tracker.refresh()
            status, headers, body = self.get(server, headers={'Accept-Encoding': 'gzip', 'If-None-Match': headers['ETag']})
            self.assertEqual(status, 200)
            self.assertEqual(len(json.loads(gzip.decompress(body))['jobs']), 2)


if __name__ == '__main__':
    unittest.main()
