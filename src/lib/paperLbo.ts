// The Paper LBO: a fictional buyout worked in your head (entry, debt repayment, exit), its returns,
// the grading of the student's estimates, a practice timer and the saved case. Ported from the
// Coach release (WSP - HTML e99e7d7); the cases, math, tolerances and storage key are unchanged, so
// a case saved there opens here as it was left.

export type LboCase = {
  readonly id: string
  readonly ebitda: number
  readonly entryMultiple: number
  readonly debtPercent: number
  readonly years: number
  readonly repaymentPercent: number
  readonly exitMultiple: number
}

export const LBO_CASES: readonly LboCase[] = [
  {
    id: 'baseline',
    ebitda: 100,
    entryMultiple: 10,
    debtPercent: 60,
    years: 5,
    repaymentPercent: 50,
    exitMultiple: 11,
  },
  {
    id: 'no-repayment',
    ebitda: 80,
    entryMultiple: 9,
    debtPercent: 60,
    years: 4,
    repaymentPercent: 0,
    exitMultiple: 12,
  },
  {
    id: 'full-repayment',
    ebitda: 120,
    entryMultiple: 8,
    debtPercent: 50,
    years: 5,
    repaymentPercent: 100,
    exitMultiple: 8,
  },
  {
    id: 'multiple-expansion',
    ebitda: 90,
    entryMultiple: 8.5,
    debtPercent: 65,
    years: 5,
    repaymentPercent: 40,
    exitMultiple: 11,
  },
  {
    id: 'contraction-loss',
    ebitda: 100,
    entryMultiple: 10,
    debtPercent: 60,
    years: 5,
    repaymentPercent: 0,
    exitMultiple: 9,
  },
  {
    id: 'repayment-led',
    ebitda: 75,
    entryMultiple: 12,
    debtPercent: 70,
    years: 6,
    repaymentPercent: 80,
    exitMultiple: 10,
  },
  {
    id: 'repayment-offsets-contraction',
    ebitda: 100,
    entryMultiple: 10,
    debtPercent: 50,
    years: 3,
    repaymentPercent: 20,
    exitMultiple: 9,
  },
  {
    id: 'unlevered-expansion',
    ebitda: 50,
    entryMultiple: 8,
    debtPercent: 0,
    years: 3,
    repaymentPercent: 0,
    exitMultiple: 10,
  },
  {
    id: 'two-year-square',
    ebitda: 100,
    entryMultiple: 8,
    debtPercent: 50,
    years: 2,
    repaymentPercent: 50,
    exitMultiple: 11,
  },
]

export type LboResult = {
  entryEV: number
  initialDebt: number
  entryEquity: number
  debtRepaid: number
  exitDebt: number
  exitEV: number
  exitEquity: number
  moic: number
  irrPercent: number
}

// Null when the assumptions leave the sponsor no positive equity (some sensitivity corners).
export function calculateLbo(c: LboCase): LboResult | null {
  const entryEV = c.ebitda * c.entryMultiple
  const initialDebt = (entryEV * c.debtPercent) / 100
  const entryEquity = entryEV - initialDebt
  const debtRepaid = (initialDebt * c.repaymentPercent) / 100
  const exitDebt = initialDebt - debtRepaid
  const exitEV = c.ebitda * c.exitMultiple
  const exitEquity = exitEV - exitDebt
  const moic = exitEquity / entryEquity
  const irrPercent = (Math.pow(moic, 1 / c.years) - 1) * 100
  const r = {
    entryEV,
    initialDebt,
    entryEquity,
    debtRepaid,
    exitDebt,
    exitEV,
    exitEquity,
    moic,
    irrPercent,
  }
  const valid =
    c.repaymentPercent >= 0 &&
    c.repaymentPercent <= 100 &&
    c.exitMultiple > 0 &&
    entryEquity > 0 &&
    exitEquity > 0 &&
    Object.values(r).every(Number.isFinite)
  return valid ? r : null
}

