// The Coach's page without the fonts and images its stylesheet embeds. The page is one 8.9 MB file
// (coach/index.html, packaged elsewhere and never changed here) and a browser waits for all of it
// before the Coach starts; 1.3 MB of it is 21 fonts and 3 images written into the stylesheet as
// base64, which no compression shrinks: of the 2.5 MB the page is sent as, they are 0.9 MB. Served
// as files of their own, the page is 1.6 MB as sent, the text font and the icons load beside it,
// and the 20 math fonts load only when an answer shows math.
//
//   node scripts/split-coach.mjs     (before scripts/brotli-copies.mjs, which codes the result)
//
// Into `.coach/`: each font and image as `<start of its SHA-256>.woff2|png`, served at
// /coach/files/, and the page that points at them as `<SHA-256 of coach/index.html>.html`, which
// the gateway (resume-builder/server.py) sends in place of the page it was made from. Named by
// content like the Brotli copies, so a page made from another coach/index.html is never sent, and
// a file already there is left as it is (a browser holding it keeps it): delete `.coach` after
// changing this script. Where this never ran, or the page embeds nothing, the page goes whole as
// before. Only `url(data:…)` in the stylesheet is touched: no script changes (checked below), so
// the page's own security policy, which pins its scripts by hash, holds as it is.
import assert from 'node:assert/strict'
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

const root = resolve(import.meta.dirname, '..')
const out = join(root, '.coach')
const sha = (bytes) => createHash('sha256').update(bytes).digest('hex')
const kept = new Set()
// Whole on disk before it takes its name: the gateway may be serving while this runs.
const write = (name, bytes) => {
  if (kept.has(name) || (kept.add(name), existsSync(join(out, name)))) return
  writeFileSync(join(out, `${name}.part`), bytes)
  renameSync(join(out, `${name}.part`), join(out, name))
}

mkdirSync(out, { recursive: true })
const page = readFileSync(join(root, 'coach/index.html'))
// latin1 keeps every byte as it is through the replace.
const whole = page.toString('latin1')
const split = whole.replace(
  /url\(data:(font\/woff2|image\/png);base64,([A-Za-z0-9+/=]+)\)/g,
  (_, type, data) => {
    const bytes = Buffer.from(data, 'base64')
    const name = `${sha(bytes).slice(0, 16)}.${type === 'font/woff2' ? 'woff2' : 'png'}`
    write(name, bytes)
    return `url(/coach/files/${name})`
  },
)
const scripts = (html) => html.match(/<script\b[\s\S]*?<\/script>/g).join('')
assert.ok(scripts(split) === scripts(whole), 'A script of the Coach page would change.')
const files = kept.size
if (files) write(`${sha(page)}.html`, Buffer.from(split, 'latin1'))
for (const name of readdirSync(out)) if (!kept.has(name)) rmSync(join(out, name), { force: true })
console.log(
  files
    ? `The Coach's page: ${page.length} bytes as ${split.length}, and ${files} files`
    : 'The Coach page embeds no fonts or images in its stylesheet: it goes whole.',
)
