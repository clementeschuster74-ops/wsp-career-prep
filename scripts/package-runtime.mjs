import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { cp, mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const [resumeSource, coachSource] = process.argv.slice(2);
assert(resumeSource && coachSource, 'Usage: node scripts/package-runtime.mjs RESUME_SOURCE COACH_SOURCE');
const packagedApp = await readFile(resolve(root, 'resume-builder/app/app.js'), 'utf8');
const originalApp = packagedApp
  .replace('import { installWorkspaceNavigation } from "./wsp-navigation.mjs";\n', '')
  .replace('editor: { default: 380, min: 300, max: 560', 'editor: { default: 560, min: 300, max: 560')
  .replace('    installWorkspaceNavigation({ docsWorkspace, crmWorkspace, store, flushFields: () => bulletEditors?.flush({ wait: true }), openResumeLibrary, cancelVoice: () => voiceSession?.cancel(), reportError: error => { docsWorkspace.reportError(error); toast(error.message, "error"); } });\n', '')
  .replace('\n  window.addEventListener("wsp-workspace-inactive", () => voiceSession?.cancel());', '');
assert.equal(originalApp, await readFile(resolve(resumeSource, 'app.js'), 'utf8'), 'Resume frontend source changed; rebuild and verify the compatible frontend first');
const resumeFiles = [
  'ai_service.py', 'bb_job_feeds.py', 'coach_edits.py', 'coach_run.py', 'deployment.py',
  'docs_service.py', 'document_io.py', 'gmail_service.py', 'job_catalog.py', 'job_web_search.py',
  'line_refine.py', 'public_job_feeds.py', 'resume_core.py', 'resume_vision.py', 'server.py',
  'tailor_service.py', 'voice_service.py', 'watch_jobs.py', 'snapshot_resume.mjs',
  'snapshot_document.mjs', 'resume_guidance.md', 'design.json', 'requirements.txt',
  'package.json', 'package-lock.json', 'template/Anonymized_Random_Resume.docx',
  'scripts/verify-renderer.mjs',
];
const coachFiles = [
  'scripts/book-api.mjs', 'scripts/coach-web-search.mjs', 'scripts/deepseek-coach.mjs',
  'scripts/deepseek-usage.mjs', 'scripts/local-request-origin.mjs', 'scripts/question-bank-core.mjs',
  'scripts/question-bank-retrieval.mjs', 'scripts/serve-dist.mjs',
  'scripts/study-playlist-generation.mjs', 'scripts/text-coach-provider.mjs',
  'scripts/publication-text.mjs', 'src/features/books/bookKnowledgeRuntime.js',
  'src/features/books/bookPassageSummaryContract.js', 'src/features/coach/coachTitleContract.js',
  'src/services/bankQuestionRetriever.js', 'src/services/financeQueryNormalization.js',
  'src/data/bookKnowledge.generated.json', 'src/data/questions.json',
  'src/data/questionBankManifest.generated.json', 'src/data/questionBankCatalog.lock.json',
  'src/data/bankQuestionIndex.generated.json', 'src/data/questionBankAliases.json',
  'package.json', 'package-lock.json',
];
const inventory = [];
for (const [name, source, files] of [['resume', resumeSource, resumeFiles], ['coach', coachSource, coachFiles]]) {
  for (const file of files) {
    const destination = resolve(root, 'runtime', name, file);
    await mkdir(dirname(destination), { recursive: true });
    await cp(resolve(source, file), destination);
    const bytes = await readFile(destination);
    inventory.push({ path: `${name}/${file}`, sourceSha256: createHash('sha256').update(bytes).digest('hex') });
  }
}
const serverPath = resolve(root, 'runtime/coach/scripts/serve-dist.mjs');
let server = await readFile(serverPath, 'utf8');
const imports = 'import { defaultBookPackRoot, loadBookPackCatalog } from "./book-pack.mjs";\nimport { loadGeneratedBookKnowledge } from "./book-knowledge.mjs";';
assert(server.includes(imports), 'Coach publication imports changed; review snapshot adaptation');
server = server.replace(imports, '');
const catalog = /const bookPackRoot = Object\.hasOwn\(process\.env, "WSP_BOOK_PACK_ROOT"\)[\s\S]*?(?=if \(bookCatalog\.length > 0)/;
assert(catalog.test(server), 'Coach catalog startup changed; review snapshot adaptation');
server = server.replace(catalog, '// Books are excluded from this release to leave room for document rendering on 512 MB.\nconst bookCatalog = [], bookKnowledge = null;\n');
await writeFile(serverPath, server);
const textCoachPath = resolve(root, 'runtime/coach/scripts/deepseek-coach.mjs');
let textCoach = await readFile(textCoachPath, 'utf8');
const noBooksAnchor = 'export function resolveAutomaticBookGrounding(request, lookup, knowledge) {';
assert.equal(textCoach.split(noBooksAnchor).length, 2);
textCoach = 'import releaseBookAuthority from "../../../coach/book-authority.json" with { type: "json" };\n' + textCoach
  .replace(noBooksAnchor, noBooksAnchor + '\n  if (knowledge === null) {\n    const grounding = validateBookGroundingResult(request.bookGrounding);\n    return grounding?.status === "no_match"\n      && JSON.stringify(grounding.authority) === JSON.stringify(releaseBookAuthority) ? grounding : null;\n  }')
  .replace('const automaticBookGrounding = !isBookRequest && bookKnowledge !== null', 'const automaticBookGrounding = !isBookRequest');
await writeFile(textCoachPath, textCoach);
for (const [file, before, after] of [
  ['resume_vision.py', '_RENDER_SLOTS = BoundedSemaphore(2)', '# ponytail: one browser for the 512 MB instance; increase only with measured headroom.\n_RENDER_SLOTS = BoundedSemaphore(1)'],
  ['docs_service.py', 'from threading import BoundedSemaphore', 'from resume_vision import _RENDER_SLOTS as SLOTS'],
  ['docs_service.py', 'SLOTS = BoundedSemaphore(2)\n', ''],
  ['docs_service.py', "[node, str(ROOT / 'snapshot_document.mjs')]", "[node, '--max-old-space-size=64', '--max-semi-space-size=4', str(ROOT / 'snapshot_document.mjs')]"],
  ['resume_vision.py', "[node, str(Path(__file__).with_name('snapshot_resume.mjs'))]", "[node, '--max-old-space-size=64', '--max-semi-space-size=4', str(Path(__file__).with_name('snapshot_resume.mjs'))]"],
  ['snapshot_document.mjs', 'chromium.launch({ headless: true })', "chromium.launch({ headless: true, args: ['--in-process-gpu', '--js-flags=--max-old-space-size=96 --max-semi-space-size=4'] })"],
  ['snapshot_resume.mjs', 'chromium.launch({ headless: true })', "chromium.launch({ headless: true, args: ['--in-process-gpu', '--js-flags=--max-old-space-size=96 --max-semi-space-size=4'] })"],
]) {
  const destination = resolve(root, 'runtime/resume', file);
  const contents = await readFile(destination, 'utf8');
  assert.equal(contents.split(before).length, 2, `${file} render admission changed; review before packaging`);
  await writeFile(destination, contents.replace(before, after));
}
const resumeServerPath = resolve(root, 'runtime/resume/server.py');
let resumeServer = await readFile(resumeServerPath, 'utf8');
const staticAnchor = 'STATIC_FILES = {\n';
assert.equal(resumeServer.split(staticAnchor).length, 2, 'Resume static allowlist changed');
resumeServer = resumeServer.replace(staticAnchor, staticAnchor +
  '    "/wsp-navigation.mjs": "wsp-navigation.mjs",\n' +
  '    "/embedded.mjs": "embedded.mjs",\n' +
  '    "/embedded.css": "embedded.css",\n');
await writeFile(resumeServerPath, resumeServer);
const deploymentPath = resolve(root, 'runtime/resume/deployment.py');
let deployment = await readFile(deploymentPath, 'utf8');
const bindAnchor = '    return ("0.0.0.0" if public_origin() or os.environ.get("PORT") else "127.0.0.1", app_port())';
assert(deployment.includes(bindAnchor), 'Resume binding contract changed');
deployment = deployment.replace(bindAnchor,
  '    host = os.environ.get("RESUME_BIND_HOST")\n' +
  '    if host is not None and host not in {"127.0.0.1", "0.0.0.0"}:\n' +
  '        raise ValueError("RESUME_BIND_HOST must be 127.0.0.1 or 0.0.0.0.")\n' +
  '    return (host or ("0.0.0.0" if public_origin() or os.environ.get("PORT") else "127.0.0.1"), app_port())');
await writeFile(deploymentPath, deployment);
// Keep the measured memory/lifecycle corrections repeatable when refreshing the
// compatible upstream snapshot. Fail closed if its source contracts changed.
execFileSync('git', ['apply', '--directory=runtime/resume', 'scripts/resume-memory.patch'], { cwd: root });
const renderOwner = await readFile(resolve(root, 'runtime/resume/render_process.py'));
inventory.push({ path: 'resume/render_process.py', sourceSha256: createHash('sha256').update(renderOwner).digest('hex') });
for (const file of inventory) {
  file.packagedSha256 = createHash('sha256').update(await readFile(resolve(root, 'runtime', file.path))).digest('hex');
}
await writeFile(resolve(root, 'runtime/manifest.json'), JSON.stringify({
  sources: { resume: 'render-deploy-wsp current compatible runtime', coach: 'WSP - HTML release runtime' },
  exclusions: ['credentials', 'private data', 'raw Book packs', 'browser storage', 'outputs', 'local dependencies'],
  adaptations: ['Books excluded for 512 MB hosting', 'One shared Resume rendering slot', 'Resume serves embedded navigation adapters', 'Resume supports validated private bind override'],
  files: inventory,
}, null, 2) + '\n');
console.log(`Snapshotted ${inventory.length} allowlisted runtime files; upstreams unchanged.`);