// Exit multiple ±1× across the columns; repayment ±10 points down the rows, kept within 0–100%.
export function lboSensitivity(c: LboCase) {
  const p = c.repaymentPercent
  const repayments =
    p <= 10 ? [p, p + 10, p + 20] : p >= 90 ? [p - 20, p - 10, p] : [p - 10, p, p + 10]
  const exits = [c.exitMultiple - 1, c.exitMultiple, c.exitMultiple + 1]
  return {
    exits,
    rows: repayments.map((repaymentPercent) => ({
      repaymentPercent,
      cells: exits.map((exitMultiple) => ({
        exitMultiple,
        repaymentPercent,
        base: exitMultiple === c.exitMultiple && repaymentPercent === p,
        result: calculateLbo({ ...c, exitMultiple, repaymentPercent }),
      })),
    })),
  }
}

// "2.1", "2.1x", "15", "15%", ".5": null when it isn't a number (MOIC ≥ 0, IRR ≥ −100%).
export function parseEstimate(raw: string, kind: 'moic' | 'irr'): number | null {
  let text = raw.trim()
  if ((kind === 'moic' ? /[x×]$/i : /%$/).test(text)) text = text.slice(0, -1).trimEnd()
  const sign = kind === 'moic' ? '\\+?' : '[+-]?'
  if (!new RegExp(`^${sign}(?:\\d+(?:\\.\\d*)?|\\.\\d+)$`).test(text)) return null
  const value = Number(text)
  return Number.isFinite(value) && value >= (kind === 'moic' ? 0 : -100) ? value : null
}

// Within ±0.10× MOIC and ±1 percentage point IRR (a hair of float slack).
const within = (actual: number, estimate: number, tolerance: number) =>
  Math.abs(actual - estimate) <= tolerance + Number.EPSILON * Math.max(1, Math.abs(actual)) * 8

export const gradeLbo = (r: LboResult, moic: number, irr: number) => ({
  moic: within(r.moic, moic, 0.1),
  irr: within(r.irrPercent, irr, 1),
})

// The saved case: one per device, in the Coach release's shape (answerLocale stays "en").
export type LboDraft = {
  schemaVersion: 1
  caseRevision: 1
  caseId: string
  moicInput: string
  irrInput: string
  answerLocale: 'en'
  status: 'draft' | 'checked' | 'revealed'
}
export const LBO_KEY = 'wspPaperLbo.v1'

export const newDraft = (caseId = LBO_CASES[0].id): LboDraft => ({
  schemaVersion: 1,
  caseRevision: 1,
  caseId,
  moicInput: '',
  irrInput: '',
  answerLocale: 'en',
  status: 'draft',
})

// A saved case read back: null when missing, unreadable or not one of the cases.
export function parseDraft(raw: string | null): LboDraft | null {
  try {
    const d = JSON.parse(raw ?? 'null') as Partial<LboDraft> | null
    const ok =
      !!d &&
      d.schemaVersion === 1 &&
      LBO_CASES.some((c) => c.id === d.caseId) &&
      typeof d.moicInput === 'string' &&
      d.moicInput.length <= 80 &&
      typeof d.irrInput === 'string' &&
      d.irrInput.length <= 80 &&
      (d.status === 'draft' || d.status === 'checked' || d.status === 'revealed')
    return ok
      ? { ...newDraft(d.caseId), moicInput: d.moicInput!, irrInput: d.irrInput!, status: d.status! }
      : null
  } catch {
    return null
  }
}

export function readDraft(): LboDraft {
  try {
    return parseDraft(localStorage.getItem(LBO_KEY)) ?? newDraft()
  } catch {
    return newDraft()
  }
}

// False when this device can't save (private mode, storage full).
export function saveDraft(d: LboDraft): boolean {
  try {
    localStorage.setItem(LBO_KEY, JSON.stringify(d))
    return true
  } catch {
    return false
  }
}
