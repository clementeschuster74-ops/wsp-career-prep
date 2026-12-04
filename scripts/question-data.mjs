import { readdirSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

// A section's questions from its columns ('index' below), in the browser: it is sent as written
// here, so it reads nothing outside itself.
const rows = (section, c) =>
  c.ids.map((id, i) => ({
    id: `${section}-${String(id).padStart(3, '0')}`,
    number: `${c.prefix}-${c.numbers[i]}`,
    aliases: c.aliases[i],
    lesson: c.lessons[parseInt(c.lesson[i], 36)],
    difficulty: { e: 'easy', m: 'medium', h: 'hard' }[c.difficulty[i]],
    ...(c.q && { q: c.q[i] }),
  }))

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
      // The questions the app shows, section by section: a reviewed variants/ file replaces its
      // section, keeping the original IDs by number.
      const sections = () => {
        const variants = read('variants')
        return Object.entries(read('questions')).map(([section, questions]) => {
          const ids = Object.fromEntries(questions.map((x) => [x.number, x.id]))
          return [
            section,
            variants[section]?.map(({ title: _title, ...x }) => ({
              ...x,
              id: ids[x.number] ?? x.id,
            })) ?? questions,
          ]
        })
      }
      // One value per question, in the questions' order: the parts load apart and go back
      // together by position (the numbers aren't repeated in each).
      const perQuestion = (pick) =>
        Object.fromEntries(sections().map(([section, questions]) => [section, questions.map(pick)]))
      let data
      const kind = id.slice(resolved.length)
      if (['questions', 'index', 'wording', 'answers', 'rubrics'].includes(kind)) {
        // Every page reads the questions' numbers, sessions and difficulty; the rest loads apart.
        // The wording (the question and the other ways it is asked) comes with the pages that
        // show or ask questions, the key points with whatever scores an answer, and the answer
        // side (answer, framework, coach tip) with the full questions. Home names its path's
        // story milestones by their question, so the behavioral questions (about a hundred)
        // keep theirs.
        data = Object.fromEntries(
          sections().map(([section, questions]) => [
            section,
            questions.map(({ a, framework, coachTip, keyPoints, q, variants, ...index }) =>
              kind === 'questions' || kind === 'index'
                ? section.startsWith('bh-')
                  ? { ...index, q }
                  : index
                : kind === 'wording'
                  ? { q, variants }
                  : kind === 'rubrics'
                    ? (keyPoints ?? null)
                    : { a, framework, coachTip },
            ),
          ]),
        )
        // What the pages load is 'index': the same questions a column at a time, half the bytes
        // on the way to Home (an id is its section and three digits, a number the section's
        // prefix and a count, a session its place among the section's, a difficulty its first
        // letter), with the function that makes them questions again. A question that would not
        // come back as it is stops the build. 'questions' is for scripts that read them here
        // (Apple/scripts/export-content.mjs).
        if (kind === 'index') {
          const columns = Object.fromEntries(
            Object.entries(data).map(([section, questions]) => {
              const lessons = [...new Set(questions.map((x) => x.lesson))]
              const prefix = questions[0].number.replace(/-\d+$/, '')
              const c = {
                prefix,
                ids: questions.map((x) => +x.id.slice(section.length + 1)),
                numbers: questions.map((x) => +x.number.slice(prefix.length + 1)),
                aliases: questions.map((x) => x.aliases),
                lessons,
                lesson: questions.map((x) => lessons.indexOf(x.lesson).toString(36)).join(''),
                difficulty: questions.map((x) => x.difficulty[0]).join(''),
                ...('q' in questions[0] && { q: questions.map((x) => x.q) }),
              }
              // As the browser gets them: through JSON.
              if (
                JSON.stringify(rows(section, JSON.parse(JSON.stringify(c)))) !==
                JSON.stringify(questions)
              )
                this.error(`questions: ${section} has a question its columns cannot hold`)
              return [section, c]
            }),
          )
          return `const rows = ${rows};
export default Object.fromEntries(Object.entries(JSON.parse(${JSON.stringify(JSON.stringify(columns))})).map(([section, c]) => [section, rows(section, c)]));`
        }
      } else if (kind === 'tiers') {
        // How often each question is asked, per role: a letter per role (always, usually,
        // sometimes, never), in the roles' order. Each file's review notes (why) stay in the
        // source. An unrated question has no letters (never asked, as before).
        const rated = Object.assign({}, ...Object.values(read('askTiers')))
        const roles = Object.keys(Object.values(rated)[0].tiers)
        const letters = ({ tiers }) => {
          if (Object.keys(tiers).join() !== roles.join())
            this.error(`askTiers: every question is rated for ${roles.join(', ')}, in that order`)
          return roles
            .map((role) => {
              if (!['always', 'usually', 'sometimes', 'never'].includes(tiers[role]))
                this.error(`askTiers: unknown rating "${tiers[role]}"`)
              return tiers[role][0]
            })
            .join('')
        }
        data = {
          roles,
          tiers: perQuestion((x) => (rated[x.number] ? letters(rated[x.number]) : '')),
        }
      } else if (kind === 'placement' || kind === 'quick') {
        // The numbers labelled quick placement items (their timing isn't used). The pages load
        // 'quick': a 1 or a 0 per question, in the questions' order.
        data = Object.values(read('placement')).flatMap((labels) =>
          Object.entries(labels)
            .filter(([, label]) => label.quick)
            .map(([n]) => n),
        )
        if (kind === 'quick') {
          const quick = new Set(data)
          data = perQuestion((x) => +quick.has(x.number))
          for (const section in data) data[section] = data[section].join('')
        }
      } else {
        const concepts = read('concepts')
        // Each session's concepts, and apart from them what to understand by the end of each (the
        // goals, in the same order): three quarters of the bytes, read only inside a session.
        const syllabus = (file, pick) =>
          Object.fromEntries(
            Object.entries(file.syllabus ?? {}).map(([lesson, items]) => [lesson, items.map(pick)]),
          )
        if (kind === 'concepts')
          data = Object.fromEntries(
            Object.entries(concepts).map(([section, file]) => [
              section,
              {
                concepts: file.concepts,
                ...(file.syllabus && { syllabus: syllabus(file, (item) => item.concept) }),
              },
            ]),
          )
        else if (kind === 'goals')
          data = Object.assign(
            {},
            ...Object.values(concepts).map((file) => syllabus(file, (item) => item.goal)),
          )
        else if (kind === 'tags') {
          // The concept each of a question's scored key points tests, as its place among every
          // concept in the concepts module's order (file by file): their names are sent once,
          // there.
          const tags = Object.assign({}, ...Object.values(concepts).map((file) => file.tags))
          const ids = Object.values(concepts).flatMap((file) => file.concepts.map((c) => c.id))
          const at = new Map(ids.map((concept, i) => [concept, i]))
          data = perQuestion((x) =>
            (tags[x.number] ?? []).map(
              (concept) =>
                at.get(concept) ??
                this.error(`concepts: ${x.number} is tagged "${concept}", which is no concept`),
            ),
          )
        } else return
      }
      // As a JSON string, which a browser reads about twice as fast as the same data written as
      // a JavaScript object: megabytes of it are parsed before Home or the question list shows.
      return `export default JSON.parse(${JSON.stringify(JSON.stringify(data))});`
    },
  }
}
