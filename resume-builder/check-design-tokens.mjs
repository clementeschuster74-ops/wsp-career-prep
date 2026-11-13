// The Twin Token Rule across the iframe boundary: every --color-* literal that embedded.css shares
// with src/index.css must have the app's value (@theme for light blocks, .dark for dark ones), and
// nothing else in embedded.css may hard-code a color outside the printed-document block (Networking's
// own #crm-* rules are checked by its owner).
// Run: node resume-builder/check-design-tokens.mjs
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const read = (path) =>
  readFileSync(new URL(path, import.meta.url), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '')
const app = read('../src/index.css'),
  embedded = read('embedded.css')
const HEX = /#[0-9a-f]{3,8}\b/gi
const blocks = (css) =>
  [...css.matchAll(/([^{}]+)\{([^{}]*)\}/g)].map(([, selector, body]) => ({
    selector: selector.split(';').pop().trim().replace(/\s+/g, ' '),
    body,
  }))
const declarations = (body) =>
  [...body.matchAll(/(--color-[\w-]+)\s*:\s*([^;]+);/g)].map(([, name, value]) => [
    name,
    value.trim().toLowerCase(),
  ])
const tokens = (selector) =>
  Object.fromEntries(
    blocks(app)
      .filter((block) => block.selector === selector)
      .flatMap((block) => declarations(block.body)),
  )
const theme = { light: tokens('@theme'), dark: tokens('.dark') }
// Printed paper keeps its own fixed colors; its block (with the selection frame and line wash drawn
// over it) is the only one allowed literals of its own.
const PAPER = '.paper, #preview-selection-frame, #preview-line-selection, #docs-host .superdoc-page'

let mirrored = 0
for (const { selector, body } of blocks(embedded)) {
  const mode = /\[data-wsp-theme=["']dark["']\]/.test(selector) ? 'dark' : 'light'
  for (const [name, value] of declarations(body)) {
    if (!value.match(/^#[0-9a-f]{3,8}$/) || selector === PAPER) continue
    assert.ok(name in theme[mode], `${selector} ${name}: ${value} is not a src/index.css token`)
    assert.equal(value, theme[mode][name], `${selector} ${name} drifted from src/index.css`)
    mirrored++
  }
  if (selector !== PAPER && !selector.includes('crm')) {
    const stray = body
      .replace(/--color-[\w-]+\s*:\s*#[0-9a-f]{3,8}\s*;/gi, '')
      .replace(/url\("data:[^"]*"\)/g, '')
      .match(HEX)
    assert.equal(stray, null, `${selector} hard-codes ${stray}; use a --color-* token`)
  }
}
assert.ok(mirrored >= 2 * 18, `only ${mirrored} mirrored tokens found`)
console.log(`ok: ${mirrored} mirrored --color-* values match src/index.css`)
