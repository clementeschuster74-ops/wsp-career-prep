"""Shared listener/renderer settings; public origins come only from server configuration."""
import os
from urllib.parse import urlsplit


def app_port():
    port = int(os.environ.get("PORT") or os.environ.get("RESUME_APP_PORT", "8787"))
    if not 1 <= port <= 65535:
        raise ValueError("PORT must be between 1 and 65535.")
    return port


def public_origin():
    value = os.environ.get("RESUME_PUBLIC_ORIGIN") or os.environ.get("RENDER_EXTERNAL_URL", "")
    value = value.rstrip("/")
    if not value:
        if os.environ.get("RENDER") == "true":
            raise ValueError("Render must provide RENDER_EXTERNAL_URL.")
        return ""
    parsed = urlsplit(value)
    if (parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password
            or parsed.path or parsed.query or parsed.fragment or parsed.port not in {None, 443}):
        raise ValueError("The public origin must be one complete HTTPS origin.")
    host = parsed.hostname.encode("idna").decode("ascii")
    return "https://" + (f"[{host}]" if ":" in host else host)


def bind_address():
    host = os.environ.get("RESUME_BIND_HOST")
    if host is not None and host not in {"127.0.0.1", "0.0.0.0"}:
        raise ValueError("RESUME_BIND_HOST must be 127.0.0.1 or 0.0.0.0.")
    return (host or ("0.0.0.0" if public_origin() or os.environ.get("PORT") else "127.0.0.1"), app_port())
