import {
  BankIcon,
  BriefcaseIcon,
  BroadcastIcon,
  BuildingOfficeIcon,
  CloudIcon,
  CrosshairIcon,
  FactoryIcon,
  FirstAidKitIcon,
  GasPumpIcon,
  HouseLineIcon,
  ScalesIcon,
  ShoppingCartIcon,
  StorefrontIcon,
  WrenchIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Red Book: Industry Specific Questions (pp. 165–259). One check per industry, in one row, then
// deal judgment: applying the technicals to a real business or deal.
export const INDUSTRY: Section[] = [
  {
    id: 'ind-coverage',
    title: 'Industry Coverage',
    color: '#9d3f8b',
    lessons: lessons('ind', [
      [
        'Technology, Media & Telecom',
        "We'll cover the metrics and valuation approaches that matter for tech, media, and telecom businesses.",
        BroadcastIcon,
      ],
      [
        'Software as a Service (SaaS)',
        "We'll discuss recurring revenue metrics like ARR, churn, and LTV/CAC, and how SaaS companies are valued.",
        CloudIcon,
      ],
      [
        'Financial Institutions (FIG)',
        "We'll look at why banks and insurers are valued differently and the metrics used to analyze them.",
        BankIcon,
      ],
      [
        'Healthcare',
        "We'll cover the healthcare subsectors, their key drivers and risks, and how they're valued.",
        FirstAidKitIcon,
      ],
      [
        'Consumer Products & Retail',
        "We'll discuss the operating metrics that drive consumer and retail businesses, like same-store sales.",
        ShoppingCartIcon,
      ],
      [
        'Financial Restructuring',
        "We'll walk through distressed situations, bankruptcy processes, and how restructuring advisors approach them.",
        WrenchIcon,
      ],
      [
        'Real Estate (REITs)',
        "We'll cover how REITs work and why metrics like FFO and AFFO replace net income.",
        BuildingOfficeIcon,
      ],
      [
        'Real Estate Private Equity',
        "We'll discuss how real estate PE investments are structured and how their returns are measured.",
        HouseLineIcon,
      ],
      [
        'Industrials',
        "We'll look at the cyclicality, backlog, and key operating metrics of industrial businesses.",
        FactoryIcon,
      ],
      [
        'Oil & Gas',
        "We'll cover the oil and gas value chain and the reserve-based metrics used to value energy companies.",
        GasPumpIcon,
      ],
    ]),
  },
  {
    id: 'ind-judgment',
    title: 'Deal Judgment',
    color: '#9d3f8b',
    lessons: lessons('ind-dj', [
      [
        'Would You Do This Deal?',
        "We'll pressure-test a real deal from the news: the strategic logic, the price paid, and what could go wrong.",
        ScalesIcon,
      ],
      [
        'Evaluating a Business Model',
        "We'll look at how a company makes money, what protects it from competitors, and which metrics show it.",
        StorefrontIcon,
      ],
      [
        'Pitching an Acquisition Target',
        "We'll pick a buyer and a target, and build the case for why the deal makes sense for both sides.",
        CrosshairIcon,
      ],
      [
        'Walking Through a Deal You Followed',
        "We'll prepare a deal you can discuss in depth, from rationale and valuation to how the market reacted.",
        BriefcaseIcon,
      ],
    ]),
  },
]
