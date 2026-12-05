"""Local combined WSP preview. Existing Resume Builder remains the API owner."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from http.client import HTTPConnection
from pathlib import Path
from urllib.parse import parse_qs, urlsplit, unquote
from hashlib import sha256
from email.utils import formatdate, parsedate_to_datetime
from contextlib import ExitStack
import argparse
import base64
import binascii
import gzip
import http.client
import hmac
import json
import ipaddress
import math
import signal
import tempfile
import uuid
import mimetypes
import os
import re
import select
import shutil
import socket
from stat import S_ISDIR
import time
from threading import BoundedSemaphore, Condition, Event, Lock, Thread

import live_voice
import tracker_feeds
from reports import parse as parse_report
from store import ROLES, Store, Unavailable, clean_name, parse_events

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT.parent
WORKSPACE_ID = sha256(str(PROJECT.resolve()).encode()).hexdigest()[:16]
MAX_BODY = 32 * 1024 * 1024
VISITOR_KEY = os.urandom(32)  # Keys the visitor hash sent to the Resume engine, so it can't be reversed to an address.
BODY_GRACE = 30  # seconds a request body may take beyond its size at BODY_RATE
BODY_RATE = 128 * 1024  # bytes per second a request body must keep up after BODY_GRACE
UPLOAD_SECONDS = 300  # seconds each visitor address may hold the large-upload slot (body read plus upstream call) per 10 minutes
RESUME_CSP = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src 'self' data: blob:; connect-src 'self' blob:; object-src 'none'; base-uri 'none'; frame-ancestors 'self'"

# The app page's policy, enforced: its scripts run only from this origin, plus the exact pre-paint theme
# script in index.html (test_delivery verifies the built bytes), so injected markup can't run code or send
# the student's saved work elsewhere. The standalone file is one inline script, so there it only reports.
MAIN_CSP = "default-src 'self'; script-src 'self' 'sha256-HitUpkXFGh7db5sigltFwMiXsVcrrHllF/GkLRXqyrk='; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src 'self' data: blob:; connect-src 'self' https://api.openai.com; media-src 'self' blob:; worker-src 'self' blob:; frame-src 'self'; object-src 'none'; base-uri 'self'"


# Content-hashed bundles (Vite's /assets/name-<hash>.js, SuperDoc's chunks) never change under a name;
# images and fonts may be a day old; code and HTML revalidate on every load, so a deploy is never mixed.
HASHED_ASSET = re.compile(r'/(?:assets|resume-builder/assets/superdoc)/(?:.*/)?[^/]*-[\w-]{8}\.(?:js|css|woff2)'
                          r'|/coach/files/[0-9a-f]{16}\.(?:woff2|png|js)')
STATIC_CACHE = 'private, max-age=86400'


# Pages that read the question data before they paint (Progress, Study, Mock Interviews, the Question
# Bank, Paper LBO, and Practice Tools, which opens the Question Bank) start downloading it with the
# app's own files; pages without it (src/lib/routes.ts) don't, nor does the Study library while its
# search or Status filter replaces the overview (src/App.tsx). A wrong or missing hint only changes
# when that file downloads.
NO_QUESTION_DATA = re.compile(r'/(?:ask|coach|resume-builder|networking|applications|books)(?:/.*)?')
SESSION_STATUSES = {'in-progress', 'not-started', 'complete'}


def question_data_link(target):
    path, query = urlsplit(target)[2:4]
    page = path == '/index.html' or '.' not in path.rsplit('/', 1)[-1]
    if path == '/sessions':
        params = parse_qs(query, keep_blank_values=True)
        page = not params.get('q', [''])[0].strip() and params.get('status', params.get('show', ['']))[0] not in SESSION_STATUSES
    if not page or NO_QUESTION_DATA.fullmatch(path):
        return None
    try:
        chunks = json.loads((PROJECT / 'dist/.vite/manifest.json').read_text()).values()
    except (OSError, ValueError, AttributeError, RecursionError):
        return None
    file = next((c.get('file') for c in chunks if isinstance(c, dict) and c.get('name') == 'questionIndex'), None)
    return f'</{file}>; rel=modulepreload; crossorigin' if isinstance(file, str) and re.fullmatch(r'assets/[\w.-]+\.js', file, re.ASCII) else None


# API replies are JSON that shrinks to about a fifth. A proxied one is gzipped when it is whole (a
# Content-Length, so never the Coach's event stream), not already encoded, and 1 KiB to 1 MiB: at
# most WSP_MAX_REQUESTS of them are held at once. The owner's data is never gzipped: it sets one
# student's words beside other students' details, and a compressed size can leak what they share.
# The Resume engine's fonts are TrueType, which shrinks by a third (WOFF2 would not): the three
# faces of a resume's font are 0.5 MB of a first visit's download. A font is fixed for the process
# and a request for one is not held back per visitor, so each is compressed once and kept by the
# hash of its bytes (the engine serves at most four faces of six fonts).
GZIP_TYPES = ('application/json', 'text/', 'font/ttf')
GZIP_MIN, GZIP_MAX = 1024, 1024 * 1024
FONT_GZIP = {}


def gzipped(body, font):
    if not font:
        return gzip.compress(body, 6, mtime=0)
    key = sha256(body).digest()
    if key not in FONT_GZIP:
        if len(FONT_GZIP) >= 32:  # Never more than the engine can serve.
            FONT_GZIP.clear()
        FONT_GZIP[key] = gzip.compress(body, 6, mtime=0)
    return FONT_GZIP[key]


def accepts_gzip(header, coding='gzip'):
    """Whether an Accept-Encoding value lists gzip (or the coding given) with a quality above zero."""
    for part in (header or '').split(','):
        name, _, weight = part.lower().partition(';')
        if name.strip() == coding:
            return re.fullmatch(r'\s*q\s*=\s*0(?:\.0*)?\s*', weight.partition(';')[0]) is None
    return False


def file_cache(path, content_type):
    if HASHED_ASSET.fullmatch(path):
        return 'private, max-age=31536000, immutable'
    return STATIC_CACHE if content_type.startswith(('image/', 'font/')) else 'private, no-cache'


# Text files go out gzip-coded to a browser that accepts it: the app's JavaScript is 4.1 MB as built and
# 1.2 MB coded, the Coach page 8.9 MB and 3.3 MB. A file is coded the first time it is asked for, into a
# folder only this process can use (removed when it exits), and that copy serves until the file changes.
# Nothing is written beside the source files, which are hash-pinned. Images, fonts and documents are
# already compressed and go as they are. Where no temporary folder can be made, every file does.
COMPRESSIBLE = re.compile(r'\.(?:html|js|mjs|css|json|svg|map|txt|md|webmanifest|wasm)$')
try:
    GZIP_DIR = tempfile.TemporaryDirectory(prefix='wsp-gzip-')
except OSError:
    GZIP_DIR = None
GZIP_SOURCES = {}  # Each copy's name: the file it was made from, as (path, modified, changed, size).


def drop_stale_copies():
    # The copies of files since rebuilt or removed, so a workspace left running through many builds
    # keeps one copy per file it still has.
    for name, (path, *then) in list(GZIP_SOURCES.items()):
        try:
            now = os.stat(path)
            fresh = [now.st_mtime_ns, now.st_ctime_ns, now.st_size] == then
        except OSError:
            fresh = False
        if not fresh:
            GZIP_SOURCES.pop(name, None)
            Path(GZIP_DIR.name, name).unlink(missing_ok=True)


def gzip_copy(source):
    # The open file's gzip copy, open for reading, or None when it can't be made or isn't smaller: the
    # file then goes as it is. Two requests may code the same file at once; each renames its own
    # finished copy into place.
    before = os.fstat(source.fileno())
    if not GZIP_DIR or before.st_size < 1024:
        return None
    stamp = (os.path.realpath(source.name), before.st_mtime_ns, before.st_ctime_ns, before.st_size)
    copy = Path(GZIP_DIR.name, sha256('\0'.join(map(str, stamp)).encode()).hexdigest())
    try:
        # Still the folder this process made: a shared temporary folder's own cleanup may have removed
        # it, and a folder someone else then made under its name is not read.
        folder = os.lstat(GZIP_DIR.name)
        if not S_ISDIR(folder.st_mode) or folder.st_uid != os.getuid() or folder.st_mode & 0o077:
            return None
        if not copy.is_file():
            partial = tempfile.NamedTemporaryFile(dir=GZIP_DIR.name, delete=False)
            try:
                # Closed, so whole on disk, before it takes its name: another request reads it from then.
                with partial, gzip.GzipFile(fileobj=partial, mode='wb', mtime=0) as coded:
                    shutil.copyfileobj(source, coded, 65536)
                after = os.fstat(source.fileno())
                # A file rewritten while it was read, or one that grew when coded, is not kept.
                if ((after.st_mtime_ns, after.st_size) != (before.st_mtime_ns, before.st_size)
                        or os.path.getsize(partial.name) >= before.st_size):
                    return None
                os.replace(partial.name, copy)
                GZIP_SOURCES[copy.name] = stamp
                drop_stale_copies()
            finally:
                source.seek(0)
                if os.path.exists(partial.name):
                    os.unlink(partial.name)
        return copy.open('rb')
    except OSError:
        return None


# Brotli at its best setting is 14 to 24% smaller again than those gzip copies (the Coach page 2.5 MB),
# but takes seconds per megabyte and far more memory than this process may use, so those copies are
# made when the app is built (scripts/brotli-copies.mjs: the Dockerfile, the gate's speed check) and
# only read here. Each is named by its file's SHA-256, so one is never sent for a file that has since
# changed. Where the step never ran (a local workspace), every file goes as before.
#
# The Coach's page is made the same way (scripts/split-coach.mjs): `.coach/<its SHA-256>.html` is that
# page without its own script and the fonts and images its stylesheet embeds, which are beside it
# and served at /coach/files/. It goes in the page's place, and has a Brotli copy of its own.
BROTLI_DIR = PROJECT / '.brotli'
COACH_FILES = PROJECT / '.coach'
COACH_FILE = re.compile(r'files/([0-9a-f]{16}\.(?:woff2|png|js))')
BUILT_NAMES = {}  # A file as (path, modified, changed, size): its SHA-256, hashed once.


def built_copy(source, folder, suffix):
    # What the build made of the open file, `folder/<its SHA-256><suffix>`, open for reading, or None when there is none.
    stat = os.fstat(source.fileno())
    stamp = (os.path.realpath(source.name), stat.st_mtime_ns, stat.st_ctime_ns, stat.st_size)
    name = BUILT_NAMES.get(stamp)
    try:
        if not name:
            if len(BUILT_NAMES) > 4096:  # A workspace left running through many builds.
                BUILT_NAMES.clear()
            digest = sha256()
            try:
                while chunk := source.read(65536):
                    digest.update(chunk)
            finally:
                source.seek(0)  # Whatever is sent is read from the start.
            name = BUILT_NAMES[stamp] = digest.hexdigest()
        return (folder / (name + suffix)).open('rb')
    except OSError:
        return None


# The Resume Builder asks for what it starts with one thing after another: its page for startup.mjs,
# that for app.js, that for fifteen modules, those for eight more files, and then for its first data,
# each a round trip even when the browser already has the file (code revalidates). The page's reply
# names them all, so the browser asks at once: every file startup.mjs reaches, and /api/bootstrap,
# which app.js fetches first (the same request, so the browser hands it that answer). Only what a
# module imports at its top is followed, and startup.mjs's own import(): what the app loads later
# (the 433 KB rich text) stays for later. A wrong or missing name only changes when a file downloads.
RESUME_IMPORT = re.compile(rb"""^[ \t]*(?:import|export)\b[^;'"()]*?["']\./([\w.-]+\.(?:m?js|json))["']""", re.M)
RESUME_START = re.compile(rb"""\bimport\s*\(\s*["']\./([\w.-]+\.m?js)["']""")
RESUME_IMPORTS = {}  # A module as (name, modified, size): the files it imports.


