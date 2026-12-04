import { lessons, type Section } from '../lessons'

// Red Book: Accounting Questions (pp. 12–43)
export const ACCOUNTING: Section[] = [
  {
    id: 'acc-statements',
    title: 'Financial Statements & Accrual Concepts',
    color: '#0c8fc7',
    lessons: lessons('acc-fs', [
      [
        'The Three Financial Statements',
        "We'll walk through the income statement, balance sheet, and cash flow statement, and how the three connect.",
        'Files',
      ],
      [
        'Accrual Accounting Principles',
        "We'll cover revenue recognition, the matching principle, and when costs are capitalized versus expensed.",
        'CalendarDots',
      ],
      [
        'Depreciation, Capex & Intangibles',
        "We'll trace how depreciation flows through the statements, growth vs. maintenance capex, and where goodwill comes from.",
        'Factory',
      ],
      [
        'Working Capital Line Items',
        "We'll dig into A/R, deferred revenue, A/P, and inventory, and why each one moves cash the way it does.",
        'ArrowsClockwise',
      ],
      [
        'Equity, Dividends & EPS',
        "We'll cover retained earnings, what a dividend does to the three statements, and how EPS is calculated.",
        'Coins',
      ],
    ]),
  },
  {
    id: 'acc-analysis',
    title: 'Financial Statement Analysis',
    color: '#0c8fc7',
    lessons: lessons('acc-fsa', [
      [
        'Margins, EBITDA & Non-Recurring Items',
        "We'll discuss the key profitability margins, whether EBITDA is a good cash proxy, and how to treat one-time items.",
        'Receipt',
      ],
      [
        'Working Capital Analysis & Forecasting',
        "We'll look at what working capital says about a business, the cash conversion cycle, and how to forecast it.",
        'ChartLineUp',
      ],
      [
        'Returns & Efficiency Ratios',
        "We'll work through ROA, ROE, ROIC, and turnover ratios — what each measures and where each falls short.",
        'Percent',
      ],
      [
        'Liquidity & Credit Ratios',
        "We'll cover the current and quick ratios, coverage ratios like DSCR and FCCR, and how a profitable firm can still go bankrupt.",
        'Drop',
      ],
    ]),
  },
  {
    id: 'acc-advanced',
    title: 'Advanced Accounting',
    color: '#0c8fc7',
    lessons: lessons('acc-adv', [
      [
        'Taxes: DTLs, DTAs & NOLs',
        "We'll unpack effective vs. marginal tax rates, deferred tax assets and liabilities, and how NOLs work.",
        'Bank',
      ],
      [
        'Write-Downs, Leases & Investments',
        "We'll walk through write-downs, finance and operating leases, restricted cash, and intercompany investments.",
        'TrendDown',
      ],
      [
        'PIK Interest, OID & Share Count',
        "We'll cover PIK interest, original issue discount, model circularities, and forecasting the diluted share count.",
        'Stack',
      ],
    ]),
  },
]
