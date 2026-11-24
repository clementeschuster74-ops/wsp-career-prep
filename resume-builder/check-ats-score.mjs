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
  stepNavMarkup,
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
  {
    ...ats,
    components: [
      ...ats.components,
      { label: 'Readable text', earned: 15, max: 15 },
      { label: 'Polish', earned: 6, max: 16 },
    ],
  },
  { escapeHtml, caption: 'Resume score: <how>.' },
)
assert.ok(
  parts.startsWith('<details class="ats-read"><summary>How it’s scored</summary>'),
  'all inside the disclosure',
)
assert.ok(parts.endsWith('</details>'), 'nothing listed outside it')
assert.ok(
  parts.indexOf('Polish') < parts.indexOf('Contact') &&
    parts.indexOf('Contact') < parts.indexOf('Readable text'),
  'every part, most points lost first',
)
assert.match(
  parts,
  /<div><dt>Contact<\/dt><dd class="ats-points"><svg class="ats-meter"[^]*?class="ats-meter-fill" width="38"[^]*?<span>12 \/ 15<\/span>/,
  'a meter filled to the share earned',
)
assert.match(parts, /<div data-low><dt>Polish/, 'under 60% is marked low')
assert.match(
  parts,
  /<p class="ats-note">Resume score: &#60;how&#62;.<\/p>/,
  'the caption is escaped',
)
assert.match(parts, /Read back from the exported PDF/)
assert.doesNotMatch(
  scorePartsMarkup({ ...ats, note: 'Held to 59' }, { escapeHtml }),
  /Held to 59/,
  'the note is shown beside the caption, not here',
)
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
// A bullet flagged for its wording still shows that the PDF loses some of its text.
const lost = sectionChecks(
  resume,
  {
    issues: [analysis.issues[0]],
    ats: {
      fields: [
        {
          group: 'text',
          label: 'Characters the font can’t print',
          expected: 'Built ★ models',
          read: null,
          ok: false,
          cause: 'Your resume font has no “★”.',
          nodeId: 'b1',
          field: 'text',
        },
      ],
    },
  },
  null,
)[1].issues.map((row) => row.title)
assert.deepEqual(
  lost,
  ['Remove first-person wording', 'Characters the font can’t print isn’t read as you wrote it'],
  'an ATS text miss is not hidden by an unrelated rule on the same field',
)
// The banker's findings that cost points get a row where they belong, unless a rule above already says it;
// a tip, a contact finding and the read-back never do, and nothing is listed while the resume isn't scored.
const banker = {
  findings: [
    {
      rule: 'page-fill',
      severity: 'major',
      problem:
        'About 36% of the page is empty at the bottom. Add a real detail so the page looks complete.',
    },
    {
      rule: 'misspelling',
      severity: 'major',
      nodeId: 'b2',
      field: 'text',
      problem: '“recieved” in “St. Mary’s Fund” is misspelled: write “received”.',
    },
    {
      rule: 'uneven-roles',
      severity: 'minor',
      nodeId: 'e1',
      field: 'role',
      problem:
        '“Analyst, Hart & Co.” has 4 bullets and “Intern, WSP Fund” has 1. Even them out, about three each.',
    },
    {
      rule: 'first-person',
      severity: 'minor',
      nodeId: 'b1',
      field: 'text',
      problem: '2 of 8 bullets use “I”.',
    },
    {
      rule: 'no-phone',
      severity: 'major',
      nodeId: 'p1',
      field: 'phone',
      problem: 'Add your phone number.',
    },
    { rule: 'read-back', severity: 'major', problem: 'Part of your resume doesn’t read back.' },
    {
      rule: 'undated',
      severity: 'major',
      nodeId: 'e1',
      field: 'date',
      problem: '“Summers” isn’t a date.',
    },
    {
      rule: 'gpa',
      severity: 'tip',
      nodeId: 'e1',
      field: 'gpa',
      problem: 'If your GPA is 3.5 or higher, add it.',
    },
  ],
}
const dated = {
  group: 'entry',
  label: 'Hart — dates',
  expected: 'Summers',
  ok: false,
  cause: 'Not a date.',
  nodeId: 'e1',
  field: 'date',
}
const scored = { issues: [analysis.issues[0]], ats: { fields: [dated] }, banker }
const [, bankerExperience, bankerPage] = sectionChecks(resume, scored, null)
assert.deepEqual(
  bankerExperience.issues.map((row) => [
    row.title,
    row.why,
    Boolean(row.issue),
    Boolean(row.minor),
  ]),
  [
    ['Remove first-person wording', 'Bullets omit pronouns.', true, false],
    ['Hart — dates isn’t read as you wrote it', 'Not a date.', true, false],
    ['“recieved” in “St. Mary’s Fund” is misspelled: write “received”', '', true, false],
    [
      'Even out your roles',
      '“Analyst, Hart & Co.” has 4 bullets and “Intern, Wall Street Prep Fund” has 1. Even them out, about three each.',
      true,
      true,
    ],
  ],
  'banker findings join their section once, minor ones last',
)
assert.deepEqual(
  bankerPage.issues.map((row) => [row.title, row.why, row.issue]),
  [
    [
      'Fill the page',
      'About 36% of the page is empty at the bottom. Add a real detail so the page looks complete.',
      null,
    ],
  ],
  'a finding about no one field is on Whole page, with no Resolve',
)
assert.equal(
  sectionChecks(resume, { ...scored, ats: null }, null).flatMap((step) => step.issues).length,
  1,
  'no banker rows while the resume is not scored',
)
assert.deepEqual(
  sectionChecks(resume, scored, {
    spelling: [{ nodeId: 'b2', field: 'text', word: 'Recieved', correction: 'Received' }],
  })[1]
    .issues.map((row) => row.title)
    .filter((title) => /recieved/i.test(title)),
  ['“Recieved” should be “Received”'],
  'a misspelling the AI review also found is listed once',
)
const titles = (passed) => passed.map((item) => item.title)
assert.deepEqual(titles(contact.passed), ['An ATS reads your email', 'Email provided'])
assert.deepEqual(
  contact.passed.map((item) => item.group),
  ['ATS reading', 'Contact details'],
)
assert.equal(experience.issues[0].count, 2)
assert.equal(experience.issues[0].noun, 'bullets')
assert.equal(experience.issues[1].title, 'An ATS won’t recognize this heading')
assert.equal(experience.issues[1].fixId, 'ats-2')
assert.ok(
  experience.issues.some((row) => row.title === 'Clarity (AI review)' && row.fixId === 'quality-0'),
)
assert.ok(experience.issues.some((row) => row.fixId === 'spelling-0'))
assert.deepEqual(experience.passed, [
  { title: 'Strong openers (Wall Street Prep convention)', group: 'Wording' },
])
assert.deepEqual(
  page.issues.map((row) => row.title),
  ['Fits one page', 'Structure (AI review)'],
)
assert.equal(page.issues[1].issue, null, 'a finding without a field has no Resolve')
assert.deepEqual(titles(page.passed), ['An ATS reads all of your text', 'One page'])
assert.equal(page.passed[1].group, 'Page layout')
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
  !titles(sectionChecks(resume, garbled, review).at(-1).passed).includes(
    'An ATS reads all of your text',
  ),
  'a text miss on the page never also passes as all text read',
)
const resolveAction = (issue) =>
  `<button data-issue-node="${issue.nodeId}" data-issue-field="${issue.field}">Resolve</button>`
