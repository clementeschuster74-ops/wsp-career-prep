"""Delivery/startup regressions: synthetic children and loopback ephemeral listeners only."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from hashlib import sha256
from threading import Event
from unittest.mock import Mock, patch
import base64
import gzip
import json
import re
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

import server
from test_server import gateway, request, supervisor
from test_gateway_controls import listener, call


class HeaderTests(unittest.TestCase):
    def test_main_html_headers_theme_hash_and_conditional_responses(self):
        original = (server.PROJECT / 'dist/index.html').read_bytes()
        theme = re.search(rb'<script>(.*?)</script>', original, re.S)[1]
        expected_hash = "'sha256-" + base64.b64encode(sha256(theme).digest()).decode() + "'"
        with gateway() as port:
            for path in ('/', '/questions?topic=accounting', '/index.html'):
                status, headers, body = request(port, path)
                self.assertEqual((status, body), (200, original))
                # Enforced, not only reported: scripts run only from this origin or as the hashed theme script.
                policy = headers['Content-Security-Policy']
                self.assertEqual(policy.split('script-src ')[1].split(';')[0], f"'self' {expected_hash}")
                self.assertTrue(policy.startswith("default-src 'self';") and policy.endswith("; frame-ancestors 'self'"), policy)
                self.assertNotIn('Content-Security-Policy-Report-Only', headers)
                expected = {'X-Frame-Options':'SAMEORIGIN', 'Permissions-Policy':'microphone=(self)',
                            'Strict-Transport-Security':'max-age=31536000', 'X-Robots-Tag':'noindex'}
                for name, value in expected.items(): self.assertEqual(headers[name], value)
                self.assertNotIn('Cross-Origin-Opener-Policy', headers)
                self.assertEqual(headers['Server'], 'workspace')  # Not the Python version it runs on.
                for method, validators, code in [('HEAD', {}, 200), ('GET', {'If-None-Match':headers['ETag']}, 304)]:
                    status, subsequent, body = request(port, path, validators, method)
                    self.assertEqual((status, body), (code, b''))
                    for name in (*expected, 'Content-Security-Policy', 'ETag', 'Cache-Control'):
                        self.assertEqual(subsequent[name], headers[name])

    def test_text_files_go_gzip_coded_only_to_a_browser_that_accepts_it(self):
        original = (server.PROJECT / 'dist/index.html').read_bytes()
        # No Brotli copies here, as in a workspace whose build never made them: `br` is not offered.
        with TemporaryDirectory() as none, patch.object(server, 'BROTLI_DIR', Path(none)), \
                patch.object(server, 'COACH_FILES', Path(none)), gateway() as port:
            status, plain, body = request(port, '/')
            self.assertEqual((status, body, plain['Vary']), (200, original, 'Accept-Encoding'))
            self.assertNotIn('Content-Encoding', plain)
            for accepted in ('gzip', 'br;q=1.0, GZIP;q=0.8, *;q=0.1'):
                status, coded, body = request(port, '/', {'Accept-Encoding': accepted})
                self.assertEqual((status, gzip.decompress(body)), (200, original))
                self.assertEqual((coded['Content-Encoding'], coded['Vary'], coded['Content-Type'], int(coded['Content-Length'])),
                                 ('gzip', 'Accept-Encoding', 'text/html', len(body)))
                self.assertLess(len(body), len(original))
                # Each coding has its own ETag; every other header (the policies, nosniff, the preload) is the same.
                self.assertEqual(coded['ETag'], plain['ETag'][:-1] + '-gzip"')
                differs = {'ETag', 'Content-Length', 'Content-Encoding', 'Date', 'X-Request-Id'}
                self.assertEqual(*({k: v for k, v in headers.items() if k not in differs} for headers in (coded, plain)))
            for headers, expected in [({'If-None-Match': coded['ETag']}, 304), ({'If-None-Match': plain['ETag']}, 200)]:
                self.assertEqual(request(port, '/', {'Accept-Encoding': 'gzip', **headers})[0], expected)
            status, head, body = request(port, '/', {'Accept-Encoding': 'gzip'}, 'HEAD')
            self.assertEqual((status, body, head['Content-Length']), (200, b'', coded['Content-Length']))
            for refused in ('identity', 'gzip;q=0', 'gzip; q=0.0', 'gzip; q=0.0;x=1', 'br', ''):
                self.assertEqual(request(port, '/', {'Accept-Encoding': refused})[2], original, refused)
            # The Coach page keeps the policy read from its uncoded source; an image is never coded.
            status, coach, body = request(port, '/coach/', {'Accept-Encoding': 'gzip'})
            self.assertEqual(gzip.decompress(body), (server.PROJECT / 'coach/index.html').read_bytes())
            self.assertIn("frame-ancestors 'self'", coach['Content-Security-Policy'])
            image = request(port, '/favicon.png', {'Accept-Encoding': 'gzip'})[1]
            self.assertNotIn('Content-Encoding', image)
            self.assertNotIn('Vary', image)

    def test_a_file_goes_as_its_brotli_copy_only_when_the_build_made_one_for_what_it_holds_now(self):
        original = (server.PROJECT / 'dist/index.html').read_bytes()
        made = b'made by scripts/brotli-copies.mjs' * 8  # Sent as it is: the gateway never codes Brotli itself.
        with TemporaryDirectory() as copies, patch.object(server, 'BROTLI_DIR', Path(copies)), \
                patch.dict(server.BUILT_NAMES, clear=True), gateway() as port:
            copy = Path(copies, sha256(original).hexdigest() + '.br')
            copy.write_bytes(made)
            plain = request(port, '/')[1]
            for accepted in ('gzip, deflate, br, zstd', 'BR'):
                status, coded, body = request(port, '/', {'Accept-Encoding': accepted})
                self.assertEqual((status, body), (200, made))
                self.assertEqual((coded['Content-Encoding'], coded['Vary'], coded['Content-Type'], int(coded['Content-Length'])),
                                 ('br', 'Accept-Encoding', 'text/html', len(made)))
                self.assertEqual(coded['ETag'], plain['ETag'][:-1] + '-br"')
                differs = {'ETag', 'Content-Length', 'Content-Encoding', 'Date', 'X-Request-Id'}
                self.assertEqual(*({k: v for k, v in headers.items() if k not in differs} for headers in (coded, plain)))
            for headers, expected in [({'If-None-Match': coded['ETag']}, 304), ({'If-None-Match': plain['ETag']}, 200)]:
                self.assertEqual(request(port, '/', {'Accept-Encoding': 'br', **headers})[0], expected)
            # A browser that refuses br gets gzip or the file; an image has no copy to get.
            self.assertEqual(request(port, '/', {'Accept-Encoding': 'gzip, br;q=0'})[1]['Content-Encoding'], 'gzip')
            self.assertEqual(request(port, '/', {'Accept-Encoding': 'identity'})[2], original)
            self.assertNotIn('Content-Encoding', request(port, '/favicon.png', {'Accept-Encoding': 'br'})[1])
            # A copy is found by what the file holds: one made from other bytes is never sent for it.
            copy.rename(Path(copies, sha256(original + b' ').hexdigest() + '.br'))
            status, coded, body = request(port, '/', {'Accept-Encoding': 'gzip, br'})
            self.assertEqual((coded['Content-Encoding'], gzip.decompress(body)), ('gzip', original))
            self.assertEqual(request(port, '/', {'Accept-Encoding': 'br'})[2], original)

    def test_the_coach_page_goes_split_only_when_the_build_split_the_page_it_is_now(self):
        page = (server.PROJECT / 'coach/index.html').read_bytes()
        name = sha256(page).hexdigest() + '.html'
        script = b'<script type="module" src="/coach/files/0123456789abcdef.js"></script>'
        split = page[:8192] + script + b'<!-- the rest, split by scripts/split-coach.mjs -->'  # Its head holds its policy.
        font = b'wOF2 as scripts/split-coach.mjs wrote it'
        with TemporaryDirectory() as made, patch.object(server, 'COACH_FILES', Path(made)), \
                patch.object(server, 'BROTLI_DIR', Path(made)), patch.dict(server.BUILT_NAMES, clear=True), gateway() as port:
            whole = request(port, '/coach/')
            self.assertEqual(whole[2], page)
            # The stylesheet the page links last is named with it, to be asked for as the page arrives.
            self.assertIn(b'<link rel="stylesheet" href="/coach/embedded.css"></head>', page[-40000:])
            self.assertEqual(whole[1]['Link'], '</coach/embedded.css>; rel=preload; as=style')
            self.assertEqual(request(port, '/coach/', {'If-None-Match': whole[1]['ETag']})[1]['Link'], whole[1]['Link'])
            for path in ('/coach/embedded.js', '/coach/embedded.css'):
                self.assertNotIn('Link', request(port, path)[1])
            Path(made, name).write_bytes(split)
            Path(made, '0123456789abcdef.woff2').write_bytes(font)
            Path(made, '0123456789abcdef.js').write_bytes(b'var e=Object.create')
            status, headers, body = request(port, '/coach/')
            self.assertEqual((status, body), (200, split))
            self.assertEqual(headers['Content-Security-Policy'], whole[1]['Content-Security-Policy'])
            self.assertNotEqual(headers['ETag'], whole[1]['ETag'])
            # Its script, now a file, is named first: the app downloads it with the page (warmModules).
            self.assertEqual(headers['Link'], '</coach/files/0123456789abcdef.js>; rel=modulepreload, ' + whole[1]['Link'])
            status, headers, body = request(port, '/coach/files/0123456789abcdef.woff2')
            self.assertEqual((status, headers['Content-Type'], body), (200, 'font/woff2', font))
            status, headers, body = request(port, '/coach/files/0123456789abcdef.js')
            self.assertEqual((status, headers['Content-Type'], headers['Cache-Control'], body),
                             (200, 'text/javascript', 'private, max-age=31536000, immutable', b'var e=Object.create'))
            # Only the files it made, by their names: not the page, nor anything outside the folder.
            for path in ('/coach/files/0123456789abcdee.woff2', '/coach/files/0123456789abcdee.js', '/coach/files/' + name, '/coach/files/..%2Findex.html'):
                self.assertIn(request(port, path)[0], (403, 404), path)
            # Found by what the Coach's page holds: one split from other bytes is never sent for it.
            Path(made, name).rename(Path(made, sha256(page + b' ').hexdigest() + '.html'))
            self.assertEqual(request(port, '/coach/')[2], page)

    def test_gzip_copy_follows_the_file_and_falls_back_to_the_file_itself(self):
        with TemporaryDirectory() as root:
            file = Path(root, 'page.js')
            cache = Path(root, 'cache')
            cache.mkdir(mode=0o700)
            replace = server.os.replace

            def whole_then_named(partial, copy):  # Another request may read the copy from its naming on.
                self.assertEqual(gzip.decompress(Path(partial).read_bytes()), file.read_bytes())
                replace(partial, copy)

            # A rewritten file gets a new copy, and the copy of what it was goes.
            with patch.object(server.GZIP_DIR, 'name', str(cache)), patch.object(server.os, 'replace', whole_then_named):
                for text in (b'a' * 5000, b'b' * 6000):
                    file.write_bytes(text)
                    with file.open('rb') as source, server.gzip_copy(source) as copy:
                        self.assertEqual((gzip.decompress(copy.read()), source.tell()), (text, 0))
                    self.assertEqual(len(list(cache.iterdir())), 1)
            file.write_bytes(b'tiny')
            with file.open('rb') as source:
                self.assertIsNone(server.gzip_copy(source))
            file.write_bytes(b'a' * 5000)
            # A cache folder that is gone, or one another account could write to, is not used.
            folder = Path(root, 'missing')
            with file.open('rb') as source, patch.object(server.GZIP_DIR, 'name', str(folder)):
                self.assertIsNone(server.gzip_copy(source))
                folder.mkdir()
                folder.chmod(0o777)
                self.assertIsNone(server.gzip_copy(source))
                self.assertEqual(source.read(), b'a' * 5000)

    @unittest.skipUnless((server.PROJECT / 'WSP Interview Prep.html').is_file(), 'needs `npm run build:single`')
    def test_standalone_page_is_one_inline_script_so_its_policy_only_reports(self):
        with gateway() as port:
            status, headers, _ = request(port, '/WSP%20Interview%20Prep.html', method='HEAD')
            self.assertEqual(status, 200)
            self.assertEqual(headers['Content-Security-Policy'], "frame-ancestors 'self'")
            self.assertIn("script-src 'self'", headers['Content-Security-Policy-Report-Only'])

    def test_question_data_preload_only_on_pages_that_read_it(self):
        manifest = json.loads((server.PROJECT / 'dist/.vite/manifest.json').read_text())
        data = next(chunk['file'] for chunk in manifest.values() if chunk.get('name') == 'questionIndex')
        with gateway() as port:
            for path in ('/', '/progress', '/questions/ACC-1?q=x', '/sessions/bh-s-2', '/sessions?topic=ma&q=%20', '/sessions?q=&q=dcf', '/sessions?status=bogus&show=complete', '/mock-interviews/new',
                         '/paper-lbo', '/practice-tools', '/index.html'):
                self.assertEqual(request(port, path)[1]['Link'], f'</{data}>; rel=modulepreload; crossorigin')
            for path in ('/ask', '/coach', '/resume-builder', '/networking/x', '/applications?show=offer', '/books', '/favicon.png', f'/{data}',
                         '/sessions?topic=ma&q=dcf', '/sessions?status=complete', '/sessions?show=in-progress', '/sessions?status=not-started'):
                self.assertNotIn('Link', request(port, path)[1])
        self.assertIsNone(server.question_data_link('/WSP Interview Prep.html'))

    def test_unusable_manifest_only_drops_the_preload(self):
        with TemporaryDirectory() as root:
            manifest = Path(root, 'dist/.vite/manifest.json')
            manifest.parent.mkdir(parents=True)
            for text in ('{"q": {"name": "questionIndex", "file": "assets/q\u03a9.js"}}', '[' * 100000 + ']' * 100000):
                manifest.write_text(text)
                with patch.object(server, 'PROJECT', Path(root)):
                    self.assertIsNone(server.question_data_link('/'))

    def test_resume_page_names_what_it_starts_with(self):
        links = server.resume_start_links().split(', ')
        named = [re.fullmatch(r'<([\w.-]+)>; rel=modulepreload(; as=json)?', link) for link in links[:-1]]  # Beside the page.
        self.assertTrue(all(named), links)
        names = [link[1] for link in named]
        # What startup.mjs imports and what that imports, all the way down: not startup.mjs itself (the
        # page names it), nor what the app loads later, nor another page's code.
        self.assertEqual(names[0], 'app.js')
        self.assertLess({'state.mjs', 'crm-state.mjs', 'design.json'}, set(names))
        self.assertFalse({'startup.mjs', 'coach-rich-text.bundle.js', 'docs-render.mjs'} & set(names))
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual([bool(link[2]) for link in named], [name.endswith('.json') for name in names])
        self.assertEqual(links[-1], '</api/bootstrap>; rel=preload; as=fetch; crossorigin')
        with gateway() as port:
            page = f'/resume-builder/v/{server.resume_version()[0]}/'
            status, headers, _ = request(port, page)
            self.assertEqual((status, headers['Link']), (200, ', '.join(links)))
            self.assertEqual(request(port, page, {'If-None-Match': headers['ETag']})[1]['Link'], headers['Link'])
            for path in ('/resume-builder/docs-render.html', '/resume-builder/app.js', '/resume-builder', page + 'app.js', '/resume-builder/'):
                self.assertNotIn('Link', request(port, path)[1])

    def test_resume_page_names_only_files_that_are_there_and_imported_at_the_top(self):
        with TemporaryDirectory() as root:
            app = Path(root, 'app')
            app.mkdir()
            (app / 'startup.mjs').write_text('const { init } = await import("./app.js");\n')
            (app / 'app.js').write_text('import {\n  a,\n} from "./a.mjs";\nimport \'./gone.mjs\';\nexport * from "./a.mjs";\n'
                                        'const later = () => import("./later.js");\nconst text = "see ./notes.mjs";\n'
                                        '// import x from "./notes.mjs"\nconst how = `\n  write import "./notes.mjs" first`;\n')
            (app / 'a.mjs').write_text('import fields from "./fields.json" with { type: "json" };\nimport "./app.js";\n')
            for name in ('later.js', 'notes.mjs'):
                (app / name).write_text('')
            (app / 'fields.json').write_text('{"from": "./later.js"}')
            with patch.object(server, 'ROOT', Path(root)):
                self.assertEqual(server.resume_start_links(),
                                 '<app.js>; rel=modulepreload, <a.mjs>; rel=modulepreload, '
                                 '<fields.json>; rel=modulepreload; as=json, </api/bootstrap>; rel=preload; as=fetch; crossorigin')
                (app / 'startup.mjs').unlink()
                self.assertEqual(server.resume_start_links(), '</api/bootstrap>; rel=preload; as=fetch; crossorigin')

    def test_resume_builder_is_served_under_an_address_that_names_its_files(self):
        with TemporaryDirectory() as root:
            root = Path(root).resolve()  # As the gateway's own folder is.
            app = Path(root, 'app')
            (app / 'assets').mkdir(parents=True)
            (app / 'index.html').write_text('<script type="module" src="startup.mjs"></script>')
            (app / 'startup.mjs').write_text('await import("./app.js");\n')
            (app / 'app.js').write_text('export {}\n')
            (app / 'assets/mark.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg"/>')
            for name in ('embedded.css', 'embedded.mjs'):
                Path(root, name).write_text('')
            year = 'private, max-age=31536000, immutable'
            with patch.object(server, 'ROOT', root), gateway() as port:
                version = server.resume_version()[0]
                page, passed = f'/resume-builder/v/{version}/', '/resume-builder/v/0123456789abcdef/'
                # The plain address, and the page of a version that has passed, lead to the page as it is now.
                # A browser may remember where the plain address led; a passed version's page is asked for every time.
                for path in ('/resume-builder/', '/resume-builder/index.html', passed, passed + 'index.html'):
                    for method in ('GET', 'HEAD'):
                        status, headers, body = request(port, path + '?theme=dark', method=method)
                        self.assertEqual((status, headers['Location'], headers['Cache-Control'], body),
                                         (307, page + '?theme=dark', 'no-store' if path.startswith(passed) else 'private, max-age=604800', b''), path)
                self.assertEqual(request(port, '/resume-builder/')[1]['Location'], page)
                # The page is asked about every time, so a new version is found in one round trip, and
                # carries the policy; what it loads is kept for a year and never asked about.
                for path in (page, page + 'index.html'):
                    status, headers, body = request(port, path)
                    self.assertEqual((status, headers['Cache-Control'], headers['Link'], body),
                                     (200, 'private, no-cache', '<app.js>; rel=modulepreload, </api/bootstrap>; rel=preload; as=fetch; crossorigin',
                                      (app / 'index.html').read_bytes()), path)
                    self.assertEqual(headers['Content-Security-Policy'], server.RESUME_CSP)
                for name in ('app.js', 'startup.mjs', 'embedded.css', 'embedded.mjs', 'assets/mark.svg'):
                    status, headers, body = request(port, page + name)
                    self.assertEqual((status, headers['Cache-Control'], headers['Content-Security-Policy']), (200, year, server.RESUME_CSP), name)
                    # Under a version that has passed (a page left open through a new build), and under
                    # the plain address, a file is served as it is now and revalidates as before.
                    for old in (passed, '/resume-builder/'):
                        self.assertEqual(request(port, old + name)[::2], (200, body), old + name)
                        self.assertNotEqual(request(port, old + name)[1]['Cache-Control'], year, old + name)
                for path in (page + 'missing.js', page + '%2e%2e/embedded.css', '/resume-builder/v/' + version, f'/resume-builder/v/{version.upper()}x/app.js'):
                    self.assertIn(request(port, path)[0], (403, 404), path)
                # A changed file is a new version: the old page leads to the new one, and nothing more is kept under the old address.
                (app / 'app.js').write_text('export const changed = true\n')
                new = f'/resume-builder/v/{server.resume_version()[0]}/'
                self.assertNotEqual(new, page)
                self.assertEqual(request(port, page)[1]['Location'], new)
                self.assertEqual(request(port, page + 'app.js')[1]['Cache-Control'], 'private, no-cache')
                self.assertEqual(request(port, new + 'app.js')[1]['Cache-Control'], year)
                Path(root, 'embedded.css').write_text('a {}')  # The adapter counts too.
                version, stamp = server.resume_version()
                self.assertNotEqual(f'/resume-builder/v/{version}/', new)
                (app / '.DS_Store').write_text('')  # What a file browser leaves behind does not.
                self.assertEqual(server.resume_version()[0], version)
                new = f'/resume-builder/v/{version}/'
                # A file replaced after the version was read belongs to the next version: not kept under this one.
                stale = {**stamp, str(app / 'app.js'): (0, 0, 0)}
                with patch.object(server, 'resume_version', lambda: (version, stale)):
                    self.assertEqual(request(port, new + 'app.js')[1]['Cache-Control'], 'private, no-cache')
                    self.assertEqual(request(port, new + 'startup.mjs')[1]['Cache-Control'], year)
                # While a build replaces the files the page waits for it; a file that is there is served, and not kept.
                with patch.object(server, 'resume_version', side_effect=FileNotFoundError):
                    self.assertEqual(request(port, new)[0], 404)
                    self.assertEqual(request(port, '/resume-builder/')[0], 404)
                    status, headers, body = request(port, new + 'app.js')
                    self.assertEqual((status, headers['Cache-Control'], body), (200, 'private, no-cache', (app / 'app.js').read_bytes()))

    def test_missing_bundle_is_a_plain_uncached_404(self):
        with gateway() as port:
            for path in ('/assets/ReportCard-00000000.js', '/assets/index-00000000.css'):
                for method in ('GET', 'HEAD'):
                    status, headers, body = request(port, path, method=method)
                    self.assertEqual((status, headers['Content-Type'], headers['Cache-Control']),
                                     (404, 'text/plain; charset=utf-8', 'no-store'), path)
                    self.assertEqual(body, b'' if method == 'HEAD' else b'Not found\n')
            self.assertEqual(request(port, '/questions')[0], 200)  # Pages still fall back to the app.
            self.assertEqual(json.loads(request(port, '/resume-builder/assets/missing.js')[2])['error']['code'], 'LOCAL_SERVICE')

    def test_embedded_policies_are_preserved_and_no_main_policy_on_json_or_script(self):
        with gateway() as port:
            for path in (f'/resume-builder/v/{server.resume_version()[0]}/', '/coach/'):
                status, headers, _ = request(port, path)
                self.assertEqual(status, 200)
                self.assertIn("frame-ancestors 'self'", headers['Content-Security-Policy'])
                self.assertNotIn('Content-Security-Policy-Report-Only', headers)
            for path in ('/healthz', '/coach/embedded.js'):
                headers = request(port, path)[1]
                self.assertNotIn('Permissions-Policy', headers)
                self.assertNotIn('Content-Security-Policy-Report-Only', headers)


class StartupTests(unittest.TestCase):
    def test_static_and_health_serve_before_first_child_and_each_child_readies_independently(self):
        created, events = [], []
        actual_server = supervisor.WorkspaceHTTPServer
        def create(address, handler, **kwargs):
            instance = actual_server(('127.0.0.1', 0), handler, **kwargs)
            created.append(instance)
            return instance
        def spawn(*args, **kwargs):
            self.assertTrue(created, 'Public listener must exist before the first child starts')
            instance = created[0]
            status, _, body = request(instance.server_port, '/', {'Host':'career.example'})
            self.assertEqual(status, 200)
            self.assertEqual(body, (server.PROJECT / 'dist/index.html').read_bytes())
            health = json.loads(request(instance.server_port)[2])
            self.assertTrue(health['ok'])
            self.assertEqual(health['children'], {'resume':False,'coach':False,'interview':False})
            return Mock(poll=Mock(return_value=None))
        def healthy(port, *_args):
            flags = created[0].readiness
            if events:
                self.assertTrue(flags[events[-1]].is_set(), 'A ready child must not wait for the slowest sibling')
            events.append(port)
            return True
        checks = 0
        def check(_children):
            nonlocal checks
            checks += 1
            if checks == 3:
                health = json.loads(request(created[0].server_port)[2])
                self.assertTrue(all(health['children'].values()))
                raise SystemExit(0)
        with patch.dict('os.environ', {}, clear=True), patch.object(supervisor, 'configuration', return_value=('https://career.example', 10000)), \
             patch.object(supervisor, 'WorkspaceHTTPServer', side_effect=create), patch.object(supervisor.subprocess, 'Popen', side_effect=spawn) as processes, \
             patch.object(supervisor, 'healthy', side_effect=healthy), patch.object(supervisor, 'check_children', side_effect=check), \
             patch.object(supervisor, 'stop_children') as stopped, patch.object(supervisor.signal, 'signal'):
            with self.assertRaises(SystemExit): supervisor.main()
        self.assertEqual(processes.call_count, 3)
        self.assertEqual(len(stopped.call_args.args[0]), 3)
        self.assertEqual(created[0].fileno(), -1)
        self.assertTrue(created[0].draining.is_set())

    def test_early_child_start_failure_closes_public_listener_and_owned_children(self):
        actual_server, created = supervisor.WorkspaceHTTPServer, []
        def create(address, handler, **kwargs):
            instance = actual_server(('127.0.0.1', 0), handler, **kwargs)
            created.append(instance)
            return instance
        child = Mock(poll=Mock(return_value=None))
        with patch.dict('os.environ', {}, clear=True), patch.object(supervisor, 'configuration', return_value=('https://career.example', 10000)), \
             patch.object(supervisor, 'WorkspaceHTTPServer', side_effect=create), \
             patch.object(supervisor.subprocess, 'Popen', side_effect=[child, OSError('Synthetic startup failure')]), \
             patch.object(supervisor, 'stop_children') as stopped, patch.object(supervisor.signal, 'signal'):
            self.assertEqual(supervisor.main(), 1)
        self.assertEqual(stopped.call_args.args[0], [('Resume Builder', child)])
        self.assertEqual(len(created), 1)
        self.assertEqual(created[0].fileno(), -1)

    def test_readiness_timeout_child_exit_and_listener_start_failure_cleanup(self):
        for failure in ('timeout', 'child-exit', 'listener-start'):
            with self.subTest(failure=failure):
                actual_server, created = supervisor.WorkspaceHTTPServer, []
                def create(address, handler, **kwargs):
                    instance = actual_server(('127.0.0.1', 0), handler, **kwargs)
                    created.append(instance)
                    return instance
                child = Mock(poll=Mock(return_value=None if failure == 'timeout' else 2), returncode=2)
                await_ready = supervisor.await_ready
                with ExitStack() as stack:
                    stack.enter_context(patch.dict('os.environ', {}, clear=True))
                    stack.enter_context(patch.object(supervisor, 'configuration', return_value=('https://career.example', 10000)))
                    stack.enter_context(patch.object(supervisor, 'WorkspaceHTTPServer', side_effect=create))
                    stack.enter_context(patch.object(supervisor.subprocess, 'Popen', return_value=child))
                    stack.enter_context(patch.object(supervisor, 'healthy', return_value=False))
                    stack.enter_context(patch.object(supervisor, 'await_ready', side_effect=lambda children, checks, **kw: await_ready(children, checks, timeout=0, **kw)))
                    stopped = stack.enter_context(patch.object(supervisor, 'stop_children'))
                    stack.enter_context(patch.object(supervisor.signal, 'signal'))
                    if failure == 'listener-start':
                        stack.enter_context(patch.object(supervisor.Thread, 'start', side_effect=RuntimeError('Synthetic thread start failure')))
                    self.assertEqual(supervisor.main(), 1)
                self.assertEqual(len(stopped.call_args.args[0]), 0 if failure == 'listener-start' else 3)
                self.assertTrue(created[0].draining.is_set())
                self.assertEqual(created[0].fileno(), -1)

    def test_unexpected_listener_exit_is_fatal_and_closes_owned_resources(self):
        actual_server, created, exited = supervisor.WorkspaceHTTPServer, [], Event()
        actual_thread, workers = supervisor.Thread, []
        def thread(*args, **kwargs):
            worker = actual_thread(*args, **kwargs); workers.append(worker); return worker
        def create(address, handler, **kwargs):
            instance = actual_server(('127.0.0.1', 0), handler, **kwargs)
            instance.serve_forever = exited.set
            created.append(instance)
            return instance
        child = Mock(poll=Mock(return_value=None))
        def readiness(*args, **kwargs):
            self.assertTrue(exited.wait(1))
            workers[0].join(timeout=1)
            self.assertFalse(workers[0].is_alive())
        with patch.dict('os.environ', {}, clear=True), patch.object(supervisor, 'configuration', return_value=('https://career.example', 10000)), \
             patch.object(supervisor, 'WorkspaceHTTPServer', side_effect=create), patch.object(supervisor.subprocess, 'Popen', return_value=child), \
             patch.object(supervisor, 'await_ready', side_effect=readiness), patch.object(supervisor, 'Thread', side_effect=thread), patch.object(supervisor.time, 'sleep', side_effect=AssertionError('Dead listener kept supervisor running')), \
             patch.object(supervisor, 'stop_children') as stopped, patch.object(supervisor.signal, 'signal'):
            self.assertEqual(supervisor.main(), 1)
        self.assertEqual(len(stopped.call_args.args[0]), 3)
        self.assertTrue(created[0].draining.is_set())
        self.assertEqual(created[0].fileno(), -1)

    def test_disconnected_request_held_during_boot_never_reaches_upstream(self):
        from http.client import HTTPConnection
        waiting = Event()
        class Ready(Event):
            def wait(self, timeout=None): waiting.set(); return super().wait(timeout)
        with listener({'WSP_MAX_AI_REQUESTS':'1'}, origin='') as instance, patch('server.HTTPConnection', side_effect=OSError('Cancelled request reached transport')) as upstream:
            instance.readiness[1] = ready = Ready()
            client = HTTPConnection('127.0.0.1', instance.server_port, timeout=2)
            client.request('POST', '/api/drill', body=b'{}', headers={'Content-Type':'application/json'})
            self.assertTrue(waiting.wait(1))
            client.close(); ready.set()
            self.assertTrue(instance.controls.ai_slots.acquire(timeout=1)); instance.controls.ai_slots.release()
            upstream.assert_not_called()

    def test_delegate_waits_for_coach_without_leaking_admission(self):
        waiting = Event()
        class Ready(Event):
            def wait(self, timeout=None): waiting.set(); return super().wait(timeout)
        with listener({'WSP_MAX_AI_REQUESTS':'1'}) as instance, ThreadPoolExecutor(max_workers=1) as workers, \
             patch('live_voice.answer', return_value={'status':'answered','content':'Synthetic'}) as answer:
            instance.readiness[1] = ready = Ready()
            pending = workers.submit(call, instance, '/coach-api/live/delegate', b'{"transcript":[]}')
            self.assertTrue(waiting.wait(1))
            answer.assert_not_called()
            self.assertFalse(instance.controls.ai_slots.acquire(blocking=False))
            ready.set()
            self.assertEqual(pending.result()[0], 200)
            self.assertTrue(instance.controls.ai_slots.acquire(timeout=1)); instance.controls.ai_slots.release()
            ready.clear(); instance.ready_timeout = 0
            self.assertEqual(call(instance, '/coach-api/live/delegate', b'{"transcript":[]}')[0], 503)
            self.assertTrue(instance.controls.ai_slots.acquire(timeout=1)); instance.controls.ai_slots.release()
            self.assertEqual(answer.call_count, 1)
            with patch('live_voice.start_session', return_value={'session':{'id':'s'},'transport':{'sdp':'answer'}}) as start:
                self.assertEqual(call(instance, '/coach-api/live/session', b'{"sdp":"offer"}')[0], 201)
                start.assert_called_once()


if __name__ == '__main__': unittest.main()
