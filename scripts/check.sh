#!/usr/bin/env bash
# The CI gate: `npm run check`, run by ci.yml after `npm ci` and the Resume runtime's pip install.
# Order matters: the gateway tests need dist/.
set -euxo pipefail
cd "$(dirname "$0")/.."

# Advisories first, so a known-vulnerable dependency fails in seconds, not after the whole gate.
# Fail on any high or critical advisory in the root app's production dependencies and in all of the
# Resume runtime's (the image installs its dev dependencies too: Playwright drives the PDF renderer).
# npm audit reads the lockfile, so no install is needed.
npm audit --omit=dev --audit-level=high
npm audit --audit-level=high --prefix runtime/resume
# Python: both requirements files are fully pinned, so pip-audit needs no install either (CI installs
# it; on this computer `uv tool install pip-audit`, or uv runs it on demand). Any known advisory fails.
pip_audit=$(command -v pip-audit || echo 'uvx pip-audit')
for requirements in runtime/resume/requirements.txt resume-builder/requirements.txt; do
  $pip_audit -r "$requirements" --disable-pip --no-deps
done

npm run typecheck
npm run lint
npm run format:check
node_modules/.bin/vitest run --maxWorkers=1
npm run build # includes the bundle budget
node --test scripts/test-bundle.mjs # the budget check's own test
npm run build:api
npm run build:single # the Dockerfile builds it too
# Hash pins match the files they pin: the packaged runtime, the copied Resume frontend and the frozen
# Coach bundle (and the question catalog it was built from).
node -e "const {createHash} = require('node:crypto'), {readFileSync} = require('node:fs');
const sha = (path) => createHash('sha256').update(readFileSync(path)).digest('hex');
const provenance = require('./coach/provenance.json');
const stale = [
  ...require('./runtime/manifest.json').files.filter((f) => sha('runtime/' + f.path) !== f.packagedSha256).map((f) => 'runtime/' + f.path),
  ...require('./resume-builder/manifest.json').files.filter((f) => sha('resume-builder/app/' + f.path) !== f.sha256).map((f) => 'resume-builder/app/' + f.path),
  ...(sha('coach/index.html') !== provenance.packagedSha256 ? ['coach/index.html (npm run build:coach)'] : []),
  ...(require('./runtime/coach/src/data/questionBankManifest.generated.json').catalogVersion !== provenance.questionCatalogVersion ? ['coach/provenance.json questionCatalogVersion (npm run build:coach)'] : []),
];
if (stale.length) { console.error('Stale hash pins:', stale); process.exit(1) }"
# The Resume page loads copies of these two modules (npm run build:resume makes them).
cmp resume-builder/ats-score.mjs resume-builder/app/wsp-ats-score.mjs
cmp resume-builder/navigation.mjs resume-builder/app/wsp-navigation.mjs
node resume-builder/check-ats-score.mjs
node scripts/check-api.mjs
node scripts/question-hashes.mjs # question data unchanged
# Whitespace in every tracked file as it is on disk; patches, PDFs and the generated, hash-pinned
# voice_service.py are exempt.
git diff --check "$(git hash-object -t tree /dev/null)" -- . ':!*.patch' ':!*.pdf' ':!runtime/resume/voice_service.py'
python3 -m unittest discover -s resume-builder -p 'test_*.py'
node runtime/coach/scripts/check-provider-guards.mjs
node runtime/coach/scripts/check-native-search.mjs
node runtime/coach/scripts/check-student-context.mjs
# The Coach's start-up contract (Books-free, 64 MB heap), as the Dockerfile runs it: a throwaway copy with the
# generated dist/ the image builds from coach/index.html.
coach=$(mktemp -d)
resume=$(mktemp -d)
trap 'rm -rf "$coach" "$resume"' EXIT # Both go, however the gate ends.
mkdir -p "$coach/runtime" "$coach/coach"
cp -R runtime/coach "$coach/runtime/coach"
cp coach/book-authority.json "$coach/coach/"
mkdir -p "$coach/runtime/coach/dist"
cp coach/index.html "$coach/runtime/coach/dist/index.html"
(cd "$coach/runtime/coach" && node scripts/check-small-instance.mjs)
# Assemble the Resume runtime as the Dockerfile does, in a throwaway folder so the checkout stays
# clean, then run its offline tests.
cp -R runtime/resume/. resume-builder/app/. "$resume"/
cp resume-builder/embedded.css resume-builder/embedded.mjs "$resume"/
(cd "$resume" && npm run test:offline)
