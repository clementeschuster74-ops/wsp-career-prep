#!/usr/bin/env bash
# The CI gate: `npm run check`, run by ci.yml after `npm ci` and the Resume runtime's pip install.
# Order matters: the gateway tests need dist/.
set -euxo pipefail
cd "$(dirname "$0")/.."

# The last step audits the Python dependencies; say so now, not after ten minutes of other checks.
python3 -c 'import pip_audit' 2>/dev/null || {
  echo 'npm run check needs pip-audit on Python 3.12, as CI has: python3 -m pip install pip-audit==2.10.1' >&2
  exit 1
}

npm run typecheck
npm run lint
npm run format:check
node_modules/.bin/vitest run --maxWorkers=1
npm run build # includes the bundle budget
npm run build:api
npm run build:single # the Dockerfile builds it too
# The SuperDoc engine and the Coach's question file are built, not tracked: each must come out with
# the hash its manifest pins.
node scripts/build-embedded.mjs
# Runtime manifest hashes match the packaged files.
node -e "const {createHash} = require('node:crypto'), {readFileSync} = require('node:fs');
const stale = require('./runtime/manifest.json').files.filter((f) => createHash('sha256').update(readFileSync('runtime/' + f.path)).digest('hex') !== f.packagedSha256);
if (stale.length) { console.error('Stale packagedSha256:', stale.map((f) => f.path)); process.exit(1) }"
node scripts/check-api.mjs
node scripts/question-hashes.mjs # question data unchanged
# Whitespace in every tracked file as it is on disk; patches, PDFs, font licences (kept as their
# authors wrote them) and the generated, hash-pinned voice_service.py are exempt.
git diff --check "$(git hash-object -t tree /dev/null)" -- . ':!*.patch' ':!*.pdf' ':!*-OFL.txt' ':!runtime/resume/voice_service.py'
python3 -m unittest discover -s resume-builder -p 'test_*.py'
node runtime/coach/scripts/check-provider-guards.mjs
node runtime/coach/scripts/check-native-search.mjs
node runtime/coach/scripts/check-student-context.mjs
# Assemble the Resume runtime as the Dockerfile does, in a throwaway folder so the checkout stays
# clean, then run its offline tests.
resume=$(mktemp -d)
trap 'rm -rf "$resume"' EXIT
cp -R runtime/resume/. resume-builder/app/. "$resume"/
cp resume-builder/embedded.css resume-builder/embedded.mjs "$resume"/
(cd "$resume" && npm run test:offline)
# The speed budgets on the whole workspace, started on spare ports: every non-AI route's p95, then
# how fast the log-in and Home open on a slow 4G phone and how much JavaScript Home waits for.
# The split Coach page and the Brotli copies first, as the Dockerfile makes them: the budgets
# measure what a hosted browser is sent.
node scripts/split-coach.mjs
node scripts/brotli-copies.mjs
node scripts/check-speed.mjs "$resume"
# Fail on any high or critical advisory in the root app's production dependencies and in all of the
# Resume runtime's (the image installs its dev dependencies too: Playwright drives the PDF renderer).
# Audit reads the lockfile, so no install is needed.
npm audit --omit=dev --audit-level=high
npm audit --audit-level=high --prefix runtime/resume
# Fail on any known advisory in the Python dependencies the image installs (the Resume runtime reads
# uploaded resumes with them). Needs pip-audit, which ci.yml installs.
python3 -m pip_audit -r runtime/resume/requirements.txt -r resume-builder/requirements.txt
