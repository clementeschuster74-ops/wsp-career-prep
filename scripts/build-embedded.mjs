// The two generated parts of the embedded tools that are built here, not tracked:
// - the SuperDoc document engine the Resume Builder loads (31 MB), copied out of the
//   @superdoc/docx-engine package the Resume runtime's own `npm ci` installs, into
//   resume-builder/app/assets/superdoc/engine/;
// - the Coach server's copy of the Question Bank (2 MB), generated from src/data/questions as
//   build-coach.mjs embeds it in the Coach page, into runtime/coach/src/data/questions.json.
// Each file must come out with the SHA-256 its manifest pins (resume-builder/manifest.json,
// runtime/manifest.json), or this fails and nothing is written: a different engine version or a
// changed question can never be served as the packaged one. Files already right are left alone.
//
//   node scripts/build-embedded.mjs [engine] [questions]     (both by default)
//
// The engine comes from the first of WSP_RESUME_SOURCE, runtime/resume and
// .workspace-runtime/resume that has the package installed; the questions need the root `npm ci`.
// Run by the Dockerfile, the launcher (resume-builder/launch.py) and the gate (scripts/check.sh).
import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'

const root = resolve(import.meta.dirname, '..')
const parts = process.argv.slice(2)
const wanted = (part) => !parts.length || parts.includes(part)
const sha = (bytes) => createHash('sha256').update(bytes).digest('hex')
const current = (file, pinned) => existsSync(file) && sha(readFileSync(file)) === pinned
// Whole on disk before it takes its name: the gateway may be serving while this runs.
const write = (file, bytes) => {
  mkdirSync(dirname(file), { recursive: true })
  writeFileSync(`${file}.part`, bytes)
  renameSync(`${file}.part`, file)
}

if (wanted('engine')) {
  const folder = 'assets/superdoc/engine/'
  const pinned = JSON.parse(readFileSync(join(root, 'resume-builder/manifest.json')))
    .files.filter((file) => file.path.startsWith(folder))
    .map((file) => [file.path.slice(folder.length), file.sha256])
  const target = join(root, 'resume-builder/app', folder)
  const stale = pinned.filter(([name, hash]) => !current(join(target, name), hash))
  if (stale.length) {
    const installed = [process.env.WSP_RESUME_SOURCE, 'runtime/resume', '.workspace-runtime/resume']
      .filter(Boolean)
      .map((source) => resolve(root, source, 'node_modules/@superdoc/docx-engine'))
      .find(existsSync)
    if (!installed)
      throw new Error(
        'The SuperDoc engine is not installed. Run `npm ci` in runtime/resume (or start the workspace once), then run this again.',
      )
    // The package keeps its files in three places; the pinned hash says which one is meant.
    const built = stale.map(([name, hash]) => {
      const bytes = ['dist-cdn', 'dist', '.']
        .map((place) => join(installed, place, name))
        .filter(existsSync)
        .map((file) => readFileSync(file))
        .find((bytes) => sha(bytes) === hash)
      if (!bytes)
        throw new Error(
          `${installed} has no ${name} with the pinned hash: its version differs from the packaged Resume Builder's.`,
        )
      return [name, bytes]
    })
    for (const [name, bytes] of built) write(join(target, name), bytes)
  }
  console.log(`SuperDoc engine: ${pinned.length} files, ${stale.length} copied`)
}

if (wanted('questions')) {
  const path = 'coach/src/data/questions.json'
  const pinned = JSON.parse(readFileSync(join(root, 'runtime/manifest.json'))).files.find(
    (file) => file.path === path,
  ).packagedSha256
  const target = join(root, 'runtime', path)
  const made = !current(target, pinned)
  if (made) {
    const { coachQuestionData } = await import('./coach-questions.mjs').catch((error) => {
      throw new Error('The Coach question file needs the app dependencies: run `npm ci` first.', {
        cause: error,
      })
    })
    const { serializeGeneratedJson } =
      await import('../runtime/coach/scripts/question-bank-core.mjs')
    const text = serializeGeneratedJson((await coachQuestionData(root))['questions.json'])
    if (sha(text) !== pinned)
      throw new Error(
        'The Question Bank no longer matches the packaged Coach: run `npm run build:coach` and package the runtime.',
      )
    write(target, text)
  }
  console.log(`Coach questions: ${made ? 'generated' : 'already built'}`)
}
