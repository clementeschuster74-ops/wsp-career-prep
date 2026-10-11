import { BookOpen, MessageSquareText, UsersRound, type LucideIcon } from 'lucide-react'
import type { CoachFile } from './coachBridge'
import type { Question } from '@/data/questions'
import { navigate } from './router'

// The AI Coach has two places, like a chat app's Chat / Work split: Chat (the general Coach, Ask)
// and Sessions (structured practice), where the composer's picker chooses Study or Mock interview.
// The start screen (/coach) remembers which place and which session type were last chosen. Inside a
// conversation its mode is fixed; back returns to the start screen on that place and type.
export type CoachMode = 'ask' | 'study' | 'mock'
export type CoachTab = 'chat' | 'sessions'
export type SessionType = 'study' | 'mock'

export const COACH_MODES: Record<
  CoachMode,
  {
    name: string
    icon: LucideIcon
    heading: string
    // The line under the heading, for the role being prepared for.
    sub: (role: string) => string
    placeholder: string
  }
> = {
  ask: {
    name: 'Chat',
    icon: MessageSquareText,
    heading: 'What can I help you with?',
    sub: () =>
      'Ask about any question or concept. Attach a question from the bank so your coach sees it.',
    placeholder: 'Ask Coach',
  },
  study: {
    name: 'Study',
    icon: BookOpen,
    heading: 'What do you want to learn?',
    sub: () =>
      'Your tutor teaches one concept at a time and checks you understood it before moving on.',
    placeholder: 'Name a topic, like terminal value',
  },
  mock: {
    name: 'Mock interview',
    icon: UsersRound,
    heading: 'Practice for the real conversation.',
    sub: (role) => `A realistic mock for ${role}. Focused feedback when you finish.`,
    placeholder: 'Describe the mock you want',
  },
}

// One remembered choice, kept in this tab's memory when storage is blocked.
function remembered<T extends string>(key: string, options: readonly T[], fallback: T) {
  let value = fallback
  try {
    const saved = localStorage.getItem(key) as T | null
    if (saved && options.includes(saved)) value = saved
  } catch {
    // Storage can be blocked; the default applies.
  }
  return {
    get: () => value,
    set: (next: T) => {
      value = next
      try {
        localStorage.setItem(key, next)
      } catch {
        // The choice still holds for this visit.
      }
    },
  }
}
export const coachTab = remembered<CoachTab>('coach-tab', ['chat', 'sessions'], 'chat')
export const sessionType = remembered<SessionType>('coach-session-type', ['study', 'mock'], 'study')

// The start screen on a mode's place (and session type): back from a conversation or a library.
export function openStart(mode: CoachMode) {
  coachTab.set(mode === 'ask' ? 'chat' : 'sessions')
  if (mode !== 'ask') sessionType.set(mode)
  goTo('/coach')
}

export function goTo(path: string) {
  navigate(path)
  window.scrollTo(0, 0)
}

// A new mock interview's setup: on a suggested interview (`start`), or with the student's own first
// message to the coordinator, and in voice when asked. Both ride on the history entry, not in the
// address.
export const openMockSetup = (start?: string, message?: string, voice?: boolean) =>
  navigate(`/mock-interviews/new${start ? `?start=${start}` : ''}`, {
    state: message || voice ? { message, voice } : undefined,
  })

// A question attached to a study turn, and whether the student has shown its answer (`open`: it
// shows now; `shown`: it has been shown, which the tutor is told).
export type Attached = { question: Question; open: boolean; shown: boolean }

// A study session as a new conversation that starts with the student's message, files and attached
// question (sent in place of the tutor's opening). They ride on the history entry, like the mock's
// first message. `voice`: it opens talking.
export const openStudy = (
  lessonId: string,
  message: string,
  files: CoachFile[],
  attached: Attached | null = null,
  voice = false,
) => navigate(`/sessions/${lessonId}?c=new`, { state: { message, files, attached, voice } })
