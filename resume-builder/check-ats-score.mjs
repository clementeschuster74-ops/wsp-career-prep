// Checks the score card markup against the score API contract. Usage: node resume-builder/check-ats-score.mjs
import assert from 'node:assert/strict'
import {
  fixPrompt,
  jobMatchCounts,
  jobMatchMarkup,
  qualityMarkup,
  scoreFindings,
  scorePartsMarkup,
  sectionChecks,
  sectionGuidanceMarkup,
  sectionStepMarkup,
} from './ats-score.mjs'

const escapeHtml = (value) =>
  String(value).replace(/[&<>"']/g, (char) => `&#${char.charCodeAt(0)};`)
const fieldAction = (field) =>
  `<button data-issue-node="${field.nodeId}" data-issue-field="${field.field}">Edit field</button>`
const ats = {
  score: 82,
  components: [
    {
      id: 'contact',
      label: 'Contact',
      earned: 12,
      max: 15,
      summary: 'Phone not read from your PDF',
    },
  ],
  fields: [
    {
      group: 'contact',
      label: 'Email',
      expected: 'a@b.co',
      read: 'a@b.co',
      ok: true,
      cause: null,
      nodeId: 'p1',
      field: 'email',
    },
    {
      group: 'contact',
      label: 'Phone <b>',
      expected: '555',
      read: null,
      ok: false,
      cause: 'Shares a line with the city.',
      nodeId: 'p1',
      field: 'phone',
    },
  ],
  explanation: 'Read back from the exported PDF.',
}
const parts = scorePartsMarkup(
  { ...ats, components: [...ats.components, { label: 'Readable text', earned: 15, max: 15 }] },
  { escapeHtml },
)
assert.ok(parts.indexOf('Contact') < parts.indexOf('Readable text'), 'most points lost first')
assert.match(parts, /Contact<\/dt><dd class="ats-points">12 \/ 15/)
assert.match(parts, /<div data-full><dt>Readable text/, 'a part with every point earned is marked')
assert.equal(scorePartsMarkup(undefined, { escapeHtml }), '')

// The AI quality grade is its own labeled line, beside the Resume score and not inside it.
const review = {
  quality: 78,
  field: 'finance',
  ratings: Object.fromEntries(
    ['relevance', 'impact', 'clarity', 'structure', 'polish'].map((id) => [
      id,
      { rating: 4, reason: `${id} <ok>` },
    ]),
  ),
  spelling: [{ nodeId: 'b1', field: 'text', word: 'modle', correction: 'model' }],
  findings: [
    { criterion: 'clarity', nodeId: 'b1', field: 'text', problem: 'Opens with a duty.' },
    { criterion: 'structure', nodeId: '', field: '', problem: 'Dates read back out of order.' },
  ],
}
// Section by section: each issue in the section that holds its field, one row per rule, passed checks beside them.
const resume = {
  sections: [
    {
      id: 's-p',
      type: 'personal',
      title: 'Personal information',
      entries: [{ id: 'p1', type: 'personal' }],
    },
    {
      id: 's-x',
      type: 'experience',
      title: 'Experience',
      entries: [
        {
          id: 'e1',
          type: 'experience',
          bullets: [
            { id: 'b1', type: 'bullet' },
            { id: 'b2', type: 'bullet' },
          ],
        },
      ],
    },
    { id: 's-h', type: 'skills', title: 'Hidden', hidden: true, entries: [] },
  ],
}
const analysis = {
  ats: {
    ...ats,
    fields: [
      ...ats.fields,
      {
        group: 'section',
        label: 'Experience heading',
        expected: 'Stuff',
        read: null,
        ok: false,
        cause: 'Not a standard heading.',
        nodeId: 's-x',
        field: 'title',
      },
      { group: 'text', label: 'Text recovered', ok: true, nodeId: null, field: null },
    ],
  },
  issues: [
    {
      rule: 'first-person',
      status: 'needs-work',
      nodeId: 'b1',
      field: 'text',
      title: 'Remove first-person wording',
      message: 'Bullets omit pronouns.',
    },
    {
      rule: 'first-person',
      status: 'needs-work',
      nodeId: 'b2',
      field: 'text',
      title: 'Remove first-person wording',
      message: 'Bullets omit pronouns.',
    },
    {
      rule: 'missing-phone',
      status: 'needs-work',
      nodeId: 'p1',
      field: 'phone',
      title: 'Missing phone',
      message: 'Recruiters need a phone.',
    },
    {
      rule: 'page-overflow',
      status: 'needs-work',
      nodeId: '',
      field: '',
      title: 'Fits one page',
      message: 'Runs over a page.',
    },
  ],
  checks: [
    { id: 'missing-email', category: 'contact', status: 'pass', title: 'Email provided' },
    {
      id: 'weak-opener',
      category: 'language',
      status: 'pass',
      title: 'Strong openers (WSP convention)',
    },
    { id: 'two-page-resume', category: 'presentation', status: 'pass', title: 'One page' },
    { id: 'missing-name', category: 'contact', status: 'needs-work', title: 'Name provided' },
  ],
}
const steps = sectionChecks(resume, analysis, review)
assert.deepEqual(
  steps.map((step) => step.title),
  ['Personal information', 'Experience', 'Whole page'],
  'hidden sections are left out',
)
const [contact, experience, page] = steps
assert.deepEqual(
  contact.issues.map((row) => row.title),
  ['Missing phone'],
  'an ATS miss already flagged by a rule is shown once',
)
assert.deepEqual(contact.passed, ['An ATS reads your email', 'Email provided'])
assert.equal(experience.issues[0].count, 2)
assert.equal(experience.issues[0].noun, 'bullets')
assert.equal(experience.issues[1].title, 'An ATS won’t recognize this heading')
assert.equal(experience.issues[1].fixId, 'ats-2')
assert.ok(
  experience.issues.some((row) => row.title === 'Clarity (AI review)' && row.fixId === 'quality-0'),
)
assert.ok(experience.issues.some((row) => row.fixId === 'spelling-0'))
assert.deepEqual(experience.passed, ['Strong openers (Wall Street Prep convention)'])
assert.deepEqual(
  page.issues.map((row) => row.title),
  ['Fits one page', 'Structure (AI review)'],
)
assert.equal(page.issues[1].issue, null, 'a finding without a field has no Resolve')
assert.deepEqual(page.passed, ['An ATS reads all of your text', 'One page'])
const polished = {
  ...analysis,
  issues: [
    {
      rule: 'bullet-right-edge',
      severity: 'minor',
      status: 'needs-work',
      nodeId: 'p1',
      field: 'email',
      title: 'Minor',
      message: '',
    },
    ...analysis.issues,
  ],
}
assert.notEqual(
  sectionChecks(resume, polished, review)[0].issues[0].title,
  'Minor',
  'a minor rule never leads a section',
)
const garbled = {
  ...analysis,
  ats: {
    ...analysis.ats,
    fields: [
      ...analysis.ats.fields,
      { group: 'text', label: 'Unreadable characters', ok: false, cause: 'x' },
    ],
  },
}
assert.ok(
  !sectionChecks(resume, garbled, review).at(-1).passed.includes('An ATS reads all of your text'),
  'a text miss on the page never also passes as all text read',
)
const resolveAction = (issue) =>
  `<button data-issue-node="${issue.nodeId}" data-issue-field="${issue.field}">Resolve</button>`
const step = sectionStepMarkup(steps, 1, {
  escapeHtml,
  resolveAction,
  fixAction: (id) => `<button data-finding-fix="${id}">Fix with AI</button>`,
})
assert.match(step, /<strong>Experience<\/strong><span>2 of 3 · 4 to fix<\/span>/)
assert.match(step, /data-check-step="0">Prev/)
assert.match(step, /Remove first-person wording<\/strong> <span>· 2 bullets/)
assert.match(step, /data-issue-node="b1" data-issue-field="text">Resolve/)
assert.match(step, /data-tone="pass">.*Strong openers/s)
const last = sectionStepMarkup(steps, 2, { escapeHtml, resolveAction })
assert.match(last, /data-check-step="3" disabled>Next/)
assert.doesNotMatch(last, /data-issue-node=""/)
assert.match(sectionGuidanceMarkup(steps, 0, { escapeHtml }), /Make it easy to reach you/)
assert.match(sectionGuidanceMarkup(steps, 1, { escapeHtml }), /Choose an accurate action verb/)
assert.match(sectionGuidanceMarkup(steps, 2, { escapeHtml }), /Check the finished page/)

const match = {
  score: 60,
  summary: {
    required: { matched: 4, partial: 1, total: 6 },
    preferred: { matched: 0, partial: 0, total: 0 },
  },
  requirements: [
    {
      text: 'Excel',
      status: 'matched',
      importance: 'preferred',
      matchedAs: null,
      evidenceLocation: 'skills',
      evidence: [],
    },
    {
      text: 'DCF',
      status: 'matched',
      importance: 'required',
      matchedAs: 'discounted cash flow',
      evidenceLocation: 'experience',
      evidence: [{ nodeId: 'b1', field: 'text', text: 'Built discounted cash flow models' }],
    },
    {
      text: 'Valuation',
      status: 'partial',
      importance: 'required',
      matchedAs: null,
      evidenceLocation: 'skills',
      evidence: [],
    },
    {
      text: 'M&A',
      status: 'missing',
      importance: 'required',
      matchedAs: null,
      evidenceLocation: null,
      evidence: [],
    },
  ],
}
assert.equal(jobMatchCounts(match), 'Required 4/6', 'empty groups are left out')
assert.equal(jobMatchCounts({ requirements: [] }), '')
const rows = jobMatchMarkup(match, { escapeHtml })
assert.deepEqual(
  [...rows.matchAll(/requirement-text">([^<]+)/g)].map((m) => m[1]),
  ['M&#38;A', 'Valuation', 'DCF', 'Excel'],
)
assert.match(rows, /Partial<\/strong> · Required · Listed in Skills only/)
assert.match(rows, /Matched as “discounted cash flow”/)
assert.doesNotMatch(
  rows.split('Excel')[1],
  /Listed in Skills only/,
  'only partial Skills evidence is labelled',
)
assert.match(rows, /data-issue-node="b1" data-issue-field="text"/)
console.log('ats-score markup: ok')

const quality = qualityMarkup(review, { escapeHtml, fieldName: 'Finance' })
assert.match(quality, /<dt>Quality grade<\/dt><dd class="ats-points">78 \/ 100/)
assert.match(quality, /separate from your Resume score/)
assert.match(quality, /clarity &#60;ok&#62;/, 'AI text is escaped')
assert.doesNotMatch(
  quality,
  /modle|Opens with a duty/,
  'findings and spelling live in their sections',
)

// Fix with AI: a miss gets one only when it can be fixed; contact details never can.
const withDate = {
  ...ats,
  fields: [
    ...ats.fields,
    {
      group: 'entry',
      label: 'Harrow — dates',
      expected: 'Summer',
      read: null,
      ok: false,
      cause: 'Not a date.',
      nodeId: 'e1',
      field: 'date',
    },
    {
      group: 'text',
      label: 'Exported PDF',
      expected: null,
      read: null,
      ok: false,
      cause: 'No PDF.',
      nodeId: null,
      field: null,
    },
  ],
}
const findings = scoreFindings(withDate, review)
assert.deepEqual(
  findings.map((finding) => finding.id),
  ['ats-2', 'ats-3', 'quality-0', 'quality-1', 'spelling-0'],
  'ids point at the field index; contact misses are left out',
)
assert.deepEqual(findings[0], {
  id: 'ats-2',
  source: 'ats',
  label: 'Harrow — dates',
  wrote: 'Summer',
  problem: 'Not a date.',
  nodeId: 'e1',
  field: 'date',
})
assert.deepEqual(findings[4], {
  id: 'spelling-0',
  source: 'quality',
  label: 'Spelling',
  problem: '“modle” should be “model”',
  nodeId: 'b1',
  field: 'text',
})
assert.ok(
  findings.every((finding) => Object.values(finding).every((value) => typeof value === 'string')),
  'plain strings, as the API wants',
)
assert.deepEqual(scoreFindings(null, null), [])
assert.equal(
  scoreFindings(
    { fields: Array(40).fill({ ok: false, group: 'text', label: 'x', cause: 'y' }) },
    null,
  ).length,
  24,
)
// AI findings are data, never the student's words: only the app's own ATS wording is spelled out in the message.
assert.ok(
  findings.slice(2).every((f) => !fixPrompt([f]).includes(f.problem)),
  'a quality finding is never quoted',
)
assert.ok(fixPrompt([]).startsWith('Fix this resume now.'))
assert.ok(fixPrompt([findings[0]]).endsWith('\n- Harrow — dates: Not a date.'))
assert.ok(
  fixPrompt([findings[0]], { noQuestions: true }).includes('Don’t ask me anything') &&
    !fixPrompt([findings[0]]).includes('Don’t ask'),
)
assert.ok(
  !fixPrompt([findings[4]]).includes('modle') &&
    fixPrompt([findings[4]]).startsWith('Fix the “Spelling”'),
)
assert.match(
  fixPrompt([]),
  /Improve the writing, formatting and page fit/,
  'nothing flagged: the general request',
)
// The AI's wording never shows the abbreviation: "Wall Street Prep" in full, in the grade and in the section rows.
const said = {
  ...review,
  ratings: { ...review.ratings, impact: { rating: 3, reason: 'Matches the WSP guide.' } },
}
assert.match(
  qualityMarkup(said, { escapeHtml, fieldName: 'Finance' }),
  /Matches the Wall Street Prep guide\./,
)
assert(
  sectionChecks(resume, analysis, {
    ...review,
    findings: [{ ...review.findings[0], problem: 'Not the WSP style.' }],
  })
    .flatMap((step) => step.issues ?? [])
    .some((issue) => issue.why === 'Not the Wall Street Prep style.'),
)
console.log('score findings and quality grade: ok')
