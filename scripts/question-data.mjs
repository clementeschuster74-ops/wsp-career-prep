import { readdirSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

// Project the authoritative source at build time; shadowed originals never enter browser chunks.
export function questionData() {
  let root
  const prefix = 'virtual:wsp-data/'
  const resolved = '\0' + prefix
  return {
    name: 'wsp-question-data',
    configResolved(config) {
      root = config.root
    },
    resolveId(id) {
      if (id.startsWith(prefix)) return '\0' + id
    },
    load(id) {
      if (!id.startsWith(resolved)) return
      const read = (dir) =>
        Object.fromEntries(
          readdirSync(resolve(root, 'src/data', dir))
            .filter((name) => name.endsWith('.json'))
            .sort()
            .map((name) => {
              const path = resolve(root, 'src/data', dir, name)
              this.addWatchFile(path)
              return [name.replace(/\.json$/, ''), JSON.parse(readFileSync(path, 'utf8'))]
            }),
        )
      let data
      const kind = id.slice(resolved.length)
      if (kind === 'questions' || kind === 'answers') {
        const variants = read('variants')
        data = Object.fromEntries(
          Object.entries(read('questions')).map(([section, questions]) => {
            const ids = Object.fromEntries(questions.map((x) => [x.number, x.id]))
            const effective =
              variants[section]?.map(({ title: _title, ...x }) => ({
                ...x,
                id: ids[x.number] ?? x.id,
              })) ?? questions
            // The answer side (answer, framework, coach tip) loads lazily with the full questions.
            return [
              section,
              effective.map(({ a, framework, coachTip, ...info }) =>
                kind === 'questions' ? info : { a, framework, coachTip },
              ),
            ]
          }),
        )
      } else if (kind === 'tiers') {
        // How often each question is asked, per role; each file's review notes (why) stay in the
        // source.
        data = Object.fromEntries(
          Object.entries(read('askTiers')).map(([file, questions]) => [
            file,
            Object.fromEntries(Object.entries(questions).map(([n, { tiers }]) => [n, { tiers }])),
          ]),
        )
      } else if (kind === 'placement') {
        // The numbers labelled quick placement items (their timing isn't used).
        data = Object.values(read('placement')).flatMap((labels) =>
          Object.entries(labels)
            .filter(([, label]) => label.quick)
            .map(([n]) => n),
        )
      } else {
        const concepts = read('concepts')
        if (kind === 'concepts')
          data = Object.fromEntries(
            Object.entries(concepts).map(([section, { tags: _tags, ...rest }]) => [section, rest]),
          )
        else if (kind === 'tags')
          data = Object.assign({}, ...Object.values(concepts).map((file) => file.tags))
        else return
      }
      // As a JSON string, which a browser reads about twice as fast as the same data written as
      // a JavaScript object: megabytes of it are parsed before Home or the question list shows.
      return `export default JSON.parse(${JSON.stringify(JSON.stringify(data))});`
    },
  }
}
