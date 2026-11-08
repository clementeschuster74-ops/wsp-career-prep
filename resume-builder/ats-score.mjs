// ATS score breakdown, quality review and skill match markup (installed as app/wsp-ats-score.mjs).
// Pure functions: app.js passes its own escapeHtml and the existing "Edit field" action.

const MATCH_ORDER = ['missing', 'partial', 'matched', 'unsupported']
const MATCH_LABELS = {
  missing: 'Missing',
  partial: 'Partial',
  matched: 'Matched',
  unsupported: 'Not scored',
}
const IMPORTANCE = { required: 'Required', preferred: 'Preferred' }

// A field you left empty is missing, not misread: say so plainly, and keep "not read as you wrote them" for text
// that was written and came back different.
function missingNote(misses, total) {
  const missing = misses.filter((field) => !field.expected).length
  const misread = misses.length - missing
  return [
    missing ? `${missing} of ${total} fields ${missing === 1 ? 'is' : 'are'} missing.` : '',
    misread ? `${misread} of ${total} fields were not read as you wrote them.` : '',
  ]
    .filter(Boolean)
    .join(' ')
}

// The ATS score's parts and what the parser read back from the exported PDF. fixAction(id) returns the
// "Fix with AI" button for a miss (or nothing); ids come from scoreFindings, so a click finds the same miss.
export function atsMarkup(ats, { escapeHtml, fieldAction, fixAction = () => '' }) {
  if (!ats) return ''
  const value = (text) => (text == null || text === '' ? '<em>Nothing</em>' : escapeHtml(text))
  // ok null: a part the importer couldn't read from the uploaded file, so it wasn't checked (neutral, still editable).
  const row = (field) => `<li class="ats-field" data-ok="${field.ok}">
      <p class="ats-field-label"><strong>${escapeHtml(field.label)}</strong><span>${field.ok ? 'Read as written' : field.ok === null ? 'Not checked' : field.expected ? 'Not read as written' : 'Missing'}</span></p>
      <dl><div><dt>You wrote</dt><dd>${value(field.expected)}</dd></div>${field.ok === null ? '' : `<div><dt>Read back</dt><dd>${value(field.read)}</dd></div>`}</dl>
      ${field.cause ? `<p class="ats-field-cause">${escapeHtml(field.cause)}</p>` : ''}
      ${!field.ok && field.nodeId && field.field ? `<div class="issue-actions">${fieldAction(field)}${fixAction(`ats-${(ats.fields || []).indexOf(field)}`)}</div>` : ''}
    </li>`
  const fields = Array.isArray(ats.fields) ? ats.fields : []
  const misses = fields.filter((field) => field.ok === false)
  const unchecked = fields.filter((field) => field.ok === null)
  const read = fields.filter((field) => field.ok)
  const checked = misses.length + read.length
  const parts = [
    ...new Set(
      unchecked.map((field) =>
        field.group === 'contact'
          ? 'your contact details'
          : `your ${field.label.replace(/ heading$/, '')} section`,
      ),
    ),
  ]
  const note = unchecked.length
    ? `We couldn’t read ${new Intl.ListFormat('en').format(parts)} from the file, so ${unchecked.length === 1 ? 'it wasn’t' : 'these weren’t'} checked.${checked ? ` ${read.length} of ${checked} checked fields were read as you wrote them.` : ''}`
    : misses.length
      ? missingNote(misses, fields.length)
      : `All ${fields.length} fields were read as you wrote them.`
  // What to fix comes first: fields not read as written, else the parts that lost the most points. The scoring
  // method stays one tap away.
  const readSection = fields.length
    ? `<section class="ats-section" aria-labelledby="ats-read-title">
    <h4 id="ats-read-title">What an ATS reads from your PDF</h4>
    <p class="ats-note">${note}</p>
    ${misses.length + unchecked.length ? `<ul class="ats-fields">${[...misses, ...unchecked].map(row).join('')}</ul>` : ''}
    ${read.length ? `<details class="ats-read"><summary>Read as written (${read.length})</summary><ul class="ats-fields">${read.map(row).join('')}</ul></details>` : ''}
  </section>`
    : ''
  const lost = (part) => Number(part.max) - Number(part.earned)
  const partsSection = `<section class="ats-section" aria-labelledby="ats-parts-title">
    <h4 id="ats-parts-title">How your score adds up</h4>
    <dl class="ats-parts">${[...(ats.components || [])]
      .sort((a, b) => lost(b) - lost(a))
      .map((part) => {
        // A thin bar under the name and points, full once every point is earned
        const earned = Number(part.earned)
        const max = Number(part.max)
        const share = max > 0 ? Math.min(1, Math.max(0, earned / max)) : 0
        return `<div>
      <dt>${escapeHtml(part.label)}</dt><dd class="ats-points">${earned} / ${max}</dd>
      <dd class="ats-bar" aria-hidden="true"${share === 1 ? ' data-full' : ''}><span style="width:${Math.round(share * 100)}%"></span></dd>
      ${part.summary ? `<dd class="ats-part-summary">${escapeHtml(part.summary)}</dd>` : ''}</div>`
      })
      .join('')}</dl>
    ${ats.explanation ? `<details class="ats-read"><summary>How it’s scored</summary><p class="ats-note">${escapeHtml(ats.explanation)}</p></details>` : ''}
  </section>`
  return misses.length + unchecked.length ? readSection + partsSection : partsSection + readSection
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

// The AI quality review, beside the ATS score and not part of it: its grade and five ratings, what to fix and its
// spelling mistakes, each with the existing "Edit field" action and a Fix with AI button (fixAction(id)).
export function qualityMarkup(
  review,
  { escapeHtml, fieldAction, fieldName, fixAction = () => '' },
) {
  if (!review?.ratings) return ''
  const typos = Array.isArray(review.spelling) ? review.spelling : []
  const findings = Array.isArray(review.findings) ? review.findings : []
  const actions = (item, id) =>
    `<div class="issue-actions">${item.nodeId && item.field ? fieldAction(item) : ''}${fixAction(id)}</div>`
  return `<section class="ats-section" aria-labelledby="quality-title">
    <h4 id="quality-title">AI quality review</h4>
    <p class="ats-note">Rated against good ${escapeHtml(fieldName || 'Finance')} resumes at your stage. This grade is separate from your ATS score.</p>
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
  </section>
  ${
    findings.length
      ? `<section class="ats-section" aria-labelledby="findings-title">
    <h4 id="findings-title">What to fix</h4>
    <ul class="ats-fields">${findings
      .map(
        (item, index) => `<li class="ats-field" data-ok="false">
      <p class="ats-field-label"><strong>${escapeHtml(CRITERIA[item.criterion] || '')}</strong></p>
      <p class="ats-field-cause">${escapeHtml(item.problem)}</p>
      ${actions(item, `quality-${index}`)}</li>`,
      )
      .join('')}</ul>
  </section>`
      : ''
  }
  <section class="ats-section" aria-labelledby="spelling-title">
    <h4 id="spelling-title">Spelling</h4>
    ${
      typos.length
        ? `<ul class="ats-fields">${typos
            .map(
              (typo, index) => `<li class="ats-field" data-ok="false">
      <p class="ats-field-label"><strong>${escapeHtml(typo.word)}</strong><span>Should be “${escapeHtml(typo.correction)}”</span></p>
      <div class="issue-actions">${fieldAction(typo)}${fixAction(`spelling-${index}`)}</div></li>`,
            )
            .join('')}</ul>`
        : '<p class="ats-note">No spelling mistakes found.</p>'
    }
  </section>`
}
