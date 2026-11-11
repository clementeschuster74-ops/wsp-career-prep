// Resume score breakdown, quality review and skill match markup (installed as app/wsp-ats-score.mjs).
// Pure functions: app.js passes its own escapeHtml and the existing "Edit field" action.

const MATCH_ORDER = ['missing', 'partial', 'matched', 'unsupported']
const MATCH_LABELS = {
  missing: 'Missing',
  partial: 'Partial',
  matched: 'Matched',
  unsupported: 'Not scored',
}
const IMPORTANCE = { required: 'Required', preferred: 'Preferred' }

// The app's bands for a 0-100 result; the engine draws the same lines (banker_score NAILED and ALMOST).
export const scoreBand = (score) =>
  score === null || score === undefined
    ? ''
    : score >= 80
      ? 'Nailed It'
      : score >= 60
        ? 'Almost There'
        : 'Shaky'
const bandTone = (band) =>
  band === 'Nailed It' ? 'good' : band === 'Almost There' ? 'okay' : 'poor'

// The Resume score's named parts under the score ring, one compact row each, the weakest first: the part and its
// band. "What lowered your score" under them lists, part by part, the problems that cost points, in the engine's
// own words (banker findings; for the ATS read, its parts that fell short); tips cost nothing and say so.
// resolveAction(finding) is the control that opens the place to fix; whyOpen keeps that list open across
// re-renders. The scoring method stays one tap away.
export function scorePartsMarkup(
  ats,
  { escapeHtml, findings = [], resolveAction = () => '', whyOpen = false },
) {
  const parts = Array.isArray(ats?.components) ? ats.components : []
  if (!parts.length) return ''
  const share = (part) => Number(part.earned) / Number(part.max)
  const note = ats.note ? `<p class="ats-note">${escapeHtml(ats.note)}</p>` : ''
  const reasons = (part) =>
    part.id === 'read'
      ? (ats.readComponents || [])
          .filter((item) => Number(item.earned) < Number(item.max) && item.summary)
          .map((item) => `<li>${escapeHtml(inFull(`${item.label}: ${item.summary}`))}</li>`)
      : findings
          .filter((finding) => finding.component === part.id)
          .map(
            (finding) =>
              `<li>${finding.severity === 'tip' ? '<strong>Tip:</strong> ' : ''}${escapeHtml(inFull(finding.problem))}${finding.nodeId && finding.field ? ` ${resolveAction(finding)}` : ''}</li>`,
          )
  const sorted = [...parts].sort((a, b) => share(a) - share(b))
  const why = sorted
    .map((part) => [part, reasons(part)])
    .filter(([, list]) => list.length)
    .map(([part, list]) => `<h5>${escapeHtml(part.label)}</h5><ul>${list.join('')}</ul>`)
    .join('')
  return `${note}<dl class="ats-parts">${sorted
    .map((part) => {
      const band = part.band || scoreBand(Math.round(100 * share(part)))
      return `<div data-tone="${bandTone(band)}"><dt>${escapeHtml(part.label)}</dt><dd class="ats-band">${band}</dd></div>`
    })
    .join('')}</dl>
    ${why ? `<details class="ats-read ats-why"${whyOpen ? ' open' : ''}><summary>What lowered your score</summary>${why}</details>` : ''}
    ${ats.explanation ? `<details class="ats-read"><summary>How it’s scored</summary><p class="ats-note">${escapeHtml(ats.explanation)}</p></details>` : ''}`
}

// Passed checks carry no field, so each is shown on the sections it is about: contact checks on the contact
// section, education and experience checks on every section of that type, the rest on Whole page.
const EXPERIENCE_RULES =
  /experience|bullet|first-person|weak-open|vague|no-result|no-finance|transaction|leadership|weak-phrase/
const checkHome = (check) =>
  check.category === 'contact'
    ? 'personal'
    : /education/.test(check.id)
      ? 'education'
      : EXPERIENCE_RULES.test(check.id)
        ? 'experience'
        : ''
// The checks' own wording says "WSP"; the student always reads the name in full.
const inFull = (text) =>
  typeof text === 'string' ? text.replace(/\bWSP\b/g, 'Wall Street Prep') : text

