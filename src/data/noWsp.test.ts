import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { expect, test } from 'vitest'

// Visible text and AI prompts always say "Wall Street Prep", never "WSP". These are the only
// places the letters legitimately appear: file names, URLs, a header, and the prompt rule itself.
const ALLOWED = [
  'Start WSP Workspace.command',
  'WSP%20Interview%20Prep.html',
  'X-WSP-Owner',
  'never WSP',
]
const walk = (dir: string): string[] =>
  readdirSync(dir, { withFileTypes: true }).flatMap((e) =>
    e.isDirectory() ? walk(join(dir, e.name)) : [join(dir, e.name)],
  )
// Comments are not shown to anyone; import paths are file names.
const code = (source: string) =>
  source
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|[^:'"`\w])\/\/.*$/gm, '$1')
    .replace(/from\s+'[^']*'/g, '')

test('no visible text or prompt says WSP', () => {
  const files = [...walk('src'), ...walk('server')]
    .filter((f) => /\.tsx?$/.test(f) && !/\.test\./.test(f))
    .concat('resume-builder/app/index.html')
  expect(files.length).toBeGreaterThan(100)
  const found = files.flatMap((file) =>
    code(readFileSync(file, 'utf8'))
      .split('\n')
      .filter((line) => /\bWSP\b/.test(ALLOWED.reduce((l, ok) => l.split(ok).join(''), line)))
      .map((line) => `${file}: ${line.trim().slice(0, 100)}`),
  )
  expect(found).toEqual([])
})
