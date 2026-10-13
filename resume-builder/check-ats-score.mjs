// Checks the score card markup against the score API contract. Usage: node resume-builder/check-ats-score.mjs
import assert from 'node:assert/strict'
import { atsMarkup, jobMatchCounts, jobMatchMarkup } from './ats-score.mjs'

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