const PLURALS = {
  bullet: 'bullets',
  experience: 'roles',
  education: 'schools',
  transaction: 'deals',
}

// The resume checks one section at a time: every visible section in page order, then Whole page for what
// belongs to no section. Each issue row is one rule (or one ATS read-back miss, or one AI finding) in that
// section, with how many places it applies to and the first place for Resolve; `fixId` matches scoreFindings
// ids. review is the current AI quality review, or nothing.
export function sectionChecks(resume, analysis, review) {
  const home = new Map()
  const types = new Map()
  const walk = (nodes, sectionId) => {
    for (const node of nodes || []) {
      home.set(node.id, sectionId || node.id)
      types.set(node.id, node.type)
      for (const key of ['entries', 'details', 'bullets']) walk(node[key], sectionId || node.id)
    }
  }
  walk(resume.sections)
  const steps = resume.sections
    .filter((section) => !section.hidden)
    .map((section) => ({
      id: section.id,
      type: section.type,
      title: section.title || 'Untitled section',
      issues: [],
      passed: [],
    }))
  const page = { id: 'page', type: 'page', title: 'Whole page', issues: [], passed: [] }
  const stepOf = (nodeId) => steps.find((step) => step.id === home.get(nodeId)) || page
  const rows = new Map()
  for (const issue of analysis?.issues || []) {
    // The older engine's "score is capped at 59" row is about its own number, which is not the Resume score.
    if (issue.rule === 'readiness-ceiling') continue
    const step = stepOf(issue.nodeId)
    const key = `${step.id} ${issue.rule}`
    if (rows.has(key)) rows.get(key).count += 1
    else {
      const row = {
        // Resolve needs a field to open or an action to take (Add section); page-wide rules have neither.
        issue: issue.nodeId || issue.action ? issue : null,
        title: inFull(issue.title),
        why: inFull(issue.message),
        tone: issue.status,
        count: 1,
        noun: PLURALS[types.get(issue.nodeId)] || 'places',
        minor: issue.severity === 'minor',
      }
      rows.set(key, row)
      step.issues.push(row)
    }
  }
  const flagged = new Set((analysis?.issues || []).map((issue) => `${issue.nodeId} ${issue.field}`))
  const read = new Map()
  const missed = new Set()
  ;(analysis?.ats?.fields || []).forEach((field, index) => {
    const step = stepOf(field.nodeId)
    if (field.ok === false) missed.add(step)
    if (field.ok) read.set(step, [...(read.get(step) || []), field])
    else if (!flagged.has(`${field.nodeId} ${field.field}`))
      step.issues.push({
        issue: field.nodeId && field.field ? field : null,
        title:
          field.ok === null
            ? `${field.label} couldn’t be read from your file`
            : field.group === 'section'
              ? 'An ATS won’t recognize this heading'
              : field.expected
                ? `${field.label} isn’t read as you wrote it`
                : `${field.label} is missing`,
        why: field.ok === null ? 'It wasn’t checked. Paste the text instead.' : inFull(field.cause),
        tone: field.ok === null ? 'needs-review' : 'needs-work',
        count: 1,
        fixId: `ats-${index}`,
      })
  })
  ;(review?.findings || []).forEach((item, index) =>
    stepOf(item.nodeId).issues.push({
      issue: item.nodeId && item.field ? item : null,
      title: `${CRITERIA[item.criterion] || 'Quality'} (AI review)`,
      why: item.problem,
      tone: 'needs-work',
      count: 1,
      fixId: `quality-${index}`,
    }),
  )
  ;(review?.spelling || []).forEach((typo, index) =>
    stepOf(typo.nodeId).issues.push({
      issue: typo.nodeId && typo.field ? typo : null,
      title: `“${typo.word}” should be “${typo.correction}”`,
      why: 'Spelling mistake found by the AI review.',
      tone: 'needs-work',
      count: 1,
      fixId: `spelling-${index}`,
    }),
  )
  for (const check of analysis?.checks || []) {
    if (check.status !== 'pass') continue
    const type = checkHome(check)
    const targets = type ? steps.filter((step) => step.type === type) : []
    for (const step of targets.length ? targets : [page]) step.passed.push(inFull(check.title))
  }
  for (const [step, fields] of read) {
    if (step === page && missed.has(page)) continue // a text miss on the page: never also "reads all of your text"
    step.passed.unshift(
      step.type === 'personal'
        ? `An ATS reads your ${new Intl.ListFormat('en').format(fields.map((field) => field.label.toLowerCase()))}`
        : step === page
          ? 'An ATS reads all of your text'
          : missed.has(step)
            ? `An ATS reads the other ${fields.length === 1 ? 'field' : `${fields.length} fields`} as you wrote ${fields.length === 1 ? 'it' : 'them'}`
            : 'An ATS reads this section as you wrote it',
    )
  }
  // Substantive problems first: a minor polish rule (say, a bullet's last line) never leads a section.
  for (const step of [...steps, page])
    step.issues.sort((a, b) => Boolean(a.minor) - Boolean(b.minor))
  return [...steps, page]
}

