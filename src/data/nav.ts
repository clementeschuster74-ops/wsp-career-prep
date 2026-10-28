import {
  BriefcaseBusiness,
  FileText,
  BookMarked,
  UsersRound,
  House,
  LibraryBig,
  MessageCircleQuestion,
  Route,
  type LucideIcon,
} from 'lucide-react'

// The AI Coach is one workspace: its start screen (coach), Ask's chat (ask), Study's sessions
// (coaching) and mock interviews. The sidebar's AI Coach item stays current on all of them.
export type Page =
  | 'question-bank'
  | 'coaching'
  | 'mock-interviews'
  | 'report-card'
  | 'path'
  | 'resume-builder'
  | 'coach'
  | 'ask'
  | 'books'
  | 'practice-tools'
  | 'paper-lbo'
  | 'networking'
  | 'applications'
  // The owner's usage and feedback (components/owner); not in the sidebar.
  | 'command-center'

const AI_PAGES: Page[] = ['coach', 'ask', 'coaching', 'mock-interviews']
export const isAIPage = (page: Page) => AI_PAGES.includes(page)

export const PAGES: { id: Page; label: string; icon: LucideIcon; blurb: string }[] = [
  {
    id: 'report-card',
    label: 'Home',
    icon: House,
    blurb: 'Your path to ready: what to do next, your level and your practice streak.',
  },
  {
    id: 'path',
    label: 'Path',
    icon: Route,
    blurb: 'Your five stages to ready, step by step, from your story to mock interviews.',
  },
  {
    id: 'question-bank',
    label: 'Questions',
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
    id: 'applications',
    label: 'Applications',
    icon: BriefcaseBusiness,
    blurb: 'Track every application: each bank’s status, dates, posting and notes.',
  },
  {
    id: 'books',
    label: 'Books',
    icon: BookMarked,
    blurb: 'Your book library is empty.',
  },
]

// The id of the phone's closed menu bar's right end, where a page can put one control of its own
// (Home's practice streak).
export const TOP_BAR_END = 'top-bar-end'
