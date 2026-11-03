// Copies src/shared.css into the two stylesheets whose servers serve a fixed list of files (so an
// @import there would have nothing to fetch): the Resume Builder app and the AI Coach. src/index.css
// imports the file itself. `--check` writes nothing and fails when a copy has drifted.
import { createHash } from 'node:crypto'
import { readFile, writeFile } from 'node:fs/promises'
import { resolve } from 'node:path'

const root = resolve(import.meta.dirname, '..')
const read = (path) => readFile(resolve(root, path), 'utf8')
const check = process.argv.includes('--check')
const shared = (await read('src/shared.css')).trim()
const block = `/* shared:start (src/shared.css, copied by scripts/sync-shared-css.mjs) */\n${shared}\n/* shared:end */`
const drifted = []
for (const path of ['resume-builder/app/styles.css', 'coach/embedded.css']) {
  const css = await read(path)
  const marked = /\/\* shared:start[\s\S]*?\/\* shared:end \*\//
  const next = marked.test(css) ? css.replace(marked, () => block) : `${block}\n${css}`
  if (next === css) continue
  drifted.push(path)
  if (!check) await writeFile(resolve(root, path), next)
}
if (check) {
  if (drifted.length) {
    console.error(`Out of sync with src/shared.css: ${drifted.join(', ')}. Run: npm run sync:css`)
    process.exit(1)
  }
} else {
  // resume-builder/check.py pins every packaged app file by size and hash.
  const manifestPath = resolve(root, 'resume-builder/manifest.json')
  const manifest = JSON.parse(await readFile(manifestPath, 'utf8'))
  const entry = manifest.files.find((file) => file.path === 'styles.css')
  const bytes = await readFile(resolve(root, 'resume-builder/app/styles.css'))
  Object.assign(entry, {
    bytes: bytes.length,
    sha256: createHash('sha256').update(bytes).digest('hex'),
  })
  await writeFile(manifestPath, JSON.stringify(manifest, null, 2) + '\n')
}