const ISSUE_ICON =
  '<svg class="check-icon" viewBox="0 0 20 20" aria-hidden="true"><circle cx="10" cy="10" r="8"/><path d="M10 6v4.5"/><circle class="check-dot" cx="10" cy="13.6" r="1"/></svg>'
const PASS_ICON =
  '<svg class="check-icon" viewBox="0 0 20 20" aria-hidden="true"><circle cx="10" cy="10" r="8"/><path d="m6.6 10.2 2.2 2.2 4.6-4.8"/></svg>'

// The Prev/Next header both tabs share: the section's name, where it is and how many issues it has.
export function stepNavMarkup(steps, index, { escapeHtml }) {
  const step = steps[index]
  const count = step.issues.length
  return `<nav class="check-steps" aria-label="Resume sections">
    <button type="button" class="text-button" data-check-step="${index - 1}"${index ? '' : ' disabled'}>Prev</button>
    <p aria-live="polite"><strong>${escapeHtml(step.title)}</strong><span>${index + 1} of ${steps.length} · ${count ? `${count} to fix` : 'All passed'}</span></p>
    <button type="button" class="text-button" data-check-step="${index + 1}"${index < steps.length - 1 ? '' : ' disabled'}>Next</button>
  </nav>`
}

// One section's issues (each with a one-line why, Resolve and, where it works, Fix with AI) and passed checks.
// resolveAction(issue) returns the Resolve control for an issue; extra is markup added at the end (Whole page's
// AI ratings).
export function sectionStepMarkup(
  steps,
  index,
  { escapeHtml, resolveAction, fixAction = () => '', extra = '' },
) {
  const step = steps[index]
  const issue = (row) => `<li class="check-row" data-tone="${escapeHtml(row.tone)}">${ISSUE_ICON}
      <p class="check-title"><strong>${escapeHtml(row.title)}</strong>${row.count > 1 ? ` <span>· ${row.count} ${row.noun}</span>` : ''}</p>
      ${row.why ? `<p class="check-why">${escapeHtml(row.why)}</p>` : ''}
      ${row.issue || row.fixId ? `<div class="check-actions">${row.issue ? resolveAction(row.issue) : ''}${row.fixId ? fixAction(row.fixId) : ''}</div>` : ''}
    </li>`
  return `${stepNavMarkup(steps, index, { escapeHtml })}
  ${step.issues.length ? `<ul class="check-list">${step.issues.map(issue).join('')}</ul>` : ''}
  ${
    step.passed.length
      ? `<h4 class="check-heading">Passed</h4><ul class="check-list">${step.passed
          .map(
            (title) =>
              `<li class="check-row" data-tone="pass">${PASS_ICON}<p class="check-title">${escapeHtml(title)}</p></li>`,
          )
          .join('')}</ul>`
      : ''
  }
  ${step.issues.length + step.passed.length ? '' : '<p class="ats-note">Nothing to check in this section yet.</p>'}
  ${extra}`
}

