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
