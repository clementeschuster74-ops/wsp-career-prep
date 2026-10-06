import {
  ArrowFatDownIcon,
  ArrowsCounterClockwiseIcon,
  BankIcon,
  BellIcon,
  BridgeIcon,
  ChartLineIcon,
  ChartPieSliceIcon,
  CurrencyDollarIcon,
  DiamondIcon,
  FastForwardIcon,
  FileTextIcon,
  FunctionIcon,
  ListBulletsIcon,
  MegaphoneIcon,
  PackageIcon,
  RocketLaunchIcon,
  RulerIcon,
  ShapesIcon,
  SignatureIcon,
  StackIcon,
  StrategyIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Red Book: Capital Markets Questions (pp. 111–164). Current-events questions from General
// Market Knowledge (index levels, the next FOMC meeting) are left out on purpose.
export const CAPITAL_MARKETS: Section[] = [
  {
    id: 'cm-debt',
    title: 'Debt & Leveraged Finance',
    color: '#46c1e2',
    lessons: lessons('cm-d', [
      [
        'Bonds, Loans & Seniority',
        "We'll compare bonds and leveraged loans, investment grade vs. high yield, and where each tranche sits in the capital structure.",
        StackIcon,
      ],
      [
        'Coupons, Yields & Rates',
        "We'll cover how debt is priced, coupon vs. yield, fixed vs. floating rates, and bonds trading at a discount or premium.",
        CurrencyDollarIcon,
      ],
      [
        'Duration & Convexity',
        "We'll measure a bond's sensitivity to rates with Macaulay and modified duration, and what convexity adds.",
        RulerIcon,
      ],
      [
        'Revolvers, Amortization & Prepayment',
        "We'll discuss revolving credit facilities, amortization schedules, call features, and refinancing risk.",
        ArrowsCounterClockwiseIcon,
      ],
      [
        'Covenants',
        "We'll cover why lenders use covenants and the difference between maintenance and incurrence covenants.",
        SignatureIcon,
      ],
      [
        'Bridge Loans & Financing Commitments',
        "We'll walk through bridge loans, staple financing, commitment letters, and short-term funding like commercial paper.",
        BridgeIcon,
      ],
    ]),
  },
  {
    id: 'cm-equity',
    title: 'Equity Financing',
    color: '#46c1e2',
    lessons: lessons('cm-e', [
      [
        'Venture Capital Rounds & Growth Equity',
        "We'll trace a startup's funding rounds, pre- vs. post-money valuation, and how growth equity differs from VC.",
        RocketLaunchIcon,
      ],
      [
        'VC Terms',
        "We'll cover preferred stock, liquidation preferences, anti-dilution protection, and other key term sheet provisions.",
        FileTextIcon,
      ],
      [
        'IPOs & Underwriting',
        "We'll walk through the IPO process — underwriting syndicates, roadshows, the S-1, and lockup periods.",
        BellIcon,
      ],
      [
        'Other Equity Offerings',
        "We'll compare follow-on offerings, direct listings, SPACs, private placements, and PIPEs.",
        ShapesIcon,
      ],
    ]),
  },
  {
    id: 'cm-macro',
    title: 'General Market Knowledge',
    color: '#46c1e2',
    lessons: lessons('cm-m', [
      [
        'The Fed & Monetary Policy',
        "We'll cover how the Fed sets policy — the FOMC, the fed funds rate, open market operations, and QE.",
        BankIcon,
      ],
      [
        'Rates, the Yield Curve & Inflation',
        "We'll discuss what shapes the yield curve, what an inversion signals, and how inflation is measured and fought.",
        ChartLineIcon,
      ],
    ]),
  },
  {
    id: 'cm-hedge-funds',
    title: 'Hedge Fund Investing Strategies',
    color: '#46c1e2',
    lessons: lessons('cm-h', [
      [
        'Pitching a Stock',
        "We'll practice building a view on a company — its business model, growth, cash flows, and risks.",
        MegaphoneIcon,
      ],
      [
        'Hedge Fund Strategies',
        "We'll compare long/short, market neutral, merger arbitrage, activism, global macro, and momentum strategies.",
        StrategyIcon,
      ],
      [
        'Portfolio Theory & Performance',
        "We'll cover modern portfolio theory, the Sharpe ratio, diversification, and the efficient market hypothesis.",
        ChartPieSliceIcon,
      ],
      [
        'Shorting & Special Situations',
        "We'll walk through how a short sale works, index vs. alpha shorts, and why special situations get attention.",
        ArrowFatDownIcon,
      ],
      [
        'Value Investing',
        "We'll discuss margin of safety, economic moats, value traps, and how value investors handle volatility.",
        DiamondIcon,
      ],
    ]),
  },
  {
    id: 'cm-trading',
    title: 'Sales & Trading',
    color: '#46c1e2',
    lessons: lessons('cm-t', [
      [
        'Market Structure & Trading',
        "We'll cover what sales & trading does, how orders get routed, and the role of indices, ETFs, and regulation.",
        ListBulletsIcon,
      ],
      [
        'Options & the Greeks',
        "We'll work through calls and puts, what drives an option's premium, implied volatility, and the Greeks.",
        FunctionIcon,
      ],
      [
        'Forwards, Futures & Swaps',
        "We'll compare forwards and futures, how margin and clearing houses work, and what credit default swaps do.",
        FastForwardIcon,
      ],
      [
        'Securitized Products',
        "We'll explain securitization and how MBS, ABS, CDOs, and CLOs are built and differ.",
        PackageIcon,
      ],
    ]),
  },
]