def resume_start_links():
    names, links = ['startup.mjs'], []
    for name in names:  # Grows as it is read.
        try:
            path = ROOT / 'app' / name
            stat = path.stat()
            key = (name, stat.st_mtime_ns, stat.st_size)
            imports = RESUME_IMPORTS.get(key)
            if imports is None:
                if len(RESUME_IMPORTS) > 512:  # A workspace left running through many builds.
                    RESUME_IMPORTS.clear()
                text = b'' if name.endswith('.json') else path.read_bytes()
                found = RESUME_IMPORT.findall(text) + (RESUME_START.findall(text) if name == names[0] else [])
                imports = RESUME_IMPORTS[key] = [module.decode() for module in found]
        except OSError:
            continue
        if name != names[0]:  # The page names startup.mjs itself.
            links.append(f'<{name}>; rel=modulepreload' + ('; as=json' if name.endswith('.json') else ''))
        for module in imports:
            if module not in names:
                names.append(module)
    return ', '.join(links + ['</api/bootstrap>; rel=preload; as=fetch; crossorigin'])


# Code revalidates, so the Resume Builder opened with every file already in the browser still asked
# about some thirty of them, six at a time: five rounds of round trips before it could start. Its page
# is now answered at an address that names what all its files hold, /resume-builder/v/<version>/, and
# a browser keeps what it fetches under that address for a year without asking again; everything the
# page loads is relative to it. The plain address redirects there, and so does the page of a version
# that has passed, so no page mixes two builds; the page itself is asked about every time, which is the
# one round trip that finds a new build (a browser remembers the plain address's redirect, and after a
# new build is led on from the old page's address). A file asked for under a passed version (a page left
# open through a new build) is served as it is now and revalidates, as every file did before. The
# versioned address has to keep answering for as long as browsers remember that redirect.
RESUME_VERSIONED = re.compile(r'/resume-builder/v/([0-9a-f]{16})/(.*)')
RESUME_VERSION = [None, '']  # The files as they were when last read, and their version.
RESUME_VERSION_LOCK = Lock()


def file_stamp(stat):
    return stat.st_mtime_ns, stat.st_ctime_ns, stat.st_size


def resume_files(folder):
    for entry in os.scandir(folder):
        if entry.is_dir():
            yield from resume_files(entry.path)
        elif not entry.name.startswith('.'):  # Not what a file browser or an editor leaves behind.
            yield entry.path, file_stamp(entry.stat())


def resume_version():
    """The version of the Resume Builder's files, and each file as it was when the version was read."""
    # Every file the page can load: the packaged app and the adapter beside it. Read again only when one changed,
    # by one thread at a time.
    with RESUME_VERSION_LOCK:
        stamp = dict(resume_files(ROOT / 'app'))
        stamp.update((str(path), file_stamp(path.stat())) for path in (ROOT / 'embedded.css', ROOT / 'embedded.mjs'))
        if RESUME_VERSION[0] != stamp:
            digest = sha256()
            for path in sorted(stamp):
                digest.update(os.path.relpath(path, ROOT).encode() + b'\0' + sha256(Path(path).read_bytes()).digest())
            RESUME_VERSION[:] = stamp, digest.hexdigest()[:16]
        return RESUME_VERSION[1], stamp


def public_origin(value):
    if not value:
        return ''
    parsed = urlsplit(value)
    if (parsed.scheme != 'https' or not parsed.hostname or parsed.username is not None
            or parsed.password is not None or parsed.path or parsed.query or parsed.fragment
            or not re.fullmatch(r'[a-z0-9.-]+(?::[0-9]+)?', parsed.netloc)
            or value != f'https://{parsed.netloc}' or parsed.port == 0):
        raise ValueError('Public origin must be a canonical HTTPS origin without credentials, path, query, or fragment.')
    return value


def credentials(environment):
    username, password = environment.get('WORKSPACE_USERNAME', ''), environment.get('WORKSPACE_PASSWORD', '')
    if bool(username) != bool(password) or ':' in username or any(c in username + password for c in '\r\n\x00'):
        raise ValueError('Set both WORKSPACE_USERNAME and WORKSPACE_PASSWORD; username must not contain a colon.')
    return (username + ':' + password).encode() if username and environment.get('WORKSPACE_PUBLIC_ACCESS') != 'true' else None


# Units are conservative admission weights, not currency or measured provider cost.
PAID_ROUTES = {
    '/api/drill': (1, 'deepseek'), '/api/session': (4, 'deepseek'),
    '/api/interview': (4, 'deepseek'), '/api/plan': (4, 'deepseek'),
    '/api/plan/next': (4, 'deepseek'), '/api/voice': (2, 'openai'),
    '/coach-api/coach': (8, 'deepseek/brave'),
    '/coach-api/coach/title': (1, 'deepseek'),
    '/coach-api/coach/note-cleanup': (2, 'deepseek'),
    '/coach-api/coach/passage-summary': (4, 'deepseek'),
    '/coach-api/study-playlists/generate': (12, 'deepseek'),
    '/coach-api/live/session': (60, 'openai'),
    '/coach-api/live/delegate': (8, 'deepseek/brave'),
    '/api/coach': (12, 'resume-ai/gemini'),
    '/api/coach-run/start': (12, 'resume-ai'), '/api/coach-run/step': (12, 'resume-ai'),
    '/api/docs/coach': (12, 'resume-ai'), '/api/chat-title': (1, 'resume-ai'),
    '/api/quality-review': (4, 'resume-ai'), '/api/tailor': (12, 'resume-ai'),
    '/api/proposals': (8, 'resume-ai'), '/api/intake-proposals': (8, 'resume-ai'),
    '/api/ai/connection': (1, 'resume-ai'), '/api/voice/transcribe': (4, 'openai'),
}


def body_field(body, name):
    """One top-level field of a JSON request body, or None when the body isn't a JSON object."""
    try:
        data = json.loads(body)
    except (ValueError, UnicodeError, RecursionError):
        return None
    return data.get(name) if isinstance(data, dict) else None


def paid_route(path, body):
    if path in {'/api/import', '/api/job-watch'}:
        try:
            data = json.loads(body)
        except RecursionError as error:
            raise ValueError('Request nesting is invalid.') from error
        except (ValueError, UnicodeError):
            return None  # The backend retains its existing invalid-input response.
        if isinstance(data, dict):
            if path == '/api/import' and 'text' in data:
                return (8, 'resume-ai')
            if path == '/api/job-watch' and (data.get('action') == 'check' or
                    (data.get('action') == 'configure' and data.get('enabled') is True)):
                return (0, 'gemini')  # Each background provider attempt reserves its own units.
    return PAID_ROUTES.get(path)


# The app's reports and the Coach's own Flag, usage events, and the owner's command center: the gateway
# answers them itself from the owner's store (store.py).
REPORT_PATHS = {'/api/reports', '/coach-api/question-reports'}
OWNER_READS = {'/api/reports', '/api/owner/summary', '/api/owner/visitor'}
SIGN_IN_PATHS = {'/api/owner/sign-in', '/api/owner/sign-out'}
OWNER_PATHS = REPORT_PATHS | OWNER_READS | SIGN_IN_PATHS | {'/api/events', '/api/owner/student'}

# The owner's sign-in: WSP_OWNER_PASSWORD (15 characters or more, as OWASP asks without a second factor)
# opens a 12-hour session cookie the browser's scripts can't read, signed with a key made from the
# password, so changing it signs everyone out.
SESSION_SECONDS = 12 * 3600
# The Resume engine's document renders share one headless Chromium, so each visitor gets a fair share.
DOC_RENDERS = {'/api/docs/render', '/api/docs/pdf', '/api/docs/finish'}


