# Local backend optimization — 2026-10-07

Baseline: clean `career-workspace-release` commit `04a9fa5f4b4aa1ce11bf51bedb017bfc3aa85a58`.
This report records the local measurement phase before publication. During that
phase, no push, deployment, Render configuration change, live-provider request,
or restart of an existing service was performed. Deployment verification is a
separate gate; these measurements do not establish hosted memory headroom.

## Kept changes

- `scripts/resume-memory.patch` releases the decoded DOCX returned by validation as
  soon as its SHA is extracted. Previously an unused local retained that buffer
  throughout native rendering; proposal validation retained two copies. All archive,
  size, hash, revision, signature, permission, and render-slot checks are unchanged.
  `runtime/resume/docs_service.py` was regenerated, not hand-edited.
- The Dockerfile separates frontend compilation from the final runtime. The final
  root npm installation uses the existing lock with `--omit=dev`; the Coach-only npm
  install is removed after tracing all its backend imports. The production Anthropic
  SDK and its closure remain. Resume dependencies, Chromium, fonts, SuperDoc, Python
  PDF/DOCX libraries and every public asset remain unchanged.
- Repaired the stale runtime-packager frontend guard. `build-resume.mjs` records the
  exact source-app hash used to build the artifact; `package-runtime.mjs` verifies both
  that source hash and the generated artifact hash before copying runtime files.
  The old inverse-transform guard omitted the already-shipped motion adaptations.

The existing 512 MB controls remain: one shared browser slot, bounded Node heaps,
whole-tree timeout/cancellation cleanup, streaming static assets, cached successful
renderer readiness, two-worker job-feed refreshes, verified TLS reuse, and the
supervisor-hosted public gateway. No model, prompt, context, generation setting,
rate limit, authentication, persistence format, route, or UI behavior was changed.

## Measurements

macOS, pinned local Python 3.12 and Node 22, isolated loopback processes with fresh
synthetic state and no provider keys. Resume figures are medians across three fresh
processes. These are private-engine measurements, not combined Linux/cgroup or
Render cold-start measurements. Full samples and generated exports are in
`output/backend-optimization/{baseline,after}`.

| Measurement | Before | After |
|---|---:|---:|
| Resume start through first complete bootstrap | 426 ms | 407 ms |
| Warm bootstrap median | 13.43 ms | 12.18 ms |
| DOCX export median | 54.93 ms | 50.35 ms |
| Standard PDF export median | 10.25 ms | 9.12 ms |
| DOCX import median | 19.49 ms | 18.41 ms |
| Native Chromium PDF median | 1,208 ms | 1,166 ms |
| Validation throughput, four concurrent clients | 1,530 requests/s | 1,798 requests/s |
| Resume idle process-tree RSS | 75.97 MiB | 73.58 MiB |
| Resume post-workload RSS | 65.48 MiB | 88.09 MiB |
| Native render sampled process-tree peak RSS | 582.02 MiB | 598.30 MiB |
| Live unused decoded data: direct render, 4 MiB DOCX | 4 MiB | 0 |
| Live unused decoded data: proposal validation | 8 MiB | 0 |
| Installed root npm payload, fresh production install | 233.82 MiB | 131.73 MiB |

Startup, latency and throughput differences are within uncontrolled host/run
variation; no reliable speedup is claimed. Aggregate RSS is also inconclusive:
sampled peak ranges overlap, and macOS process-tree RSS includes shared pages and
is not a Linux memory-budget measurement. The confirmed memory benefit is the
decoded-buffer lifetime reduction, not a claimed reduction in total RSS. The npm
saving is 107,041,811 logical bytes (102.08 MiB), not a measured compressed image
delta. The additional Coach install is absent; no assets were removed.

### Rejected speed optimizations

Three retrieval variants were tested: query normalization once per intent,
early termination of unfiltered diversity ranking, and their combination. All
preserved exact results, including scores, ranking, contexts and revision checks.
The fastest reduced a tight-loop median from about 32 ms to 2.3 ms, but equal-rate
production-loader measurements showed higher RSS despite unchanged live JS heap.
Normalization-only also increased RSS; ranking-only had no stable latency benefit.
All production retrieval changes were reverted byte-for-byte to the baseline.
No explicit GC, new cache, runtime flag, quality reduction, or memory trade-off was
introduced. See `output/backend/retrieval-memory-decision.md` and its raw JSON.

## Verification

- Three complete before/after import/export runs: every DOCX ZIP entry identical;
  standard/native PDF page counts, text, fonts and character geometry identical;
  rasterized PDF pages pixel-identical at 108 dpi. Creation metadata in PDFs is not
  claimed byte-identical. Import/bootstrap JSON matches except newly generated IDs
  and timestamps; tested failure status codes and bodies match exactly.
- DOCX memory regression fails on the baseline and passes after regeneration.
  It checks real validation, attestation, mapped-edit output, input immutability,
  failures, timeouts, cancellation, secret stripping and exclusive slot release.
  Its browser substitute measures allocation lifetime; actual native output was
  separately checked above and by the packaged-runtime check.
- Packaged runtime checks pass for PDF/DOCX export/reimport, native PDF/PNG,
  visual Coach, full paragraph preservation, renderer origin isolation,
  detached-child cleanup, cancellation, and the hosted Gmail privacy guard.
- Seventeen gateway/server tests pass, including authentication, origin checks,
  bounded streaming, cancellation and startup/shutdown behavior.
- Fresh offline production dependency installation passes with an unchanged lock.
  Coach runs without any `node_modules` in its isolated ancestry. Real SDK-backed
  drill/study/mock handlers and streamed voice pass with synthetic transports.
- The packager rejects modified source or generated frontend before copying any
  runtime files. All 53 runtime hashes match; all 158 public Resume files, the main
  HTML, Coach bundle, UI source, and AI provider code remain unchanged.

Reproducible commands (run from the repository; use the same Python/Node/browser
and dependency directory for both revisions):

```sh
python scripts/profile-backend.py BASELINE_TREE RESUME_NODE_MODULES output/backend-optimization/baseline --runs 3
python scripts/profile-backend.py . RESUME_NODE_MODULES output/backend-optimization/after --runs 3
python scripts/check-backend-equivalence.py output/backend-optimization/baseline output/backend-optimization/after
node scripts/check-retrieval-performance.mjs 04a9fa5
node scripts/check-runtime-dependencies.mjs
python -m unittest discover -s resume-builder -p 'test_server.py'
RESUME_PYTHON=PYTHON_PATH RESUME_TEST_NODE_MODULES=RESUME_NODE_MODULES node runtime/resume/check-packaged.mjs
```

`profile-backend.py` uses temporary copies, unused ports and disabled synthetic
job-watch state. It never restarts existing services. The original baseline tree
for this run is `/tmp/wsp-backend-baseline-aL88np`.

## Remaining limitations

Docker/another container engine was unavailable during this local pass, so the
changed multi-stage image was not built or measured on Linux here. Compressed image size, image build
time, combined cold-start time, cgroup peak memory and 512 MB headroom remain
unverified by this local pass. Existing Linux profiling support is retained, but
no Render operation was performed during measurement. Live AI/voice provider performance and nondeterministic generated
responses were not tested; provider configuration/code is untouched and synthetic
transport checks are not a claim of live-provider equivalence.
