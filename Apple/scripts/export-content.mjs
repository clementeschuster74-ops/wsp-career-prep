// Writes the app's bundled content from src/data, using the web build's own projection
// (scripts/question-data.mjs) and curriculum (src/data/curriculum.ts), so native and web read the
// same questions, tiers, concepts and topics. Fails if the bank's count or IDs differ from the source.
// Usage: node export-content.mjs <output content.json>
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { register } from 'node:module'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..')
const data = resolve(root, 'src/data')
const out = process.argv[2]
const fail = (message) => {
  console.error(`error: ${message}`)
  process.exit(1)
}
if (!out) fail('usage: node export-content.mjs <output content.json>')

// curriculum.ts imports Phosphor icons for its lesson cards; the app only needs their names.
const iconNames = [
  ...new Set(
    readdirSync(resolve(data, 'chapters')).flatMap((file) =>
      [...readFileSync(resolve(data, 'chapters', file), 'utf8').matchAll(/import\s*{([^}]*)}\s*from\s*'@phosphor-icons\/react'/g)]
        .flatMap((m) => m[1].split(',').map((s) => s.trim()).filter(Boolean)),
    ),
  ),
]
const icons = iconNames.map((n) => `export const ${n} = ${JSON.stringify(n.replace(/Icon$/, ''))};`).join('\n')
register(
  'data:text/javascript,' +
    encodeURIComponent(`
export async function resolve(specifier, context, next) {
  if (specifier === '@phosphor-icons/react') return { url: 'wsp:icons', shortCircuit: true }
  if (/^\\.\\.?\\//.test(specifier) && !/\\.[cm]?[jt]s$/.test(specifier)) return next(specifier + '.ts', context)
  return next(specifier, context)
}
export async function load(url, context, next) {
  if (url === 'wsp:icons') return { format: 'module', source: ${JSON.stringify(icons)}, shortCircuit: true }
  return next(url, context)
}`),
)

const { questionData } = await import(pathToFileURL(resolve(root, 'scripts/question-data.mjs')))
const plugin = questionData()
plugin.configResolved({ root })
// Each module is `export default JSON.parse("<its data as JSON text>");`.
const project = (kind) => {
  const code = plugin.load.call({ addWatchFile() {} }, '\0virtual:wsp-data/' + kind)
  const [head, tail] = ['export default JSON.parse(', ');']
  if (!code.startsWith(head) || !code.endsWith(tail)) fail(`unexpected ${kind} module`)
  return JSON.parse(JSON.parse(code.slice(head.length, -tail.length)))
}
// The web loads the wording, the key points and the answer side apart from the questions; the app
// bundles whole questions.
const info = project('questions')
const wording = project('wording')
const answers = project('answers')
const rubrics = project('rubrics')
const questions = Object.fromEntries(
  Object.entries(info).map(([section, xs]) => [
    section,
    // In the source's order, as before: the wording ahead of the difficulty.
    xs.map(({ q: _q, difficulty, ...x }, i) => ({
      ...x,
      ...wording[section][i],
      difficulty,
      ...(rubrics[section][i] && { keyPoints: rubrics[section][i] }),
      ...answers[section][i],
    })),
  ]),
)
// Likewise each session's concepts and their goals: the app reads them as { concept, goal } items.
const goals = project('goals')
const concepts = Object.fromEntries(
  Object.entries(project('concepts')).map(([section, file]) => [
    section,
    {
      ...file,
      ...(file.syllabus && {
        syllabus: Object.fromEntries(
          Object.entries(file.syllabus).map(([lesson, ids]) => [lesson, ids.map((concept, i) => ({ concept, goal: goals[lesson][i] }))]),
        ),
      }),
    },
  ]),
)

const curriculum = await import(pathToFileURL(resolve(data, 'curriculum.ts')))
const chapters = curriculum.CHAPTERS.map((name) => ({
  name,
  short: curriculum.CHAPTER_SHORT[name],
  sections: curriculum.CURRICULA[name].map(({ id, title, color, lessons }) => ({
    id,
    title,
    color,
    lessons: lessons.map(({ id, title, intro, icon }) => ({ id, title, intro, icon })),
  })),
}))
const priorities = Object.fromEntries(
  curriculum.ROLES.map((role) => [role, Object.fromEntries(curriculum.CHAPTERS.map((c) => [c, curriculum.priorityFor(role, c)]))]),
)

