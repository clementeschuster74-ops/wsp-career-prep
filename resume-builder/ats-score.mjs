// Resume score breakdown and skill match markup (installed as app/wsp-ats-score.mjs).
// Pure functions: app.js passes its own escapeHtml and the existing "Edit field" action.

const MATCH_ORDER = ['missing', 'partial', 'matched', 'unsupported']
const MATCH_LABELS = {
  missing: 'Missing',
  partial: 'Partial',
  matched: 'Matched',
  unsupported: 'Not scored',
}
const IMPORTANCE = { required: 'Required', preferred: 'Preferred' }

// The five parts of the deterministic score, then what the parser read back from the exported PDF.
export function atsMarkup(ats, { escapeHtml, fieldAction }) {
  if (!ats) return ''
  const value = (text) => (text == null || text === '' ? '<em>Nothing</em>' : escapeHtml(text))
  // ok null: a part the importer couldn't read from the uploaded file, so it wasn't checked (neutral, still editable).
  const row = (field) => `<li class="ats-field" data-ok="${field.ok}">
      <p class="ats-field-label"><strong>${escapeHtml(field.label)}</strong><span>${field.ok ? 'Read as written' : field.ok === null ? 'Not checked' : 'Not read as written'}</span></p>
      <dl><div><dt>You wrote</dt><dd>${value(field.expected)}</dd></div>${field.ok === null ? '' : `<div><dt>Read back</dt><dd>${value(field.read)}</dd></div>`}</dl>
      ${field.cause ? `<p class="ats-field-cause">${escapeHtml(field.cause)}</p>` : ''}
      ${!field.ok && field.nodeId && field.field ? `<div class="issue-actions">${fieldAction(field)}</div>` : ''}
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
      ? `${misses.length} of ${fields.length} fields were not read as you wrote them.`
      : `All ${fields.length} fields were read as you wrote them.`
  // What to fix comes first; the scoring method stays one tap away.
  return `${
    fields.length
      ? `<section class="ats-section" aria-labelledby="ats-read-title">
    <h4 id="ats-read-title">What an ATS reads from your PDF</h4>
    <p class="ats-note">${note}</p>
    ${misses.length + unchecked.length ? `<ul class="ats-fields">${[...misses, ...unchecked].map(row).join('')}</ul>` : ''}
    ${read.length ? `<details class="ats-read"><summary>Read as written (${read.length})</summary><ul class="ats-fields">${read.map(row).join('')}</ul></details>` : ''}
  </section>`
      : ''
  }
  <section class="ats-section" aria-labelledby="ats-parts-title">
    <h4 id="ats-parts-title">How your score adds up</h4>
    <dl class="ats-parts">${(ats.components || [])
      .map(
        (part) => `<div>
      <dt>${escapeHtml(part.label)}</dt><dd class="ats-points">${Number(part.earned)} / ${Number(part.max)}</dd>
      ${part.summary ? `<dd class="ats-part-summary">${escapeHtml(part.summary)}</dd>` : ''}</div>`,
      )
      .join('')}</dl>
    ${ats.explanation ? `<details class="ats-read"><summary>How it’s scored</summary><p class="ats-note">${escapeHtml(ats.explanation)}</p></details>` : ''}
  </section>`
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
      ${evidence.length ? `<details class="requirement-evidence"><summary>Where it appears (${evidence.length})</summary><ul>${evidence.map((item) => `<li><button type="button" class="text-button" data-issue-node="${escapeHtml(item.nodeId)}" data-issue-field="${escapeHtml(item.field)}">${escapeHtml(item.text.slice(0, 140))}</button></li>`).join('')}</ul></details>` : ''}
    </li>`
    })
    .join('')
}

// The Resume score with AI on: the quality review (runtime/resume/quality_review.py), scaled by how
// cleanly an ATS reads the exported PDF back (the four read-back parts, 70 points): a perfect read keeps
// the grade, half a read keeps 85% of it. A withheld score (unread contact or core section) stays withheld.
export function resumeScore(review, ats) {
  if (!Number.isFinite(review?.quality) || !Number.isFinite(ats?.score)) return null
  const read = (ats.components || [])
    .filter((part) => part.id !== 'content')
    .reduce((sum, part) => sum + Number(part.earned), 0)
  return Math.round(review.quality * (0.7 + (0.3 * Math.min(read, 70)) / 70))
}

const CRITERIA = {
  relevance: 'Relevance',
  impact: 'Impact',
  clarity: 'Clarity',
  structure: 'Structure',
  polish: 'Polish',
}

// The review's five ratings and its spelling mistakes, each with the existing "Edit field" action.
export function qualityMarkup(review, { escapeHtml, fieldAction, fieldName }) {
  if (!review?.ratings) return ''
  const typos = Array.isArray(review.spelling) ? review.spelling : []
  return `<section class="ats-section" aria-labelledby="quality-title">
    <h4 id="quality-title">Quality</h4>
    <p class="ats-note">Rated against good ${escapeHtml(fieldName || 'Finance')} resumes at your stage.</p>
    <dl class="ats-parts">${Object.entries(CRITERIA)
      .filter(([id]) => review.ratings[id])
      .map(
        ([id, label]) => `<div>
      <dt>${label}</dt><dd class="ats-points">${Number(review.ratings[id].rating)} / 5</dd>
      <dd class="ats-part-summary">${escapeHtml(review.ratings[id].reason)}</dd></div>`,
      )
      .join('')}</dl>
  </section>
  <section class="ats-section" aria-labelledby="spelling-title">
    <h4 id="spelling-title">Spelling</h4>
    ${
      typos.length
        ? `<ul class="ats-fields">${typos
            .map(
              (typo) => `<li class="ats-field" data-ok="false">
      <p class="ats-field-label"><strong>${escapeHtml(typo.word)}</strong><span>Should be “${escapeHtml(typo.correction)}”</span></p>
      <div class="issue-actions">${fieldAction(typo)}</div></li>`,
            )
            .join('')}</ul>`
        : '<p class="ats-note">No spelling mistakes found.</p>'
    }
  </section>`
}
