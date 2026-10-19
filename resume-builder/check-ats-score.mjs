// Checks the score card markup against the score API contract. Usage: node resume-builder/check-ats-score.mjs
import assert from 'node:assert/strict'
import {
  atsMarkup,
  fixPrompt,
  jobMatchCounts,
  jobMatchMarkup,
  qualityMarkup,
  scoreFindings,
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
const html = atsMarkup(ats, { escapeHtml, fieldAction })
assert.match(html, /Contact<\/dt><dd class="ats-points">12 \/ 15/)
assert.ok(html.indexOf('Phone &#60;b&#62;') < html.indexOf('Email'), 'misses come first, escaped')
assert.equal(html.match(/Edit field/g).length, 1, 'only misses get the field jump')
assert.match(html, /<em>Nothing<\/em>/)
assert.match(html, /1 of 2 fields were not read/)
assert.ok(
  html.indexOf('ats-read-title') < html.indexOf('ats-parts-title'),
  'what to fix comes before the scoring method',
)
assert.equal(atsMarkup(undefined, { escapeHtml, fieldAction }), '')
// Parts the importer couldn't read (ok null) are not checked: neutral, editable, and left out of the read-back count.
const unread = atsMarkup(
  {
    ...ats,
    fields: [
      ...ats.fields,
      {
        group: 'contact',
        label: 'Name',
        expected: 'Jordan Example',
        read: null,
        ok: null,
        cause: "Couldn't read from your file",
        nodeId: 'p1',
        field: 'name',
      },
    ],
  },
  { escapeHtml, fieldAction },
)
assert.match(
  unread,
  /data-ok="null">\s*<p class="ats-field-label"><strong>Name<\/strong><span>Not checked<\/span>/,
)
assert.match(
  unread,
  /<dd>Jordan Example<\/dd><\/div><\/dl>/,
  'shows what the resume holds, no read-back line',
)
assert.match(
  unread,
  /We couldn’t read your contact details from the file, so it wasn’t checked\. 1 of 2 checked fields were read as you wrote them\./,
)
assert.equal(unread.match(/Edit field/g).length, 2)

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

// The AI quality grade is its own labeled line, beside the ATS score and not inside it.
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
const fixable = new Set(scoreFindings(ats, review).map((finding) => finding.id))
const fixAction = (id) =>
  fixable.has(id) ? `<button data-finding-fix="${id}">Fix with AI</button>` : ''
const quality = qualityMarkup(review, { escapeHtml, fieldAction, fixAction, fieldName: 'Finance' })
assert.match(quality, /<dt>Quality grade<\/dt><dd class="ats-points">78 \/ 100/)
assert.match(quality, /separate from your ATS score/)
assert.match(quality, /data-finding-fix="quality-0"/)
assert.match(quality, /data-finding-fix="spelling-0"/)
assert.doesNotMatch(quality, /data-issue-node=""/, 'a whole-resume finding has no field jump')
assert.equal(
  quality.match(/Edit field/g).length,
  2,
  'findings and spelling with a field keep the field jump',
)
assert.match(quality, /clarity &#60;ok&#62;/, 'AI text is escaped')
assert.equal(
  qualityMarkup({ ...review, findings: [] }, { escapeHtml, fieldAction }).includes('What to fix'),
  false,
)

// Fix buttons: a miss gets one only when it can be fixed; contact details never can.
const missMarkup = atsMarkup(ats, { escapeHtml, fieldAction, fixAction })
assert.doesNotMatch(missMarkup, /data-finding-fix="ats-1"/, 'the contact miss is edited by hand')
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
console.log('score findings and quality grade: ok')
