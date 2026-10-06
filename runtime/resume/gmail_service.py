"""Local, read-only Gmail connection. OAuth credentials never leave server memory."""
from __future__ import annotations

import base64
from datetime import datetime, timezone
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import re
import secrets
import threading
import time
from urllib.error import HTTPError, URLError
from urllib.parse import parse_qs, urlencode, urlparse
from urllib.request import Request, urlopen
import webbrowser

SCOPE = "https://www.googleapis.com/auth/gmail.readonly"
TOKEN_URL = "https://oauth2.googleapis.com/token"
API_URL = "https://gmail.googleapis.com/gmail/v1/users/me/"
EMAIL = re.compile(r"[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+\Z")


def request_json(url, *, form=None, token=None):
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    body = urlencode(form).encode() if form is not None else None
    if body is not None:
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    try:
        with urlopen(Request(url, data=body, headers=headers), timeout=20) as response:
            raw = response.read(2 * 1024 * 1024 + 1)
        if len(raw) > 2 * 1024 * 1024:
            raise ValueError("Google returned more data than this preview can handle.")
        result = json.loads(raw)
        if not isinstance(result, dict):
            raise ValueError("Google returned an invalid response. Try again.")
        return result
    except HTTPError as exc:
        # Never surface provider bodies: OAuth responses can contain credentials.
        if exc.code == 401:
            raise ValueError("Gmail access expired or was revoked. Disconnect locally, then reconnect.") from None
        if exc.code == 403:
            raise ValueError("Google denied access. Enable Gmail API in your project and allow Gmail read access when connecting. Your organisation may also restrict access.") from None
        if exc.code == 429:
            raise ValueError("Google is rate limiting requests. Wait a moment and try again.") from None
        raise ValueError(f"Google could not complete the request (HTTP {exc.code}). Try reconnecting.") from None
    except (URLError, TimeoutError, OSError, json.JSONDecodeError):
        raise ValueError("Could not reach Google. Check your connection and try again.") from None


