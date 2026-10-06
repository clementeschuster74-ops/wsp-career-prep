import {
  BarbellIcon,
  ChartLineUpIcon,
  CoinVerticalIcon,
  GaugeIcon,
  GearIcon,
  SignOutIcon,
  TargetIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Red Book: Leveraged Buyout Questions (pp. 90–110). The LBO modeling tests (p. 110) are left
// to Mock Interviews.
export const LBO: Section[] = [
  {
    id: 'lbo-investing',
    title: 'Private Equity Investing',
    color: '#ee6d2c',
    lessons: lessons('lbo-pe', [
      [
        'LBO Fundamentals',
        "We'll establish what an LBO is, why sponsors use debt, and the main levers that drive returns.",
        BarbellIcon,
      ],
      [
        'What Makes a Good LBO Candidate',
        "We'll discuss the traits of an attractive target and the diligence questions a sponsor asks before investing.",
        TargetIcon,
      ],
      [
        'Debt Capacity',
        "We'll cover how much debt a business can support, how that ties to purchase price, and how the debt is structured.",
        GaugeIcon,
      ],
      [
        'Exits & Value Creation',
        "We'll compare exit routes and how sponsors create value — EBITDA growth, debt paydown, multiples, and add-ons.",
        SignOutIcon,
      ],
      [
        'PE Fund Economics',
        "We'll break down 2 and 20, distribution waterfalls, clawbacks, and rollover equity.",
        CoinVerticalIcon,
      ],
    ]),
  },
  {
    id: 'lbo-modeling',
    title: 'LBO Modeling',
    color: '#ee6d2c',
    lessons: lessons('lbo-m', [
      [
        'Building an LBO Model',
        "We'll walk through the mechanics of an LBO model, from sources & uses to the debt schedule and cash sweep.",
        GearIcon,
      ],
      [
        'IRR, MoM & Returns Analysis',
        "We'll calculate IRR and MoM, see why you need both, and discuss the sensitivities that matter most.",
        ChartLineUpIcon,
      ],
    ]),
  },
]
