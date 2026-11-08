import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
// @ts-expect-error the web's plain modules have no types
import { atsMarkup, fixPrompt, jobMatchCounts, jobMatchMarkup, scoreFindings } from '../../../resume-builder/app/wsp-ats-score.mjs'
// @ts-expect-error the web's plain modules have no types
import { unreadParts } from '../../../resume-builder/app/state.mjs'

// What the Resume Builder's Review tab actually does, for the native parity test: app.js's
// `notScored` (with `hasText` and `isBulletGuide`) over the twenty example resumes and variants that
// reach each rule, and wsp-ats-score.mjs's `scoreFindings`, `fixPrompt`, `jobMatchCounts`,
// `jobMatchMarkup` (the requirements' order and words) and `atsMarkup` (its note and rows). The app.js
// functions are read from the web's own source, not copied. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/resume-review.vitest.config.ts
const here = (path: string) => fileURLToPath(new URL(path, import.meta.url))
const out = (name: string, data: unknown) => writeFileSync(here(name), JSON.stringify(data) + '\n')

const source = readFileSync(here('../../../resume-builder/app/app.js'), 'utf8')
const slice = (from: string, to: string) => {
  const start = source.indexOf(from)
  const end = source.indexOf(to, start)
  if (start < 0 || end < 0) throw new Error(`app.js no longer has ${from}`)
  return source.slice(start, end)
}
const web = new Function(
  'unreadParts',
  `${slice('function isBulletGuide(', 'function editableSpan(')}
   ${slice('// Contact details alone are not a resume', 'function jobMatchScore(')}
   return { notScored, scorable }`,
)(unreadParts) as { notScored: (resume: unknown) => { scope: string; caption: string } | null }

const library = JSON.parse(
  readFileSync(here('../../../resume-builder/app/assets/test-resumes/demo-library.json'), 'utf8'),
)
const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value))

// Variants of a real resume that reach each branch of `notScored`.
const blank = (value: unknown): unknown => {
  if (typeof value === 'string') return ''
  if (Array.isArray(value)) return value.map(blank)
  if (value && typeof value === 'object')
    return Object.fromEntries(
      Object.entries(value).map(([key, item]) => [key, ['id', 'type', 'label'].includes(key) ? item : blank(item)]),
    )
  return value
}
const variants = (resume: any) => {
  const list: [string, any][] = [['as shipped', resume]]
  const unread = (part: string) => {
    const copy = clone(resume)
    copy.source = { ...copy.source, unread: [{ part }] }
    return copy
  }
  list.push(['contact unread', unread('contact')])
  const education = resume.sections.find((s: any) => s.type === 'education')
  const experience = resume.sections.find((s: any) => s.type === 'experience')
  const skills = resume.sections.find((s: any) => s.type === 'skills')
  if (education) list.push(['education unread', unread(education.id)])
  if (experience) list.push(['experience unread', unread(experience.id)])
  if (skills) list.push(['skills unread', unread(skills.id)])
  list.push(['unknown part unread', unread('no-such-section')])
  const untitled = clone(resume)
  const target = untitled.sections.find((s: any) => s.type === 'experience')
  if (target) {
    target.title = ''
    untitled.source = { ...untitled.source, unread: [{ part: target.id }] }
    list.push(['untitled experience unread', untitled])
  }
  const emptied = clone(resume)
  emptied.sections = emptied.sections.map((s: any) => (s.type === 'personal' ? s : blank(s)))
  list.push(['content blanked', emptied])
  const guides = clone(resume)
  guides.sections = guides.sections.map((s: any) =>
    s.type === 'personal'
      ? s
      : JSON.parse(JSON.stringify(blank(s)).replace(/"text":""/g, '"text":"______"')),
  )
  list.push(['bullet guides only', guides])
  const hidden = clone(resume)
  hidden.sections = hidden.sections.map((s: any) => (s.type === 'personal' ? s : { ...s, hidden: true }))
  list.push(['every section hidden', hidden])
  const contactOnly = clone(resume)
  contactOnly.sections = contactOnly.sections.filter((s: any) => s.type === 'personal')
  list.push(['contact only', contactOnly])
  return list
}

