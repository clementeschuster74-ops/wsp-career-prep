// resume-builder/app/ is generated (npm run build:resume); fail if any file differs from
// resume-builder/manifest.json or is missing from it, so a hand edit can't ship.
import { createHash } from 'node:crypto'
import { readFileSync, readdirSync } from 'node:fs'
import { join, relative } from 'node:path'

const app = 'resume-builder/app'
const listed = new Map(
  JSON.parse(readFileSync('resume-builder/manifest.json', 'utf8')).files.map((f) => [f.path, f]),
)
const problems = []
for (const entry of readdirSync(app, { recursive: true, withFileTypes: true })) {
  if (!entry.isFile() || entry.name === '.DS_Store') continue
  const path = relative(app, join(entry.parentPath, entry.name))
  const file = listed.get(path)
  listed.delete(path)
  if (!file) problems.push(`not in manifest: ${path}`)
  else if (
    createHash('sha256')
      .update(readFileSync(join(app, path)))
      .digest('hex') !== file.sha256
  )
    problems.push(`changed: ${path}`)
}
for (const path of listed.keys()) problems.push(`missing: ${path}`)
if (problems.length) {
  console.error(`${app} does not match resume-builder/manifest.json:\n  ${problems.join('\n  ')}`)
  process.exit(1)
}
