from __future__ import annotations

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from copy import deepcopy
from base64 import b64encode
from functools import lru_cache
import json
import mimetypes
import os
from pathlib import Path
import re
from urllib.parse import urlparse
from deployment import app_port, bind_address, public_origin

import ai_service
import provider_guard
from ai_service import AIError, provider_status, check_connection, coach_reply, coach_title, generate_intake_proposals, organize_pasted_resume, propose_rewrites, validate_intake_proposal, validate_proposal
from coach_edits import validate as validate_coach_edits
import coach_run
from keyword_gaps import keyword_gaps
import quality_review
import docs_service
from render_process import CANCELLED, disconnected
from ats_score import ats_block, ring_score
from banker_score import banker_block
from document_io import (
    available_fonts,
    available_contact_delimiters,
    DOCX_MIME,
    PDF_MIME,
    ImportUploadError,
    LayoutOverflow,
    audit_with_page_fit,
    build_docx,
    build_pdf,
    font_bytes,
    import_audit_upload,
    import_upload,
)
from line_refine import POLICY as MARGIN_POLICY
from tailor_service import tailor_resume
from job_catalog import CATALOG, JobGone, firm_directory
from watch_jobs import WATCH
from gmail_service import GMAIL
from voice_service import voice_status, configure_voice, transcribe_audio
from resume_core import (
    SCHEMA_VERSION,
    LIMITS,
    _validate_text,
    TEMPLATE_SPEC,
    analyze_resume,
    blank_resume,
    editable_fields,
    match_job,
    validate_resume,
    validate_json_metadata,
)


ROOT = Path(__file__).resolve().parent
MAX_BODY_BYTES = LIMITS["maxRequestBytes"]
STATIC_FILES = {
    "/wsp-navigation.mjs": "wsp-navigation.mjs",
    "/wsp-ats-score.mjs": "wsp-ats-score.mjs",
    "/wsp-voice.mjs": "wsp-voice.mjs",
    "/embedded.mjs": "embedded.mjs",
    "/embedded.css": "embedded.css",
    "/": "index.html",
    "/index.html": "index.html",
    "/styles.css": "styles.css",
    "/app.js": "app.js",
    "/startup.mjs": "startup.mjs",
    "/crm.mjs": "crm.mjs",
    "/crm-state.mjs": "crm-state.mjs",
    "/crm.css": "crm.css",
    "/voice.mjs": "voice.mjs",
    "/voice-orb.bundle.js": "voice-orb.bundle.js",
    "/voice-capture.worklet.js": "voice-capture.worklet.js",
    "/coach-rich-text.bundle.js": "coach-rich-text.bundle.js",
    "/coach-renderer.mjs": "coach-renderer.mjs",
    "/state.mjs": "state.mjs",
    "/sync.mjs": "sync.mjs",
    "/coach-storage.mjs": "coach-storage.mjs",
    "/saved-jobs.mjs": "saved-jobs.mjs",
    "/inline-format.mjs": "inline-format.mjs",
    "/bullet-editor.mjs": "bullet-editor.mjs",
    "/page-editor.mjs": "page-editor.mjs",
    "/bullet-layout.mjs": "bullet-layout.mjs",
    "/presentation.mjs": "presentation.mjs",
    "/presentation-consistency.mjs": "presentation-consistency.mjs",
    "/docs-editor.mjs": "docs-editor.mjs",
    "/document-store.mjs": "document-store.mjs",
    "/document-mapping.mjs": "document-mapping.mjs",
    "/docs-workspace.mjs": "docs-workspace.mjs",
    "/docs-workspace.css": "docs-workspace.css",
    "/docs-render.html": "docs-render.html",
    "/docs-render.css": "docs-render.css",
    "/docs-render.mjs": "docs-render.mjs",
    "/design.json": "design.json",
    "/assets/brand/wsp-logo-reverse.svg": "assets/brand/wsp-logo-reverse.svg",
    "/assets/brand/wsp-favicon.svg": "assets/brand/wsp-favicon.svg",
    "/assets/brand/wsp-coach.png": "assets/brand/wsp-coach.png",
    "/assets/fonts/InterVariable.woff2": "assets/fonts/InterVariable.woff2",
    "/assets/katex-0.16.47/katex.min.css": "assets/katex-0.16.47/katex.min.css",
}
STATIC_FILES.update({
    "/" + path.relative_to(ROOT).as_posix(): path.relative_to(ROOT).as_posix()
    for path in (ROOT / "assets/katex-0.16.47/fonts").glob("*.woff2")
})
STATIC_FILES.update({
    "/" + path.relative_to(ROOT).as_posix(): path.relative_to(ROOT).as_posix()
    for path in (ROOT / "assets/figma").glob("*")
    if path.is_file() and path.suffix in {".svg", ".png"}
})
STATIC_FILES["/assets/test-resumes/manifest.json"] = "assets/test-resumes/manifest.json"
STATIC_FILES["/assets/test-resumes/demo-library.json"] = "assets/test-resumes/demo-library.json"
STATIC_FILES.update({
    "/" + path.relative_to(ROOT).as_posix(): path.relative_to(ROOT).as_posix()
    for path in (ROOT / "assets/test-resumes").glob("*")
    if path.is_file() and path.suffix in {".pdf", ".docx"}
})


