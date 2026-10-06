import {
  ArrowsLeftRightIcon,
  ArrowsMergeIcon,
  ArrowsSplitIcon,
  BriefcaseIcon,
  CalculatorIcon,
  FileTextIcon,
  GavelIcon,
  HourglassMediumIcon,
  NotebookIcon,
  ShieldWarningIcon,
} from '@phosphor-icons/react'
import { lessons, type Section } from '../lessons'

// Red Book: Mergers & Acquisitions Questions (pp. 72–89)
export const MA: Section[] = [
  {
    id: 'ma-concepts',
    title: 'M&A Concepts',
    color: '#2b3d8f',
    lessons: lessons('ma-c', [
      [
        'M&A Fundamentals & Deal Rationale',
        "We'll cover the types of deals, why companies buy other companies, and why so many deals fail to create value.",
        BriefcaseIcon,
      ],
      [
        'The Sale Process',
        "We'll walk through auctions and negotiated sales, from the teaser and CIM to the LOI, no-shops, and MACs.",
        GavelIcon,
      ],
      [
        'Hostile Takeovers & Defenses',
        "We'll discuss how hostile bids are pursued and the preventive and active defenses targets use to block them.",
        ShieldWarningIcon,
      ],
      [
        'Divestitures, Spin-Offs & Carve-Outs',
        "We'll compare the ways companies separate a business and the filings that come with each.",
        ArrowsSplitIcon,
      ],
    ]),
  },
  {
    id: 'ma-accretion',
    title: 'Accretion/Dilution Modeling',
    color: '#2b3d8f',
    lessons: lessons('ma-ad', [
      [
        'Walk Me Through a Merger Model',
        "We'll build a simple accretion/dilution analysis, from offer value and control premium to pro forma EPS.",
        CalculatorIcon,
      ],
      [
        'Cash vs. Stock Consideration',
        "We'll discuss how the financing mix changes a deal, how exchange ratios work, and what each side prefers.",
        ArrowsLeftRightIcon,
      ],
      [
        'Purchase Accounting & Deal Adjustments',
        "We'll cover the balance sheet and income statement adjustments in a merger model, goodwill, and deal fees.",
        NotebookIcon,
      ],
      [
        'Synergies & Fairness Opinions',
        "We'll weigh revenue vs. cost synergies, how premiums are justified, and what a fairness opinion is for.",
        ArrowsMergeIcon,
      ],
      [
        'Taxes in M&A',
        "We'll look at what happens to a target's NOLs and why deals create deferred tax liabilities.",
        FileTextIcon,
      ],
      [
        'Earnouts, Seller Notes & WC Pegs',
        "We'll cover tools that bridge valuation gaps — earnouts, seller notes, and working capital pegs — and how to model them.",
        HourglassMediumIcon,
      ],
    ]),
  },
]
