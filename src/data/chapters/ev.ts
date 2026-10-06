import {
  BridgeIcon,
  BuildingsIcon,
  ChartPieIcon,
  CoinsIcon,
  EqualsIcon,
  ScalesIcon,
  StackIcon,
  UsersThreeIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Red Book: Equity Value vs. Enterprise Value and Capital Allocation (Valuation, pp. 44–51), plus
// debt seniority from Capital Markets (p. 111).
export const EV: Section[] = [
  {
    id: 'ev-bridge',
    title: 'Enterprise Value & Equity Value',
    color: '#1daaa4',
    lessons: lessons('ev-b', [
      [
        'Equity Value vs. Enterprise Value',
        "We'll build the bridge from enterprise value to equity value — diluted shares, net debt, and minority interest.",
        BuildingsIcon,
      ],
      [
        'Net Debt & Non-Operating Assets',
        "We'll decide what counts as debt and cash, and how investments, leases, and pensions move the bridge.",
        BridgeIcon,
      ],
      [
        'Diluted Shares & the Treasury Stock Method',
        "We'll count options, RSUs, and convertibles, and see why only in-the-money securities dilute.",
        UsersThreeIcon,
      ],
      [
        'What Changes EV and What Doesn’t',
        "We'll test the bridge with what-ifs: raising debt, issuing shares, paying a dividend, or buying back stock.",
        EqualsIcon,
      ],
    ]),
  },
  {
    id: 'ev-capital-structure',
    title: 'Capital Structure',
    color: '#1daaa4',
    lessons: lessons('ev-cs', [
      [
        'Debt vs. Equity Financing',
        "We'll weigh the cost, tax shield, and flexibility of debt against equity, and what an optimal mix looks like.",
        ScalesIcon,
      ],
      [
        'Seniority & the Capital Stack',
        "We'll order the stack from secured loans to common equity and see how seniority drives risk and return.",
        StackIcon,
      ],
      [
        'Capital Allocation',
        "We'll discuss when companies raise debt vs. equity, and when buybacks or dividends make more sense.",
        ChartPieIcon,
      ],
      [
        'Preferred Stock & Hybrid Securities',
        "We'll cover where preferred and convertible securities sit, and why a company would issue them.",
        CoinsIcon,
      ],
    ]),
  },
]
