// Question data guard, like runtime/manifest.json: src/data/manifest.json lists the sha256 of every
// question and variant file, and of the files that classify them (how often each role is asked it,
// its concepts, its placement timing) or map their IDs (merged.json). `node
// scripts/question-hashes.mjs` fails on any changed, added or removed file (CI); `--write`
// refreshes it, only after an intended content change.
import { createHash } from 'node:crypto'
import { readdirSync, readFileSync, writeFileSync } from 'node:fs'

const data = new URL('../src/data/', import.meta.url)
const manifest = new URL('manifest.json', data)
const paths = [
  ...['questions', 'variants', 'askTiers', 'concepts', 'placement'].flatMap((dir) =>
    readdirSync(new URL(`${dir}/`, data))
      .filter((name) => name.endsWith('.json'))
      .sort()
      .map((name) => `${dir}/${name}`),
  ),
  'merged.json',
]
const files = paths.map((path) => ({
  path,
  sha256: createHash('sha256')
    .update(readFileSync(new URL(path, data)))
    .digest('hex'),
}))
const text = JSON.stringify({ files }, null, 2) + '\n'
if (process.argv.includes('--write')) writeFileSync(manifest, text)
else if (readFileSync(manifest, 'utf8') !== text) {
  console.error(
    'Question data differs from src/data/manifest.json (see `git status src/data`); rerun with --write only for an intended content change.',
  )
  process.exit(1)
}
