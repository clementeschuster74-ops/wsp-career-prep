import { readFile, writeFile, mkdir, cp, readdir } from 'node:fs/promises';
import { resolve, dirname, relative, basename } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { homedir } from 'node:os';
import { build } from 'vite';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const source = resolve(process.argv[2] || process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp'));
const target = resolve(root, 'resume-builder/app');
const server = await readFile(resolve(source, 'server.py'), 'utf8');
// Copy only the original server's public allowlist, never its data, secrets or output. The Coach's
// orb is the AI Coach's (wsp-voice.mjs, below), not upstream's WebGL one.
const files = [...server.split('STATIC_FILES = {')[1].split('\n}')[0].matchAll(/^    "\/[^"]*": "([^"]+)",$/gm)].map(match => match[1])
  .filter(file => file !== 'voice-orb.bundle.js');
await mkdir(target, { recursive: true });
for (const file of new Set(files)) {
  await mkdir(dirname(resolve(target, file)), { recursive: true });
  await cp(resolve(source, file), resolve(target, file));
}
for (const folder of ['figma', 'fonts', 'katex-0.16.47', 'superdoc', 'test-resumes']) {
  await cp(resolve(source, 'assets', folder), resolve(target, 'assets', folder), { recursive: true });
}
await cp(resolve(source, 'THIRD_PARTY_LICENSES.txt'), resolve(target, 'THIRD_PARTY_LICENSES.txt'));
const html = (await readFile(resolve(target, 'index.html'), 'utf8'))
  .replace('    <link rel="modulepreload" href="voice-orb.bundle.js" />\n', '')
  .replace('</head>', '<link rel="stylesheet" href="embedded.css" />\n<script type="module" src="embedded.mjs"></script>\n</head>');
await writeFile(resolve(target, 'index.html'), html);
let application = await readFile(resolve(target, 'app.js'), 'utf8');
const sourceAppSha256 = createHash('sha256').update(application).digest('hex');
// Keep live paper, its viewport overlays and editor tabs on the same FLIP clock.
// Apply at packaging time; the original checkout and generated files are not edited by hand.
const motionReplacements = [
  ['const panels = [els.workspaceEditor, $("#template-gallery")];',
    'const panels = [els.workspaceEditor, $("#template-gallery"), $(".workspace-navigation")];'],
  ['const nodes = [...panels, els.preview, $("#sidebar-toggle")];',
    'const nodes = [...panels, els.preview, $("#sidebar-toggle"), $("#preview-selection-frame"), $("#preview-line-selection"), $("#preview-refine-tools")];'],
  ['const visible = nodes.map(node => !node.hidden && getComputedStyle(node).visibility !== "hidden");\n    update();',
    'const visible = nodes.map(node => !node.hidden && node.getClientRects().length > 0 && getComputedStyle(node).visibility !== "hidden");\n    update();\n    updatePreviewScale();'],
  ['const showing = !node.hidden && getComputedStyle(node).visibility !== "hidden";',
    'const showing = !node.hidden && node.getClientRects().length > 0 && getComputedStyle(node).visibility !== "hidden";'],
  ['Object.assign(node.style, { position: "fixed",', 'Object.assign(node.style, { margin: "0", position: "fixed",'],
  ['const offscreen = { transform: `translateX(-${showing ? next.width : previous.width}px)`, opacity: 0 };',
    'const travel = node.matches(".workspace-navigation") ? (showing ? els.workspaceEditor.getBoundingClientRect().width : before[0].width) : (showing ? next.width : previous.width);\n        const offscreen = { transform: `translateX(-${travel}px)`, opacity: 0 };'],
  ['const transition = { skipTransition() {', 'const transition = { tracksPreview: true, skipTransition() {'],
  ['positionSelectedLine({ animate: false }); // Discard bounds sampled while the paper was moving.',
    'positionSelectedLine({ animate: false });\n      positionRefineTools();'],
  ['function positionSelectedLine({ animate = true } = {}) {',
    'function positionSelectedLine({ animate = true } = {}) {\n  if (workspaceTransition?.tracksPreview) return; // The overlay shares the live paper animation.'],
  ['function positionRefineTools() {',
    'function positionRefineTools() {\n  if (workspaceTransition?.tracksPreview) return;'],
  ['  window.addEventListener("resize", () => { workspaceTransition?.skipTransition(); sizeTemplateGallery();',
    '  // The parent sidebar can resize this iframe one frame before its window resize event.\n  new ResizeObserver(updatePreviewScale).observe($(".paper-stage"));\n  window.addEventListener("resize", () => { workspaceTransition?.skipTransition(); sizeTemplateGallery();'],
];
// The Coach's live voice and orb are the AI Coach's (wsp-voice.mjs); upstream's Gemini voice setting
// only gates dictation.
const voiceReplacements = [
  ['import { VoiceSession, voiceSupported } from "./voice.mjs";', 'import { VoiceSession, voiceSupported } from "./wsp-voice.mjs";'],
  ['import("./voice-orb.bundle.js")', 'import("./wsp-voice.mjs")'],
  ['  if (!bootstrap.voice?.configured) {', '  if (mode !== "live" && !bootstrap.voice?.configured) {'],
  ['!voiceSupported() || !bootstrap.voice?.configured;', '!voiceSupported() || (lastCoachVoiceMode !== "live" && !bootstrap.voice?.configured);'],
];
// Check job match sends a tailored copy's base resume and lists the keyword gaps the engine finds
// (runtime/resume/keyword_gaps.py, after Resume-Matcher) under the evidence match.
const jobMatchReplacements = [
  ['    const result = await api("/api/job-match", { resume, jobText: text });',
    '    const result = await api("/api/job-match", { resume, jobText: text, baseResume: store.data.resumes.find(item => item.id === resume.baseResumeId) });'],
  ['<p>${escapeHtml(jobMatch.explanation)}</p>`;',
    '<p>${escapeHtml(jobMatch.explanation)}</p>${matchKeywords("Missing keywords", "Job terms this resume never uses. Add one only where it is true.", jobMatch.missingKeywords)}${matchKeywords("In your base resume, not this copy", "Tailoring left these out. Add back any that fit this job.", jobMatch.baseKeywords)}`;'],
  ['function renderJobMatch() {',
    'function matchKeywords(title, note, keywords) {\n  return keywords?.length ? `<section class="match-keywords"><h3>${title}</h3><p>${note}</p><ul>${keywords.map(keyword => `<li>${escapeHtml(keyword)}</li>`).join("")}</ul></section>` : "";\n}\n\nfunction renderJobMatch() {'],
];
// Sending a failed message again replaces it, so the conversation never shows it twice.
const coachReplacements = [
  ['  if (!retry && !voice) messages.push({ role: "user", content, ...(focus ? { focus } : {}) });',
    '  if (!retry && !voice && messages.at(-1)?.role === "user" && messages.at(-1).content === content) messages.pop();\n  if (!retry && !voice) messages.push({ role: "user", content, ...(focus ? { focus } : {}) });'],
];
for (const [before, after] of [...motionReplacements, ...voiceReplacements, ...jobMatchReplacements, ...coachReplacements]) {
  if (application.split(before).length !== 2) throw new Error(`Resume app contract changed: ${before}`);
  application = application.replace(before, after);
}
if (!application.includes('editor: { default: 560, min: 300, max: 560')) throw new Error('Resume layout contract changed; review the embedded default.');
const voiceCleanup = '  window.addEventListener("pagehide", () => voiceSession?.cancel());';
if (!application.includes(voiceCleanup)) throw new Error('Resume voice cleanup contract changed; review the embedded lifecycle.');
const navigationAnchor = '    selectTab("content", { activateWorkspace: false });';
if (application.split(navigationAnchor).length !== 2) throw new Error('Resume init contract changed; review workspace navigation.');
await cp(resolve(root, 'resume-builder/navigation.mjs'), resolve(target, 'wsp-navigation.mjs'));
await writeFile(resolve(target, 'app.js'), 'import { installWorkspaceNavigation } from "./wsp-navigation.mjs";\n' + application
  .replace('editor: { default: 560, min: 300, max: 560', 'editor: { default: 380, min: 300, max: 560')
  .replace(navigationAnchor, '    installWorkspaceNavigation({ docsWorkspace, crmWorkspace, store, flushFields: () => bulletEditors?.flush({ wait: true }), openResumeLibrary, cancelVoice: () => voiceSession?.cancel(), reportError: error => { docsWorkspace.reportError(error); toast(error.message, "error"); } });\n' + navigationAnchor)
  .replace(voiceCleanup, voiceCleanup + '\n  window.addEventListener("wsp-workspace-inactive", () => voiceSession?.cancel());'));
const voice = await readFile(resolve(target, 'voice.mjs'), 'utf8');
const worklet = 'this.audio.audioWorklet.addModule("/voice-capture.worklet.js")';
const acquiredStream = '      this.stream = stream;';
if (voice.split(worklet).length !== 2 || voice.split(acquiredStream).length !== 2) throw new Error('Resume voice transport contract changed; review embedded capture and mute.');
await writeFile(resolve(target, 'voice.mjs'), voice
  .replace(worklet, 'this.audio.audioWorklet.addModule(new URL("./voice-capture.worklet.js", import.meta.url))')
  .replace(acquiredStream, acquiredStream + '\n      stream.getAudioTracks().forEach(track => { track.enabled = !this.muted; });'));
// resume-builder/voice.mjs with the AI Coach's voice engine and orb, without React, beside upstream's
// voice.mjs (which it extends for dictation).
const upstreamVoice = resolve(target, 'voice.mjs');
await build({
  configFile: false, publicDir: false, logLevel: 'warn',
  build: {
    outDir: target, emptyOutDir: false,
    lib: { entry: resolve(root, 'resume-builder/voice.mjs'), formats: ['es'], fileName: () => 'wsp-voice.mjs' },
    rolldownOptions: {
      external: ['react', upstreamVoice], output: { paths: { [upstreamVoice]: './voice.mjs' } },
      treeshake: { moduleSideEffects: 'no-external' }, // drops the engine's unused React import
    },
  },
});
const manifest = [];
async function inventory(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const path = resolve(directory, entry.name);
    if (entry.isDirectory()) await inventory(path);
    else {
      const bytes = await readFile(path);
      manifest.push({ path: relative(target, path), bytes: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') });
    }
  }
}
await inventory(target);
await writeFile(resolve(root, 'resume-builder/manifest.json'), JSON.stringify({
  source: basename(source),
  sourceAppSha256,
  files: manifest,
}, null, 2) + '\n');
console.log(`Packaged ${manifest.length} public files (${(manifest.reduce((sum, file) => sum + file.bytes, 0) / 1048576).toFixed(1)} MiB). No browser storage or server credentials copied.`);
