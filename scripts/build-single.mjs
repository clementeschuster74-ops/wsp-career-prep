import assert from 'node:assert/strict'
import { readFile, writeFile } from 'node:fs/promises'
import { build } from 'vite'

const result = await build({
  mode: 'standalone',
  base: './',
  build: {
    write: false,
    assetsInlineLimit: Infinity,
    cssCodeSplit: false,
    modulePreload: false,
    // One entry: the page's (the log-in's file is an entry of its own in the site's build).
    rolldownOptions: { input: 'index.html', output: { codeSplitting: false } },
  },
})
const output = result.output
const html = output.find((file) => file.fileName === 'index.html')
const js = output.filter((file) => file.type === 'chunk')
const css = output.filter((file) => file.fileName.endsWith('.css'))
assert.equal(js.length, 1, 'Standalone build must contain one JavaScript bundle')
assert.equal(css.length, 1, 'Standalone build must contain one stylesheet')
const inline = async (name) =>
  `data:image/png;base64,${(await readFile(`public/${name}`)).toString('base64')}`
const icon = await inline('favicon.png')
const touchIcon = await inline('apple-touch-icon.png')
const bundled = String(html.source)
  .replace(
    /<script type="module"[^>]*src="[^"]+"[^>]*><\/script>/,
    () => `<script type="module">${js[0].code.replace(/<\/script/gi, '<\\/script')}</script>`,
  )
  .replace(
    /<link rel="stylesheet"[^>]*>/,
    () => `<style>${String(css[0].source).replace(/<\/style/gi, '<\\/style')}</style>`,
  )
  .replaceAll('./favicon.png', icon)
  .replaceAll('./apple-touch-icon.png', touchIcon)
  // One file has no site to install, so it has no manifest.
  .replace(/<link rel="manifest"[^>]*>/, '')
assert(!/<script[^>]+src=|<link[^>]+href="\.\//.test(bundled), 'Unbundled local asset')
await writeFile('WSP Interview Prep.html', bundled)
console.log(`Wrote WSP Interview Prep.html (${Buffer.byteLength(bundled)} bytes)`)
