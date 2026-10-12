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
            return [section, effective.map(({ a, ...info }) => (kind === 'questions' ? info : a))]
          }),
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
      return `export default ${JSON.stringify(data)};`
    },
  }
}
