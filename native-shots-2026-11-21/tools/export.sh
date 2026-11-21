#!/bin/sh
# Copies a ParityShots result bundle's screenshots out under their screen names.
# Usage: export.sh <result.xcresult> <out-dir>
set -e
tmp=$(mktemp -d)
xcrun xcresulttool export attachments --path "$1" --output-path "$tmp" >/dev/null
mkdir -p "$2"
python3 - "$tmp" "$2" <<'PY'
import json, re, shutil, sys
src, out = sys.argv[1:]
for test in json.load(open(f"{src}/manifest.json")):
    for a in test["attachments"]:
        name = re.sub(r"_0_[0-9A-F-]{36}", "", a["suggestedHumanReadableName"])
        if not name.endswith(".png"): name += ".png"
        shutil.copy(f"{src}/{a['exportedFileName']}", f"{out}/{name}")
PY
rm -rf "$tmp"
