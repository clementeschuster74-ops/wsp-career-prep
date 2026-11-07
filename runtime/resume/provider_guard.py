"""Bound paid transport lifetime, including blocking urllib reads and retries."""
from contextvars import ContextVar, copy_context
from functools import wraps
import json
import logging
import math
import os
import re
import socket
from threading import BoundedSemaphore, Event, Thread
import time
from uuid import uuid4

from render_process import CANCELLED

REQUEST_ID = ContextVar("provider_request_id", default="")
_ACTIVE = ContextVar("provider_operation", default=None)
_SLOTS = BoundedSemaphore(8)
LOGGER = logging.getLogger(__name__)
LOGGER.setLevel(logging.INFO)
LOGGER.propagate = False
if not LOGGER.handlers:
    LOGGER.addHandler(logging.StreamHandler())


class ResponseTooLarge(ValueError):
    pass


def request_id(value):
    return value if isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{8,80}", value) else uuid4().hex


def check():
    from ai_service import AIError
    if os.environ.get("AI_DISABLED", "").strip().lower() in {"1", "true", "yes"}:
        raise AIError("AI_UNAVAILABLE", "AI is temporarily unavailable.", 503)
    state = _ACTIVE.get()
    if state and time.monotonic() >= state["deadline"]:
        raise AIError("AI_TIMEOUT", "AI request timed out. Try again.", 504)
    if CANCELLED.get()():
        raise AIError("AI_CANCELLED", "The request was cancelled. Nothing was changed.", 503)


def remaining(maximum):
    check()
    state = _ACTIVE.get()
    return min(maximum, state["deadline"] - time.monotonic()) if state else maximum


def track(response):
    """Shutdown the socket, not a buffered file lock, when its caller leaves."""
    state = _ACTIVE.get()
    if state:
        state["socket"] = getattr(getattr(getattr(response, "fp", None), "raw", None), "_sock", None)
        if state["stop"].is_set():
            _shutdown(state)
    check()
    return response


def _shutdown(state):
    connection = state.get("socket")
    if connection is not None:
        try:
            connection.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass


def read(response, maximum):
    track(response)
    chunks, size = [], 0
    read_chunk = getattr(response, "read1", response.read)
    while True:
        check()
        chunk = read_chunk(min(65536, maximum + 1 - size))
        check()
        if not chunk:
            return b"".join(chunks)
        size += len(chunk)
        if size > maximum:
            raise ResponseTooLarge("Provider response exceeded the safe size limit")
        chunks.append(chunk)


def usage(payload):
    state = _ACTIVE.get()
    raw = payload.get("usage", payload.get("usageMetadata")) if isinstance(payload, dict) else None
    if state and isinstance(raw, dict):
        for key in ("input_tokens", "output_tokens", "total_tokens", "promptTokenCount", "candidatesTokenCount", "totalTokenCount"):
            value = raw.get(key)
            if type(value) is int and 0 <= value <= 1_000_000_000:
                state["usage"][key] = state["usage"].get(key, 0) + value


def bounded(default_seconds):
    """A late DNS/connect worker retains its slot; cancellation cannot fan it out."""
    def decorate(operation):
        @wraps(operation)
        def run(*args, **kwargs):
            from ai_service import AIError
            seconds = kwargs.get("timeout_seconds", default_seconds)
            if type(seconds) not in (int, float) or not math.isfinite(seconds) or seconds <= 0:
                raise ValueError("AI request timeout must be positive.")
            check()
            if not _SLOTS.acquire(blocking=False):
                raise AIError("AI_UNAVAILABLE", "AI is temporarily unavailable.", 503)
            started = time.monotonic()
            stopped, finished = Event(), Event()
            state = {"deadline": started + seconds, "stop": stopped, "usage": {}}
            result = {}
            context, caller_cancelled = copy_context(), CANCELLED.get()
            def work():
                token = _ACTIVE.set(state)
                cancel_token = CANCELLED.set(lambda: stopped.is_set() or caller_cancelled())
                try:
                    check()
                    result["value"] = operation(*args, **kwargs)
                except BaseException as error:
                    result["error"] = error
                finally:
                    CANCELLED.reset(cancel_token)
                    _ACTIVE.reset(token)
                    _SLOTS.release()
                    finished.set()
            worker = Thread(target=lambda: context.run(work), name="ai-provider", daemon=True)
            outcome = "failed"
            try:
                try:
                    worker.start()
                except RuntimeError:
                    _SLOTS.release()
                    raise
                while True:
                    check()
                    remaining_seconds = state["deadline"] - time.monotonic()
                    if remaining_seconds <= 0:
                        raise AIError("AI_TIMEOUT", "AI request timed out. Try again.", 504)
                    if finished.wait(min(.05, remaining_seconds)):
                        if "error" in result:
                            raise result["error"]
                        outcome = "complete"
                        return result["value"]
            except AIError as error:
                outcome = error.code
                raise
            finally:
                stopped.set()
                if not finished.is_set():
                    _shutdown(state)
                try:
                    LOGGER.info(json.dumps({
                        "requestId": request_id(REQUEST_ID.get()), "operation": operation.__module__ + "." + operation.__name__,
                        "durationMs": round((time.monotonic() - started) * 1000), "status": outcome, **state["usage"],
                    }))
                except Exception:
                    pass  # Diagnostics must not fail an otherwise successful operation.
        return run
    return decorate
