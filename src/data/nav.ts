import {
  FileText,
  BookOpen,
  Users,
  ChartColumnIncreasing,
  LibraryBig,
  MessageCircleQuestion,
  type LucideIcon,
} from 'lucide-react'

// Study, open coaching and realistic mock interviews are modes of one AI workspace.
export type Page =
  | 'question-bank'
  | 'coaching'
  | 'mock-interviews'
  | 'report-card'
  | 'resume-builder'
  | 'coach'
  | 'books'
  | 'practice-tools'
  | 'paper-lbo'
  | 'networking'

export const AI_MODES: { id: Page; label: string }[] = [
  { id: 'coaching', label: 'Study' },
  { id: 'coach', label: 'Ask Coach' },
  { id: 'mock-interviews', label: 'Mock Interview' },
]
export const isAIMode = (page: Page) => AI_MODES.some((mode) => mode.id === page)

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
    icon: Users,
    blurb: 'Manage contacts, firms, and follow-ups.',
  },
  {
    id: 'books',
    label: 'Books',
    icon: BookOpen,
    blurb: 'Your book library is empty.',
  },
]