const ats = {
  score: 82,
  components: [
    { id: 'contact', label: 'Contact', earned: 9, max: 10, summary: 'Phone not read from your PDF' },
    { id: 'keywords', label: 'Keywords', earned: 12, max: 30, summary: '' },
    { id: 'headings', label: 'Headings', earned: 10, max: 10, summary: '' },
    { id: 'content', label: 'Content', earned: 10, max: 25, summary: '' },
    { id: 'roles', label: 'Roles and dates', earned: 14, max: 15, summary: '' },
  ],
  fields: [
    { group: 'contact', label: 'Email', expected: 'a@b.co', read: 'a@b.co', ok: true, cause: null, nodeId: 'p1', field: 'email' },
    { group: 'contact', label: 'Phone', expected: '555', read: null, ok: false, cause: 'Shares a line with the city.', nodeId: 'p1', field: 'phone' },
    { group: 'headings', label: 'Experience heading', expected: 'Professional Experience', read: 'Work', ok: false, cause: 'Use a standard heading such as Experience.', nodeId: 's2', field: 'title' },
    { group: 'headings', label: 'Leadership heading', expected: '', read: null, ok: false, cause: 'No heading was read.', nodeId: 's3', field: 'title' },
    { group: 'entries', label: 'Education heading', expected: 'Education', read: null, ok: null, cause: null, nodeId: 's1', field: 'title' },
    { group: 'contact', label: 'Name', expected: 'Avery Lin', read: null, ok: null, cause: null, nodeId: 'p1', field: 'name' },
    { group: 'entry', label: 'Analyst date', expected: '', read: null, ok: false, cause: 'No date was read.', nodeId: 'e1', field: 'dates' },
    { group: 'entry', label: 'Associate date', expected: 'Jun 2022', read: null, ok: false, cause: 'The date is on its own line.', nodeId: 'e2', field: 'dates' },
    { group: 'entries', label: 'Summary', expected: 'x'.repeat(300), read: 'x', ok: false, cause: 'y'.repeat(300), nodeId: 'b1', field: 'text' },
  ],
  explanation: 'Read back from the exported PDF.',
}
const quality = {
  quality: 74,
  field: 'finance',
  ratings: {},
  findings: [
    { criterion: 'impact', problem: 'Bullet has no result.', nodeId: 'b1', field: 'text' },
    { criterion: 'clarity', problem: 'Vague scope.', nodeId: 'b2', field: 'text' },
    { criterion: 'nonsense', problem: 'Unknown criterion.', nodeId: 'b3', field: 'text' },
    { criterion: 'polish', problem: '   ', nodeId: 'b4', field: 'text' },
  ],
  spelling: [
    { word: 'managment', correction: 'management', nodeId: 'b5', field: 'text' },
    { word: 'teh', correction: 'the', nodeId: '', field: 'text' },
  ],
}
const manyFindings = {
  ...quality,
  findings: Array.from({ length: 30 }, (_, i) => ({ criterion: 'impact', problem: `Problem ${i}`, nodeId: `n${i}`, field: 'text' })),
}

const requirement = (text: string, status: string, importance: string, extra: object = {}) => ({ text, status, importance, ...extra })
const matches = [
  {
    summary: { required: { matched: 4, total: 6 }, preferred: { matched: 2, total: 3 } },
    counts: { matched: 6, partial: 1, missing: 2 },
    requirements: [
      requirement('Excel', 'matched', 'required', { matchedAs: 'Microsoft Excel' }),
      requirement('Python', 'missing', 'preferred'),
      requirement('DCF', 'missing', 'required'),
      requirement('LBO', 'partial', 'required', { evidenceLocation: 'skills' }),
      requirement('Bloomberg', 'unsupported', 'preferred'),
      requirement('Leadership', 'matched', 'other'),
      requirement('M&A', 'partial', 'preferred', { evidenceLocation: 'experience' }),
      requirement('Valuation', 'unsupported', 'required'),
    ],
  },
  { summary: { required: { matched: 0, total: 0 }, preferred: { matched: 1, total: 2 } }, counts: { matched: 1, partial: 0, missing: 1 }, requirements: [] },
  { summary: {}, counts: { matched: 2, partial: 1, missing: 1 }, requirements: [] },
]