// Guidance for the section type on screen (the writing tips that used to be one page, split by section).
const GUIDANCE = {
  contribution:
    '<section><h4>Make your contribution clear</h4><p><strong>Action + work + purpose or result.</strong> Say exactly what you did, how you did it, and why it mattered. Separate your contribution from the team’s work.</p></section>',
  verbs: `<section><h4>Choose an accurate action verb</h4><ul class="review-verb-list">
        <li><strong>Analysis:</strong> Analyzed, modeled, evaluated, researched.</li>
        <li><strong>Deliverables:</strong> Built, developed, prepared, implemented.</li>
        <li><strong>Communication:</strong> Presented, translated.</li>
        <li><strong>Leadership, when supported:</strong> Led, managed, executed, negotiated.</li>
      </ul><p>For supporting work, keep “supported” and specify your part.</p></section>`,
  every:
    '<section><h4>Make every point add something</h4><p>Cut repeated phrases. If two bullets describe the same work, trim the overlap or replace one with a distinct contribution you can support. Keep useful two-line bullets; don’t pad them.</p></section>',
  evidence:
    '<section><h4>Make the evidence count</h4><p>Add verified scope, scale or outcomes where they make the work clearer. Name specific tools and methods you used. If a detail is missing, check your records; never invent a metric or expand your responsibilities.</p></section>',
  page: '<section><h4>Check the finished page</h4><p>Scan headings, dates and locations for a consistent rhythm. Check awkward line breaks and dense bullets in the preview. Prioritize relevant experience while keeping every claim accurate.</p></section>',
  contact:
    '<section><h4>Make it easy to reach you</h4><p>Keep contact details together beneath your name. Use a professional email and a current <strong>LinkedIn or portfolio link</strong> that adds relevant evidence of your work. City and region are usually enough for location.</p></section>',
}
const GUIDANCE_BY_TYPE = {
  personal: ['contact'],
  experience: ['contribution', 'verbs', 'every', 'evidence'],
  page: ['page'],
}

export function sectionGuidanceMarkup(steps, index, { escapeHtml }) {
  const keys = GUIDANCE_BY_TYPE[steps[index].type] || ['every', 'evidence']
  return `${stepNavMarkup(steps, index, { escapeHtml })}<div class="review-guidance">${keys.map((key) => GUIDANCE[key]).join('')}</div>`
}

// "Required 4/6 · Preferred 2/3"; groups without requirements are left out.
export function jobMatchCounts(match) {
  return Object.entries(IMPORTANCE)
    .map(([key, label]) => [label, match?.summary?.[key]])
    .filter(([, group]) => group?.total)
    .map(([label, group]) => `${label} ${group.matched}/${group.total}`)
    .join(' · ')
}

export function jobMatchMarkup(match, { escapeHtml }) {
  // Required gaps first: importance, then missing before partial before matched.
  const rank = (item) =>
    (item.importance === 'required' ? 0 : item.importance === 'preferred' ? 10 : 20) +
    MATCH_ORDER.indexOf(item.status)
  const requirements = [...match.requirements].sort((a, b) => rank(a) - rank(b))
  return requirements
    .map((requirement) => {
      const notes = [
        IMPORTANCE[requirement.importance],
        requirement.matchedAs ? `Matched as “${escapeHtml(requirement.matchedAs)}”` : '',
        requirement.status === 'partial' && requirement.evidenceLocation === 'skills'
          ? 'Listed in Skills only'
          : '',
      ].filter(Boolean)
      const evidence = requirement.evidence || []
      return `<li class="requirement" data-status="${escapeHtml(requirement.status)}">
      <p class="requirement-text">${escapeHtml(requirement.text)}</p>
      <p class="requirement-meta"><strong>${MATCH_LABELS[requirement.status] || escapeHtml(requirement.status)}</strong>${notes.map((note) => ` · ${note}`).join('')}</p>
      ${evidence.length ? `<details class="requirement-evidence"><summary>Where it appears (${evidence.length})</summary><ul>${evidence.map((item) => `<li><button type="button" class="text-button" data-issue-node="${escapeHtml(item.nodeId)}" data-issue-field="${escapeHtml(item.field)}">${escapeHtml(item.text)}</button></li>`).join('')}</ul></details>` : ''}
    </li>`
    })
    .join('')
}