@lru_cache(maxsize=128)
def _icon_data_url(relative: str) -> bytes:
    content_type = "image/svg+xml" if relative.endswith(".svg") else "image/png"
    return b"data:" + content_type.encode() + b";base64," + b64encode((ROOT / STATIC_FILES["/" + relative]).read_bytes())


def static_asset_bytes(relative: str) -> bytes:
    body = (ROOT / relative).read_bytes()
    if relative in {"index.html", "styles.css", "app.js", "bullet-editor.mjs"}:
        # Ship approved icons with their callers: a proxy 502 must not erase a
        # control or a CSS active/phone variant. No client retries or new assets.
        def inline_icon(match):
            asset = match[2].decode("ascii")
            if "/" + asset not in STATIC_FILES:
                return match[0]
            return match[1] + _icon_data_url(asset) + match[1]

        body = re.sub(rb'''(["'])(assets/figma/[a-z0-9-]+\.(?:svg|png))\1''', inline_icon, body)
    return body


FONT_ROUTES = {
    "/fonts/garamond-regular.ttf": "regular",
    "/fonts/garamond-bold.ttf": "bold",
    "/fonts/garamond-italic.ttf": "italic",
    "/fonts/garamond-bold-italic.ttf": "bold-italic",
}

for font_id in available_fonts():
    if font_id != "garamond":
        for face in ("regular", "bold", "italic", "bold-italic"):
            FONT_ROUTES[f"/fonts/{font_id}-{face}.ttf"] = (face, font_id)


def _slug(value: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9]+", "-", value).strip("-").lower()
    return cleaned[:60] or "resume"


def _ai_status() -> dict:
    return provider_status()


def bootstrap() -> dict:
    library = validate_backup(json.loads((ROOT / "assets/test-resumes/demo-library.json").read_text()))
    canonical = next(resume for resume in library["resumes"] if resume["id"] == library["activeResumeId"])
    return {
        "schemaVersion": SCHEMA_VERSION,
        "gradeRubricVersion": ai_service.GRADE_RUBRIC_VERSION,
        "checklistVersion": "resume-checklist-2",
        "limits": dict(LIMITS),
        "marginPolicy": MARGIN_POLICY,
        "contactDelimiters": available_contact_delimiters(),
        "canonicalResume": canonical,
        "initialLibrary": library,
        "blankResume": blank_resume(),
        "template": TEMPLATE_SPEC,
        "fonts": available_fonts(),
        "editableFields": editable_fields(canonical),
        "ai": _ai_status(),
        "voice": voice_status(),
    }


def _migrate_presentation(resume):
    if not isinstance(resume, dict):
        raise ValueError("Resume must be an object.")
    if "presentation" not in resume:
        resume["presentation"] = {"preset": "classic", "accent": "ink"}
    presentation = resume["presentation"]
    if isinstance(presentation, dict) and "preset" not in presentation:
        legacy = presentation.get("template")
        presentation["preset"] = legacy if isinstance(legacy, str) and legacy in {"classic", "wsp", "compact"} else "classic"
    if isinstance(presentation, dict):
        presentation.setdefault("accent", "ink")


