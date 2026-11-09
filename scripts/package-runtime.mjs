import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { cp, mkdir, readdir, readFile, writeFile } from 'node:fs/promises'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { execFileSync } from 'node:child_process'
import { RETRIEVER_ID_SEARCH, SERVER_FILES } from './coach-questions.mjs'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const [resumeSource, coachSource] = process.argv.slice(2)
assert(
  resumeSource && coachSource,
  'Usage: node scripts/package-runtime.mjs RESUME_SOURCE COACH_SOURCE',
)
// Verify the source and built artifact recorded by build-resume, rather than
// duplicating (and trying to reverse) its evolving guarded UI adaptations.
const frontend = JSON.parse(await readFile(resolve(root, 'resume-builder/manifest.json'), 'utf8'))
const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex')
assert.equal(
  sha256(await readFile(resolve(resumeSource, 'app.js'))),
  frontend.sourceAppSha256,
  'Resume frontend source changed; rebuild and verify the compatible frontend first',
)
assert.equal(
  sha256(await readFile(resolve(root, 'resume-builder/app/app.js'))),
  frontend.files.find((file) => file.path === 'app.js')?.sha256,
  'Resume frontend artifact changed; rebuild and verify it first',
)
const resumeFiles = [
  'ai_service.py',
  'bb_job_feeds.py',
  'coach_edits.py',
  'coach_run.py',
  'deployment.py',
  'docs_service.py',
  'document_io.py',
  'gmail_service.py',
  'job_catalog.py',
  'job_web_search.py',
  'line_refine.py',
  'public_job_feeds.py',
  'resume_core.py',
  'resume_vision.py',
  'server.py',
  'tailor_service.py',
  'voice_service.py',
  'watch_jobs.py',
  'resume_guidance.md',
  'design.json',
  'requirements.txt',
  'package.json',
  'package-lock.json',
  'template/Anonymized_Random_Resume.docx',
]
const coachFiles = [
  'scripts/book-api.mjs',
  'scripts/coach-web-search.mjs',
  'scripts/deepseek-coach.mjs',
  'scripts/deepseek-usage.mjs',
  'scripts/local-request-origin.mjs',
  'scripts/question-bank-core.mjs',
  'scripts/question-bank-retrieval.mjs',
  'scripts/serve-dist.mjs',
  'scripts/study-playlist-generation.mjs',
  'scripts/text-coach-provider.mjs',
  'src/features/books/bookKnowledgeRuntime.js',
  'src/features/books/bookPassageSummaryContract.js',
  'src/features/coach/coachTitleContract.js',
  'src/services/bankQuestionRetriever.js',
  'src/services/financeQueryNormalization.js',
  'src/data/bookKnowledge.generated.json',
  'package.json',
  'package-lock.json',
]
const inventory = []
for (const [name, source, files] of [
  ['resume', resumeSource, resumeFiles],
  ['coach', coachSource, coachFiles],
]) {
  for (const file of files) {
    const destination = resolve(root, 'runtime', name, file)
    await mkdir(dirname(destination), { recursive: true })
    await cp(resolve(source, file), destination)
    const bytes = await readFile(destination)
    inventory.push({
      path: `${name}/${file}`,
      sourceSha256: createHash('sha256').update(bytes).digest('hex'),
    })
  }
}
const serverPath = resolve(root, 'runtime/coach/scripts/serve-dist.mjs')
let server = await readFile(serverPath, 'utf8')
const imports =
  'import { defaultBookPackRoot, loadBookPackCatalog } from "./book-pack.mjs";\nimport { loadGeneratedBookKnowledge } from "./book-knowledge.mjs";'