class GmailConnection:
    def __init__(self):
        self.lock = threading.RLock()
        self.token = ""
        self.email = ""
        self.expires = 0
        self.pending = None
        self.error = ""
        self.generation = 0

    def status(self):
        with self.lock:
            if self.token and time.time() >= self.expires:
                self.token = ""
                self.email = ""
                self.error = "Gmail access expired. Connect again to continue."
            return {"connected": bool(self.token), "email": self.email, "pending": self.pending is not None,
                    "error": self.error, "expiresAt": int(self.expires * 1000) if self.token else None}

    def disconnect(self):
        with self.lock:
            self.generation += 1
            pending, self.pending = self.pending, None
            self.token = self.email = self.error = ""
            self.expires = 0
        if pending:
            pending["timer"].cancel()
            pending["server"].shutdown()
            pending["server"].server_close()
        return self.status()

    def connect(self, client):
        config = client.get("installed") if isinstance(client, dict) else None
        if not isinstance(config, dict):
            raise ValueError("Choose a Google OAuth client JSON for a Desktop app, downloaded from your own Google Cloud project.")
        client_id, client_secret = config.get("client_id"), config.get("client_secret")
        if not isinstance(client_id, str) or not re.fullmatch(r"[A-Za-z0-9_-]{5,200}\.apps\.googleusercontent\.com", client_id):
            raise ValueError("The Desktop OAuth client ID is missing or invalid.")
        if not isinstance(client_secret, str) or not 1 <= len(client_secret) <= 300 or any(c.isspace() for c in client_secret):
            raise ValueError("The Desktop OAuth client secret is missing or invalid.")
        with self.lock:
            if self.pending or self.token:
                raise ValueError("Disconnect the current Gmail session before connecting another account.")
            self.generation += 1
            generation = self.generation
            self.error = ""
            state, verifier = secrets.token_urlsafe(32), secrets.token_urlsafe(64)
            connection = self

            class Callback(BaseHTTPRequestHandler):
                def log_message(self, *_args):
                    pass  # OAuth codes and state must never appear in request logs.

                def do_GET(self):
                    parsed = urlparse(self.path)
                    values = parse_qs(parsed.query)
                    valid = (len(self.path) < 16384 and parsed.path == "/oauth/callback"
                             and self.headers.get("Host") == f"127.0.0.1:{self.server.server_port}"
                             and len(values.get("state", [])) == 1
                             and secrets.compare_digest(values["state"][0], state))
                    with connection.lock:
                        valid = valid and connection.generation == generation and connection.pending is not None and not connection.pending.get('claimed')
                        if valid:
                            pending = connection.pending
                            pending['claimed'] = True
                    if not valid:
                        self.send_response(400)
                        self.end_headers()
                        self.wfile.write(b"This sign-in request is invalid or expired. Return to the CRM.")
                        return
                    pending["timer"].cancel()
                    message = "Gmail connected. You can close this tab and return to the CRM."
                    try:
                        if values.get("error") or len(values.get("code", [])) != 1:
                            raise ValueError("Google sign-in was cancelled. Connect again when you are ready.")
                        token = request_json(TOKEN_URL, form={"client_id": client_id, "client_secret": client_secret,
                            "code": values["code"][0], "code_verifier": verifier, "redirect_uri": redirect,
                            "grant_type": "authorization_code"})
                        access = token.get("access_token")
                        if (not isinstance(access, str) or not access or len(access) > 8192
                                or token.get("token_type", "").lower() != "bearer"
                                or SCOPE not in token.get("scope", SCOPE).split()):
                            raise ValueError("Google did not grant Gmail read access. Connect again and allow that permission.")
                        profile = request_json(API_URL + "profile", token=access)
                        email = profile.get("emailAddress", "")
                        if not isinstance(email, str) or not EMAIL.fullmatch(email):
                            raise ValueError("Google did not return a valid Gmail account.")
                        duration = min(3600, max(1, int(token.get("expires_in", 3600))))
                        with connection.lock:
                            if connection.generation == generation:
                                connection.token, connection.email = access, email
                                connection.expires = time.time() + duration - min(30, duration / 2)
                            else:
                                message = "This sign-in was cancelled in the CRM. You can close this tab."
                    except (ValueError, TypeError, AttributeError):
                        message = "Gmail could not connect. Return to the CRM and try again. Check that Gmail API is enabled and this account is an OAuth test user."
                        with connection.lock:
                            if connection.generation == generation:
                                connection.error = message
                    finally:
                        with connection.lock:
                            if connection.generation == generation:
                                connection.pending = None
                        try:
                            body = message.encode()
                            self.send_response(200)
                            self.send_header("Content-Type", "text/plain; charset=utf-8")
                            self.send_header("Content-Length", str(len(body)))
                            self.send_header("Cache-Control", "no-store")
                            self.send_header("Referrer-Policy", "no-referrer")
                            self.end_headers()
                            self.wfile.write(body)
                        finally:
                            self.server.shutdown()
                            self.server.server_close()

            server = ThreadingHTTPServer(("127.0.0.1", 0), Callback)
            server.daemon_threads = True
            redirect = f"http://127.0.0.1:{server.server_port}/oauth/callback"

            def expire():
                with self.lock:
                    if self.generation != generation or self.pending is None:
                        return
                    self.pending = None
                    self.error = "Google sign-in timed out. Connect again to retry."
                server.shutdown()
                server.server_close()

            timer = threading.Timer(300, expire)
            timer.daemon = True
            self.pending = {"server": server, "timer": timer}
            threading.Thread(target=server.serve_forever, daemon=True).start()
            timer.start()
        challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
        url = "https://accounts.google.com/o/oauth2/v2/auth?" + urlencode({
            "client_id": client_id, "redirect_uri": redirect, "response_type": "code", "scope": SCOPE,
            "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
            "access_type": "online", "prompt": "select_account consent"})
        # ponytail: session-only access; use an OS keychain if persistent sign-in becomes necessary.
        try:
            opened = webbrowser.open(url, new=2)
        except webbrowser.Error:
            opened = False
        return {**self.status(), "authorizationUrl": url, "browserOpened": bool(opened)}

    def preview(self, email, page_token=""):
        if not isinstance(email, str) or len(email) > 320 or not EMAIL.fullmatch(email):
            raise ValueError("Add a valid contact email before importing Gmail history.")
        if not isinstance(page_token, str) or len(page_token) > 2048 or any(c.isspace() for c in page_token):
            raise ValueError("The Gmail page reference is invalid. Start the preview again.")
        with self.lock:
            if not self.status()["connected"]:
                raise ValueError("Connect Gmail before importing conversation history.")
            token, account, generation = self.token, self.email, self.generation
        params = {"q": f'{{from:"{email}" to:"{email}"}}', "maxResults": 25, "includeSpamTrash": "false"}
        if page_token:
            params["pageToken"] = page_token
        result = request_json(API_URL + "messages?" + urlencode(params), token=token)
        messages = result.get("messages", [])
        if not isinstance(messages, list) or len(messages) > 25:
            raise ValueError("Google returned an invalid message list. Try again.")
        # ponytail: fetch 25 headers sequentially; use a small worker pool if latency warrants it.
        rows = []
        for message in messages:
            message_id = message.get("id", "") if isinstance(message, dict) else ""
            if not isinstance(message_id, str) or not re.fullmatch(r"[a-fA-F0-9]{1,100}", message_id):
                raise ValueError("Google returned an invalid message reference.")
            query = urlencode([("format", "metadata"), *(('metadataHeaders', name) for name in ['Subject', 'From', 'To', 'Date'])])
            item = request_json(API_URL + f"messages/{message_id}?{query}", token=token)
            headers = {h.get("name", "").lower(): h.get("value", "") for h in item.get("payload", {}).get("headers", [])}
            thread_id = item.get("threadId", "")
            if not isinstance(thread_id, str) or not re.fullmatch(r"[a-fA-F0-9]{1,100}", thread_id):
                raise ValueError("Google returned an invalid thread reference.")
            try:
                date = datetime.fromtimestamp(int(item["internalDate"]) / 1000, timezone.utc).isoformat()
            except (KeyError, ValueError, TypeError, OverflowError, OSError):
                raise ValueError("Google returned an invalid message date.") from None
            rows.append({"id": message_id, "threadId": thread_id, "date": date,
                         **{name: str(headers.get(name, ""))[:2000] for name in ['subject', 'from', 'to']}})
        with self.lock:
            if self.generation != generation:
                raise ValueError("The Gmail connection changed. Open the preview again.")
        return {"account": account, "messages": rows, "nextPageToken": result.get("nextPageToken", "")}


GMAIL = GmailConnection()