def validate_backup(payload: object) -> dict:
    if not isinstance(payload, dict) or payload.get("schemaVersion") != SCHEMA_VERSION:
        raise ValueError("Backup schema is unsupported.")
    validate_json_metadata(payload)
    try:
        size = len(json.dumps(payload, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode("utf-8"))
    except (TypeError, UnicodeError) as exc:
        raise ValueError("Backup must contain safe JSON metadata.") from exc
    if size > LIMITS["maxBackupBytes"]:
        raise ValueError("Backup exceeds the size limit.")
    payload = deepcopy(payload)
    payload.setdefault("libraryRevision", 0)
    payload.setdefault("revisions", {})
    resumes = payload.get("resumes")
    if not isinstance(resumes, list) or not 1 <= len(resumes) <= LIMITS["maxResumes"]:
        raise ValueError("Backup must contain between 1 and 50 resumes.")
    for resume in resumes:
        _migrate_presentation(resume)
        validate_resume(resume)
    ids = {resume["id"] for resume in resumes}
    if len(ids) != len(resumes):
        raise ValueError("Backup contains duplicate resume IDs.")
    active = payload.get("activeResumeId")
    if active not in ids:
        raise ValueError("Backup active resume does not exist.")
    revisions = payload.get("revisions", {})
    if not isinstance(revisions, dict):
        raise ValueError("Backup revisions must be an object.")
    for resume_id, items in revisions.items():
        if resume_id not in ids or not isinstance(items, list) or len(items) > LIMITS["maxRevisions"]:
            raise ValueError("Backup revision history is malformed.")
        seen_revisions = set()
        for item in items:
            if not isinstance(item, dict) or not isinstance(item.get("resume"), dict):
                raise ValueError("Backup contains a malformed revision.")
            _migrate_presentation(item["resume"])
            validate_resume(item["resume"])
            if item["resume"]["id"] != resume_id:
                raise ValueError("Backup revision belongs to another resume.")
            for key in ("id", "createdAt", "label"):
                _validate_text(item.get(key), "Revision " + key, required=True)
            if item["id"] in seen_revisions:
                raise ValueError("Backup contains duplicate revision IDs.")
            seen_revisions.add(item["id"])
    if "defaultResumeId" in payload and payload["defaultResumeId"] not in ids:
        raise ValueError("The default resume is missing from this backup.")
    notes = payload.get("notes", {})
    if not isinstance(notes, dict) or len(notes) > LIMITS["maxResumes"]:
        raise ValueError("Backup review notes are malformed.")
    for resume_id, items in notes.items():
        if resume_id not in ids or not isinstance(items, list) or len(items) > LIMITS["maxNotesPerResume"]:
            raise ValueError("Backup review notes are malformed.")
        seen = set()
        for note in items:
            if not isinstance(note, dict) or not {"id", "text", "nodeId", "field", "createdAt", "resolved"}.issubset(note):
                raise ValueError("Backup contains an invalid review note.")
            if not all(isinstance(note[key], str) and len(note[key]) <= LIMITS["maxFieldChars"] and not re.search(r"[\x00-\x08\x0e-\x1f]", note[key]) for key in ("id", "text", "nodeId", "field", "createdAt")):
                raise ValueError("Backup contains invalid review note text.")
            if not note["id"] or note["id"] in seen or not note["text"].strip() or len(note["text"]) > LIMITS["maxNoteChars"] or not note["createdAt"] or not isinstance(note["resolved"], bool):
                raise ValueError("Backup contains an invalid review note.")
            seen.add(note["id"])
    if "libraryRevision" in payload and (type(payload["libraryRevision"]) is not int or payload["libraryRevision"] < 0):
        raise ValueError("Backup library revision must be a nonnegative integer.")
    for resume_id in ids:
        payload["revisions"].setdefault(resume_id, [])
    return payload


class ResumeHTTPServer(ThreadingHTTPServer):
    # A proxy can fan out the editor's assets faster than Python accepts them.
    # Keep pending connections queued instead of using Python 3.12's backlog of 5.
    request_queue_size = 128


class Handler(BaseHTTPRequestHandler):
    server_version = "ResumeBuilder/1"

    def log_message(self, format: str, *args) -> None:
        # BaseHTTPRequestHandler includes raw URLs (and malformed request text).
        # Only fixed fields and a validated correlation ID may reach the log.
        status = str(args[1]) if format == '"%s" %s %s' and len(args) == 3 else ""
        try:
            provider_guard.LOGGER.info(json.dumps({
                "requestId": provider_guard.request_id(provider_guard.REQUEST_ID.get() or getattr(self, "headers", {}).get("X-Request-Id")),
                "surface": "resume_http",
                "method": self.command if getattr(self, "command", None) in {"GET", "HEAD", "POST", "OPTIONS"} else "OTHER",
                "status": int(status) if re.fullmatch(r"[1-5]\d{2}", status) else None,
            }))
        except Exception:
            pass  # Logging must not affect the response.

    def _security_headers(self) -> None:
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        # Browser annotation overlays inject inline CSS for their UI and position.
        # Permit those styles while keeping scripts and network access same-origin.
        self.send_header(
            "Content-Security-Policy",
            "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; font-src 'self' data:; "
            "img-src 'self' data: blob:; connect-src 'self' blob: wss://generativelanguage.googleapis.com; object-src 'none'; base-uri 'none'; frame-ancestors 'none'",
        )

    def _send_json(self, payload: object, status: int = 200) -> None:
        if getattr(self, "_coach_stream", False):
            try:
                if status >= 400:
                    error = payload["error"]
                    self._send_coach_event({"type": "error", "error": error["message"], "code": error["code"], "status": status})
                else:
                    self._send_coach_event({"type": "result", "result": payload})
            except OSError:
                pass
            return
        body = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode()
        self._send_bytes(body, "application/json; charset=utf-8", status=status)

    def _send_coach_event(self, payload: dict) -> None:
        if getattr(self, "_coach_disconnected", False):
            return
        body = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode()
        try:
            self.wfile.write(b"data: " + body + b"\n\n")
            self.wfile.flush()
        except OSError:
            self._coach_disconnected = True
            raise

    def _start_coach_stream(self) -> None:
        self._coach_stream = True
        self.close_connection = True
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache, no-store")
        self.send_header("X-Accel-Buffering", "no")
        self.send_header("Connection", "close")
        self._security_headers()
        self.end_headers()
        self.wfile.flush()

    def _send_bytes(self, body: bytes, content_type: str, *, filename: str | None = None, cache: str = "no-store", status: int = 200) -> None:
        try:
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", cache)
            if filename:
                self.send_header("Content-Disposition", f'attachment; filename="{filename}"')
            self._security_headers()
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            # Navigation or an aborted fetch can close the client mid-response.
            # Do not attempt a second HTTP error response on that connection.
            self.close_connection = True

    def _request_error(self, exc: Exception) -> str:
        """Our own ValueErrors are sentences written for the student. Anything else (a KeyError, a TypeError, a
        library's ValueError) could expose internals, so it gets a plain message and only its type reaches the log."""
        text = str(exc) if type(exc) is ValueError else ""
        if re.fullmatch(r"[^\n]{0,299}[.?!]", text):
            return text
        provider_guard.LOGGER.info(json.dumps({
            "requestId": provider_guard.request_id(provider_guard.REQUEST_ID.get() or self.headers.get("X-Request-Id")),
            "event": "invalid_request", "error": type(exc).__name__}))
        return "This request couldn't be read. Reload the page and try again."

    def _request_origin(self) -> str:
        host = self.headers.get("Host", "").lower()
        hosted = public_origin()
        if hosted and host == urlparse(hosted).netloc.lower():
            return hosted
        # Disposable Chromium workers access only our loopback listener.
        if self.client_address[0] in {"127.0.0.1", "::1"} and host in {
                f"127.0.0.1:{self.server.server_port}", f"localhost:{self.server.server_port}"}:
            return "http://" + host
        raise PermissionError("This host is not configured for Resume Builder.")

    def _send_file(self, path: Path, content_type: str, *, cache: str) -> None:
        # SuperDoc's engine/worker assets are large. Reading each into a Python
        # bytes object retains tens of MB across HTTP worker allocator arenas.
        with path.open('rb') as source:
            try:
                self.send_response(200)
                self.send_header('Content-Type', content_type)
                self.send_header('Content-Length', str(os.fstat(source.fileno()).st_size))
                self.send_header('Cache-Control', cache)
                self._security_headers()
                self.end_headers()
                if self.command != 'HEAD':
                    while chunk := source.read(65536):
                        self.wfile.write(chunk)
            except (BrokenPipeError, ConnectionResetError):
                self.close_connection = True

    def _check_local_request(self) -> None:
        expected = self._request_origin()
        if self.headers.get("Origin") and self.headers["Origin"] != expected:
            raise PermissionError("Cross-origin requests are not allowed.")

    def _read_json(self) -> dict:
        self._check_local_request()
        content_type = self.headers.get("Content-Type", "").split(";", 1)[0].strip().lower()
        if content_type != "application/json":
            raise ValueError("API requests must use application/json.")
        raw_length = self.headers.get("Content-Length", "")
        if not raw_length.isdigit():
            raise ValueError("Content-Length is required.")
        length = int(raw_length)
        if length <= 0 or length > MAX_BODY_BYTES:
            raise ValueError("Request body exceeds the safe size limit.")
        try:
            payload = json.loads(self.rfile.read(length))
        except json.JSONDecodeError as exc:
            raise ValueError("Request body is not valid JSON.") from exc
        if not isinstance(payload, dict):
            raise ValueError("Request body must be a JSON object.")
        return payload

    def do_GET(self) -> None:
        try:
            path = urlparse(self.path).path
            if path == "/healthz":
                self._send_json({"ok": True})
                return
            self._check_local_request()
            if path == "/api/bootstrap":
                self._send_json(bootstrap())
                return
            if path == "/api/firm-directory":
                self._send_json({"firms": firm_directory()})
                return
            if path == "/api/job-watch":
                self._send_json(WATCH.status())
                return
            if path in FONT_ROUTES:
                self._send_bytes(font_bytes(*(FONT_ROUTES[path] if isinstance(FONT_ROUTES[path], tuple) else (FONT_ROUTES[path],))), "font/ttf", cache="no-cache")
                return
            relative = STATIC_FILES.get(path)
            if path.startswith("/assets/superdoc/"):
                asset = (ROOT / path.lstrip("/")).resolve()
                if asset.is_relative_to((ROOT / "assets/superdoc").resolve()) and asset.is_file():
                    relative = str(asset.relative_to(ROOT))
            if relative:
                target = ROOT / relative
                content_type = mimetypes.guess_type(target.name)[0] or "application/octet-stream"
                if target.suffix in {".js", ".mjs"}:
                    content_type = "text/javascript; charset=utf-8"
                elif target.suffix == ".css":
                    content_type = "text/css; charset=utf-8"
                elif target.suffix == ".html":
                    content_type = "text/html; charset=utf-8"
                elif target.suffix == ".svg":
                    content_type = "image/svg+xml"
                elif target.suffix == ".woff2":
                    content_type = "font/woff2"
                cache = "no-cache" if path.startswith("/assets/") else "no-store"
                if relative in {'index.html', 'styles.css', 'app.js', 'bullet-editor.mjs'}:
                    self._send_bytes(static_asset_bytes(relative), content_type, cache=cache)
                else:
                    self._send_file(target, content_type, cache=cache)
                return
            self._send_json({"error": {"code": "NOT_FOUND", "message": "Resource not found."}}, 404)
        except PermissionError as exc:
            self._send_json({"error": {"code": "LOCAL_ONLY", "message": str(exc)}}, 403)
        except FileNotFoundError:
            self._send_json({"error": {"code": "NOT_FOUND", "message": "Resource not found."}}, 404)

    def do_POST(self) -> None:
        request_token = provider_guard.REQUEST_ID.set(provider_guard.request_id(self.headers.get("X-Request-Id")))
        token = CANCELLED.set(lambda: disconnected(self.connection))
        try:
            self._handle_post()
        finally:
            CANCELLED.reset(token)
            provider_guard.REQUEST_ID.reset(request_token)

    def _handle_post(self) -> None:
        try:
            data = self._read_json()
            path = urlparse(self.path).path
            if path.startswith("/api/crm/gmail/"):
                if public_origin():
                    raise PermissionError("Hosted Gmail is unavailable: the desktop OAuth connection is one shared server session. Use the local app for Gmail.")
                origin = self.headers.get("Origin")
                if self.headers.get("X-CRM-Request") != "1" or (origin and origin != self._request_origin()):
                    raise PermissionError("Gmail requests must come from this CRM window.")
                if path == "/api/crm/gmail/status":
                    self._send_json(GMAIL.status())
                elif path == "/api/crm/gmail/connect":
                    self._send_json(GMAIL.connect(data.get("client")))
                elif path == "/api/crm/gmail/disconnect":
                    self._send_json(GMAIL.disconnect())
                elif path == "/api/crm/gmail/preview":
                    self._send_json(GMAIL.preview(data.get("email"), data.get("pageToken", "")))
                else:
                    self._send_json({"error": {"code": "NOT_FOUND", "message": "Gmail route not found."}}, 404)
            elif path.startswith("/api/voice/"):
                if self.headers.get("Origin") != self._request_origin():
                    raise PermissionError("Voice requests must come from this app.")
                actions = {"/api/voice/configure": configure_voice, "/api/voice/transcribe": transcribe_audio}
                if path not in actions:
                    raise ValueError("Unknown voice action.")
                self._send_json(actions[path](data))
            elif path == "/api/docs/render":
                self._send_json(docs_service.render_request(data))
            elif path == "/api/docs/seed":
                self._send_bytes(build_docx(validate_resume(data.get('resume')), check_fit=False), DOCX_MIME)
            elif path == "/api/docs/finish":
                self._send_json(docs_service.finish_text_edit(data))
            elif path == "/api/docs/coach":
                self._send_json(docs_service.coach(data))
            elif path == "/api/docs/validate":
                self._send_json(docs_service.validate_proposal(data))
            elif path == "/api/docs/pdf":
                self._send_bytes(docs_service.pdf_request(data), PDF_MIME, filename="resume.pdf")
            elif path == "/api/analyze":
                resume = validate_resume(data.get("resume"))
                source_text = data.get("sourceText", "")
                if not isinstance(source_text, str):
                    raise ValueError("Audit source text must be text.")
                assessment = ai_service.assessment_context(resume)
                audit = audit_with_page_fit(resume, source_text, keep_pdf=True)
                pdf = audit.pop("pdf", None)
                analysis = analyze_resume(resume, page_fit=audit["pageFit"], bullet_lines=audit["bulletLines"], bullet_layouts=audit["bulletLayouts"],
                                          as_of=assessment["asOfDate"])
                ink: list = []  # the exported PDF is read once: the ATS read-back also measures where the page's text ends
                ats = ats_block(resume, pdf, audit["pageFit"], analysis["asOfDate"], ink)
                banker = banker_block(resume, analysis, ats, {"bullets": audit["bulletLayouts"], "ink": ink})
                self._send_json({**analysis, "ats": ring_score(ats, banker), "banker": banker, "assessmentContext": assessment, "audit": audit})
            elif path == "/api/quality-review":
                self._send_json(quality_review.review(validate_resume(data.get("resume"))))
            elif path == "/api/job-match":
                self._send_json(keyword_gaps(match_job(data.get("resume"), data.get("jobText", "")), data.get("resume"), data.get("baseResume")))
            elif path == "/api/tailor":
                self._send_json(tailor_resume(data))
            elif path == "/api/jobs":
                if not isinstance(data.get("refresh", False), bool):
                    raise ValueError("Refresh must be true or false.")
                self._send_json(CATALOG.listing(refresh=data.get("refresh", False)))
            elif path == "/api/job-watch":
                action = data.get("action")
                if action == "status":
                    result = WATCH.status()
                elif action == "configure":
                    result = WATCH.configure(data.get("enabled"))
                elif action == "check":
                    result = WATCH.request_check()
                elif action == "acknowledge":
                    result = WATCH.acknowledge()
                else:
                    raise ValueError("Choose a watch action.")
                self._send_json(result)
            elif path == "/api/job":
                self._send_json(CATALOG.detail(data.get("id")))
            elif path == "/api/proposals":
                self._send_json(propose_rewrites(data))
            elif path == "/api/validate-proposal":
                self._send_json(validate_proposal(data))
            elif path == "/api/intake-proposals":
                self._send_json(generate_intake_proposals(data))
            elif path == "/api/validate-intake-proposal":
                self._send_json(validate_intake_proposal(data))
            elif path == "/api/validate-coach-edits":
                self._send_json(validate_coach_edits(data))
            elif path in {"/api/coach-run/start", "/api/coach-run/step", "/api/coach-run/cancel"}:
                if self.headers.get("Origin") != self._request_origin():
                    raise PermissionError("Coach runs must come from this app.")
                action = path.rsplit("/", 1)[-1]
                # The gateway names a hosted visitor by a hash of their address; anything else is no visitor.
                visitor = self.headers.get("X-WSP-Visitor", "")
                visitor = visitor if re.fullmatch(r"[0-9a-f]{32}", visitor) else ""
                perform = {"start": lambda body: coach_run.create(body, visitor), "step": coach_run.step, "cancel": coach_run.cancel}[action]
                accepts_stream = any(value.split(";", 1)[0].strip().lower() == "text/event-stream" for value in self.headers.get("Accept", "").split(","))
                if action != "cancel" and accepts_stream:
                    self._start_coach_stream()
                    with ai_service.public_reply_stream(lambda text: self._send_coach_event({"type": "reply", "text": text})):
                        self._send_json(perform(data))
                else:
                    self._send_json(perform(data))
            elif path == "/api/coach":
                self._send_json(coach_reply(data))
            elif path == "/api/chat-title":
                self._send_json(coach_title(data))
            elif path == "/api/ai/connection":
                if self.headers.get("Origin") != self._request_origin():
                    raise PermissionError("Connection tests must come from this app.")
                self._send_json(check_connection(data))
            elif path == "/api/import":
                self._send_json(organize_pasted_resume(data) if "text" in data else {"resume": import_upload(data)})
            elif path == "/api/import-audit":
                self._send_json(import_audit_upload(data))
            elif path == "/api/audit":
                source_text = data.get("sourceText", "")
                if not isinstance(source_text, str):
                    raise ValueError("Audit source text must be text.")
                self._send_json({"audit": audit_with_page_fit(validate_resume(data.get("resume")), source_text)})
            elif path == "/api/validate":
                resume = validate_resume(data.get("resume"))
                self._send_json({"valid": True, "editableFields": editable_fields(resume)})
            elif path == "/api/validate-backup":
                self._send_json({"valid": True, "backup": validate_backup(data.get("backup"))})
            elif path in {"/api/pdf", "/api/docx", "/api/export/pdf", "/api/export/docx"}:
                resume = validate_resume(data.get("resume"))
                title = _slug(resume.get("title", "resume"))
                if path.endswith("/pdf"):
                    self._send_bytes(build_pdf(resume), PDF_MIME, filename=f"{title}.pdf")
                else:
                    self._send_bytes(build_docx(resume), DOCX_MIME, filename=f"{title}.docx")
            else:
                self._send_json({"error": {"code": "NOT_FOUND", "message": "API route not found."}}, 404)
        except AIError as exc:
            diagnostics = {"diagnostics": exc.diagnostics} if getattr(exc, "diagnostics", None) else {}
            self._send_json({"error": {"code": exc.code, "message": str(exc), **diagnostics}}, exc.status)
        except ImportUploadError as exc:
            self._send_json({"error": {"code": exc.code, "message": str(exc)}}, exc.status)
        except LayoutOverflow as exc:
            self._send_json(
                {
                    "error": {
                        "code": "LAYOUT_OVERFLOW",
                        "message": str(exc),
                        "nodeId": exc.node_id,
                        "field": exc.field,
                    }
                },
                422,
            )
        except PermissionError as exc:
            self._send_json({"error": {"code": "LOCAL_ONLY", "message": str(exc)}}, 403)
        except JobGone as exc:
            self._send_json({"error": {"code": "NOT_FOUND", "message": str(exc)}}, 404)
        except (ValueError, KeyError, TypeError) as exc:
            self._send_json({"error": {"code": "INVALID_REQUEST", "message": self._request_error(exc)}}, 400)
        except Exception:
            self._send_json({"error": {"code": "SERVER_ERROR", "message": "The local server could not complete this request."}}, 500)


if __name__ == "__main__":
    server = ResumeHTTPServer(bind_address(), Handler)
    print(f"AI Resume Builder listening on {server.server_address[0]}:{app_port()}", flush=True)
    WATCH.start()
    try:
        server.serve_forever()
    finally:
        WATCH.stop.set()
        WATCH.wake.set()
        server.server_close()