const escapeHtml = (value: unknown) => String(value).replace(/[&<>"']/g, (char) => `&#${char.charCodeAt(0)};`)
const text = (html: string) => html.replace(/<[^>]*>/g, '').replace(/&#(\d+);/g, (_, code) => String.fromCharCode(Number(code))).replace(/\s+/g, ' ').trim()

test('resume review goldens', () => {
  // Every resume as shipped, and every variant for the first four.
  const resumes = library.resumes.flatMap((resume: any, index: number) =>
    variants(resume).slice(0, index < 4 ? undefined : 1).map(([variant, value]) => ({
      resume: resume.id,
      variant,
      value,
      notScored: web.notScored(value),
    })),
  )

  const atsCases = [ats, { ...ats, fields: ats.fields.filter((f) => f.ok !== null) }, { ...ats, fields: ats.fields.filter((f) => f.ok === true) }, { ...ats, fields: ats.fields.filter((f) => f.ok === false && !f.expected) }, { ...ats, fields: ats.fields.filter((f) => f.ok === false && f.group === 'headings') }, { ...ats, fields: [] }].map((value) => {
    const html = atsMarkup(value, { escapeHtml, fieldAction: () => '' })
    // The note under "What an ATS reads", not the parts' explanation, which can come first now.
    const read = (html.split('id="ats-read-title"')[1]?.match(/<p class="ats-note">[\s\S]*?<\/p>/) || [''])[0]
    return {
      ats: value,
      note: text(read),
      rows: [...html.matchAll(/<p class="ats-field-label"><strong>([\s\S]*?)<\/strong><span>([\s\S]*?)<\/span><\/p>/g)].map((m) => ({
        label: text(m[1]),
        status: text(m[2]),
      })),
      // The parts list: its order by points lost, and whether it leads the fields not read as written.
      parts: [...html.split('<dl class="ats-parts">')[1].split('</dl>')[0].matchAll(/<dt>([\s\S]*?)<\/dt>/g)].map((m) => text(m[1])),
      partsFirst: html.includes('ats-read-title') ? html.indexOf('ats-parts-title') < html.indexOf('ats-read-title') : null,
      readCount: (html.match(/<summary>Read as written \((\d+)\)<\/summary>/) || [])[1] ?? null,
    }
  })

  const findingCases = [
    { ats, quality },
    { ats, quality: null },
    { ats: null, quality },
    { ats: null, quality: null },
    { ats, quality: manyFindings },
  ].map((input) => ({ ...input, findings: scoreFindings(input.ats, input.quality) }))

  const prompts = [
    null,
    ...scoreFindings(ats, quality),
    { source: 'quality', problem: 'No label.' },
    { source: 'ats', label: 'L'.repeat(300), problem: 'P'.repeat(300) },
  ].flatMap((finding) => [false, true].map((noQuestions) => ({ finding, noQuestions, prompt: fixPrompt(finding ? [finding] : [], { noQuestions }) })))

  const requirements = matches.map((match) => {
    const html = match.requirements.length ? jobMatchMarkup(match, { escapeHtml }) : ''
    return {
      match,
      counts: jobMatchCounts(match),
      lines: [...html.matchAll(/<p class="requirement-text">([\s\S]*?)<\/p>\s*<p class="requirement-meta">([\s\S]*?)<\/p>/g)].map((m) => ({
        text: text(m[1]),
        meta: text(m[2]),
      })),
    }
  })

  out('resume-review.json', { resumes, atsCases, findingCases, prompts, requirements })
})
