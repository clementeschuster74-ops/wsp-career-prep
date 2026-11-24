// Resume score breakdown, quality review and job match markup (installed as app/wsp-ats-score.mjs).
// Pure functions: app.js passes its own escapeHtml and the existing "Edit field" action.

const MATCH_ORDER = ['missing', 'partial', 'matched', 'unsupported']
const MATCH_LABELS = {
  missing: 'Missing',
  partial: 'Partial',
  matched: 'Matched',
  unsupported: 'Not scored',
}
const IMPORTANCE = { required: 'Required', preferred: 'Preferred' }

// "How it’s scored": the caption, every part of the Resume score (most points lost first, each with a small meter,
// data-low under 60%) and the scoring method. The note (a held score) is shown beside the caption, not here.
export function scorePartsMarkup(ats, { escapeHtml, caption = '' }) {
  const parts = Array.isArray(ats?.components) ? ats.components : []
  if (!parts.length) return ''
  const lost = (part) => Number(part.max) - Number(part.earned)
  const row = (part) => {
    const earned = Number(part.earned)
    const max = Number(part.max)
    const share = max > 0 ? Math.min(1, Math.max(0, earned / max)) : 1
    return `<div${share < 0.6 ? ' data-low' : ''}><dt>${escapeHtml(part.label)}</dt><dd class="ats-points"><svg class="ats-meter" viewBox="0 0 48 4" aria-hidden="true"><rect class="ats-meter-track" width="48" height="4" rx="2"/><rect class="ats-meter-fill" width="${Math.round(48 * share)}" height="4" rx="2"/></svg><span>${earned} / ${max}</span></dd></div>`
  }
  const sorted = [...parts].sort((a, b) => lost(b) - lost(a))
  return `<details class="ats-read"><summary>How it’s scored</summary>${caption ? `<p class="ats-note">${escapeHtml(caption)}</p>` : ''}<dl class="ats-parts">${sorted.map(row).join('')}</dl>${ats.explanation ? `<p class="ats-note">${escapeHtml(ats.explanation)}</p>` : ''}</details>`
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
// A passed check's broad group (Passed shows one row per group); the ATS read-back lines are "ATS reading".
const PASSED_GROUPS = {
  contact: 'Contact details',
  structure: 'Structure',
  presentation: 'Page layout',
  language: 'Wording',
  consistency: 'Consistency',
}
const GROUP_ORDER = [
  'ATS reading',
  'Contact details',
  'Structure',
  'Page layout',
  'Wording',
  'Consistency',
  'Other checks',
]

// The checks' own wording says "WSP"; the student always reads the name in full.
const inFull = (text) =>
  typeof text === 'string' ? text.replace(/\bWSP\b/g, 'Wall Street Prep') : text

const PLURALS = {
  bullet: 'bullets',
  experience: 'roles',
  education: 'schools',
  transaction: 'deals',
}

// The banker's read is four fifths of the Resume score, and each point it takes is a finding. Some repeat a check
// that already has a row, in the banker's words: a finding is listed unless one of these rules is flagged. The
// rest (an empty page bottom, a misspelling, uneven roles, skills no bullet backs) are only the banker's.
const BANKER_SAME_AS = {
  results: ['no-result'],
  'action-verbs': ['weak-opener', 'weak-opening'],
  'first-person': ['first-person'],
  'bullet-shape': ['long-bullet'],
  'bullet-count': ['experience-bullet-count', 'missing-experience-bullets'],
  'no-bullets': ['missing-experience-bullets'],
  'no-experience': ['missing-experience-section'],
  'no-education': ['missing-education-section'],
  'summary-section': ['profile-section', 'summary-fluff'],
  references: ['references-line'],
  'personal-details': ['personal-details'],
  'one-page': ['two-page-resume', 'page-overflow'],
  'unplaced-text': ['unplaced-import-content'],
  placeholder: ['placeholder-content'],
  'year-only': ['year-only-date'],
  'casual-date': ['informal-present', 'two-digit-year'],
  'date-order': ['date-order'],
  'bullet-punctuation': ['mixed-bullet-terminal-punctuation'],
  'location-format': ['location-format'],
  'skills-stuffing': ['skills-stuffing'],
  'half-line': ['bullet-right-edge'],
  'technical-skills': ['missing-skills'],
}
// Contact findings are the contact checks' own, and the read-back is the ATS rows: always listed already.
const BANKER_RESTATES = /^(?:no|bad)-(?:contact|name|email|phone|location|linkedin)$|^read-back$/
// A row names the thing to do and opens for the banker's sentence. A finding with no name here (a misspelling
// names its own word) is titled by its first sentence.
const BANKER_TITLES = {
  'page-fill': 'Fill the page',
  'uneven-roles': 'Even out your roles',
  'unbacked-skills': 'Show your skills in your experience',
  'half-line': 'End bullets on a full line',
  results: 'Show the scale or result of your work',
  'action-verbs': 'Open with what you did',
  'bullet-count': 'Balance the bullets under each role',
  school: 'Add your school',
  degree: 'Name your degree',
  'degree-abbreviation': 'Spell out your degree',
  'graduation-date': 'Add your graduation date',
  coursework: 'Add relevant coursework',
  'education-first': 'Move Education to the top',
  'high-school': 'Remove high school',
  'casual-heading': 'Use a standard heading',
  'nonstandard-heading': 'Use a standard heading',
  'heading-case': 'Match your other headings',
  'interests-section': 'Fold interests into Skills & Interests',
  'coursework-section': 'Move coursework under your school',
  'long-coursework': 'Shorten the coursework line',
  'section-order': 'Reorder your sections',
  'empty-section': 'Fill or remove the empty section',
  'email-handle': 'Use a professional email',
  'street-address': 'Show only your city and state',
  'date-format': 'Use one date format',
  'lowercase-start': 'Start with a capital letter',
  'all-caps': 'Use sentence case',
  'double-space': 'Remove the double space',
  'stray-character': 'Remove the stray character',
  'role-location': 'Add the role’s location',
  tense: 'Use the past tense',
  interests: 'Add specific interests',
  'soft-skills': 'Cut soft skills',
  'technical-skills': 'Add your tools',
}
// A date the ATS rows already call unreadable, missing or reversed.
const BANKER_DATE = ['undated', 'reversed-dates']

// A finding's first sentence and the rest. A full stop inside “quoted” text (an employer's “Hart & Co.”) ends nothing.
function firstSentence(text) {
  let quoted = 0
  for (let i = 0; i < text.length; i += 1) {
    if (text[i] === '“') quoted += 1
    else if (text[i] === '”') quoted -= 1
    else if (!quoted && /[.!?]/.test(text[i]) && /^\s+[A-Z“]/.test(text.slice(i + 1)))
      return [text.slice(0, i), text.slice(i + 1).trim()]
  }
  return [text.replace(/\.$/, ''), '']
}

// The resume checks one section at a time: every visible section in page order, then Whole page for what
// belongs to no section. Each issue row is one rule (or one ATS read-back miss, or one AI finding) in that
// section, with how many places it applies to and the first place for Resolve; `fixId` matches scoreFindings
// ids. The banker's findings that cost points and have no row yet follow, each in the section it names. review is
// the current AI quality review, or nothing.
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
    // One row when a rule already covers it (a contact detail, a heading, a date, anything missing). A name,
    // title or text the resume holds that the PDF loses is its own problem, whatever else that field is flagged for.
    const sameAsRule =
      !field.expected || field.field === 'date' || ['contact', 'section'].includes(field.group)
    if (field.ok) read.set(step, [...(read.get(step) || []), field])
    else if (!(sameAsRule && flagged.has(`${field.nodeId} ${field.field}`)))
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
  const rules = new Set((analysis?.issues || []).map((issue) => issue.rule))
  const unreadDates = new Set(
    (analysis?.ats?.fields || [])
      .filter((field) => field.ok === false && field.field === 'date')
      .map((field) => field.nodeId),
  )
  // Only while the resume is scored (ats): a tip costs nothing and is not a problem to fix.
  for (const finding of analysis?.ats ? analysis.banker?.findings || [] : []) {
    if (
      finding.severity === 'tip' ||
      BANKER_RESTATES.test(finding.rule) ||
      (BANKER_SAME_AS[finding.rule] || []).some((rule) => rules.has(rule)) ||
      (BANKER_DATE.includes(finding.rule) && unreadDates.has(finding.nodeId)) ||
      // A misspelling the AI review also found is its row below, the one Fix with AI acts on.
      (finding.rule === 'misspelling' &&
        (review?.spelling || []).some(
          (typo) =>
            typo.nodeId === finding.nodeId &&
            finding.problem.toLowerCase().includes(`“${typo.word.toLowerCase()}”`),
        ))
    )
      continue
    const problem = inFull(finding.problem)
    const [title, why] = BANKER_TITLES[finding.rule]
      ? [BANKER_TITLES[finding.rule], problem]
      : firstSentence(problem)
    stepOf(finding.nodeId).issues.push({
      issue:
        finding.nodeId && finding.field
          ? { nodeId: finding.nodeId, field: finding.field, title }
          : null,
      title,
      why,
      tone: 'needs-work',
      count: 1,
      minor: finding.severity === 'minor',
    })
  }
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
    for (const step of targets.length ? targets : [page])
      step.passed.push({
        title: inFull(check.title),
        group: PASSED_GROUPS[check.category] || 'Other checks',
      })
  }
  for (const [step, fields] of read) {
    if (step === page && missed.has(page)) continue // a text miss on the page: never also "reads all of your text"
    step.passed.unshift({
      title:
        step.type === 'personal'
          ? `An ATS reads your ${new Intl.ListFormat('en').format(fields.map((field) => field.label.toLowerCase()))}`
          : step === page
            ? 'An ATS reads all of your text'
            : missed.has(step)
              ? `An ATS reads the other ${fields.length === 1 ? 'field' : `${fields.length} fields`} as you wrote ${fields.length === 1 ? 'it' : 'them'}`
              : 'An ATS reads this section as you wrote it',
      group: 'ATS reading',
    })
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

// The previous / next section footer both tabs share, each button named after its section; none past either end.
export function stepNavMarkup(steps, index, { escapeHtml }) {
  const previous = steps[index - 1]
  const next = steps[index + 1]
  const count = next?.issues.length
  return `<nav class="check-steps" aria-label="Resume sections">${
    previous
      ? `<button type="button" class="check-step-button" data-dir="prev" data-check-step="${index - 1}" aria-label="Previous section: ${escapeHtml(previous.title)}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m15 18-6-6 6-6"/></svg><span>${escapeHtml(previous.title)}</span></button>`
      : ''
  }${
    next
      ? `<button type="button" class="check-step-button" data-dir="next" data-check-step="${index + 1}" aria-label="Next section: ${escapeHtml(next.title)}${count ? `, ${count} to fix` : ''}">${count ? `<span class="check-step-count">${count}</span>` : ''}<span>${escapeHtml(next.title)}</span><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m9 18 6-6-6-6"/></svg></button>`
      : ''
  }</nav>`
}

// One section's issues, each a closed row that opens for its why (and Fix with AI when Resolve is the row's action),
// then its passed checks in one closed Passed list, in broad groups (a group of one shows its check).
// resolveAction(issue) returns the Resolve control for an issue; extra is markup added at the end (Whole page's
// AI ratings).
export function sectionStepMarkup(
  steps,
  index,
  { escapeHtml, resolveAction, fixAction = () => '', extra = '' },
) {
  const step = steps[index]
  const issue = (row) => {
    // One action at the right: Resolve when the row has one, else Fix with AI; with both, Fix with AI opens with the why.
    const resolve = row.issue ? resolveAction(row.issue) : ''
    const fix = row.fixId ? fixAction(row.fixId) : ''
    const more = resolve && fix ? fix : ''
    const title = `<strong>${escapeHtml(row.title)}</strong>${row.count > 1 ? ` <span>${row.count} ${row.noun}</span>` : ''}`
    return `<li class="check-row" data-tone="${escapeHtml(row.tone)}">${ISSUE_ICON}${
      row.why || more
        ? `<details class="check-detail"><summary><span class="check-title">${title}</span></summary>${row.why ? `<p class="check-why">${escapeHtml(row.why)}</p>` : ''}${more ? `<div class="check-more-actions">${more}</div>` : ''}</details>`
        : `<p class="check-title">${title}</p>`
    }${resolve || fix ? `<div class="check-actions">${resolve || fix}</div>` : ''}</li>`
  }
  return `${step.issues.length ? `<ul class="check-list">${step.issues.map(issue).join('')}</ul>` : ''}
  ${
    step.passed.length
      ? `<details class="check-passed-all"><summary>Passed <span class="check-count">${step.passed.length}</span></summary><ul class="check-list check-passed">${GROUP_ORDER.map(
          (group) => [group, step.passed.filter((item) => item.group === group)],
        )
          .filter(([, items]) => items.length)
          .map(
            ([group, items]) =>
              `<li class="check-row" data-tone="pass">${PASS_ICON}${
                items.length === 1
                  ? `<p class="check-title">${escapeHtml(items[0].title)}</p>`
                  : `<details class="check-group"><summary><span>${group}</span><span class="check-group-count">${items.length}</span></summary><ul>${items.map((item) => `<li>${escapeHtml(item.title)}</li>`).join('')}</ul></details>`
              }</li>`,
          )
          .join('')}</ul></details>`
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
  return `<div class="review-guidance">${keys.map((key) => GUIDANCE[key]).join('')}</div>`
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
    <dl class="ats-parts"><div><dt>Quality grade</dt><dd class="ats-points">${Number(review.quality)} / 100</dd></div>${Object.entries(
      CRITERIA,
    )
      .filter(([id]) => review.ratings[id])
      .map(
        ([id, label]) => `<div>
      <dt>${label}</dt><dd class="ats-points">${Number(review.ratings[id].rating)} / 5</dd>
      <dd class="ats-part-summary">${escapeHtml(review.ratings[id].reason)}</dd></div>`,
      )
      .join('')}</dl>
  </section>`
}
