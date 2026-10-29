import { beforeEach, expect, test, vi } from 'vitest'

beforeEach(() => {
  localStorage.clear()
  vi.resetModules()
})

test("Home's old application dates move into the tracker once, and delete clears only that date", async () => {
  localStorage.setItem(
    'application-dates',
    JSON.stringify([
      { id: 'a', firm: 'Lazard', kind: 'opens', date: '2099-01-05' },
      { id: 'b', firm: '  ', kind: 'closes', date: '2099-01-06' },
    ]),
  )
  const { currentApplications } = await import('@/data/applications')
  const { removeApplication, saveApplication } = await import('./applicationDates')
  expect(localStorage.getItem('application-dates')).toBeNull()
  const [lazard] = currentApplications()
  expect(currentApplications()).toHaveLength(1)
  expect(lazard).toMatchObject({ firm: 'Lazard', opens: '2099-01-05', closes: null })

  saveApplication({ id: `${lazard.id}:opens`, firm: 'Lazard', kind: 'closes', date: '2099-02-01' })
  expect(currentApplications()[0]).toMatchObject({ opens: null, closes: '2099-02-01' })
  // A new date for a firm already tracked lands on its entry
  saveApplication({ firm: 'lazard', kind: 'opens', date: '2099-01-20' })
  expect(currentApplications()).toHaveLength(1)
  expect(currentApplications()[0]).toMatchObject({ opens: '2099-01-20', closes: '2099-02-01' })
  removeApplication(`${lazard.id}:closes`)
  expect(currentApplications()).toEqual([expect.objectContaining({ firm: 'Lazard', closes: null })])
})

test("a starred bank is open when its dates or a live posting's opening day say so, and a date ahead comes first", async () => {
  const { blankApplication } = await import('@/data/applications')
  const { banksOf } = await import('./applicationDates')
  const dayFrom = (n: number) => {
    const d = new Date(Date.now() + n * 86_400_000)
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  }
  const entry = (firm: string, program: 'sa-2027' | 'sa-2028', patch: object, id = firm) => ({
    ...blankApplication(firm, program),
    id,
    updated: 0,
    ...patch,
  })
  const posting = (firm: string, program: 'sa-2027' | 'sa-2028') => ({
    id: `${firm}-${program}`,
    firm,
    program,
    role: 'Summer Analyst',
    url: 'https://example.com/job',
    location: 'London',
    opened: dayFrom(-3),
    closes: null as string | null,
    closed: false,
  })
  const banks = banksOf(
    [
      entry('Goldman Sachs', 'sa-2027', { starred: true }),
      entry('Goldman Sachs', 'sa-2028', { starred: true }, 'gs-2028'),
      entry('Lazard', 'sa-2027', { starred: true, closes: dayFrom(9) }),
      entry('Evercore', 'sa-2027', { starred: true, opens: dayFrom(-20), closes: dayFrom(-1) }),
      entry('Small Advisory Co', 'sa-2027', { starred: true }),
      entry('Moelis & Company', 'sa-2027', { opens: dayFrom(-5) }),
    ],
    [
      posting('Goldman Sachs', 'sa-2027'),
      posting('Lazard', 'sa-2027'),
      posting('Evercore', 'sa-2027'),
    ],
  )
  expect(banks.map((b) => [b.firm, b.program, b.next?.kind ?? null, b.open])).toEqual([
    ['Lazard', 'sa-2027', 'closes', false],
    ['Evercore', 'sa-2027', null, false],
    ['Goldman Sachs', 'sa-2027', null, true],
    ['Goldman Sachs', 'sa-2028', null, false],
    ['Small Advisory Co', 'sa-2027', null, false],
  ])
  // With no date of its own, a starred bank's next date is its live posting's deadline; one that
  // came down gives none
  const deadline = dayFrom(17)
  const [perella, raine] = banksOf(
    [
      entry('Perella Weinberg Partners', 'sa-2028', { starred: true }),
      entry('Raine Group', 'sa-2028', { starred: true }),
    ],
    [
      { ...posting('Perella Weinberg Partners', 'sa-2028'), closes: deadline },
      { ...posting('Raine Group', 'sa-2028'), closes: dayFrom(5), closed: true },
    ],
  )
  expect(perella.next).toEqual({
    id: 'Perella Weinberg Partners:closes',
    firm: 'Perella Weinberg Partners',
    kind: 'closes',
    date: deadline,
  })
  expect(raine.next).toBeNull()
})
