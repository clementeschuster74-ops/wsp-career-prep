"""Serial native checks. Only newly created simulators are ever booted or removed."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time
from datetime import datetime

ROOT = Path(__file__).resolve().parents[2]
MATRIX = ("WSPPrep iPhone 17e", "WSPPrep iPhone 18 Pro Max", "WSPPrep iPad mini", "WSPPrep iPad Pro 13")


def run(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def capacity(wait=0):
    """Load and free disk may settle for up to `wait` seconds: a new simulator's first boot pushes the
    1-minute load past 200, and a deleted simulator's space comes back a little later."""
    cpus = os.cpu_count() or 1
    deadline = time.monotonic() + wait
    while True:
        load = os.getloadavg()[0]
        free = shutil.disk_usage(ROOT).free / 1024**3
        # Leave headroom for Xcode and one simulator; never stop another session to obtain it.
        if free >= 10 and load <= cpus * 2:
            return
        if time.monotonic() >= deadline:
            raise RuntimeError(f"Host busy: load {load:.1f} on {cpus} CPUs, {free:.1f} GiB free. "
                               "Need load <= twice CPU count and >= 10 GiB free before native checks.")
        time.sleep(15)


def destinations(devices):
    result = []
    for name in MATRIX:
        matches = [(runtime, d) for runtime, entries in devices.items()
                   if '.iOS-' in runtime for d in entries
                   if d.get('isAvailable') and d['name'] == name]
        if len(matches) != 1:
            raise RuntimeError(f"Expected one available {name} reference device, found {len(matches)}.")
        runtime, device = matches[0]
        result.append((name, device['deviceTypeIdentifier'], runtime))
    return result


def test(destination, label, output):
    log = output / f"{label}.log"
    print(f"Testing {label}; log: {log}", flush=True)
    with log.open('w') as stream:
        subprocess.run([
            'xcodebuild', '-project', str(ROOT / 'Apple/WSPPrep.xcodeproj'),
            '-scheme', 'WSPPrep', '-configuration', 'Debug',
            '-destination', destination, '-destination-timeout', '60',
            '-derivedDataPath', str(ROOT / 'output/apple/DerivedData'),
            '-resultBundlePath', str(output / f'{label}.xcresult'),
            '-jobs', '1', '-parallel-testing-enabled', 'NO',
            '-maximum-concurrent-test-simulator-destinations', '1',
            'CODE_SIGN_IDENTITY=-', 'test',
        ], cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, check=True)


def main():
    if run('git', 'branch', '--show-current') != 'apple-native':
        raise RuntimeError('Native checks must run from the apple-native worktree.')
    capacity()
    refs = destinations(json.loads(run('xcrun', 'simctl', 'list', 'devices', 'available', '-j'))['devices'])
    output = ROOT / 'output/apple' / datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    output.mkdir(parents=True)
    test('platform=macOS', 'macOS', output)
    for index, (name, kind, runtime) in enumerate(refs):
        capacity(wait=900)
        # Reuse only the reference device's type/runtime, never its data or running process.
        device = run('xcrun', 'simctl', 'create', f'WSPPrep check {output.name} {index}', kind, runtime)
        try:
            test(f'platform=iOS Simulator,id={device}', name.replace(' ', '-'), output)
        finally:
            subprocess.run(['xcrun', 'simctl', 'shutdown', device], capture_output=True)
            subprocess.run(['xcrun', 'simctl', 'delete', device], check=True)
    print(f'All native destinations passed: {output}')


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, subprocess.CalledProcessError) as error:
        print(f'Native checks stopped: {error}', file=sys.stderr)
        sys.exit(1)