def owner_session(password, expires):
    key = sha256(b'wsp-owner-session:' + password.encode()).digest()
    return f'{expires}.{hmac.new(key, str(expires).encode(), sha256).hexdigest()}'


def owner_store(environment):
    """Postgres where DATABASE_URL points; on this computer a SQLite file; hosted without one, none, so
    reports say they weren't sent rather than land in files a restart erases."""
    if environment.get('DATABASE_URL'):
        return Store(environment['DATABASE_URL'])
    if environment.get('WSP_PUBLIC_ORIGIN') or environment.get('RENDER_EXTERNAL_URL'):
        return None
    return Store(str(PROJECT / '.private' / 'workspace.db'))


def body_limit(path):
    if path == '/_internal/ai-admission':
        return 1024
    if path in {'/api/job-watch', '/api/jobs'}:
        return 4096  # Small JSON the gateway reads itself, so it is never spooled to a file.
    if path == '/api/tracker':
        return 0  # A read: nothing is sent to it.
    if path == '/api/voice/transcribe':
        return 6 * 1024 * 1024  # A two-minute recording (live_voice.MAX_AUDIO) in base64 and JSON.
    if path in REPORT_PATHS:
        return 16 * 1024
    if path == '/api/events':
        return 32 * 1024
    if path in SIGN_IN_PATHS or path == '/api/owner/student':
        return 2048
    if path.startswith('/coach-api/'):
        return 8192 if path.endswith('/generate') else 128 * 1024
    if re.fullmatch(r'/api/(?:drill(?:/status)?|session|interview|plan(?:/next)?|voice(?:/status)?)', path):
        return 1024 * 1024
    # Resume permits 26,990,508-byte JSON envelopes (base64 source plus library/metadata).
    # Keep complete native documents and escaped backups valid; one large upload at a time.
    # Only the API takes large bodies: anything else is refused before it can take the upload slot.
    return MAX_BODY if path.startswith('/api/') else 1024 * 1024


def trusted_ip(peer, forwarded, networks):
    def address(value):
        value = value.strip()
        if value.startswith('['):  # Some proxies add the port: [2001:db8::1]:51234 or 203.0.113.7:51234.
            value = value[1:].partition(']')[0]
        elif value.count(':') == 1:
            value = value.partition(':')[0]
        parsed = ipaddress.ip_address(value)
        return parsed.ipv4_mapped if isinstance(parsed, ipaddress.IPv6Address) and parsed.ipv4_mapped else parsed
    peer = remote = address(peer)
    # Only configured immediate proxies can vouch for the rightmost untrusted hop. Hops are read from the
    # right and no further than that one: the visitor writes the entries before it, so junk or bulk there
    # must not make them look like the proxy, which no per-address limit counts.
    hops = forwarded.rsplit(',', 16)[-16:] if forwarded else []
    while hops and any(remote in network for network in networks):
        try:
            remote = address(hops.pop())
        except ValueError:
            return str(peer)
    return str(remote)


def address_block(value):
    """The unit the per-address limits count: one IPv6 visitor usually holds a whole /64 and could take a
    fresh address per request."""
    ip = ipaddress.ip_address(value)
    return str(ipaddress.ip_network(f'{ip}/64', strict=False)) if ip.version == 6 else str(ip)


def setting(environment, name, default, *, minimum=1, maximum=1000000):
    try:
        value = int(environment.get(name, default))
    except (TypeError, ValueError):
        raise ValueError(f'{name} must be an integer.') from None
    if not minimum <= value <= maximum:
        raise ValueError(f'{name} is outside its supported range.')
    return value


# Behind a proxy whose address every visitor shares, all browsers together may use this many browsers'
# AI allowance (GatewayControls.admit): about what four AI calls at once can serve, so it stops a flood
# of made-up cookies, not a class.
PROXY_SHARE = 10


