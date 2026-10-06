import {
  BriefcaseIcon,
  ClockIcon,
  CompassIcon,
  HandshakeIcon,
  ShieldCheckIcon,
  TrophyIcon,
  UserIcon,
  WarningCircleIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Not a Red Book chapter. Sessions talk through how to frame an answer and why it works, rather
// than rehearsing a script.
export const BEHAVIORAL: Section[] = [
  {
    id: 'bh-story',
    title: 'Your Story',
    color: '#e0a21b',
    lessons: lessons('bh-s', [
      [
        'Walk Me Through Your Resume',
        "We'll shape your background into a two-minute story that ends with why you're in this interview.",
        UserIcon,
      ],
      [
        'Why This Role, Why This Firm',
        "We'll connect your reasons to what the job actually involves and what sets this firm apart.",
        BriefcaseIcon,
      ],
      [
        'Strengths, Weaknesses & Accomplishments',
        "We'll pick examples that back up your claims and frame a weakness honestly without sinking yourself.",
        TrophyIcon,
      ],
    ]),
  },
  {
    id: 'bh-judgment',
    title: 'Practical Judgment',
    color: '#e0a21b',
    lessons: lessons('bh-j', [
      [
        'Competing Deadlines',
        "We'll work through what you'd do when two senior people need something from you by the same time.",
        ClockIcon,
      ],
      [
        'Catching & Owning Mistakes',
        "We'll discuss what to do when you find an error in something already sent to a client.",
        WarningCircleIcon,
      ],
      [
        'Teamwork & Difficult Colleagues',
        "We'll frame stories about disagreement and conflict so they show judgment, not blame.",
        HandshakeIcon,
      ],
      [
        'Ethical Gray Areas',
        "We'll talk through situations with no clean answer, like confidential information or a request that feels off.",
        ShieldCheckIcon,
      ],
      [
        'Questions to Ask Your Interviewer',
        "We'll figure out what's worth asking at the end, and what your questions say about you.",
        CompassIcon,
      ],
    ]),
  },
]
