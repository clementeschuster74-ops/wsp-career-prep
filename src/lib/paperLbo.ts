// The Paper LBO: a fictional buyout worked in your head (entry, debt repayment, exit), its returns,
// the grading of the student's estimates and the saved case, at three levels. Standard is the Coach
// release's nine cases (WSP - HTML e99e7d7; the cases, math, tolerances and storage key are
// unchanged, so a case saved there opens here as it was left). Foundation and Advanced are generated
// from a seed kept in the case ID ("advanced-4821"), so they never run out and reopen exactly.

export type LboCase = {
  readonly id: string
  readonly ebitda: number
  readonly entryMultiple: number
  readonly debtPercent: number
  readonly years: number
  readonly repaymentPercent: number
  readonly exitMultiple: number
  // Advanced only: EBITDA compounding each year, and fees on entry EV paid with equity.
  readonly growthPercent?: number
  readonly feePercent?: number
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
  fees: number
  initialDebt: number
  entryEquity: number
  debtRepaid: number
  exitDebt: number
  exitEbitda: number
  exitEV: number
  exitEquity: number
  moic: number
  irrPercent: number
}

// Null when the assumptions leave the sponsor no positive equity (some sensitivity corners).
export function calculateLbo(c: LboCase): LboResult | null {
  const entryEV = c.ebitda * c.entryMultiple
  const fees = (entryEV * (c.feePercent ?? 0)) / 100
  const initialDebt = (entryEV * c.debtPercent) / 100
  const entryEquity = entryEV + fees - initialDebt
  const debtRepaid = (initialDebt * c.repaymentPercent) / 100
  const exitDebt = initialDebt - debtRepaid
  const exitEbitda = c.ebitda * Math.pow(1 + (c.growthPercent ?? 0) / 100, c.years)
  const exitEV = exitEbitda * c.exitMultiple
  const exitEquity = exitEV - exitDebt
  const moic = exitEquity / entryEquity
  const irrPercent = (Math.pow(moic, 1 / c.years) - 1) * 100
  const r = {
    entryEV,
    fees,
    initialDebt,
    entryEquity,
    debtRepaid,
    exitDebt,
    exitEbitda,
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

export type LboLevel = 'foundation' | 'standard' | 'advanced'
export const LBO_LEVELS: { id: LboLevel; label: string; blurb: string }[] = [
  {
    id: 'foundation',
    label: 'Foundation',
    blurb: 'Round numbers. EBITDA stays flat and the business exits at its entry multiple.',
  },
  {
    id: 'standard',
    label: 'Standard',
    blurb: 'Partial debt repayment, and an exit multiple that expands or contracts.',
  },
  {
    id: 'advanced',
    label: 'Advanced',
    blurb: 'EBITDA growth, transaction fees and less friendly numbers.',
  },
]

const GENERATED = /^(foundation|advanced)-(\d{1,9})$/
export const levelOf = (caseId: string): LboLevel =>
  (GENERATED.exec(caseId)?.[1] as LboLevel | undefined) ?? 'standard'

// A small seeded generator (mulberry32), so a seed always makes the same case.
function random(seed: number) {
  let a = seed >>> 0
  return <T>(list: readonly T[]): T => {
    a = (a + 0x6d2b79f5) >>> 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return list[Math.floor((((t ^ (t >>> 14)) >>> 0) / 4294967296) * list.length)]
  }
}

// Foundation keeps the answer on a quarter turn (1.5×, 2.25×) so it can be done cleanly in your
// head; Advanced keeps returns plausible (1.3× to 4.5×). Each draw is retried until it fits.
function generate(level: 'foundation' | 'advanced', seed: number): LboCase | null {
  const pick = random(seed)
  for (let i = 0; i < 200; i++) {
    const c: LboCase =
      level === 'foundation'
        ? (() => {
            const entryMultiple = pick([6, 8, 10])
            return {
              id: `${level}-${seed}`,
              ebitda: pick([50, 100, 150, 200]),
              entryMultiple,
              debtPercent: pick([50, 60]),
              years: pick([3, 5]),
              repaymentPercent: pick([0, 50, 100]),
              exitMultiple: entryMultiple,
            }
          })()
        : (() => {
            const entryMultiple = pick([7, 7.5, 8, 8.5, 9, 9.5, 10, 11])
            return {
              id: `${level}-${seed}`,
              ebitda: pick([40, 60, 75, 90, 120, 150, 180]),
              entryMultiple,
              debtPercent: pick([50, 55, 60, 65, 70]),
              years: pick([4, 5, 6]),
              repaymentPercent: pick([20, 30, 40, 50, 60, 70, 80]),
              exitMultiple: entryMultiple + pick([-1, -0.5, 0, 0.5, 1, 1.5]),
              growthPercent: pick([4, 5, 6, 8, 10, 12, 15]),
              feePercent: pick([2, 2.5, 3]),
            }
          })()
    const r = calculateLbo(c)
    if (!r) continue
    if (
      level === 'foundation'
        ? r.moic >= 1.25 && Number.isInteger(r.moic * 4)
        : r.moic >= 1.3 && r.moic <= 4.5
    )
      return c
  }
  return null
}

export function caseFor(caseId: string): LboCase | null {
  const m = GENERATED.exec(caseId)
  return m
    ? generate(m[1] as 'foundation' | 'advanced', Number(m[2]))
    : (LBO_CASES.find((c) => c.id === caseId) ?? null)
}

// The case after this one at a level: Standard steps through its nine; the others draw a new seed.
export function nextCaseId(level: LboLevel, after?: string): string {
  if (level === 'standard') {
    const i = LBO_CASES.findIndex((c) => c.id === after)
    return LBO_CASES[(i + 1) % LBO_CASES.length].id
  }
  for (;;) {
    const id = `${level}-${1 + Math.floor(Math.random() * 999_999_999)}`
    if (id !== after && caseFor(id)) return id
  }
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

// "2.1", "2.1x", "15", "15%", ".5", "−5" (a typographic minus), "2,5" (a decimal comma): null when
// it isn't a number (MOIC ≥ 0, IRR ≥ −100%).
export function parseEstimate(raw: string, kind: 'moic' | 'irr'): number | null {
  let text = raw
    .trim()
    .replace(/^\u2212/, '-')
    // One or two decimals after a comma; "1,000" is a thousands separator and reads as no number
    .replace(/^([+-]?\d*),(\d{1,2})(?!\d)/, '$1.$2')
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

// A saved case read back: null when missing, unreadable or not a case this app can make.
export function parseDraft(raw: string | null): LboDraft | null {
  try {
    const d = JSON.parse(raw ?? 'null') as Partial<LboDraft> | null
    const ok =
      !!d &&
      d.schemaVersion === 1 &&
      typeof d.caseId === 'string' &&
      !!caseFor(d.caseId) &&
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
