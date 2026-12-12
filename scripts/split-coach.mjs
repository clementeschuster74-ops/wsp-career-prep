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
// 3.9 s with the script in the page and in 2.9 s with it in a file (from the third visit on). The script's bytes are the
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
// another coach/index.html is never sent, and a font, image or script already there is left as
// it is (a browser holding it keeps it). Where this never ran, or the page has neither, the page
// goes whole as before. No other script changes (checked below), and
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
// Whole on disk before it takes its name: the gateway may be serving while this runs. A font,
// image or script already there is left as it is; the page is written again when it would differ,
// so a page an earlier version of this script made never stays.
const write = (name, bytes, page = false) => {
  const file = join(out, name)
  if (kept.has(name)) return
  kept.add(name)
  if (existsSync(file) && (!page || bytes.equals(readFileSync(file)))) return
  writeFileSync(`${file}.part`, bytes)
  renameSync(`${file}.part`, file)
}

mkdirSync(out, { recursive: true })
const source = readFileSync(join(root, 'coach/index.html'))
// latin1 keeps every byte as it is through the replace.
const whole = source.toString('latin1')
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
      !/\r|\0|<!--/.test(code) && whole.includes(`<script type="module">${code}</script>`),
      "The Coach page's script would not read the same from a file.",
    )
    const bytes = Buffer.from(code, 'latin1')
    const name = `${sha(bytes).slice(0, 16)}.js`
    write(name, bytes)
    return `<script type="module" src="/coach/files/${name}"></script>`
  })
// The page is now read long before its script is here, and the text font it shows (346 kB) would
// download beside the script and slow it: a first visit on a slow link took a second longer.
// The fonts' rules go into a stylesheet of their own that applies to nothing until the adapter
// (coach/embedded.js) says the script has arrived, so the font downloads while the Coach starts,
// as it did when the script was in the page.
let fonts = ''
const page = split
  .replace(
    /@font-face\{[^{}]*url\(\/coach\/files\/[0-9a-f]{16}\.woff2\)[^{}]*\}/g,
    (rule) => ((fonts += rule), ''),
  )
  .replace('</style>', () => `</style><style media="not all" data-wsp-fonts>${fonts}</style>`)
const held = split.includes('<script type="module" src=') && fonts ? page : split
const scripts = (html) =>
  html
    .replace(MODULE, '')
    .match(/<script\b[\s\S]*?<\/script>/g)
    .join('')
assert.ok(
  scripts(held.replace(/<script type="module" src="[^"]+"><\/script>/, '')) === scripts(whole),
  'Another script of the Coach page would change.',
)
// The gateway names the script in the page's reply from the page's first 32 KiB.
assert.ok(
  held.indexOf('<script type="module" src=') < 32768,
  "The Coach page's script is past where the gateway looks.",
)
const files = kept.size
if (files) write(`${sha(source)}.html`, Buffer.from(held, 'latin1'), true)
for (const name of readdirSync(out)) if (!kept.has(name)) rmSync(join(out, name), { force: true })
console.log(
  files
    ? `The Coach's page: ${source.length} bytes as ${held.length}, and ${files} files`
    : 'The Coach page has no script or fonts to move out: it goes whole.',
)
