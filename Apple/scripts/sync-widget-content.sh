#!/bin/sh
# Puts the bank's question numbers and wordings into the widget extension as daily-questions.json
# (about 180 KB, so the widget never reads the app's 3.6 MB content.json): the same locked content
# sync-content.sh checks and exports. Run by the widget's "Sync widget content" build phase.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
full="${DERIVED_FILE_DIR:?}/content.json"
out="${TARGET_BUILD_DIR:?}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:?}/daily-questions.json"
mkdir -p "$(dirname "$full")" "$(dirname "$out")"
"$here/sync-content.sh" "$full"
if [ -f "$out" ] && [ ! "$full" -nt "$out" ]; then
  exit 0
fi
node -e '
const fs = require("fs");
const content = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
const rows = Object.values(content.questions).flat().map((x) => [x.number, x.q]);
fs.writeFileSync(process.argv[2], JSON.stringify(rows));
' "$full" "$out"
