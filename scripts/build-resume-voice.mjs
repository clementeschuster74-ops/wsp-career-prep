// Rebuild just the shared native voice adapter, without refreshing any upstream files.
import { build } from 'vite'
import { readFile, writeFile } from 'node:fs/promises'
import { createHash } from 'node:crypto'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const target = resolve(root, 'resume-builder/app')
export async function buildResumeVoice() {
  const upstreamVoice = resolve(target, 'voice.mjs')
  await build({
    configFile: false,
    publicDir: false,
    logLevel: 'warn',
    build: {
      outDir: target,
      emptyOutDir: false,
      lib: {
        entry: resolve(root, 'resume-builder/voice.mjs'),
        formats: ['es'],
        fileName: () => 'wsp-voice.mjs',
      },
      rolldownOptions: {
        external: ['react', upstreamVoice],
        output: { paths: { [upstreamVoice]: './voice.mjs' } },
        treeshake: { moduleSideEffects: 'no-external' }, // drops the engine's unused React import
      },
    },
  })
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await buildResumeVoice()
  const file = resolve(root, 'resume-builder/manifest.json')
  const manifest = JSON.parse(await readFile(file, 'utf8'))
  const bytes = await readFile(resolve(target, 'wsp-voice.mjs'))
  const entry = manifest.files.find((entry) => entry.path === 'wsp-voice.mjs')
  if (!entry) throw new Error('Missing voice manifest entry')
  Object.assign(entry, {
    bytes: bytes.length,
    sha256: createHash('sha256').update(bytes).digest('hex'),
  })
  await writeFile(file, JSON.stringify(manifest, null, 2) + '\n')
}
