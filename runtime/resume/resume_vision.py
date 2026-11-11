"""Capture the actual resume HTML for Coach without changing the user's browser."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
from threading import BoundedSemaphore, Lock
from deployment import app_port
from render_process import renderer_env, run_renderer

# ponytail: one browser for the 512 MB instance; increase only with measured headroom.
_RENDER_SLOTS = BoundedSemaphore(1)
_STATUS_LOCK = Lock()
_renderer_ready = None


def renderer_status() -> dict:
    global _renderer_ready
    # Dependencies do not change inside a deployed image. Do not import all of
    # Playwright in a second Node process every time a rendered preview bootstraps.
    # Failed probes are not cached: local installation can recover without restart.
    with _STATUS_LOCK:
        if _renderer_ready is None:
            result = _probe_renderer()
            if not result['available']:
                return result
            _renderer_ready = result
        return dict(_renderer_ready)


def _probe_renderer() -> dict:
    node = os.environ.get('RESUME_NODE') or shutil.which('node')
    if not node:
        return {"available": False, "code": "RENDERER_NODE_MISSING", "message": "Install Node.js or set RESUME_NODE."}
    try:
        result = subprocess.run([node, '--max-old-space-size=64', '--max-semi-space-size=4', '--input-type=module', '-e',
            "import { chromium } from 'playwright'; import { existsSync } from 'node:fs'; process.exit(existsSync(chromium.executablePath()) ? 0 : 2)"],
            cwd=Path(__file__).parent, capture_output=True, timeout=5, check=False)
        if result.returncode == 0:
            return {"available": True, "code": None, "message": "Renderer dependencies available; rendering verified per request."}
        code = "RENDERER_BROWSER_MISSING" if result.returncode == 2 else "RENDERER_PLAYWRIGHT_MISSING"
        return {"available": False, "code": code, "message": "Run npm ci and npx playwright install chromium."}
    except (OSError, subprocess.SubprocessError):
        return {"available": False, "code": "RENDERER_UNAVAILABLE", "message": "Check RESUME_NODE and the local renderer installation."}


def capture_resume(resume: dict) -> dict:
    node = os.environ.get('RESUME_NODE') or shutil.which('node')
    if not node:
        raise ValueError('Node.js is required to render the resume for Coach.')
    if not _RENDER_SLOTS.acquire(timeout=5):
        # Typed, so Coach does not spend another paid redraft on a busy browser.
        from ai_service import AIError  # ai_service imports this module at load.
        raise AIError('AI_RENDERER_BUSY', 'Coach is rendering another resume. Try again shortly.', 503)
    try:
        result = run_renderer(
            [node, '--max-old-space-size=64', '--max-semi-space-size=4', str(Path(__file__).with_name('snapshot_resume.mjs'))],
            input=json.dumps({'resume': resume, 'port': app_port()}),
            timeout=30, env=renderer_env(),
        )
        result.check_returncode()
        image = json.loads(result.stdout)
        if not image.get('image', '').startswith('data:image/png;base64,') or len(image['image']) > 4_000_000:
            raise ValueError('Invalid preview image')
        image['sha256'] = hashlib.sha256(image['image'].encode()).hexdigest()
        return image
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError, ValueError, RuntimeError) as exc:
        raise ValueError('The current resume preview could not be rendered. Reopen the app and try again.') from exc
    finally:
        _RENDER_SLOTS.release()
