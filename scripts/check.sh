#!/usr/bin/env bash
# The CI gate: `npm run check`, run by ci.yml after `npm ci` and the Resume runtime's pip install.
# Order matters: the gateway tests need dist/.
set -euxo pipefail
cd "$(dirname "$0")/.."

npm run typecheck
git diff --name-only --diff-filter=d 57b62a8 HEAD -- '*.js' '*.mjs' '*.ts' '*.tsx' | xargs -r node_modules/.bin/oxlint
node_modules/.bin/vitest run --maxWorkers=1
npm run build # includes the bundle budget
npm run build:api
npm run build:single # the Dockerfile builds it too
# Runtime manifest hashes match the packaged files.
node -e "const {createHash} = require('node:crypto'), {readFileSync} = require('node:fs');
const stale = require('./runtime/manifest.json').files.filter((f) => createHash('sha256').update(readFileSync('runtime/' + f.path)).digest('hex') !== f.packagedSha256);
if (stale.length) { console.error('Stale packagedSha256:', stale.map((f) => f.path)); process.exit(1) }"
node scripts/check-api.mjs
git diff --exit-code 5557a7c -- src/data/questions/ src/data/variants/ # I1 question data unchanged
git diff --check 57b62a8 HEAD
python3 -m unittest discover -s resume-builder -p 'test_*.py'
node runtime/coach/scripts/check-provider-guards.mjs
node runtime/coach/scripts/check-native-search.mjs
node runtime/coach/scripts/check-student-context.mjs
# Assemble the Resume runtime as the Dockerfile does, then run its offline tests.
cp -R resume-builder/app/. runtime/resume/
cp resume-builder/embedded.css resume-builder/embedded.mjs runtime/resume/
(cd runtime/resume && npm run test:offline)
# One high advisory (source-map-js, GHSA-68fv-2mgg-jv7q) is open today; fail on anything worse.
npm audit --omit=dev --audit-level=critical