class GatewayControls:
    MAX_BUCKETS = 4096

    def __init__(self, environment, *, clock=time.monotonic, wall=time.time):
        self.clock, self.wall = clock, wall
        self.capacity = setting(environment, 'AI_IP_CALLS_PER_10MIN', 60)
        self.budget = setting(environment, 'AI_DAILY_BUDGET', 1000, minimum=0)
        self.disabled = environment.get('AI_DISABLED', '').strip().lower() in {'1', 'true', 'yes'}  # As provider_guard.py.
        self.owner = environment.get('WSP_OWNER_KEY', '')
        self.internal = environment.get('WSP_INTERNAL_AI_TOKEN', '')
        try:
            self.trusted_proxies = tuple(ipaddress.ip_network(value.strip()) for value in
                                         environment.get('WSP_TRUSTED_PROXY_CIDRS', '').split(',') if value.strip())
        except ValueError:
            raise ValueError('Trusted proxy configuration is invalid.') from None
        # Render puts Cloudflare in front of every service and Cloudflare sets CF-Connecting-IP itself, while
        # Render only appends to X-Forwarded-For, so a visitor could write that header's earlier entries.
        self.cloudflare = environment.get('RENDER') == 'true' and not self.trusted_proxies
        self.client_daily = setting(environment, 'AI_IP_DAILY_UNITS', 300, minimum=0)
        self.client_slots = setting(environment, 'WSP_MAX_REQUESTS_PER_CLIENT', 6, maximum=64)
        self.lock = Lock()
        self.buckets = {}
        self.spent_by = {}  # Today's units per visitor address, so one visitor can't spend everyone's budget.
        self.browsers, self.spent_browsers = {}, {}  # The same two counts per browser cookie (see admit).
        self.pools, self.spent_pools = {}, {}  # And per address, for all its browsers together.
        # How many browsers' allowance one address may use: 3 as usage has (60 events a browser, 180 an
        # address); a workspace for one class behind one address sets the size of the class.
        self.address_share = setting(environment, 'WSP_BROWSERS_PER_ADDRESS', 3, maximum=1000)
        self.held = {}  # Request slots each visitor address holds now.
        self.day, self.spent = int(wall() // 86400), 0
        self.ai_slots = BoundedSemaphore(setting(environment, 'WSP_MAX_AI_REQUESTS', 4, maximum=32))
        # One body over 1 MiB at a time, held through the upstream call to bound memory and temp files. Each
        # visitor address may hold it UPLOAD_SECONDS (300 s) in any 10 minutes, checked on arrival (read_body)
        # and charged on release (dispatch) for the whole hold, from acquiring it in read_body to the release:
        # body read plus upstream call. So one address keeps it busy about half the window plus at most one
        # more request. A request refused before taking the slot spends nothing. Many addresses at once are
        # out of scope.
        self.upload_slot = BoundedSemaphore(1)

    def hold(self, ip):
        with self.lock:
            if self.held.get(ip, 0) >= self.client_slots or (ip not in self.held and len(self.held) >= self.MAX_BUCKETS):
                return False
            self.held[ip] = self.held.get(ip, 0) + 1
            return True

    def release(self, ip):
        with self.lock:
            self.held[ip] -= 1
            if not self.held[ip]:
                del self.held[ip]

    def room(self, table, key, now):
        """Whether this key can be counted: it is already, or there is space once idle buckets go."""
        if key not in table and len(table) >= self.MAX_BUCKETS:
            for idle in [k for k, value in table.items() if now - value[1] >= 600]:
                del table[idle]
        return key in table or len(table) < self.MAX_BUCKETS

    def admit(self, ip, weight, *, hosted, owner='', background=False, known=False, visitor=None):
        """A call must fit two counts of calls, and of the day's units, and one that fits no further spends
        nothing: every check comes before any count, so a browser that keeps asking costs nobody else a turn.
        - Its own: its browser's, by the `wsp_visitor` cookie (Handler.visitor), so students behind one
          address are not one visitor; without a cookie (the Apple app) its address's, which those
          browsers share as every browser did before.
        - Its address's pool, for all browsers there together, since anyone can make a cookie up:
          `address_share` browsers' worth where `ip` is the visitor's own address (`known`), and of the
          day's units never more than half the day's budget. Where `ip` is a proxy's that every visitor
          shares, PROXY_SHARE browsers' worth of calls; where proxies are named and this peer isn't one
          (someone who came straight here), one browser's worth, as before."""
        with self.lock:
            if self.disabled:
                return 503, 60
            bypass = bool(self.owner) and hmac.compare_digest(sha256(owner.encode()).digest(), sha256(self.owner.encode()).digest())
            if not hosted or (bypass and not background):
                return 200, 0
            now = self.clock()
            day = int(self.wall() // 86400)
            if day > self.day:
                self.day, self.spent, self.spent_by, self.spent_browsers, self.spent_pools = day, 0, {}, {}, {}
            until_tomorrow = max(1, math.ceil((self.day + 1) * 86400 - self.wall()))
            if visitor and not (self.room(self.browsers, visitor, now)
                                and (visitor in self.spent_browsers or len(self.spent_browsers) < self.MAX_BUCKETS)):
                visitor = None  # No room to count another browser (a flood of made-up cookies): it counts with those that have none.
            draws, spends = [], []
            if not background:
                share = self.address_share if known else 1 if self.trusted_proxies else PROXY_SHARE
                draws = [(self.pools, ip, self.capacity * share),
                         (self.browsers, visitor, self.capacity) if visitor else (self.buckets, ip, self.capacity)]
                if not all(self.room(table, key, now) for table, key, _ in draws):
                    return 503, 60
                # By address only where addresses tell visitors apart; behind one shared proxy address that would stop everyone.
                if known:
                    spends.append((self.spent_pools, ip, min(self.client_daily * self.address_share, max(self.client_daily, self.budget // 2))))
                if visitor:
                    spends.append((self.spent_browsers, visitor, self.client_daily))
                elif known:
                    spends.append((self.spent_by, ip, self.client_daily))
            left = []
            for table, key, capacity in draws:
                tokens, last = table.get(key, (capacity, now))
                left.append(min(capacity, tokens + max(0, now - last) * capacity / 600))
                if left[-1] < 1:
                    return 429, max(1, math.ceil((1 - left[-1]) * 600 / capacity))
            for table, key, cap in spends:
                if table.get(key, 0) + weight > cap or (key not in table and len(table) >= self.MAX_BUCKETS):
                    return 429, until_tomorrow
            if self.spent + weight > self.budget:
                return 503, until_tomorrow
            for (table, key, _), tokens in zip(draws, left):
                table[key] = (tokens - 1, now)
            self.spent += weight
            for table, key, _ in spends:
                table[key] = table.get(key, 0) + weight
            return 200, 0


class WorkspaceHTTPServer(ThreadingHTTPServer):
    request_queue_size = 128
    max_connections = 128  # Accept-time thread bound; WSP_MAX_REQUESTS caps proxied requests.
    daemon_threads = True

    def __init__(self, address, handler, *, environment=None):
        environment = os.environ if environment is None else environment
        self.controls = GatewayControls(environment)
        self.slots = BoundedSemaphore(setting(environment, 'WSP_MAX_REQUESTS', 16, maximum=64))
        self.ready_timeout = setting(environment, 'WSP_READY_TIMEOUT', 15, minimum=0, maximum=90)
        self.drain_timeout = setting(environment, 'WSP_DRAIN_TIMEOUT', 10, minimum=0, maximum=20)
        self.readiness = {}
        self.store = owner_store(environment)
        self.owner_password = environment.get('WSP_OWNER_PASSWORD', '')
        if 0 < len(self.owner_password) < 15:
            print('WSP_OWNER_PASSWORD is shorter than 15 characters, so the command center sign-in is off.', flush=True)
            self.owner_password = ''
        self.windows = {}  # kind -> {key: (10-minute window start, count)}, for limited().
        self.wrong_passwords = {}  # Visitor address -> digest of the last wrong workspace password it sent.
        self.browser_key = os.urandom(32)  # Signs the cookie of a browser that has signed in (Handler.known_browser).
        self.signed_out = {}  # Owner session cookie -> its expiry: signing out ends that session here too.
        self.draining = Event()
        self.active = Condition()
        self.active_sockets = set()
        self.idle_sockets = {}  # Accepted, request not parsed yet; insertion order, so the oldest comes first.
        super().__init__(address, handler)

    def process_request(self, request, client_address):
        # No request slot here, and at the cap a socket whose request is not parsed yet (normally one that sent nothing)
        # yields its place: idle sockets never make a static file wait or 503. A parsed request is never closed for room.
        with self.active:
            admitted = not self.draining.is_set()
            if admitted and len(self.active_sockets) >= self.max_connections:
                idle = next(iter(self.idle_sockets), None)  # Idle longest first, not a connection accepted a moment ago.
                admitted = idle is not None
                if admitted:
                    self.active_sockets.discard(idle)
                    del self.idle_sockets[idle]
                    try:
                        idle.shutdown(socket.SHUT_RDWR)  # Its handler sees EOF; parse_request stops it before routing.
                    except OSError:
                        pass
            if admitted:
                self.active_sockets.add(request)
                self.idle_sockets[request] = None
        if not admitted:
            request_id = uuid.uuid4().hex
            body = json.dumps({'error': 'ai_unavailable', 'requestId': request_id}).encode()
            try:
                request.settimeout(1)
                request.sendall((f'HTTP/1.0 503 Service Unavailable\r\nContent-Type: application/json\r\nContent-Length: {len(body)}\r\nX-Request-Id: {request_id}\r\nRetry-After: 1\r\nConnection: close\r\n\r\n').encode() + body)
            except OSError:
                pass
            self.shutdown_request(request)
            return
        request.settimeout(20)
        try:
            super().process_request(request, client_address)
        except BaseException:
            self.release_request(request)
            raise

    def release_request(self, request):
        with self.active:
            self.active_sockets.discard(request)
            self.idle_sockets.pop(request, None)
            self.active.notify_all()

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.release_request(request)

    def wait_ready(self, port):
        event = self.readiness.get(port)
        return not self.draining.is_set() and (event is None or event.wait(self.ready_timeout)) and not self.draining.is_set()

    def drain(self, timeout=None):
        self.draining.set()
        for ready in self.readiness.values():
            ready.set()  # Wake held requests so they can reject during shutdown.
        with self.active:
            self.active.wait_for(lambda: not self.active_sockets, self.drain_timeout if timeout is None else timeout)
            for connection in self.active_sockets:
                try:
                    connection.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass


class Handler(BaseHTTPRequestHandler):
    def version_string(self):
        return 'workspace'  # The Server header; the default names the Python version.

    def parse_request(self):
        parsed = super().parse_request()  # Reads the headers too, so a socket trickling them stays closable for room.
        with self.server.active:
            self.server.idle_sockets.pop(self.connection, None)  # Parsed from here on; never closed for room.
            closed = self.connection not in self.server.active_sockets  # Closed for room while its headers came in.
        self.close_connection = self.close_connection or closed
        return parsed and not closed

    def send_error(self, code, message=None, explain=None):
        self.request_id = getattr(self, 'request_id', uuid.uuid4().hex)
        self.error(code, 'Request could not be processed.')

    def send_response(self, code, message=None):
        self.response_status = code
        super().send_response(code, message)
        if not hasattr(self, 'request_id'):
            self.request_id = uuid.uuid4().hex
        self.send_header('X-Request-Id', self.request_id)

    def admission_error(self, status, retry=0):
        if retry:
            self.retry_after = retry
        self.respond(status, json.dumps({'error': 'rate_limited' if status == 429 else 'ai_unavailable',
                                        'requestId': self.request_id, 'retryAfter': retry}).encode())

    def read_body(self, path):
        lengths = self.headers.get_all('Content-Length', [])
        length = lengths[0] if lengths else '0'
        if len(lengths) > 1 or len(length) > 10 or not length.isascii() or not length.isdigit() or self.headers.get('Transfer-Encoding'):
            self.error(400, 'Request framing is invalid.')
            return False
        length = int(length)
        if length > body_limit(path):
            self.error(413, 'Request exceeds the local service limit.')
            return False
        large = length > 1024 * 1024
        if large:
            if self.address_limited('upload-seconds', UPLOAD_SECONDS, 0):  # See GatewayControls.upload_slot.
                self.admission_error(429, 60)
                return False
            if not self.server.controls.upload_slot.acquire(blocking=False):
                self.admission_error(503, 1)
                return False
            self.upload_admitted, self.upload_since = True, time.monotonic()
        # Large binary/backup envelopes stream through a disposable file, not a 160 MiB byte copy.
        spooled = large and path != '/api/import'
        sink = tempfile.TemporaryFile() if spooled else bytearray()
        # The socket timeout only bounds each read, so a trickled body could hold its slot forever:
        # the whole body must arrive at no less than BODY_RATE (128 KiB/s) after a 30 s grace.
        deadline = time.monotonic() + BODY_GRACE + length / BODY_RATE
        remaining = length
        while remaining:
            if time.monotonic() > deadline:
                self.close_connection = True
                self.error(408, 'Request body arrived too slowly.')
                return False
            chunk = self.rfile.read1(min(65536, remaining))
            if not chunk:
                self.error(400, 'Request body is incomplete.')
                return False
            if spooled:
                sink.write(chunk)
            else:
                sink += chunk
            remaining -= len(chunk)
        if spooled:
            sink.seek(0)
        self.request_body = sink if spooled else bytes(sink)
        self.body_length = length
        return True

    def internal_admission(self):
        expected = f'http://127.0.0.1:{self.server.server_port}'
        supplied = self.headers.get('X-WSP-Internal', '')
        token = self.server.controls.internal
        if (self.command != 'POST' or self.client_address[0] not in {'127.0.0.1', '::1'}
                or self.headers.get_all('Host', []) != [expected.removeprefix('http://')]
                or self.headers.get_all('Origin', []) != [expected]
                or len(self.headers.get_all('X-WSP-Internal', [])) != 1 or not token
                or not hmac.compare_digest(sha256(supplied.encode()).digest(), sha256(token.encode()).digest())):
            return self.error(403, 'Only this workspace may access the service.')
        if not self.read_body('/_internal/ai-admission'):
            return
        try:
            if self.headers.get('Content-Type', '').split(';')[0] != 'application/json' or json.loads(self.request_body) != {'operation': 'job-search'}:
                raise ValueError
        except (ValueError, UnicodeError):
            return self.error(400, 'Request body is invalid.')
        self.provider = 'gemini'
        status, retry = self.server.controls.admit('background', 2, hosted=bool(self.server.public_origin), background=True)
        if status != 200:
            return self.admission_error(status, retry)
        self.respond(200, json.dumps({'ok': True, 'requestId': self.request_id}).encode())

    def dispatch(self):
        self.request_id, self.response_status = uuid.uuid4().hex, 500
        self.request_body = None
        self.ai_admitted = self.upload_admitted = self.slot_admitted = False
        self.upload_since = 0
        self.client_held = None
        self.retry_after = 0
        self.provider = None
        started = time.monotonic()
        path = ''
        try:
            path = unquote(urlsplit(self.path).path)
            return self.route(path)
        except (ValueError, RecursionError):
            self.error(400, 'Request body is invalid.')
        except (OSError, TimeoutError):
            self.close_connection = True
        finally:
            if hasattr(self.request_body, 'close'):
                self.request_body.close()
            if self.upload_admitted:
                # Charged before the release, so the next large request from this address already sees it.
                self.address_limited('upload-seconds', UPLOAD_SECONDS, time.monotonic() - self.upload_since)
                self.server.controls.upload_slot.release()
            if self.ai_admitted:
                self.server.controls.ai_slots.release()
            if self.slot_admitted:
                self.server.slots.release()
            if self.client_held:
                self.server.controls.release(self.client_held)
            if path.startswith(('/api/', '/coach-api/', '/_internal/')):
                known = path in PAID_ROUTES or path in OWNER_PATHS or path in {'/api/import', '/api/job-watch', '/api/tracker', '/_internal/ai-admission'}
                route = path if known else '/coach-api/other' if path.startswith('/coach-api/') else '/api/other'
                print(json.dumps({'id': self.request_id, 'route': route, 'status': self.response_status,
                                  'ms': round((time.monotonic() - started) * 1000, 1), 'provider': self.provider,
                                  'inputTokens': None, 'outputTokens': None}), flush=True)

    def log_message(self, *_args):
        pass  # Request bodies, queries and user documents never enter the log.

    def allowed(self):
        host = self.headers.get('Host', '')
        origin = self.server.public_origin
        local = host in {f'127.0.0.1:{self.server.server_port}', f'localhost:{self.server.server_port}'}
        health = self.command == 'GET' and self.path == '/healthz'
        expected = origin if origin and host == urlsplit(origin).netloc else f'http://{host}'
        # Shared links are cross-site top-level navigations. Permit public page
        # loads while retaining the origin/fetch restrictions on API requests.
        public_navigation = (bool(origin) and self.command in {'GET', 'HEAD'}
                             and self.headers.get('Sec-Fetch-Mode') == 'navigate'
                             and self.headers.get('Sec-Fetch-Dest') == 'document'
                             and not unquote(urlsplit(self.path).path).startswith(('/api/', '/coach-api/', '/fonts/')))
        return (len(self.headers.get_all('Host', [])) == 1
                and len(self.headers.get_all('Origin', [])) <= 1
                and ((origin and host == urlsplit(origin).netloc) or (local and (not origin or health)))
                and self.headers.get('Origin', expected) == expected
                and (self.headers.get('Sec-Fetch-Site') != 'cross-site' or public_navigation))

    def authenticated(self):
        authorization = self.headers.get('Authorization', '')
        if len(self.headers.get_all('Authorization', [])) != 1 or len(authorization) > 8192:
            return False
        scheme, _, encoded = authorization.partition(' ')
        try:
            supplied = base64.b64decode(encoded, validate=True) if scheme.lower() == 'basic' else b''
            return hmac.compare_digest(sha256(supplied).digest(), sha256(self.server.credentials).digest())
        except (binascii.Error, ValueError):
            return False

    def access(self):
        """200, 401 (ask for the workspace password) or 429: after thirty wrong passwords from one address in
        10 minutes, that address is refused until they end, a right guess too, so guessing goes nowhere. A
        request without a password is only asked for one and never counts. Only new sign-ins wait: a
        browser there that signed in before carries on (known_browser), and nobody elsewhere waits. Where
        every visitor arrives from one proxy address there is no cap (address_limited), since one person's
        wrong tries would stop every new sign-in."""
        if not self.server.credentials or (self.command == 'GET' and self.path == '/healthz'):
            return 200
        if not self.headers.get_all('Authorization'):
            return 401
        right = self.authenticated()
        weight = 0
        if not right:
            # The same wrong password again tells a guesser nothing, and it is what a saved one that is out
            # of date looks like on every request: it counts once.
            key, tried = self.client_key(), sha256(','.join(self.headers.get_all('Authorization')).encode()).digest()
            with self.server.controls.lock:
                last = self.server.wrong_passwords
                weight = int(last.get(key) != tried)
                if key not in last and len(last) >= 20000:
                    last.clear()  # Forgetting only makes a repeat count once more.
                last[key] = tried
        # Checked and counted in one step, so tries sent at the same moment can't slip past the cap.
        if self.address_limited('workspace-login', 30, weight):
            # Only new sign-ins wait: a browser that signed in before the lock carries on, with the right password.
            return 200 if right and self.known_browser() else 429
        return 200 if right else 401

    def known_browser(self):
        """This browser signed in before with the right workspace password: its cookie from the app page says so,
        and only this process can make one (a restart ends them all, as it ends the locks)."""
        made = hmac.new(self.server.browser_key, self.server.credentials, 'sha256').hexdigest()
        return hmac.compare_digest(self.cookie('wsp_known').encode(), made.encode())

    def unchanged(self, tag, mtime):
        # Proxies that compress (Render's Cloudflare) weaken ETags, so match weakly, in a list or *;
        # If-Modified-Since counts only without If-None-Match, as RFC 9110 says, and only when it is
        # exactly the file's time: a file replaced by an older copy (cp -p, rsync -a) is not unchanged.
        match = self.headers.get('If-None-Match')
        if match is not None:
            return match.strip() == '*' or tag in {t.strip().removeprefix('W/') for t in match.split(',')}
        try:
            since = parsedate_to_datetime(self.headers.get('If-Modified-Since', ''))
            return mtime < int(time.time()) and int(since.timestamp()) == mtime
        except (TypeError, ValueError):
            return False

    def respond(self, status, body, content_type='application/json', *, embedded=False, coach=False, authenticate=False, source=None, packed=None, encoding=None, cache='private, no-cache', cookie=None, tag=None, location=None):
        # A file revalidates, so an unchanged one (the ~9 MB Coach page) is not sent again.
        # `encoding` is None for a reply that is never coded, 'identity' for one that could have been
        # (caches then keep the two apart), 'gzip' for a body already gzip-coded. `packed` is the open
        # coded copy of `source` (gzip, or Brotli when `encoding` says 'br'), sent in its place under
        # its own ETag. `tag` is the ETag of a body that isn't a file (the job feed).
        modified = None
        if packed and encoding != 'br':
            encoding = 'gzip'
        if source:
            stat = os.fstat(source.fileno())
            tag = f'"{stat.st_mtime_ns:x}-{stat.st_ctime_ns:x}-{stat.st_size:x}{f"-{encoding}" if packed else ""}"'
            # Chromium ignores an ETag on this HTTP/1.0 server's own responses, so Last-Modified goes
            # too, but only once its second is over: a rewrite within it would look unchanged.
            if int(stat.st_mtime) < int(time.time()):
                modified = formatdate(int(stat.st_mtime), usegmt=True)
            if self.unchanged(tag, int(stat.st_mtime)):
                status = 304
        elif tag and self.headers.get('If-None-Match') is not None and self.unchanged(tag, 0):
            status = 304
        self.send_response(status)
        self.send_header('Content-Type', content_type)
        if getattr(self, 'retry_after', 0):
            self.send_header('Retry-After', str(self.retry_after))
        self.send_header('Content-Length', str(os.fstat((packed or source).fileno()).st_size if source else len(body)))
        if encoding:
            self.send_header('Vary', 'Accept-Encoding')
            if encoding != 'identity':
                self.send_header('Content-Encoding', encoding)
        self.send_header('Cache-Control', cache if tag or location else 'no-store')
        if tag:
            self.send_header('ETag', tag)
        if modified:
            self.send_header('Last-Modified', modified)
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('Referrer-Policy', 'same-origin')
        if authenticate:
            self.send_header('WWW-Authenticate', 'Basic realm="Wall Street Prep Career Prep", charset="UTF-8"')
        if cookie is not None:
            self.send_header('Set-Cookie', cookie)
        if location:
            self.send_header('Location', location)
        if embedded:
            self.send_header('Content-Security-Policy', RESUME_CSP)
            if content_type == 'text/html' and source and Path(source.name).name == 'index.html' and (link := resume_start_links()):
                self.send_header('Link', link)
        elif coach and content_type == 'text/html':
            if source:
                body = source.read(32768)  # Its policy, and its script where the build made that a file.
                source.seek(0)
            policy = re.search(rb'http-equiv="Content-Security-Policy"\s+content="([^"]+)"', body)
            if policy:
                self.send_header('Content-Security-Policy', policy[1].decode() + "; frame-ancestors 'self'")
            # The page links the adapter's stylesheet last, after megabytes of its own, and its script
            # may not run before that stylesheet is in: asked for only then, it held the Coach's start
            # by a round trip. Named here, the browser asks while the page is still arriving. The
            # page's script is named where the build made it a file (scripts/split-coach.mjs): the app
            # reads the name to download it before the Coach starts in the background (warmModules).
            script = re.search(rb'<script type="module" src="(/coach/files/[0-9a-f]{16}\.js)">', body)
            self.send_header('Link', (f'<{script[1].decode()}>; rel=modulepreload, ' if script else '')
                             + '</coach/embedded.css>; rel=preload; as=style')
        elif content_type == 'text/html':
            if link := question_data_link(self.path):
                self.send_header('Link', link)
            if source and Path(source.name).parent == PROJECT:  # The standalone file; the app page is in dist/.
                self.send_header('Content-Security-Policy', "frame-ancestors 'self'")
                self.send_header('Content-Security-Policy-Report-Only', MAIN_CSP)
            else:
                self.send_header('Content-Security-Policy', MAIN_CSP + "; frame-ancestors 'self'")
            # Two cookies that end with the browser session and name nobody: the browser's own count for the
            # AI allowance (visitor), and that it has signed in to this workspace (known_browser).
            if self.server.public_origin:
                issue = lambda value: self.send_header('Set-Cookie', value + '; Path=/; HttpOnly; SameSite=Lax'
                                                       + ('; Secure' if self.server.public_origin.startswith('https://') else ''))
                if not self.visitor():
                    issue(f'wsp_visitor={uuid.uuid4().hex}')
                if self.server.credentials and self.authenticated() and not self.known_browser():
                    issue('wsp_known=' + hmac.new(self.server.browser_key, self.server.credentials, 'sha256').hexdigest())
            self.send_header('X-Frame-Options', 'SAMEORIGIN')
            self.send_header('Permissions-Policy', 'microphone=(self)')
            self.send_header('Strict-Transport-Security', 'max-age=31536000')
            self.send_header('X-Robots-Tag', 'noindex')
        self.end_headers()
        try:
            if self.command != 'HEAD' and status != 304:
                if source:
                    while chunk := (packed or source).read(65536):
                        self.wfile.write(chunk)
                else:
                    self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True

    def error(self, status, message):
        self.respond(status, json.dumps({'error': {'code': 'LOCAL_SERVICE', 'message': message}, 'requestId': self.request_id}).encode())

    def disconnected(self):
        try:
            return bool(select.select([self.connection], [], [], 0)[0]
                        and not self.connection.recv(1, socket.MSG_PEEK))
        except OSError:
            return True

    def live(self, action):
        length = self.headers.get('Content-Length', '')
        if self.command != 'POST' or self.headers.get('Content-Type', '').split(';')[0] != 'application/json' or not length.isdigit() or not 0 < int(length) <= 2 * live_voice.MAX_SDP:
            return self.error(400, 'Voice request is invalid.')
        try:
            data = json.loads(self.request_body)
            if not isinstance(data, dict):
                raise ValueError
            if action == 'delegate' and not self.server.wait_ready(self.server.coach_port):
                return self.admission_error(503, 1)
            operation = live_voice.VoiceOperation(
                live_voice.SESSION_SECONDS if action == 'session' else live_voice.DELEGATE_SECONDS,
                self.disconnected, self.server.controls.ai_slots.release)
            # The worker owns this admission until cleanup completes, even when DNS/connect
            # cannot be interrupted and the caller has already received a deadline response.
            self.ai_admitted = False
            try:
                result = operation.run(lambda: (
                    live_voice.start_session(data.get('sdp'), mode=data.get('mode', 'chat'), quota_checked=True,
                                             operation=operation, request_id=self.request_id)
                    if action == 'session' else
                    live_voice.answer(data.get('transcript'), self.server.coach_port,
                                      context=data.get('studentContext'), operation=operation, request_id=self.request_id)))
            except (OSError, RuntimeError):
                if action == 'session':
                    raise live_voice.VoiceError(503, 'VOICE_NETWORK', 'Could not reach OpenAI. Check the connection and try again.') from None
                result = {'status': 'error', 'content': live_voice.FAILED}
            self.respond(201 if action == 'session' else 200, json.dumps(result).encode())
        except ValueError:
            self.error(400, 'Voice request is invalid.')
        except live_voice.VoiceError as error:
            self.respond(error.status, json.dumps({'error': {'code': error.code, 'message': error.message}, 'requestId': self.request_id}).encode())

    # OpenAI's spoken lines and dictation for every screen, in this process like GPT-Live (the key
    # never leaves it): /api/voice/status, POST /api/voice {text} -> MP3, POST /api/voice/transcribe
    # {audio: base64} -> {text}. Admission and body limits are the paid routes'.
    def audio(self, path):
        if path == '/api/voice/status':
            if self.command not in {'GET', 'HEAD'}:
                return self.error(405, 'Method not allowed.')
            return self.respond(200, json.dumps({'voice': live_voice.configured()}).encode())
        if self.command != 'POST' or self.headers.get('Content-Type', '').split(';')[0] != 'application/json':
            return self.error(400, 'Voice request is invalid.')
        try:
            data = json.loads(self.request_body.read() if hasattr(self.request_body, 'read') else self.request_body)
            if not isinstance(data, dict):
                raise ValueError
            operation = live_voice.VoiceOperation(live_voice.AUDIO_SECONDS, self.disconnected,
                                                  self.server.controls.ai_slots.release)
            self.ai_admitted = False  # The worker owns the admission until it exits, as in live().
            try:
                if path == '/api/voice':
                    mp3 = operation.run(lambda: live_voice.speak(data.get('text'), operation=operation, request_id=self.request_id))
                    return self.respond(200, mp3, 'audio/mpeg')
                result = operation.run(lambda: live_voice.transcribe(data.get('audio'), operation=operation, request_id=self.request_id))
            except (OSError, RuntimeError):
                raise live_voice.VoiceError(503, 'VOICE_NETWORK', 'Could not reach OpenAI. Check the connection and try again.') from None
            self.respond(200, json.dumps(result).encode())
        except (ValueError, UnicodeError):
            self.error(400, 'Voice request is invalid.')
        except live_voice.VoiceError as error:
            self.respond(error.status, json.dumps({'error': {'code': error.code, 'message': error.message}, 'requestId': self.request_id}).encode())

    def proxy(self, port=None, path=None):
        body = self.request_body
        port = port or self.server.backend_port
        if not self.server.wait_ready(port):
            return self.admission_error(503, 1)
        if self.disconnected():
            self.close_connection = True
            return
        upstream = HTTPConnection('127.0.0.1', port, timeout=600)
        headers = {key: self.headers[key] for key in ['Content-Type', 'Accept', 'X-CRM-Request', 'X-WSP-Deep-Think', 'X-WSP-Web-Search', 'Idempotency-Key'] if key in self.headers}
        headers['X-Request-Id'] = self.request_id
        # Per-visitor caps in the Resume engine (coach_run), by a hash so it never sees the address. By the
        # browser's cookie only where there is no address: made-up cookies must not each hold run slots.
        key = self.client_key() or self.visitor()
        if key:
            headers['X-WSP-Visitor'] = hmac.new(VISITOR_KEY, key.encode(), sha256).hexdigest()[:32]
        if body is not None:
            headers['Content-Length'] = str(self.body_length)
        headers['Origin'] = f'http://127.0.0.1:{port}'
        headers['Sec-Fetch-Site'] = 'same-origin'  # The gateway already validated the browser's origin and access.
        started = False
        stop_watch = Event()
        watcher = None
        try:
            upstream.request(self.command, path or self.path, body=body, headers=headers)
            if self.command == 'POST':
                def watch_disconnect():
                    while not stop_watch.wait(.1):
                        try:
                            if self.disconnected():
                                # Wake getresponse/read, not merely close our handle.
                                # The Resume backend then observes EOF and cancels
                                # its owned render tree through the shared runner.
                                if upstream.sock is not None:
                                    upstream.sock.shutdown(socket.SHUT_RDWR)
                                return
                        except OSError:
                            return
                watcher = Thread(target=watch_disconnect, daemon=True)
                watcher.start()
            response = upstream.getresponse()
            # A reply that can go gzipped says so (Vary) in either form; gzipped, upstream's length and ETag no longer describe it.
            whole = self.whole_text(response)
            packed = (gzipped(response.read(), response.getheader('Content-Type', '').startswith('font/'))  # Cut short upstream, read() raises IncompleteRead: a 503, not half a body.
                      if whole and self.command != 'HEAD' and accepts_gzip(self.headers.get('Accept-Encoding')) else None)
            self.send_response(response.status)
            for name, value in response.getheaders():
                if name.lower() not in {'connection', 'transfer-encoding', 'server', 'date', 'x-request-id'} and (packed is None or name.lower() not in {'content-length', 'etag'}):
                    if name.lower() == 'cache-control' and response.status == 200 and self.path.startswith('/fonts/'):
                        value = STATIC_CACHE  # Resume fonts are fixed for the process; stop refetching them.
                    self.send_header(name, value)
            if whole:
                self.send_header('Vary', 'Accept-Encoding')
            if packed is not None:
                self.send_header('Content-Encoding', 'gzip')
                self.send_header('Content-Length', str(len(packed)))
            self.send_header('Connection', 'close')
            self.end_headers()
            started = True
            self.close_connection = True
            if packed is not None:
                self.wfile.write(packed)
            elif self.command != 'HEAD':
                while chunk := response.read1(65536):
                    self.wfile.write(chunk)
                    self.wfile.flush()  # Preserve Coach's event stream.
        except (OSError, TimeoutError, http.client.HTTPException):  # IncompleteRead is not an OSError.
            if not started:
                service = 'Coach' if port == self.server.coach_port else 'Interview' if port == self.server.interview_port else 'Resume Builder'
                self.error(503, f'{service} service is unavailable. Start the workspace and retry. Saved browser data is unchanged.')
        finally:
            stop_watch.set()
            if watcher is not None:
                watcher.join(timeout=.3)
            upstream.close()

    def whole_text(self, response):
        """Whether a proxied reply is one the gateway gzips for a browser that takes it (see GZIP_TYPES)."""
        length = response.getheader('Content-Length', '')
        return (response.status == 200 and not response.getheader('Content-Encoding')
                and length.isdigit() and GZIP_MIN <= int(length) <= GZIP_MAX
                and response.getheader('Content-Type', '').strip().lower().startswith(GZIP_TYPES))

    def client_ip(self):
        if self.server.controls.cloudflare:
            values = self.headers.get_all('CF-Connecting-IP', [])
            if len(values) == 1:
                try:
                    return address_block(trusted_ip(values[0], '', ()))
                except ValueError:
                    pass
        # Several header lines are one list in order (RFC 9110), so a line the visitor sent ahead of the proxy's counts for nothing.
        forwarded = ','.join(self.headers.get_all('X-Forwarded-For', []))
        return address_block(trusted_ip(self.client_address[0], forwarded, self.server.controls.trusted_proxies))

    def client_key(self):
        """This visitor's own address when hosted, or None when it's only the proxy's (shared by everyone)."""
        if not self.server.public_origin:
            return None
        ip = self.client_ip()
        return None if ip == address_block(trusted_ip(self.client_address[0], '', ())) else ip

    def admit(self, weight):
        key = self.client_key()
        return self.server.controls.admit(key or self.client_ip(), weight, hosted=bool(self.server.public_origin),
                                          owner=self.owner_key(), known=key is not None, visitor=self.visitor())

    def cookie(self, name):
        # Read straight from the header: a cookie parser gives up on all of them when another on this site
        # has a value it can't read (a space, a quote, JSON).
        found = re.search(rf'(?:^|;)\s*{name}=([^;]*)', self.headers.get('Cookie', ''))
        return found[1].strip() if found else ''

    def visitor(self):
        """This browser's random cookie, given with the app page where the workspace is hosted: what its AI
        allowance is counted by. It names nobody, is never stored or logged here, and ends with the browser
        session. None without one (the Apple app, a first request) or with a value of another shape. Anyone
        can make one up, which is why an address has a pool too (GatewayControls.admit)."""
        value = self.cookie('wsp_visitor')
        return value if self.server.public_origin and re.fullmatch(r'[0-9a-f]{32}', value) else None

    def owner_key(self):
        return self.headers.get('X-WSP-Owner', '') if len(self.headers.get_all('X-WSP-Owner', [])) == 1 else ''

    def signed_in(self):
        """The owner's session cookie is valid. Without a password set: open on this computer, closed hosted."""
        password = self.server.owner_password
        if not password:
            return not self.server.public_origin
        value = self.cookie('wsp_owner')
        expires = value.partition('.')[0]
        valid = (re.fullmatch(r'[0-9]{1,12}', expires) is not None and int(expires) > time.time()
                 and hmac.compare_digest(value.encode(), owner_session(password, int(expires)).encode()))
        if valid:
            self.owner_cookie = (value, int(expires))
        with self.server.controls.lock:
            return valid and value not in self.server.signed_out

    def session_cookie(self, value, seconds):
        secure = '; Secure' if (self.server.public_origin or '').startswith('https://') else ''
        return f'wsp_owner={value}; Path=/api; Max-Age={seconds}; HttpOnly; SameSite=Strict{secure}'

    def sign_in(self, path):
        if path == '/api/owner/sign-out':
            # A copied cookie must not outlive sign-out. Kept in memory: a restart forgets it, the 12 hours still end it.
            self.owner_cookie = None
            if self.signed_in() and self.owner_cookie:
                now = time.time()
                with self.server.controls.lock:
                    self.server.signed_out = {k: v for k, v in self.server.signed_out.items() if v > now}
                    self.server.signed_out[self.owner_cookie[0]] = self.owner_cookie[1]
            return self.respond(200, b'{"status":"signed_out"}', cookie=self.session_cookie('', 0))
        password = self.server.owner_password
        if not password:
            return self.error(503, 'Sign-in is not set up on this server (WSP_OWNER_PASSWORD).')
        # Five tries per address and 100 in all every 10 minutes, so guessing goes nowhere.
        if self.limited('sign-in', self.client_ip(), 5, 100):
            return self.error(429, 'Too many tries. Wait 10 minutes, then try again.')
        try:
            supplied = json.loads(self.request_body).get('password')
            match = hmac.compare_digest(sha256(supplied.encode()).digest(), sha256(password.encode()).digest())
        except (ValueError, UnicodeError, AttributeError, TypeError):
            match = False
        if not match:
            return self.error(401, 'That password is not right.')
        expires = int(time.time()) + SESSION_SECONDS
        session = owner_session(password, expires)
        with self.server.controls.lock:
            self.server.signed_out.pop(session, None)  # Signed out and back in within the same second.
        self.respond(200, b'{"status":"signed_in"}', cookie=self.session_cookie(session, SESSION_SECONDS))

    def set_account(self, store):
        """The owner changes a student's name or role; their app takes it with the reply to its next batch."""
        try:
            data = json.loads(self.request_body)
            visitor, name, role = data['visitor'], clean_name(data.get('name')), data.get('role')
            if not (isinstance(visitor, str) and re.fullmatch(r'[A-Za-z0-9-]{8,64}', visitor)) or (role is not None and role not in ROLES):
                raise ValueError
        except (ValueError, UnicodeError, KeyError, TypeError):
            return self.error(400, 'Give a student, and a name or a role from the list.')
        try:
            found = store.set_account(visitor, name, role)
        except Unavailable:
            return self.error(503, 'The database is unavailable. Try again shortly.')
        return self.respond(200, b'{"status":"saved"}') if found else self.error(404, 'Unknown student.')

    def owner_data(self, path):
        store = self.server.store
        json_post = self.command == 'POST' and self.headers.get('Content-Type', '').split(';')[0] == 'application/json'
        if path in SIGN_IN_PATHS and json_post:
            return self.sign_in(path)
        if (self.command == 'GET' and path in OWNER_READS) or (path == '/api/owner/student' and json_post):
            # The command center: open on this computer without a password; otherwise only signed in.
            if not self.signed_in():
                return self.error(403, 'Only the owner may read this.')
            if not store:
                return self.error(503, 'No database is set up (DATABASE_URL).')
            if self.command == 'POST':
                return self.set_account(store)
            query = parse_qs(urlsplit(self.path).query)
            try:
                if path == '/api/reports':
                    data = {'reports': store.reports()}
                elif path == '/api/owner/summary':
                    days, role = query.get('days', ['30'])[0], query.get('role', [None])[0]
                    data = store.summary(int(days) if days in {'7', '30', '90'} else 30, role if role in ROLES else None)
                else:
                    visitor = query.get('id', [''])[0]
                    if not re.fullmatch(r'[A-Za-z0-9-]{8,64}', visitor):
                        return self.error(400, 'Unknown visitor.')
                    data = store.visitor(visitor)
            except Unavailable:
                return self.error(503, 'The database is unavailable. Try again shortly.')
            return self.respond(200, json.dumps(data, ensure_ascii=False).encode())
        if not json_post or path not in REPORT_PATHS | {'/api/events'}:
            return self.error(405, 'Method not allowed.')
        if path == '/api/events':
            return self.events(store)
        retryable = b'{"status":"retryable","code":"provider_failure"}'
        if not store:
            return self.respond(503, retryable)
        try:
            report = parse_report(self.request_body, self.headers.get('User-Agent', ''))
        except (ValueError, UnicodeError, TypeError):
            return self.respond(400, b'{"status":"rejected","code":"validation"}')
        # The address first, so a refused request never spends the shared count; no pseudonym goes by address.
        if (self.address_limited('reports-ip', 40)
                or self.limited('reports', report['pseudonym'] or self.client_key() or 'anonymous', 20, 300)):
            return self.respond(429, b'{"status":"rate_limited"}')
        try:
            outcome, received = store.add_report(report)
        except Unavailable:
            return self.respond(503, retryable)
        self.respond(201 if outcome == 'accepted' else 409, json.dumps({'status': outcome, 'acceptedAt': received}).encode())

    def limited(self, kind, key, each, overall, weight=1):
        """Counts `weight` more (0 only checks) for this key (a browser, or for sign-in an address); True
        past its share or everyone's share of the last 10 minutes. Only a call within its key's share
        counts toward everyone's, so one key past its own cap can't use up the overall one. Usage and
        reports go by browser, not IP: on Render every student arrives from the proxy's address. Each
        kind keeps its own counts, and a full table sheds only expired ones, so a flood of made-up
        browsers never resets anyone's count."""
        moment = time.monotonic()
        with self.server.controls.lock:
            windows = self.server.windows.setdefault(kind, {})
            if key not in windows and len(windows) >= 20000:
                windows = self.server.windows[kind] = {k: v for k, v in windows.items() if moment - v[0] <= 600}
                if weight and len(windows) >= 20000:
                    return True
            for slot, cap in ((key, each), (None, overall)):
                start, count = windows.get(slot, (moment, 0))
                if moment - start > 600:
                    start, count = moment, 0
                if weight:  # A check alone leaves no record of its key.
                    windows[slot] = (start, count + weight)
                if count >= cap:
                    return True
        return False

    def address_limited(self, kind, each, weight=1):
        """The same count by visitor address, so made-up browser ids don't each get a fresh allowance."""
        key = self.client_key()
        return key is not None and self.limited(kind, key, each, 10 ** 9, weight)

    def visitor_limited(self, kind, each, overall):
        """Counts as GatewayControls.admit counts AI calls, so students behind one address are not one visitor:
        by browser where it has its cookie (else by its address), for its address's browsers together
        (`address_share` of them, never more than half of everyone's), and for everyone. The two shared
        counts are checked before anything is counted, so a call they refuse starts no count for a made-up
        cookie, and the browser's own before they are spent, so one that keeps asking costs nobody a turn."""
        visitor, address = self.visitor(), self.client_key()
        share = min(each * self.server.controls.address_share, max(each, overall // 2))
        if self.limited(kind, 'all', overall, overall, 0) or (address is not None and self.limited(kind + '-address', address, share, 10 ** 9, 0)):
            return True
        if self.limited(kind + '-browser', visitor, each, 10 ** 9) if visitor else self.address_limited(kind + '-ip', each):
            return True
        if address is not None and self.limited(kind + '-address', address, share, 10 ** 9):
            return True  # Another of its browsers took the last of the share since the check.
        return self.limited(kind, 'all', overall, overall)

    def events(self, store):
        # Usage is best effort: the browser backs off on a refusal rather than retry.
        if not store:
            return self.respond(503, b'{"status":"unavailable"}')
        try:
            rows, browser = parse_events(json.loads(self.request_body))
        except (ValueError, UnicodeError, TypeError):
            return self.respond(400, b'{"status":"rejected"}')
        if self.address_limited('events-ip', 180) or self.limited('events', browser['visitor'], 60, 6000):
            return self.respond(429, b'{"status":"rate_limited"}')
        try:
            change = store.add_events(rows, browser)
        except Unavailable:
            return self.respond(503, b'{"status":"unavailable"}')
        self.respond(202, json.dumps({'status': 'accepted', **({'account': change} if change else {})}, ensure_ascii=False).encode())

    def route(self, path):
        if path == '/_internal/ai-admission':
            return self.internal_admission()
        if not self.allowed():
            return self.error(403, 'Only this workspace may access the service.')
        access = self.access()
        if access == 429:
            self.retry_after = 600
            return self.respond(429, json.dumps({'error': {'code': 'LOGIN_LOCKED', 'message': 'Too many wrong passwords from this network. Wait 10 minutes, then try again.'}, 'requestId': self.request_id}).encode())
        if access == 401:
            return self.respond(401, json.dumps({'error': {'code': 'AUTH_REQUIRED', 'message': 'Sign in to this workspace.'}, 'requestId': self.request_id}).encode(), authenticate=True)
        if any(segment in {'.', '..'} for segment in path.split('/')):
            return self.error(403, 'Invalid asset or endpoint path.')
        if ';' in path and path.startswith(('/api/', '/coach-api/')):
            return self.error(404, 'Unknown endpoint.')  # The Resume engine drops ;params, which would dodge paid-route admission.
        # Proxied requests and every other body read take a slot, so at most WSP_MAX_REQUESTS bodies sit in memory;
        # static GETs never wait for one.
        if self.command == 'POST' or path == '/version' or path.startswith(('/api/', '/coach-api/', '/fonts/')):
            key = self.client_key() if self.command == 'POST' else None
            if key:  # One visitor can't hold every slot by sending bodies slowly; page loads (fonts, GETs) stay free.
                if not self.server.controls.hold(key):
                    return self.admission_error(503, 1)
                self.client_held = key
            if not self.server.slots.acquire(timeout=1):
                return self.admission_error(503, 1)
            self.slot_admitted = True
        if self.command == 'POST' and not self.read_body(path):
            return
        # One openings watch serves everyone: hosted visitors read it; only the owner turns it off or clears "New".
        if (path == '/api/job-watch' and self.command == 'POST' and self.server.public_origin and not self.signed_in()
                and body_field(self.request_body, 'action') != 'status'):
            return self.error(403, 'Only the workspace owner can change the openings watch.')
        if self.command == 'POST':
            paid = paid_route(path, self.request_body)
            if paid:
                weight, self.provider = paid
                if not self.server.controls.ai_slots.acquire(blocking=False):
                    return self.admission_error(503, 1)
                self.ai_admitted = True
                status, retry = self.admit(weight)
                if status != 200:
                    return self.admission_error(status, retry)
        if path in {'/coach-api/live/session', '/coach-api/live/delegate'}:
            return self.live(path.rsplit('/', 1)[1])
        if path in {'/api/voice', '/api/voice/status', '/api/voice/transcribe'}:
            return self.audio(path)
        if path in OWNER_PATHS:
            return self.owner_data(path)
        if path == '/api/tracker':  # The banks' own job boards, kept up to date in the background (tracker_feeds.py).
            if self.command not in {'GET', 'HEAD'}:
                return self.error(405, 'Method not allowed.')
            body, packed, tag = tracker_feeds.TRACKER.reply()
            if accepts_gzip(self.headers.get('Accept-Encoding')):  # Each encoding is its own representation, so its own ETag.
                return self.respond(200, packed, encoding='gzip', tag=tag[:-1] + '-gzip"')
            return self.respond(200, body, encoding='identity', tag=tag)
        if path == '/version' and self.command in {'GET', 'HEAD'}:
            return self.proxy(self.server.interview_port)
        if path.startswith('/coach-api/'):
            if not re.fullmatch(r'/coach-api/(?:coach(?:/[a-z-]+)?|books(?:/[A-Za-z0-9:._/-]+)?|study-playlists/(?:status|generate))', path):
                return self.error(404, 'Unknown Coach endpoint.')
            return self.proxy(self.server.coach_port, self.path.replace('/coach-api/', '/api/', 1))
        if re.fullmatch(r'/api/(?:drill(?:/status)?|session|interview|plan(?:/next)?)', path):
            return self.proxy(self.server.interview_port)
        if path in DOC_RENDERS and self.visitor_limited('render', 60, 600):
            return self.admission_error(429, 60)
        # A refresh fetches every firm's job board, so visitors share a small allowance of them.
        if (path == '/api/jobs' and self.command == 'POST' and body_field(self.request_body, 'refresh') is True
                and self.visitor_limited('jobs-refresh', 6, 60)):
            return self.admission_error(429, 60)
        if path.startswith(('/api/', '/fonts/')):
            return self.proxy()
        if self.command not in {'GET', 'HEAD'}:
            return self.error(405, 'Method not allowed.')
        if path == '/healthz':
            health = {'ok': True, 'service': 'wsp-workspace', 'workspace': WORKSPACE_ID,
                      'children': {name: self.server.readiness[port].is_set() if port in self.server.readiness else None
                                   for name, port in [('resume', self.server.backend_port), ('coach', self.server.coach_port), ('interview', self.server.interview_port)]},
                      'draining': self.server.draining.is_set()}
            if not self.server.public_origin:
                health['coachPort'] = self.server.coach_port
            return self.respond(200, json.dumps(health).encode())
        embedded = path.startswith('/resume-builder/')
        coach = path.startswith('/coach/')
        kept = False  # Asked for under the address of the Resume Builder's files as they are now.
        if embedded:
            if versioned := RESUME_VERSIONED.fullmatch(path):
                path = '/resume-builder/' + versioned[2]
            page = path in {'/resume-builder/', '/resume-builder/index.html'}
            if versioned or page:
                try:
                    version, stamp = resume_version()
                except OSError:  # A build is replacing the files: no page yet, and a file as any file is served.
                    if page:
                        return self.error(404, 'Build the Wall Street Prep app and Resume Builder assets before opening this page.')
                    version, stamp = None, {}
                kept = bool(versioned) and versioned[1] == version
                if page and not kept:
                    query = urlsplit(self.path).query
                    # A browser may remember for a week where the plain address led, and so asks once, for the
                    # page there. The page of a version that has passed is asked for every time, and leads on.
                    return self.respond(307, b'', 'text/plain; charset=utf-8', embedded=True,
                                        location=f'/resume-builder/v/{version}/' + (f'?{query}' if query else ''),
                                        cache='no-store' if versioned else 'private, max-age=604800')
        if coach:
            base, name = PROJECT / 'coach', path.removeprefix('/coach/') or 'index.html'
            if file := COACH_FILE.fullmatch(name):
                base, name = COACH_FILES, file[1]
            elif name not in {'index.html', 'embedded.js', 'embedded.css'}:
                return self.error(404, 'Unknown Coach asset.')
        elif path in {'/resume-builder/embedded.css', '/resume-builder/embedded.mjs'}:
            base, name = ROOT, path.rsplit('/', 1)[1]
        elif embedded:
            base, name = ROOT / 'app', path.removeprefix('/resume-builder/') or 'index.html'
        else:
            base, name = PROJECT / 'dist', path.lstrip('/') or 'index.html'
            if name == 'WSP Interview Prep.html':
                base = PROJECT
        target = (base / name).resolve()
        if not target.is_relative_to(base.resolve()):
            return self.error(403, 'Invalid asset path.')
        if not target.is_file() and not embedded and '.' not in name.rsplit('/', 1)[-1]:
            target = base / 'index.html'
        if not target.is_file():
            if path.startswith('/assets/'):  # A stale chunk is a plain miss, not a service error.
                return self.respond(404, b'Not found\n', 'text/plain; charset=utf-8')
            return self.error(404, 'Build the Wall Street Prep app and Resume Builder assets before opening this page.')
        mime = 'text/javascript' if target.suffix in {'.js', '.mjs'} else mimetypes.guess_type(target.name)[0] or 'application/octet-stream'
        compressible = bool(COMPRESSIBLE.search(target.name))
        with target.open('rb') as source, ExitStack() as opened:
            if coach and name == 'index.html' and (split := built_copy(source, COACH_FILES, '.html')):
                source = opened.enter_context(split)
            # Kept for a year only as the file the version was read from: one replaced since belongs to the next.
            kept = kept and mime != 'text/html' and stamp.get(str(target)) == file_stamp(os.fstat(source.fileno()))
            accepted = self.headers.get('Accept-Encoding')
            brotli = compressible and accepts_gzip(accepted, 'br') and built_copy(source, BROTLI_DIR, '.br')
            packed = brotli or compressible and accepts_gzip(accepted) and gzip_copy(source)
            self.respond(200, None, mime, embedded=embedded, coach=coach, source=source,
                         packed=opened.enter_context(packed) if packed else None,
                         encoding='br' if brotli else 'identity' if compressible else None,
                         cache='private, max-age=31536000, immutable' if kept else file_cache(path, mime))

    do_GET = dispatch
    do_POST = dispatch
    do_HEAD = dispatch


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', default='127.0.0.1')
    parser.add_argument('--port', type=int, default=int(os.environ.get('PORT', '18897')))
    parser.add_argument('--backend-port', type=int, default=18895)
    parser.add_argument('--coach-port', type=int, default=4195)
    parser.add_argument('--interview-port', type=int, default=18896)
    args = parser.parse_args()
    try:
        origin = public_origin(os.environ.get('WSP_PUBLIC_ORIGIN') or os.environ.get('RENDER_EXTERNAL_URL', ''))
        auth = credentials(os.environ)
    except ValueError as error:
        parser.error(str(error))
    server = WorkspaceHTTPServer((args.host, args.port), Handler)
    server.public_origin = origin
    server.credentials = auth
    server.backend_port = args.backend_port
    server.coach_port = args.coach_port
    server.interview_port = args.interview_port
    print(f'WSP workspace: {origin or f"http://{args.host}:{args.port}"}/', flush=True)
    def stop(signum, _frame):
        raise SystemExit(128 + signum)
    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, stop)
    try:
        server.serve_forever()
    finally:
        server.socket.close()  # Nothing accepts now: refuse new connections instead of holding them through the drain.
        server.drain()
        server.server_close()
