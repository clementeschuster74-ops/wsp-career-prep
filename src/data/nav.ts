import {
  FileText,
  BookOpen,
  Users,
  GraduationCap,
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
    id: 'report-card',
    label: 'Report Card',
    icon: GraduationCap,
    blurb:
      'See how ready you are for your interviews, where you’re strong and weak, and what to do next.',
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
