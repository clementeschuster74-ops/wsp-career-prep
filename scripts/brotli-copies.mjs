// Brotli copies of the text files the gateway serves (resume-builder/server.py, `built_copy`): the
// app's build, the Resume Builder and the Coach's page. Brotli at its best setting is 14 to 24%
// smaller than the gzip copies the gateway makes itself (the Coach's page 2.5 MB against 3.3 MB),
// but takes seconds per megabyte and a lot of memory, so the copies are made here, once, when the
// app is built (the Dockerfile, the gate's speed check), never while serving.
//
//   node scripts/brotli-copies.mjs
//
// Each copy is `.brotli/<sha256 of the file>.br`: named by content, so a copy can never be served
// for a file that has changed, a rebuilt file that came out the same costs nothing, and nothing is
// written beside the source files. Copies no file here has any more are removed. The name says
// nothing of the settings below: delete `.brotli` after changing them.
import { createHash } from 'node:crypto'
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from 'node:fs'
import { join, resolve } from 'node:path'
import { promisify } from 'node:util'
import { brotliCompress, constants } from 'node:zlib'

const root = resolve(import.meta.dirname, '..')
const out = join(root, '.brotli')
// The gateway's own rule (COMPRESSIBLE and the 1 KiB floor in server.py).
const TEXT = /\.(?:html|js|mjs|css|json|svg|map|txt|md|webmanifest|wasm)$/
// `.coach` is the Coach's page as scripts/split-coach.mjs makes it, where that has run.
const files = [
  ...['dist', 'resume-builder/app', '.coach'].flatMap((folder) =>
    existsSync(join(root, folder))
      ? readdirSync(join(root, folder), { recursive: true, withFileTypes: true })
          .filter((entry) => entry.isFile())
          .map((entry) => join(entry.parentPath, entry.name))
      : [],
  ),
  ...['coach/index.html', 'coach/embedded.js', 'coach/embedded.css'].map((file) =>
    join(root, file),
  ),
  ...['embedded.mjs', 'embedded.css'].map((file) => join(root, 'resume-builder', file)),
].filter((file) => TEXT.test(file))

mkdirSync(out, { recursive: true })
const kept = new Set()
const have = new Set(readdirSync(out))
let made = 0
let before = 0
let after = 0
const compress = promisify(brotliCompress)
await Promise.all(
  files.map(async (file) => {
    const text = readFileSync(file)
    if (text.length < 1024) return
    const name = `${createHash('sha256').update(text).digest('hex')}.br`
    // The Coach's page where its split page goes in its place: that one is coded, in `.coach`.
    if (existsSync(join(root, '.coach', name.replace(/br$/, 'html')))) return
    if (kept.has(name) || (kept.add(name), have.has(name))) return // made already, now or before
    const coded = await compress(text, {
      params: {
        [constants.BROTLI_PARAM_QUALITY]: constants.BROTLI_MAX_QUALITY,
        [constants.BROTLI_PARAM_SIZE_HINT]: text.length,
      },
    })
    if (coded.length >= text.length) return void kept.delete(name) // no gain: sent as before
    // Whole on disk before it takes its name: the gateway may be serving while this runs.
    writeFileSync(join(out, `${name}.part`), coded)
    renameSync(join(out, `${name}.part`), join(out, name))
    made++
    before += text.length
    after += coded.length
  }),
)
for (const name of have) if (!kept.has(name)) rmSync(join(out, name), { force: true })
console.log(`${kept.size} Brotli copies in .brotli, ${made} new (${before} bytes as ${after})`)
