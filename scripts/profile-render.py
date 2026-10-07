"""Linux-only, synthetic render probe. Log memory/roles, never document or secrets.

Usage: python scripts/profile-render.py visual|pdf|image [--render-log]
--render-log writes to PID 1 stdout so evidence survives an OOM restart.
"""
import base64
import hashlib
import json
import os
import re
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "runtime/resume"))
mode = sys.argv[1]
assert mode in {"visual", "pdf", "image"}
output = open("/proc/1/fd/1", "w", buffering=1) if "--render-log" in sys.argv else sys.stdout


def emit(kind, **fields):
    print("WSP_RENDER_PROFILE " + json.dumps({"at": datetime.now(timezone.utc).isoformat(),
          "mode": mode, "kind": kind, **fields}), file=output, flush=True)


def memory():
    processes = []
    for folder in Path("/proc").glob("[0-9]*"):
        try:
            args = (folder / "cmdline").read_bytes().split(b"\0")
            name = Path(args[0].decode().split(' ', 1)[0]).name or (folder / 'comm').read_text().strip()
            if not any(term in name for term in ("python", "node", "chrome")):
                continue
            status = dict(line.split(":", 1) for line in (folder / "status").read_text().splitlines() if ":" in line)
            try:
                rollup = dict(line.split(":", 1) for line in (folder / "smaps_rollup").read_text().splitlines() if ":" in line)
            except OSError:  # Zombie processes have no mappings; still report them.
                rollup = {}
            match = re.search(rb'(?:^|[\x00 ])--type=([a-z-]+)', b'\0'.join(args)) if 'chrome' in name else None
            role = match[1].decode() if match else 'main'
            processes.append({"pid": int(folder.name), "ppid": int(status["PPid"]), "name": name,
                              "role": role, "state": status['State'].strip().split()[0], "rssKiB": int(status.get("VmRSS", "0 kB").split()[0]),
                              "pssKiB": int(rollup.get("Pss", "0 kB").split()[0]),
                              "privateKiB": sum(int(rollup.get(key, "0 kB").split()[0]) for key in ("Private_Clean", "Private_Dirty"))})
        except (OSError, ValueError, UnicodeError, KeyError):
            pass  # A disposable process may exit during sampling.
    return {"containerBytes": int(Path("/sys/fs/cgroup/memory.current").read_text()), "processes": processes}


done = threading.Event()
failures = []


def render():
    try:
        if mode == "visual":
            os.environ['PORT'] = '18895'
            from resume_vision import capture_resume
            library = json.loads((ROOT / "resume-builder/app/assets/test-resumes/demo-library.json").read_text())
            resume = next(item for item in library["resumes"] if item["id"] == library["defaultResumeId"])
            result = capture_resume(resume)
            emit("result", imageBytes=len(base64.b64decode(result["image"].split(",", 1)[1])),
                 width=result["width"], height=result["height"], bullets=len(result["bullets"]))
        else:
            raw = (ROOT / "resume-builder/app/assets/test-resumes/06-score-10-marcus-lee-investment-banking-analyst.docx").read_bytes()
            data = {"document": {"data": base64.b64encode(raw).decode(), "sha256": hashlib.sha256(raw).hexdigest(), "revision": "1"},
                    "allowMultipage": True, "image": True}
            origin = "http://127.0.0.1:18895"
            endpoint = "/api/docs/pdf" if mode == "pdf" else "/api/docs/render"
            request = Request(origin + endpoint, json.dumps(data).encode(), headers={"Content-Type": "application/json", "Origin": origin})
            with urlopen(request, timeout=90) as response:
                body = response.read()
                assert body.startswith(b"%PDF-") if mode == "pdf" else json.loads(body)["image"].startswith("data:image/png;base64,")
                emit("result", status=response.status, responseBytes=len(body))
    except Exception as error:
        failures.append(type(error).__name__)
        emit("failed", errorType=type(error).__name__)
    finally:
        done.set()


emit("idle", **memory())
threading.Thread(target=render, daemon=True).start()
peak = 0
while not done.is_set():
    sample = memory()
    peak = max(peak, sample["containerBytes"])
    emit("sample", **sample)
    done.wait(0.2)
for _ in range(5):
    emit("released", **memory())
    time.sleep(0.2)
emit("complete", peakBytes=peak)
sys.exit(bool(failures))