const step = sectionStepMarkup(steps, 1, {
  escapeHtml,
  resolveAction,
  fixAction: (id) => `<button data-finding-fix="${id}">Fix with AI</button>`,
})
assert.doesNotMatch(step, /check-steps/, 'previous / next is the footer, not the top of the list')
const stepRows = [...step.matchAll(/<li class="check-row" data-tone="[^"]*">[^]*?<\/li>/g)].map(
  (m) => m[0],
)
assert.match(
  stepRows[0],
  /<details class="check-detail"><summary><span class="check-title"><strong>Remove first-person wording<\/strong> <span>2 bullets<\/span><\/span><\/summary><p class="check-why">Bullets omit pronouns.<\/p><\/details><div class="check-actions"><button data-issue-node="b1" data-issue-field="text">Resolve<\/button><\/div>/,
  'a closed row that opens for its why, with Resolve at the right',
)
const both = stepRows.find((row) => row.includes('Clarity (AI review)'))
assert.match(
  both,
  /<div class="check-more-actions"><button data-finding-fix="quality-0">Fix with AI<\/button><\/div><\/details><div class="check-actions"><button data-issue-node="b1"[^>]*>Resolve<\/button><\/div>/,
  'with Resolve and Fix with AI, Fix with AI opens with the why',
)
const fixOnly = sectionStepMarkup(
  [
    {
      ...page,
      passed: [],
      issues: [{ title: 'Typo', tone: 'needs-work', count: 1, fixId: 'spelling-9' }],
    },
  ],
  0,
  {
    escapeHtml,
    resolveAction,
    fixAction: (id) => `<button data-finding-fix="${id}">Fix with AI</button>`,
  },
)
assert.match(
  fixOnly,
  /<p class="check-title"><strong>Typo<\/strong><\/p><div class="check-actions"><button data-finding-fix="spelling-9">Fix with AI<\/button><\/div>/,
  'no why and no second action: a plain title, and Fix with AI is the one action',
)
assert.match(
  step,
  /<details class="check-passed-all"><summary>Passed <span class="check-count">1<\/span><\/summary><ul class="check-list check-passed">/,
  'Passed is one closed disclosure',
)
assert.doesNotMatch(step, /<details[^>]* open/, 'everything starts closed')
assert.match(
  step,
  /data-tone="pass"><svg[^]*?<\/svg><p class="check-title">Strong openers/,
  'a group of one shows its check',
)
const grouped = sectionStepMarkup(
  [
    {
      ...page,
      issues: [],
      passed: [
        { title: 'One page', group: 'Page layout' },
        { title: 'Experience roles provided', group: 'Structure' },
        { title: 'Education provided', group: 'Structure' },
        { title: 'An ATS reads all of your text', group: 'ATS reading' },
      ],
    },
  ],
  0,
  { escapeHtml, resolveAction },
)
assert.deepEqual(
  [...grouped.matchAll(/<summary><span>([^<]+)<\/span><span class="check-group-count">(\d+)/g)].map(
    (m) => `${m[1]} ${m[2]}`,
  ),
  ['Structure 2'],
  'two or more checks in a group fold into one row',
)
assert.ok(
  grouped.indexOf('An ATS reads') < grouped.indexOf('Structure') &&
    grouped.indexOf('Structure') < grouped.indexOf('One page'),
  'groups in their fixed order',
)
assert.match(grouped, /<ul><li>Experience roles provided<\/li><li>Education provided<\/li><\/ul>/)
const last = sectionStepMarkup(steps, 2, { escapeHtml, resolveAction })
assert.doesNotMatch(last, /data-issue-node=""/)
// The footer: each button named after its section, the next one with its count; none past either end.
const middle = stepNavMarkup(steps, 1, { escapeHtml })
assert.match(
  middle,
  /<button type="button" class="check-step-button" data-dir="prev" data-check-step="0" aria-label="Previous section: Personal information"><svg[^]*?<\/svg><span>Personal information<\/span><\/button>/,
)
assert.match(
  middle,
  /<button type="button" class="check-step-button" data-dir="next" data-check-step="2" aria-label="Next section: Whole page, 2 to fix"><span class="check-step-count">2<\/span><span>Whole page<\/span><svg/,
)
assert.doesNotMatch(
  stepNavMarkup(steps, 0, { escapeHtml }),
  /data-dir="prev"/,
  'no previous on the first step',
)
assert.doesNotMatch(
  stepNavMarkup(steps, 2, { escapeHtml }),
  /data-dir="next"/,
  'no next on the last step',
)
assert.doesNotMatch(
  stepNavMarkup([page, { ...page, title: 'Clean', issues: [] }], 0, { escapeHtml }),
  /check-step-count|, \d+ to fix/,
  'no count for a section with no issues',
)
assert.doesNotMatch(sectionGuidanceMarkup(steps, 0, { escapeHtml }), /check-steps/)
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
console.log('score findings and quality grade: ok')
