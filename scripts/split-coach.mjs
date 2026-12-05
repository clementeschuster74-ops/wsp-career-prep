// The Coach's page without its own script, and without the fonts and images its stylesheet embeds.
// The page is one 8.9 MB file (coach/index.html, packaged elsewhere and never changed here) and a
// browser waits for all of it before the Coach starts.
//
// 1.3 MB of it is 21 fonts and 3 images written into the stylesheet as base64, which no compression
// shrinks: of the 2.5 MB the page is sent as, they are 0.9 MB. Served as files of their own, the
// text font and the icons load beside the page, and the 20 math fonts load only when an answer
// shows math.
//
// 6.8 MB of it is one module script written into the page. A browser reads a script inside a page
// on the page's thread and compiles it there on every visit; a script in a file of its own is
// compiled beside the page as it arrives, and a browser keeps what it compiled for the next
// visit. On a mid-range phone that already has the Coach, opened by its address it was ready in
// 3.9 s with the script in the page and in 2.9 s with it in a file. The script's bytes are the
// same (it has nothing a page reads differently from a file: checked below). What it resolves
// against its own address (a voice worklet it also carries inline) moves from /coach/ to
// /coach/files/, and neither folder serves such a file.
//
//   node scripts/split-coach.mjs     (before scripts/brotli-copies.mjs, which codes the result)
//
// Into `.coach/`: each font and image as `<start of its SHA-256>.woff2|png` and the script as
// `<start of its SHA-256>.js`, served at /coach/files/, and the page that points at them as
// `<SHA-256 of coach/index.html>.html`, which the gateway (resume-builder/server.py) sends in place
// of the page it was made from. Named by content like the Brotli copies, so a page made from
// another coach/index.html is never sent, and a file already there is left as it is (a browser
// holding it keeps it): delete `.coach` after changing this script. Where this never ran, or the
// page has neither, the page goes whole as before. No other script changes (checked below), and
// the page's own security policy already lets it run scripts from this origin.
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
const MODULE = /<script type="module">([\s\S]*?)<\/script>/
const split = whole
  .replace(/url\(data:(font\/woff2|image\/png);base64,([A-Za-z0-9+/=]+)\)/g, (_, type, data) => {
    const bytes = Buffer.from(data, 'base64')
    const name = `${sha(bytes).slice(0, 16)}.${type === 'font/woff2' ? 'woff2' : 'png'}`
    write(name, bytes)
    return `url(/coach/files/${name})`
  })
  .replace(MODULE, (_, code) => {
    // A page turns a carriage return into a line feed and drops nothing else of a script; a
    // comment opener could hide the script's end from it.
    assert.ok(
      !/\r|\0|<!--/.test(code),
      "The Coach page's script would not read the same from a file.",
    )
    const bytes = Buffer.from(code, 'latin1')
    const name = `${sha(bytes).slice(0, 16)}.js`
    write(name, bytes)
    return `<script type="module" src="/coach/files/${name}"></script>`
  })
const scripts = (html) =>
  html
    .replace(MODULE, '')
    .match(/<script\b[\s\S]*?<\/script>/g)
    .join('')
assert.ok(
  scripts(split.replace(/<script type="module" src="[^"]+"><\/script>/, '')) === scripts(whole),
  'Another script of the Coach page would change.',
)
// The gateway names the script in the page's reply from the page's first 32 KiB.
assert.ok(
  split.search(/<script type="module" src=|$/) < 32768,
  "The Coach page's script is past where the gateway looks.",
)
const files = kept.size
if (files) write(`${sha(page)}.html`, Buffer.from(split, 'latin1'))
for (const name of readdirSync(out)) if (!kept.has(name)) rmSync(join(out, name), { force: true })
console.log(
  files
    ? `The Coach's page: ${page.length} bytes as ${split.length}, and ${files} files`
    : 'The Coach page has no script or fonts to move out: it goes whole.',
)