// The lock: the bundle holds exactly the source's questions, by ID and number, each rated for every role.
// The effective source, as src/data/questionData.test.ts rebuilds it: a reviewed variants/ file
// replaces its section, keeping the original IDs by number.
const readDir = (dir) =>
  Object.fromEntries(
    readdirSync(resolve(data, dir))
      .filter((f) => f.endsWith('.json'))
      .sort()
      .map((f) => [f.replace(/\.json$/, ''), JSON.parse(readFileSync(resolve(data, dir, f), 'utf8'))]),
  )
// The ratings (with their review notes, dropped below) and the concept tags, as the source keeps
// them: by question number. The web stores both by position instead.
const tiers = Object.assign({}, ...Object.values(readDir('askTiers')))
const tags = Object.assign({}, ...Object.values(readDir('concepts')).map((file) => file.tags))
const reviewed = readDir('variants')
const source = Object.entries(readDir('questions')).flatMap(([section, xs]) => {
  const ids = Object.fromEntries(xs.map((x) => [x.number, x.id]))
  return reviewed[section]?.map((x) => ({ ...x, id: ids[x.number] ?? x.id })) ?? xs
})
const bundled = Object.values(questions).flat()
const key = (x) => `${x.id} ${x.number}`
const sourceKeys = source.map(key).sort()
const bundledKeys = bundled.map(key).sort()
if (bundled.length !== source.length) fail(`source has ${source.length} questions, bundle has ${bundled.length}`)
if (new Set(bundled.map((x) => x.id)).size !== bundled.length) fail('duplicate question IDs')
if (JSON.stringify(sourceKeys) !== JSON.stringify(bundledKeys)) fail('question IDs or numbers differ from src/data/questions')
for (const x of bundled)
  if (!curriculum.ROLES.every((role) => tiers[x.number]?.tiers[role])) fail(`${x.number} has no rating for every role`)
const sourcePoints = Object.fromEntries(source.map((x) => [x.id, JSON.stringify(x.keyPoints)]))
for (const x of bundled) if (JSON.stringify(x.keyPoints) !== sourcePoints[x.id]) fail(`${x.number}'s key points differ from src/data/questions`)
const sections = new Set(chapters.flatMap((c) => c.sections.map((s) => s.id)))
for (const section of Object.keys(questions)) if (!sections.has(section)) fail(`section ${section} is in no topic`)

// The daily games (src/data/games.ts): day 1 as the web has it (games.ts imports the app's virtual
// modules, so its START line is read as text) and the Group It puzzles.
const start = readFileSync(resolve(data, 'games.ts'), 'utf8').match(/const START = new Date\((\d+), (\d+), (\d+)\)/)
if (!start) fail('src/data/games.ts has no START date')
const games = {
  start: `${start[1]}-${String(Number(start[2]) + 1).padStart(2, '0')}-${start[3].padStart(2, '0')}`,
  groupIt: JSON.parse(readFileSync(resolve(data, 'games/group-it.json'), 'utf8')),
}

// The questions merged into another (src/data/merged.json), as [old, kept] pairs in the file's
// order: saved work on an old id moves to the kept one (Progress.moveMerged).
const merged = Object.fromEntries(
  Object.entries(JSON.parse(readFileSync(resolve(data, 'merged.json'), 'utf8'))).map(([kind, map]) => [kind, Object.entries(map)]),
)

mkdirSync(dirname(out), { recursive: true })
writeFileSync(
  out,
  JSON.stringify({
    games,
    roles: curriculum.ROLES,
    chapters,
    priorities,
    questions,
    tiers: Object.fromEntries(Object.entries(tiers).map(([n, { tiers }]) => [n, tiers])),
    concepts,
    tags,
    placement: project('placement'),
    merged,
  }),
)
console.log(`Content: ${bundled.length} questions in ${Object.keys(questions).length} sections -> ${out}`)
