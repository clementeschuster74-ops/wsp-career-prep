import { BookOpen, MessageSquareText, UsersRound, type LucideIcon } from 'lucide-react'
import { navigate } from './router'

// The AI Coach's modes. Its start screen (/coach) is Ask; Study and Mock interview are added to
// the composer there (from + or the chips under it) and each has its own page. Inside a
// conversation the mode is fixed, shown in the breadcrumb and the composer.
export type CoachMode = 'ask' | 'study' | 'mock'

export const COACH_MODES: Record<
  CoachMode,
  {
    name: string
    // What adds it on the start screen.
    add: string
    icon: LucideIcon
    // Its page (Ask's is the start screen), where back from one of its conversations goes.
    home: string
    heading: string
    // The line under the heading, for the role being prepared for.
    sub: (role: string) => string
    placeholder: string
  }
> = {
  ask: {
    name: 'Ask',
    add: 'Ask',
    icon: MessageSquareText,
    home: '/coach',
    heading: 'What can I help you with?',
    sub: () =>
      'Ask about any question or concept. Attach a question from the bank so your coach sees it.',
    placeholder: 'Ask Coach',
  },
  study: {
    name: 'Study',
    add: 'Study a topic',
    icon: BookOpen,
    home: '/sessions',
    heading: 'What do you want to learn?',
    sub: () =>
      'Your tutor teaches one concept at a time and checks you understood it before moving on.',
    placeholder: 'Name a topic, like terminal value or the three statements',
  },
  mock: {
    name: 'Mock interview',
    add: 'Mock interview',
    icon: UsersRound,
    home: '/mock-interviews',
    heading: 'Practice for the real conversation.',
    sub: (role) => `A realistic mock for ${role}. Focused feedback when you finish.`,
    placeholder: 'Tell the coordinator what you want, or pick one below',
  },
}

export function goTo(path: string) {
  navigate(path)
  window.scrollTo(0, 0)
}

// A new mock interview's setup: on a suggested interview (`start`), or with the student's own first
// message to the coordinator. The message rides on the history entry, not in the address.
export const openMockSetup = (start?: string, message?: string) =>
  navigate(`/mock-interviews/new${start ? `?start=${start}` : ''}`, {
    state: message ? { message } : undefined,
  })
