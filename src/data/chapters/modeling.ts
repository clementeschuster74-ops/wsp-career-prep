import {
  ArrowsClockwiseIcon,
  BugIcon,
  CheckSquareIcon,
  GridFourIcon,
  LinkIcon,
  MagnifyingGlassIcon,
  SlidersHorizontalIcon,
  TreeStructureIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Not a Red Book chapter: how models are built and the Excel reasoning behind them. Timed modeling
// tests are left to Mock Interviews.
export const MODELING: Section[] = [
  {
    id: 'fm-three-statement',
    title: 'Three-Statement Modeling',
    color: '#5b7cfa',
    lessons: lessons('fm-3s', [
      [
        'Linking the Three Statements',
        "We'll trace how each line flows between the statements and why the balance sheet has to balance.",
        LinkIcon,
      ],
      [
        'Forecast Drivers & Assumptions',
        "We'll pick drivers for revenue, margins, and working capital, and discuss what makes an assumption defensible.",
        TreeStructureIcon,
      ],
      [
        'Circular References & Interest',
        "We'll see why interest on average debt creates a circularity and the ways models handle it.",
        ArrowsClockwiseIcon,
      ],
      [
        'Why the Balance Sheet Doesn’t Balance',
        "We'll work through the usual culprits and how you'd track down an imbalance in someone else's model.",
        BugIcon,
      ],
    ]),
  },
  {
    id: 'fm-excel',
    title: 'Excel Logic',
    color: '#5b7cfa',
    lessons: lessons('fm-x', [
      [
        'Lookups & References',
        "We'll compare VLOOKUP, INDEX/MATCH, and XLOOKUP, and when relative vs. absolute references matter.",
        MagnifyingGlassIcon,
      ],
      [
        'Sensitivity Tables & Scenarios',
        "We'll set up data tables and scenario toggles, and decide which inputs are worth flexing.",
        SlidersHorizontalIcon,
      ],
      [
        'Model Structure & Formatting',
        "We'll cover separating inputs from calculations, color conventions, and keeping a model easy to audit.",
        GridFourIcon,
      ],
      [
        'Error Checks & Auditing',
        "We'll build checks that catch mistakes early and talk through how you'd review a model you didn't build.",
        CheckSquareIcon,
      ],
    ]),
  },
]