assert(server.includes(imports), 'Coach publication imports changed; review snapshot adaptation')
server = server.replace(imports + '\n', '')
const catalog =
  /const bookPackRoot = Object\.hasOwn\(process\.env, "WSP_BOOK_PACK_ROOT"\)[\s\S]*?(?=if \(bookCatalog\.length > 0)/
assert(catalog.test(server), 'Coach catalog startup changed; review snapshot adaptation')
server = server.replace(
  catalog,
  '// Books are excluded from this release to leave room for document rendering on 512 MB.\nconst bookCatalog = [], bookKnowledge = null;\n',
)
await writeFile(serverPath, server)
const textCoachPath = resolve(root, 'runtime/coach/scripts/deepseek-coach.mjs')
let textCoach = await readFile(textCoachPath, 'utf8')
const noBooksAnchor = 'export function resolveAutomaticBookGrounding(request, lookup, knowledge) {'
assert.equal(textCoach.split(noBooksAnchor).length, 2)
textCoach = textCoach
  .replace(
    '\n',
    '\nimport releaseBookAuthority from "../../../coach/book-authority.json" with { type: "json" };\n',
  )
  .replace(
    noBooksAnchor,
    noBooksAnchor +
      '\n  if (knowledge === null) {\n    const grounding = validateBookGroundingResult(request.bookGrounding);\n    return grounding?.status === "no_match"\n      && JSON.stringify(grounding.authority) === JSON.stringify(releaseBookAuthority) ? grounding : null;\n  }',
  )
  .replace(
    'const automaticBookGrounding = !isBookRequest && bookKnowledge !== null',
    'const automaticBookGrounding = !isBookRequest',
  )
  // A file-bearing Ask reaches the host up to 8,000 characters (coach/embedded.js); the server takes the same.
  .replace('const MAX_USER_CODE_UNITS = 4_000;', 'const MAX_USER_CODE_UNITS = 8_000;')
await writeFile(textCoachPath, textCoach)
const retrieverPath = resolve(root, 'runtime/coach/src/services/bankQuestionRetriever.js')
const retriever = await readFile(retrieverPath, 'utf8')
assert.equal(
  retriever.split(RETRIEVER_ID_SEARCH[0]).length,
  2,
  'Coach question ID search changed; review adaptation',
)
await writeFile(retrieverPath, retriever.replace(...RETRIEVER_ID_SEARCH))
for (const [file, before, after] of [
  [
    'resume_vision.py',
    '_RENDER_SLOTS = BoundedSemaphore(2)',
    '# ponytail: one browser for the 512 MB instance; increase only with measured headroom.\n_RENDER_SLOTS = BoundedSemaphore(1)',
  ],
  [
    'docs_service.py',
    'from threading import BoundedSemaphore',
    'from resume_vision import _RENDER_SLOTS as SLOTS',
  ],
  ['docs_service.py', 'SLOTS = BoundedSemaphore(2)\n', ''],
  [
    'docs_service.py',
    "[node, str(ROOT / 'snapshot_document.mjs')]",
    "[node, '--max-old-space-size=64', '--max-semi-space-size=4', str(ROOT / 'snapshot_document.mjs')]",
  ],
  [
    'resume_vision.py',
    "[node, str(Path(__file__).with_name('snapshot_resume.mjs'))]",
    "[node, '--max-old-space-size=64', '--max-semi-space-size=4', str(Path(__file__).with_name('snapshot_resume.mjs'))]",
  ],
  // GPT-Live in the gateway replaced the Gemini live-voice issuer; the dictation route goes too (the gateway transcribes with OpenAI).
  ['server.py', ', transcribe_audio, live_token', ', transcribe_audio'],
  [
    'server.py',
    ',\n                           "/api/voice/transcribe": transcribe_audio, "/api/voice/live": live_token}',
    ', "/api/voice/transcribe": transcribe_audio}',
  ],
  ['voice_service.py', 'from datetime import datetime, timedelta, timezone\n', ''],
  ['voice_service.py', 'from resume_core import flattened_text, validate_resume\n', ''],
  ['voice_service.py', 'LIVE_MODEL = "gemini-3.1-flash-live-preview"\n', ''],
  // The browser never opens a Google socket: the gateway's own policy has no such host either.
  [
    'server.py',
    "connect-src 'self' blob: wss://generativelanguage.googleapis.com;",
    "connect-src 'self' blob:;",
  ],
  // Pillow 13.0.0 fixes the advisories pip-audit reports for 12.3.0 (the gate fails on any); pdfplumber
  // and reportlab accept it, and the offline and packaged checks pass with it.
  ['requirements.txt', 'Pillow==12.3.0\n', 'Pillow==13.0.0\n'],
  // The model writes the name in full (the Coach prompt carries the same rule).
  [
    'resume_guidance.md',
    'not an official WSP scoring formula.',
    'not an official Wall Street Prep scoring formula. Write Wall Street Prep in full in every reply; never abbreviate it to WSP.',
  ],
]) {
  const destination = resolve(root, 'runtime/resume', file)
  const contents = await readFile(destination, 'utf8')
  assert.equal(
    contents.split(before).length,
    2,
    `${file} render admission changed; review before packaging`,
  )
  await writeFile(destination, contents.replace(before, after))
}
{
  const destination = resolve(root, 'runtime/resume/voice_service.py')
  const contents = await readFile(destination, 'utf8')
  const issuer = contents.indexOf('\n\ndef live_token(data):')
  assert(issuer > 0, 'Resume voice issuer changed; review before packaging')
  await writeFile(
    destination,
    contents
      .slice(0, issuer)
      .replace('Local Gemini voice gateway.', 'Local Gemini dictation (speech to text).') + '\n',
  )
}
// The upstream scripts name tests and builders that are not packaged; run the packaged offline
// checks instead (from the image layout: runtime/resume plus resume-builder/app).
{
  const destination = resolve(root, 'runtime/resume/package.json')
  const pkg = JSON.parse(await readFile(destination, 'utf8'))
  assert.equal(
    pkg.scripts?.['test:offline'],
    'python3 test_render_deployment.py',
    'Resume package scripts changed; review before packaging',
  )
  pkg.scripts = {
    test: 'npm run test:offline',
    'test:offline':
      'for c in check-*.py; do python3 "$c" || exit 1; done && python3 -m unittest test_provider_guards',
  }
  await writeFile(destination, JSON.stringify(pkg, null, 2) + '\n')
}
const resumeServerPath = resolve(root, 'runtime/resume/server.py')
let resumeServer = await readFile(resumeServerPath, 'utf8')
const staticAnchor = 'STATIC_FILES = {\n'
assert.equal(resumeServer.split(staticAnchor).length, 2, 'Resume static allowlist changed')
resumeServer = resumeServer.replace(
  staticAnchor,
  staticAnchor +
    '    "/wsp-navigation.mjs": "wsp-navigation.mjs",\n' +
    '    "/embedded.mjs": "embedded.mjs",\n' +
    '    "/embedded.css": "embedded.css",\n',
)
await writeFile(resumeServerPath, resumeServer)
const deploymentPath = resolve(root, 'runtime/resume/deployment.py')
let deployment = await readFile(deploymentPath, 'utf8')
const bindAnchor =
  '    return ("0.0.0.0" if public_origin() or os.environ.get("PORT") else "127.0.0.1", app_port())'
assert(deployment.includes(bindAnchor), 'Resume binding contract changed')
deployment = deployment.replace(
  bindAnchor,
  '    host = os.environ.get("RESUME_BIND_HOST")\n' +
    '    if host is not None and host not in {"127.0.0.1", "0.0.0.0"}:\n' +
    '        raise ValueError("RESUME_BIND_HOST must be 127.0.0.1 or 0.0.0.0.")\n' +
    '    return (host or ("0.0.0.0" if public_origin() or os.environ.get("PORT") else "127.0.0.1"), app_port())',
)
await writeFile(deploymentPath, deployment)
// Keep the measured memory/lifecycle corrections repeatable when refreshing the
// compatible upstream snapshot. Fail closed if its source contracts changed.
execFileSync('git', ['apply', '--directory=runtime/resume', 'scripts/resume-memory.patch'], {
  cwd: root,
})
// The Resume Builder's ATS read-back score, import parser, AI privacy and speed changes.
execFileSync('git', ['apply', '--directory=runtime/resume', 'scripts/resume-runtime.patch'], {
  cwd: root,
})
// The Coach decides on its own when an answer needs the web (the manual toggle is removed).
execFileSync('git', ['apply', '--directory=runtime/coach', 'scripts/coach-native-search.patch'], {
  cwd: root,
})
// The Coach reads the student's progress summary from the host app (studentContext), names the
// question the student attached, and reads typos and dictation slips without pointing them out.
execFileSync('git', ['apply', '--directory=runtime/coach', 'scripts/coach-student-context.patch'], {
  cwd: root,
})
// Bound every copied provider path after applying the compatible upstream adaptations.
execFileSync(
  'git',
  ['apply', '--directory=runtime/resume', 'scripts/resume-provider-guards.patch'],
  { cwd: root },
)
execFileSync('git', ['apply', '--directory=runtime/coach', 'scripts/coach-provider-guards.patch'], {
  cwd: root,
})
// Linux hosts have no Arial file: Arial reads the metric-compatible Liberation Sans there.
execFileSync('git', ['apply', '--directory=runtime/resume', 'scripts/resume-fonts.patch'], {
  cwd: root,
})
// source-map-js 1.2.2 fixes GHSA-68fv-2mgg-jv7q (high); the Dockerfile installs this lockfile.
execFileSync('git', ['apply', '--directory=runtime/resume', 'scripts/resume-lockfile.patch'], {
  cwd: root,
})
// Resume AI is DeepSeek only (no OpenAI fallback); the Coach reads the ATS misses and quality findings, and a Fix may remove what a finding says to remove.
execFileSync('git', ['apply', '--directory=runtime/resume', 'scripts/resume-score.patch'], {
  cwd: root,
})
// /api/analyze also returns the banker's score (banker_score.py) beside the ATS score.
execFileSync('git', ['apply', '--directory=runtime/resume', 'scripts/resume-banker.patch'], {
  cwd: root,
})
// Dictation is OpenAI's through the gateway; the engine takes no audio, so a direct hit never reaches Google.
{
  const serverPath = resolve(root, 'runtime/resume/server.py')
  let contents = await readFile(serverPath, 'utf8')
  for (const [before, after] of [
    [
      'from voice_service import voice_status, configure_voice, transcribe_audio\n',
      'from voice_service import voice_status\n',
    ],
    [
      '            elif path.startswith("/api/voice/"):\n                if self.headers.get("Origin") != self._request_origin():\n                    raise PermissionError("Voice requests must come from this app.")\n                actions = {"/api/voice/configure": configure_voice, "/api/voice/transcribe": transcribe_audio}\n                if path not in actions:\n                    raise ValueError("Unknown voice action.")\n                self._send_json(actions[path](data))\n',
      '',
    ],
  ]) {
    assert.equal(
      contents.split(before).length,
      2,
      'Resume voice routes changed; review before packaging',
    )
    contents = contents.replace(before, after)
  }
  await writeFile(serverPath, contents)
}
// These are authoritative release sources, not upstream snapshots. The Coach's question data
// is generated from the main Question Bank by build-coach.mjs.
for (const file of [
  'render_process.py',
  'provider_guard.py',
  'ai_privacy.py',
  'ats_score.py',
  'content_checks.py',
  'banker_score.py',
  'resume_import.py',
  'keyword_gaps.py',
  'quality_review.py',
  'chromium-renderer.mjs',
  'snapshot_document.mjs',
  'snapshot_resume.mjs',
  'scripts/verify-renderer.mjs',
]
  .map((file) => `resume/${file}`)
  .concat(SERVER_FILES.map((file) => `coach/src/data/${file}`))
  // Their checks are release sources too: the manifest gate notices an edit to any of them.
  .concat(
    (await readdir(resolve(root, 'runtime/resume')))
      .filter((file) => /^(?:check|test)[-_].+\.(?:py|mjs)$/.test(file))
      .sort()
      .map((file) => `resume/${file}`),
    (await readdir(resolve(root, 'runtime/coach/scripts')))
      .filter((file) => /^check-.+\.mjs$/.test(file))
      .sort()
      .map((file) => `coach/scripts/${file}`),
  )) {
  const bytes = await readFile(resolve(root, 'runtime', file))
  inventory.push({ path: file, sourceSha256: createHash('sha256').update(bytes).digest('hex') })
}
for (const file of inventory) {
  file.packagedSha256 = createHash('sha256')
    .update(await readFile(resolve(root, 'runtime', file.path)))
    .digest('hex')
}
await writeFile(
  resolve(root, 'runtime/manifest.json'),
  JSON.stringify(
    {
      // Revisions the hashes above were taken from (the Resume frontend's app.js is the same from e5f7e2e).
      sources: {
        resume: 'render-deploy-wsp a84edf7',
        coach: 'WSP - HTML e99e7d7',
      },
      exclusions: [
        'credentials',
        'private data',
        'raw Book packs',
        'browser storage',
        'outputs',
        'local dependencies',
      ],
      adaptations: [
        'Books excluded for 512 MB hosting',
        'Coach questions generated from the main Question Bank, found by their IDs',
        'One shared Resume rendering slot',
        'Resume serves embedded navigation adapters',
        'Resume supports validated private bind override',
        'Bounded asset streaming and cached readiness',
        'Whole-tree render ownership and Linux orphan reaping',
        'Release validated DOCX buffers before rendering',
        'Coach searches the web natively when an answer needs it',
        'Coach answers from the student progress summary',
        'Gemini live-voice issuer removed (GPT-Live runs in the gateway)',
        'Resume ATS read-back score, import parser, AI privacy and speed (resume-runtime.patch)',
        'Check job match lists keyword gaps (after Resume-Matcher)',
        'Resume score is the ATS read-back; AI grades quality and spelling beside it',
        'Resume AI is DeepSeek only and the Coach reads the ATS misses and quality findings (resume-score.patch)',
        "Resume analysis adds a deterministic banker's score beside the ATS score (resume-banker.patch)",
        'Bounded paid transports, redacted request logs and background Gemini admission',
        'Resume Arial falls back to Liberation Sans where Arial is not installed',
        'Resume lockfile takes source-map-js 1.2.2',
        'Renderer processes get an allowlisted environment, no server secrets',
        'Resume policy has no Google socket host and writes Wall Street Prep in full',
        'Resume takes Pillow 13.0.0 (pip-audit advisories in 12.3.0)',
      ],
      files: inventory,
    },
    null,
    2,
  ) + '\n',
)
console.log(`Snapshotted ${inventory.length} allowlisted runtime files; upstreams unchanged.`)