// What the score panel can send to the Coach: every ATS field not read as written (contact details are checked
// locally and never an AI target), then the quality review's findings and spelling mistakes. Plain strings only,
// the shape /api/coach-run accepts as `findings`; `id` is for the panel's Fix buttons and stays out of the request.
export function scoreFindings(ats, review) {
  const found = []
  const add = (id, finding) =>
    found.push({
      id,
      ...Object.fromEntries(
        Object.entries(finding).filter(([, value]) => typeof value === 'string' && value.trim()),
      ),
    })
  ;(ats?.fields || []).forEach((field, index) => {
    // A date that isn't on the resume has no fact for the Coach to use, like a missing contact detail.
    if (
      field.ok === false &&
      field.group !== 'contact' &&
      (field.expected || field.group !== 'entry')
    )
      add(`ats-${index}`, {
        source: 'ats',
        label: field.label,
        wrote: field.expected,
        read: field.read,
        problem: field.cause,
        nodeId: field.nodeId,
        field: field.field,
      })
  })
  ;(review?.findings || []).forEach((item, index) =>
    add(`quality-${index}`, {
      source: 'quality',
      label: CRITERIA[item.criterion],
      problem: item.problem,
      nodeId: item.nodeId,
      field: item.field,
    }),
  )
  ;(review?.spelling || []).forEach((typo, index) =>
    add(`spelling-${index}`, {
      source: 'quality',
      label: 'Spelling',
      problem: `“${typo.word}” should be “${typo.correction}”`,
      nodeId: typo.nodeId,
      field: typo.field,
    }),
  )
  return found.filter((finding) => finding.problem).slice(0, 24)
}

// The chat message for a Fix: one finding ("Fix resume with AI" sends them one at a time), or the generic request when
// nothing is flagged. Quality findings travel only as data (scoreFindings): the Coach treats the student's own words as
// facts it may use, and an AI finding's suggestions are not the student's facts. ATS misses are the app's own wording
// about the student's text (for example the standard headings to use), so they are spelled out. "flagged in my resume
// checks" lets the Coach remove what a finding says to remove (coach_edits.removal_findings). In "Fix resume with AI"
// (noQuestions) the Coach makes the part of the fix those facts support instead of asking; the run lists the rest.
export function fixPrompt([finding], { noQuestions = false } = {}) {
  if (!finding)
    return 'Fix this resume now. Improve the writing, formatting and page fit using only my existing facts. Keep all content and transaction ownership intact. Apply supported improvements and flag anything that needs my input.'
  const ats =
    finding.source === 'ats' ? `\n- ${finding.label}: ${finding.problem}`.slice(0, 240) : ''
  return `Fix the ${finding.label ? `“${finding.label}” ` : ''}problem flagged in my resume checks, using only my existing facts (remove the item if the check says to), and keep everything else as it is.${noQuestions ? ' Don’t ask me anything: make every improvement those facts support now, even if it only partly fixes the problem, and add no new numbers or claims.' : ''}${ats}`
}

const CRITERIA = {
  relevance: 'Relevance',
  impact: 'Impact',
  clarity: 'Clarity',
  structure: 'Structure',
  polish: 'Polish',
}

// The AI quality review, beside the Resume score and not part of it: its grade and five ratings, shown on Whole page.
// Its findings and spelling mistakes are rows in the sections they name (sectionChecks).
export function qualityMarkup(review, { escapeHtml, fieldName }) {
  if (!review?.ratings) return ''
  return `<section class="ats-section" aria-labelledby="quality-title">
    <h4 id="quality-title">AI quality review</h4>
    <p class="ats-note">Rated against good ${escapeHtml(fieldName || 'Finance')} resumes at your stage. This grade is separate from your Resume score.</p>
    <dl class="ats-parts">${[['Quality grade', scoreBand(Number(review.quality)), '']]
      .concat(
        Object.entries(CRITERIA)
          .filter(([id]) => review.ratings[id])
          // A 1 to 5 rating on the same lines as the bands: 4 and 5, 3, then 1 and 2.
          .map(([id, label]) => [
            label,
            scoreBand(Number(review.ratings[id].rating) * 20),
            review.ratings[id].reason,
          ]),
      )
      .map(
        ([label, band, reason]) =>
          `<div data-tone="${bandTone(band)}"><dt>${label}</dt><dd class="ats-band">${band}</dd>${reason ? `<dd class="ats-part-summary">${escapeHtml(reason)}</dd>` : ''}</div>`,
      )
      .join('')}</dl>
  </section>`
}
