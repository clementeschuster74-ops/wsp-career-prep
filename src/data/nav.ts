import {
  FileText,
  BookOpen,
  UsersRound,
  ChartColumnIncreasing,
  LibraryBig,
  MessageCircleQuestion,
  type LucideIcon,
} from 'lucide-react'

// The AI Coach is one workspace: its start screen (coach), Ask's chat (ask), Study's sessions
// (coaching) and mock interviews. The sidebar's AI Coach item stays current on all of them.
export type Page =
  | 'question-bank'
  | 'coaching'
  | 'mock-interviews'
  | 'report-card'
  | 'resume-builder'
  | 'coach'
  | 'ask'
  | 'books'
  | 'practice-tools'
  | 'paper-lbo'
  | 'networking'

const AI_PAGES: Page[] = ['coach', 'ask', 'coaching', 'mock-interviews']
export const isAIPage = (page: Page) => AI_PAGES.includes(page)

export const PAGES: { id: Page; label: string; icon: LucideIcon; blurb: string }[] = [
  {
    id: 'report-card',
    label: 'Progress',
    icon: ChartColumnIncreasing,
    blurb: 'What to do next, how much you practice, and how ready you are for your role.',
  },
  {
    id: 'question-bank',
    label: 'Question Bank',
    icon: LibraryBig,
    blurb: 'Browse and study technical interview questions and answers by topic.',
  },
  {
    id: 'coaching',
    label: 'AI Coach',
    icon: MessageCircleQuestion,
    blurb:
      "Work through a topic with a coach who asks questions, pushes on weak spots, and explains when you're stuck.",
  },
  {
    id: 'resume-builder',
    label: 'Resume Builder',
    icon: FileText,
    blurb: 'Create, refine, and export your recruiting resume.',
  },
  {
    id: 'networking',
    label: 'Networking',
    icon: UsersRound,
    blurb: 'Manage contacts, firms, and follow-ups.',
  },
  {
    id: 'books',
    label: 'Books',
    icon: BookOpen,
    blurb: 'Your book library is empty.',
  },
]
