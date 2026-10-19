// Writes src/data/merged.json: every question that was merged into another, by id and by number,
// so saved progress and old links move to the question that was kept.
//   node scripts/merged-map.mjs [<git revision of an earlier release>]
// The map is cumulative: entries already in the file stay, and chains are followed to a live
// question. It fails if any question of the earlier release no longer resolves.
import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'

// The last release with all 2,104 questions, before the merges from Scott's version.
const from = process.argv[2] ?? '9381912'
const OUT = 'src/data/merged.json'

const git = (...args) => execFileSync('git', args, { encoding: 'utf8', maxBuffer: 1 << 28 })
const readAt = (rev) => (dir) =>
  Object.fromEntries(
    git('ls-tree', '--name-only', `${rev}:src/data/${dir}`)
      .split('\n')
      .filter((name) => name.endsWith('.json'))
      .map((name) => [
        name.slice(0, -5),
        JSON.parse(git('show', `${rev}:src/data/${dir}/${name}`)),
      ]),
  )
const readNow = (dir) =>
  Object.fromEntries(
    readdirSync(`src/data/${dir}`)
      .filter((name) => name.endsWith('.json'))
      .map((name) => [
        name.slice(0, -5),
        JSON.parse(readFileSync(`src/data/${dir}/${name}`, 'utf8')),
      ]),
  )

// The questions the app shows, as scripts/question-data.mjs builds them: a variants file replaces
// its section, keeping the ids of the questions file.
function questions(read) {
  const variants = read('variants')
  return Object.entries(read('questions')).flatMap(([section, list]) => {
    const ids = Object.fromEntries(list.map((x) => [x.number, x.id]))
    return (variants[section] ?? list).map((x) => ({ ...x, id: ids[x.number] ?? x.id }))
  })
}

const live = questions(readNow)
const liveIds = new Set(live.map((x) => x.id))
const byNumber = new Map(live.flatMap((x) => [x.number, ...(x.aliases ?? [])].map((n) => [n, x])))
const old = questions(readAt(from))

const map = existsSync(OUT) ? JSON.parse(readFileSync(OUT, 'utf8')) : { ids: {}, numbers: {} }
for (const x of old) {
  if (liveIds.has(x.id)) continue
  const kept = byNumber.get(x.number)
  if (!kept) throw new Error(`${x.number} (${x.id}) from ${from} no longer resolves`)
  map.ids[x.id] = kept.id
  map.numbers[x.number] = kept.number
}
// Follow chains (a kept question merged later) and check every entry lands on a live question.
const liveNumbers = new Set(live.map((x) => x.number))
for (const [kind, alive] of [
  ['ids', liveIds],
  ['numbers', liveNumbers],
]) {
  for (const key of Object.keys(map[kind])) {
    let to = map[kind][key]
    for (let hops = 0; !alive.has(to) && map[kind][to] && hops < 50; hops++) to = map[kind][to]
    if (!alive.has(to)) throw new Error(`${kind} ${key} → ${to} is not a live question`)
    if (alive.has(key)) throw new Error(`${kind} ${key} is a live question and can't be merged`)
    map[kind][key] = to
  }
}
const sorted = (o) => Object.fromEntries(Object.entries(o).sort(([a], [b]) => a.localeCompare(b)))
writeFileSync(
  OUT,
  JSON.stringify({ ids: sorted(map.ids), numbers: sorted(map.numbers) }, null, 2) + '\n',
)
console.log(
  `${OUT}: ${Object.keys(map.ids).length} ids, ${Object.keys(map.numbers).length} numbers`,
)
