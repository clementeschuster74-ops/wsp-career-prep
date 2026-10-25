#!/bin/sh
# Puts src/data into the app bundle as content.json (see export-content.mjs). Fails if the question
# data lock (src/data/manifest.json), the question count or the IDs don't match the source.
# Run by the app's "Sync content" build phase, or by hand with an output path.
set -eu
cd "$(dirname "$0")/../.."
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v node >/dev/null || { echo "error: node 22 is needed to sync the question content"; exit 1; }
out="${1:-${TARGET_BUILD_DIR:?}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:?}/content.json}"
# Nothing it reads changed since the last sync.
if [ -f "$out" ] && [ -z "$(find src/data scripts/question-data.mjs Apple/scripts/export-content.mjs -newer "$out" -print -quit)" ]; then
  exit 0
fi
node scripts/question-hashes.mjs
node Apple/scripts/export-content.mjs "$out"
