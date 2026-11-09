import {
  BriefcaseBusiness,
  FileText,
  BookMarked,
  UsersRound,
  House,
  LibraryBig,
  MessageCircleQuestion,
  // Route, (Path's icon, with Path below)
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

export const PAGES: { id: Page; label: string; icon: LucideIcon }[] = [
  {
    id: 'report-card',
    label: 'Home',
    icon: House,
  },
  // Path is hidden for now (its page still opens at its URL); uncomment it and its icon to show it.
  // {
  //   id: 'path',
  //   label: 'Path',
  //   icon: Route,
  // },
  {
    id: 'question-bank',
    label: 'Questions',
    icon: LibraryBig,
  },
  {
    id: 'coaching',
    label: 'AI Coach',
    icon: MessageCircleQuestion,
  },
  {
    id: 'resume-builder',
    label: 'Resume Builder',
    icon: FileText,
  },
  {
    id: 'networking',
    label: 'Networking',
    icon: UsersRound,
  },
  {
    id: 'applications',
    label: 'Applications',
    icon: BriefcaseBusiness,
  },
  {
    id: 'books',
    label: 'Books',
    icon: BookMarked,
  },
]

// The id of the phone's closed menu bar's right end, where a page can put one control of its own
// (Home's practice streak).
export const TOP_BAR_END = 'top-bar-end'
