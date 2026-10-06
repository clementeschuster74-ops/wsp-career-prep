import {
  FileText,
  BookOpen,
  Users,
  GraduationCap,
  LibraryBig,
  MessageCircleQuestion,
  MessagesSquare,
  type LucideIcon,
} from 'lucide-react'

// Top-level sections: the questions themselves, mock interviews (perform, no help), study sessions
// (work through a topic with a coach who helps), then the report card (how ready all that adds up
// to, and what to do next).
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

export const PAGES: { id: Page; label: string; icon: LucideIcon; blurb: string }[] = [
  {
    id: 'question-bank',
    label: 'Question Bank',
    icon: LibraryBig,
    blurb: 'Browse and study technical interview questions and answers by topic.',
  },
  {
    id: 'mock-interviews',
    label: 'Interview Coach',
    // Two speech bubbles: a back-and-forth Q&A with an interviewer
    icon: MessagesSquare,
    blurb: 'Practice full interviews under realistic conditions, with feedback at the end.',
  },
  {
    id: 'coaching',
    label: 'Study Sessions',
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
    blurb: 'Read your preparation guides and discuss them with Coach.',
  },
]
