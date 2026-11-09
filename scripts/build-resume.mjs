import { readFile, writeFile, mkdir, cp, readdir, stat } from 'node:fs/promises'
import { resolve, dirname, relative, basename } from 'node:path'
import { fileURLToPath } from 'node:url'
import { createHash } from 'node:crypto'
import { homedir } from 'node:os'
import { buildResumeVoice } from './build-resume-voice.mjs'
import { execFileSync } from 'node:child_process'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const source = resolve(
  process.argv[2] ||
    process.env.WSP_RESUME_SOURCE ||
    resolve(homedir(), 'Desktop/render-deploy-wsp'),
)
const target = resolve(root, 'resume-builder/app')
const server = await readFile(resolve(source, 'server.py'), 'utf8')
// Copy only the original server's public allowlist, never its data, secrets or output. The Coach's
// orb is the AI Coach's (wsp-voice.mjs, below), not upstream's WebGL one.
const files = [
  ...server
    .split('STATIC_FILES = {')[1]
    .split('\n}')[0]
    .matchAll(/^    "\/[^"]*": "([^"]+)",$/gm),
]
  .map((match) => match[1])
  .filter((file) => file !== 'voice-orb.bundle.js')
// Fail before writing anything: the checkout may be dirty, and a half-copied target holds unpatched upstream files.
const missing = []
for (const file of new Set(files)) await stat(resolve(source, file)).catch(() => missing.push(file))
if (missing.length)
  throw new Error(`Resume source is missing ${missing.join(', ')}; nothing was written.`)
// Also before writing: a source that isn't a git checkout stops here, not after the copy.
const sourceRevision = execFileSync('git', ['-C', source, 'rev-parse', '--short', 'HEAD'], {
  encoding: 'utf8',
}).trim()
await mkdir(target, { recursive: true })
for (const file of new Set(files)) {
  await mkdir(dirname(resolve(target, file)), { recursive: true })
  await cp(resolve(source, file), resolve(target, file))
}
// assets/test-resumes (the demo library) is ours: resume-builder/demo-resumes/generate.py writes it.
for (const folder of ['figma', 'fonts', 'katex-0.16.47', 'superdoc']) {
  await cp(resolve(source, 'assets', folder), resolve(target, 'assets', folder), {
    recursive: true,
  })
}
await cp(resolve(source, 'THIRD_PARTY_LICENSES.txt'), resolve(target, 'THIRD_PARTY_LICENSES.txt'))
await cp(
  resolve(root, 'public/licenses/SuperDoc-LICENSE.txt'),
  resolve(target, 'assets/superdoc/LICENSE'),
)
await cp(resolve(root, 'public/licenses/Inter-OFL.txt'), resolve(target, 'assets/fonts/OFL.txt'))
const html = (await readFile(resolve(target, 'index.html'), 'utf8')).replace(
  '</head>',
  '<link rel="stylesheet" href="embedded.css" />\n<script type="module" src="embedded.mjs"></script>\n</head>',
)
await writeFile(resolve(target, 'index.html'), html)
let application = await readFile(resolve(target, 'app.js'), 'utf8')
const sourceAppSha256 = createHash('sha256').update(application).digest('hex')
// Keep live paper, its viewport overlays and editor tabs on the same FLIP clock.
// Apply at packaging time; the original checkout and generated files are not edited by hand.
const motionReplacements = [
  [
    'const panels = [els.workspaceEditor, $("#template-gallery")];',
    'const panels = [els.workspaceEditor, $("#template-gallery"), $(".workspace-navigation")];',
  ],
  [
    'const nodes = [...panels, els.preview, $("#sidebar-toggle")];',
    'const nodes = [...panels, els.preview, $("#sidebar-toggle"), $("#preview-selection-frame"), $("#preview-line-selection"), $("#preview-refine-tools")];',
  ],
  [
    'const visible = nodes.map(node => !node.hidden && getComputedStyle(node).visibility !== "hidden");\n    update();',
    'const visible = nodes.map(node => !node.hidden && node.getClientRects().length > 0 && getComputedStyle(node).visibility !== "hidden");\n    update();\n    updatePreviewScale();',
  ],
  [
    'const showing = !node.hidden && getComputedStyle(node).visibility !== "hidden";',
    'const showing = !node.hidden && node.getClientRects().length > 0 && getComputedStyle(node).visibility !== "hidden";',
  ],
  [
    'Object.assign(node.style, { position: "fixed",',
    'Object.assign(node.style, { margin: "0", position: "fixed",',
  ],
  [
    'const offscreen = { transform: `translateX(-${showing ? next.width : previous.width}px)`, opacity: 0 };',
    'const travel = node.matches(".workspace-navigation") ? (showing ? els.workspaceEditor.getBoundingClientRect().width : before[0].width) : (showing ? next.width : previous.width);\n        const offscreen = { transform: `translateX(-${travel}px)`, opacity: 0 };',
  ],
  [
    'const transition = { skipTransition() {',
    'const transition = { tracksPreview: true, skipTransition() {',
  ],
  [
    'positionSelectedLine({ animate: false }); // Discard bounds sampled while the paper was moving.',
    'positionSelectedLine({ animate: false });\n      positionRefineTools();',
  ],
  [
    'function positionSelectedLine({ animate = true } = {}) {',
    'function positionSelectedLine({ animate = true } = {}) {\n  if (workspaceTransition?.tracksPreview) return; // The overlay shares the live paper animation.',
  ],
  [
    'function positionRefineTools() {',
    'function positionRefineTools() {\n  if (workspaceTransition?.tracksPreview) return;',
  ],
  [
    '  window.addEventListener("resize", () => { workspaceTransition?.skipTransition(); sizeTemplateGallery();',
    '  // The parent sidebar can resize this iframe one frame before its window resize event.\n  new ResizeObserver(updatePreviewScale).observe($(".paper-stage"));\n  window.addEventListener("resize", () => { workspaceTransition?.skipTransition(); sizeTemplateGallery();',
  ],
]
// GPT-Live has a thinking phase upstream's voice didn't (between the student's turn and the
// Coach's spoken reply); without it the orb read "Voice ready" mid-conversation.
motionReplacements.push([
  '  if (phase === "transcribing") return { state: "thinking", label: "Transcribing…" };',
  '  if (phase === "thinking") return { state: "thinking", label: "Coach is thinking" };\n  if (phase === "transcribing") return { state: "thinking", label: "Transcribing…" };',
])
for (const [before, after] of motionReplacements) {
  if (application.split(before).length !== 2)
    throw new Error(`Resume app contract changed: ${before}`)
  application = application.replace(before, after)
}
if (!application.includes('editor: { default: 560, min: 300, max: 560'))
  throw new Error('Resume layout contract changed; review the embedded default.')
const voiceCleanup = '  window.addEventListener("pagehide", () => voiceSession?.cancel());'
if (!application.includes(voiceCleanup))
  throw new Error('Resume voice cleanup contract changed; review the embedded lifecycle.')
const navigationAnchor = '    selectTab("content", { activateWorkspace: false });'
if (application.split(navigationAnchor).length !== 2)
  throw new Error('Resume init contract changed; review workspace navigation.')
await cp(resolve(root, 'resume-builder/navigation.mjs'), resolve(target, 'wsp-navigation.mjs'))
await cp(resolve(root, 'resume-builder/ats-score.mjs'), resolve(target, 'wsp-ats-score.mjs'))
await writeFile(
  resolve(target, 'app.js'),
  'import { installWorkspaceNavigation } from "./wsp-navigation.mjs";\n' +
    application
      .replace(
        'editor: { default: 560, min: 300, max: 560',
        'editor: { default: 380, min: 300, max: 560',
      )
      .replace(
        navigationAnchor,
        '    installWorkspaceNavigation({ docsWorkspace, crmWorkspace, store, flushFields: () => bulletEditors?.flush({ wait: true }), openResumeLibrary, cancelVoice: () => voiceSession?.cancel(), reportError: error => { docsWorkspace.reportError(error); toast(error.message, "error"); } });\n' +
          navigationAnchor,
      )
      .replace(
        voiceCleanup,
        voiceCleanup +
          '\n  window.addEventListener("wsp-workspace-inactive", () => voiceSession?.cancel());',
      ),
)
const voice = await readFile(resolve(target, 'voice.mjs'), 'utf8')
const worklet = 'this.audio.audioWorklet.addModule("/voice-capture.worklet.js")'
const acquiredStream = '      this.stream = stream;'
if (voice.split(worklet).length !== 2 || voice.split(acquiredStream).length !== 2)
  throw new Error('Resume voice transport contract changed; review embedded capture and mute.')
await writeFile(
  resolve(target, 'voice.mjs'),
  voice
    .replace(
      worklet,
      'this.audio.audioWorklet.addModule(new URL("./voice-capture.worklet.js", import.meta.url))',
    )
    .replace(
      acquiredStream,
      acquiredStream +
        '\n      stream.getAudioTracks().forEach(track => { track.enabled = !this.muted; });',
    ),
)
// resume-builder/voice.mjs with the AI Coach's voice engine and orb, without React, beside upstream's
// voice.mjs (which it extends for dictation).
await buildResumeVoice()
// Our Resume Builder changes (ATS score UI, import, editor, speed, the AI Coach's voice, job-match
// keyword gaps); fails closed if upstream moved.
execFileSync('git', ['apply', '--directory=resume-builder/app', 'scripts/resume-app.patch'], {
  cwd: root,
})
// Dictation is OpenAI's through the gateway's /api/voice/transcribe (resume-builder/live_voice.py),
// not the Resume engine's Gemini, so its readiness isn't the engine's voice status: a server
// without OpenAI says so when a recording is sent.
const patched = await readFile(resolve(target, 'app.js'), 'utf8')
if (patched.split('!bootstrap.voice?.configured').length !== 3)
  throw new Error('Resume dictation contract changed; review its readiness check.')
await writeFile(
  resolve(target, 'app.js'),
  patched.replaceAll('!bootstrap.voice?.configured', '!voiceSupported()'),
)
const manifest = []
async function inventory(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const path = resolve(directory, entry.name)
    if (entry.isDirectory()) await inventory(path)
    else {
      const bytes = await readFile(path)
      manifest.push({
        path: relative(target, path),
        bytes: bytes.length,
        sha256: createHash('sha256').update(bytes).digest('hex'),
      })
    }
  }
}
await inventory(target)
await writeFile(
  resolve(root, 'resume-builder/manifest.json'),
  JSON.stringify(
    {
      source: basename(source),
      sourceRevision,
      sourceAppSha256,
      files: manifest,
    },
    null,
    2,
  ) + '\n',
)
console.log(
  `Packaged ${manifest.length} public files (${(manifest.reduce((sum, file) => sum + file.bytes, 0) / 1048576).toFixed(1)} MiB). No browser storage or server credentials copied.`,
)
