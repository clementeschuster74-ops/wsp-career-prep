import {
  ChartBarIcon,
  CompassIcon,
  FlowArrowIcon,
  HandshakeIcon,
  InfinityIcon,
  MoneyIcon,
  PercentIcon,
  ScalesIcon,
  SlidersHorizontalIcon,
  UsersThreeIcon,
  WarningIcon,
  WaveformIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Red Book: Valuation Questions (pp. 44–71). Equity value vs. enterprise value and capital
// allocation live in the EV chapter; the open-ended valuation questions in Brainteasers.
export const VALUATION: Section[] = [
  {
    id: 'val-theory',
    title: 'Valuation Fundamentals',
    color: '#1daaa4',
    lessons: lessons('val-cft', [
      [
        'Valuation Approaches',
        "We'll compare intrinsic and relative valuation, when to use each method, and how private companies differ.",
        CompassIcon,
      ],
      [
        'Free Cash Flow',
        "We'll define free cash flow, what it's meant to capture, and why some items are left out of it.",
        MoneyIcon,
      ],
      [
        'CAGR vs. IRR',
        "We'll separate CAGR from IRR, and see what each one captures that the other misses.",
        PercentIcon,
      ],
    ]),
  },
  {
    id: 'val-intrinsic',
    title: 'Intrinsic Valuation',
    color: '#1daaa4',
    lessons: lessons('val-dcf', [
      [
        'Walk Me Through a DCF',
        "We'll go step by step through an unlevered DCF, from projecting free cash flow to arriving at implied value.",
        FlowArrowIcon,
      ],
      [
        'WACC & the Cost of Capital',
        "We'll build WACC from the cost of equity and after-tax cost of debt, and see how rates affect valuation.",
        ScalesIcon,
      ],
      [
        'Beta & Risk',
        "We'll cover systematic vs. unsystematic risk, industry vs. regression betas, and how to unlever and relever beta.",
        WaveformIcon,
      ],
      [
        'Terminal Value',
        "We'll compare the perpetuity growth and exit multiple approaches and how to sanity-check the result.",
        InfinityIcon,
      ],
      [
        'Diluted Shares & DCF Adjustments',
        "We'll handle options, restricted stock, and convertibles in the share count, plus leases and tax rate changes.",
        UsersThreeIcon,
      ],
      [
        'When a DCF Breaks Down & the DDM',
        "We'll discuss when a DCF is the wrong tool, like early-stage startups, and how the dividend discount model differs.",
        WarningIcon,
      ],
    ]),
  },
  {
    id: 'val-relative',
    title: 'Relative Valuation',
    color: '#1daaa4',
    lessons: lessons('val-rel', [
      [
        'Trading Comps',
        "We'll cover building a peer group, the pros and cons of trading comps, and why multiples differ across companies.",
        ChartBarIcon,
      ],
      [
        'Transaction Comps',
        "We'll discuss what precedent deals tell you that trading comps can't, and the questions to ask about each deal.",
        HandshakeIcon,
      ],
      [
        'Choosing the Right Multiple',
        "We'll match numerators to denominators, compare P/E, PEG, and P/B, and decide when revenue beats EBITDA.",
        SlidersHorizontalIcon,
      ],
    ]),
  },
]
