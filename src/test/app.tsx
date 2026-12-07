import { screen, within } from '@testing-library/react'
import type userEvent from '@testing-library/user-event'
import { type Chapter } from '@/data/curriculum'
import { TOPIC_QUESTIONS } from '@/data/questionIndex'
import { askTierOf } from '@/data/relevance'

// What the App tests share. They are split across files only so the files run side by side.
export const main = () => within(screen.getByRole('main'))

// The library, a topic at a time (Study Sessions opens on For you).
export const library = (path = '/sessions?topic=accounting') =>
  window.history.replaceState(null, '', path)

// Opens Questions, which opens on All questions, on Accounting.
export const openQuestionBank = async (user: ReturnType<typeof userEvent.setup>) => {
  await user.click(screen.getByRole('button', { name: 'Questions' }))
  // The list is the page's first render, so the first look allows for its lazy chunk loading
  return screen.findByRole(
    'button',
    { name: /^ACC-1\s*Walk me through the three financial statements/ },
    { timeout: 10_000 },
  )
}
// Presses one of a filter's buttons (in its set on the list page).
// The list's Filters menu: opens it (if it isn't), then a facet's options beside it.
export type User = ReturnType<typeof userEvent.setup>
export const openFilters = async (user: User) => {
  if (!main().queryByRole('menu', { name: 'Filters' }))
    await user.click(main().getByRole('button', { name: /^Filters/ }))
}
export const filterOption = async (user: User, facet: string, option: string) => {
  await openFilters(user)
  await user.hover(main().getByRole('menuitem', { name: new RegExp(`^${facet}`) }))
  // Filters take several options; Sort takes one
  return within(main().getByRole('menu', { name: facet })).getByRole(
    facet === 'Sort' ? 'menuitemradio' : 'menuitemcheckbox',
    { name: option },
  )
}
export const pick = async (user: User, facet: string, option: string) =>
  user.click(await filterOption(user, facet, option))
// Starred sits with the tags beside the search, not in the Filters menu.
export const starredToggle = () =>
  within(main().getByRole('group', { name: 'Your tags' })).getByRole('button', {
    name: 'Starred',
  })
// A row's meta glyphs are icons; their words are hidden text (and a tooltip, which isn't read).
export const srOnly = { selector: '.sr-only' }
// The toggle under the list for questions outside the role (an eye and how many).
export const outside = () => main().getByRole('button', { name: /outside your role|more match/ })
// How many questions the list shows: All questions' pager total, or your list's rows.
export const shownCount = () => {
  const total = main().queryByText(/^[\d,]+–[\d,]+ of [\d,]+$/)?.textContent
  return total
    ? Number(total.split(' of ')[1].replace(',', ''))
    : main().getAllByRole('button', { name: /^[A-Z]+-\d+/ }).length
}

export const ibCount = (topic: Chapter, tiers: string[]) =>
  TOPIC_QUESTIONS[topic].filter((x) => tiers.includes(askTierOf('Investment Banking', x))).length
