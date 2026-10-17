// Static fake data. No backend: every screen reads from here.
// Coaching sessions are built from the WSP Red Book (docs/coaching-outline.md).
import { ACCOUNTING } from './chapters/accounting'
import { BEHAVIORAL } from './chapters/behavioral'
import { BRAINTEASERS } from './chapters/brainteasers'
import { CAPITAL_MARKETS } from './chapters/capital-markets'
import { EV } from './chapters/ev'
import { INDUSTRY } from './chapters/industry'
import { LBO } from './chapters/lbo'
import { MA } from './chapters/ma'
import { MODELING } from './chapters/modeling'
import { VALUATION } from './chapters/valuation'
import type { Section } from './lessons'

export { type Lesson, type LessonStatus, type Section } from './lessons'

// Interview topics, shared with the Question Bank. Most follow the Red Book's technical chapters;
// Financial Modeling, Brainteasers, and Behavioral don't come from it.
export const CHAPTERS = [
  'Accounting',
  'EV / Equity Value / Capital Structure',
  'Valuation',
  'M&A',
  'LBO / Sponsors',
  'Financial Modeling / Excel Logic',
  'Corporate Finance / Markets',
  'Brainteasers',
  'Industry / Deal Judgment',
  'Behavioral / Practical Judgment',
] as const
export type Chapter = (typeof CHAPTERS)[number]

// Short labels for the sidebar's filter button.
export const CHAPTER_SHORT: Record<Chapter, string> = {
  Accounting: 'Accounting',
  'EV / Equity Value / Capital Structure': 'EV & Cap Structure',
  Valuation: 'Valuation',
  'M&A': 'M&A',
  'LBO / Sponsors': 'LBOs',
  'Financial Modeling / Excel Logic': 'Modeling',
  'Corporate Finance / Markets': 'Corp Fin',
  Brainteasers: 'Brainteasers',
  'Industry / Deal Judgment': 'Industry',
  'Behavioral / Practical Judgment': 'Behavioral',
}

export const CURRICULA: Record<Chapter, Section[]> = {
  Accounting: ACCOUNTING,
  'EV / Equity Value / Capital Structure': EV,
  Valuation: VALUATION,
  'M&A': MA,
  'LBO / Sponsors': LBO,
  'Financial Modeling / Excel Logic': MODELING,
  'Corporate Finance / Markets': CAPITAL_MARKETS,
  Brainteasers: BRAINTEASERS,
  'Industry / Deal Judgment': INDUSTRY,
  'Behavioral / Practical Judgment': BEHAVIORAL,
}

// Card icon fill color by row (section position), the same in every chapter. Outlines stay dark.
export const ICON_FILLS = [
  '#87d9ff', // light blue
  '#73ffab', // mint
  '#c79fff', // violet
  '#ff9f9f', // salmon
  '#9fbdff', // periwinkle
  '#ffc288', // peach
  '#b6c7dc', // blue-grey
  '#f5a3c7', // pink
]

// Roles a student can prepare for, and how much each chapter matters for that role. The Red Book
// chapters come from its "Prioritize Based on the Specific Role" table (p. 10): a full Harvey ball
// is high, a half or three-quarter ball is medium, a quarter or empty ball is low. EV follows
// Valuation, and Corporate Finance / Markets follows Capital Markets. Modeling, Brainteasers, and
// Behavioral aren't in the table, so those are our own estimates. Industry questions depend on
// the group rather than the role.
export const ROLES = [
  'Investment Banking',
  'Private Equity',
  'Restructuring',
  'Hedge Fund / Equity Research',
  'Corporate FP&A',
  'Sales & Trading',
] as const
export type Role = (typeof ROLES)[number]

export type Priority = 'high' | 'medium' | 'low' | 'varies'

type RoleChapter = Exclude<Chapter, 'Industry / Deal Judgment'>
const P: Record<Role, Record<RoleChapter, Priority>> = {
  'Investment Banking': {
    Accounting: 'high',
    'EV / Equity Value / Capital Structure': 'high',
    Valuation: 'high',
    'M&A': 'high',
    'LBO / Sponsors': 'medium',
    'Financial Modeling / Excel Logic': 'high',
    'Corporate Finance / Markets': 'high',
    Brainteasers: 'low',
    'Behavioral / Practical Judgment': 'high',
  },
  'Private Equity': {
    Accounting: 'high',
    'EV / Equity Value / Capital Structure': 'high',
    Valuation: 'high',
    'M&A': 'medium',
    'LBO / Sponsors': 'high',
    'Financial Modeling / Excel Logic': 'high',
    'Corporate Finance / Markets': 'high',
    Brainteasers: 'low',
    'Behavioral / Practical Judgment': 'high',
  },
  Restructuring: {
    Accounting: 'high',
    'EV / Equity Value / Capital Structure': 'high',
    Valuation: 'high',
    'M&A': 'medium',
    'LBO / Sponsors': 'medium',
    'Financial Modeling / Excel Logic': 'high',
    'Corporate Finance / Markets': 'high',
    Brainteasers: 'low',
    'Behavioral / Practical Judgment': 'high',
  },
  'Hedge Fund / Equity Research': {
    Accounting: 'high',
    'EV / Equity Value / Capital Structure': 'high',
    Valuation: 'high',
    'M&A': 'medium',
    'LBO / Sponsors': 'low',
    'Financial Modeling / Excel Logic': 'medium',
    'Corporate Finance / Markets': 'high',
    Brainteasers: 'medium',
    'Behavioral / Practical Judgment': 'high',
  },
  'Corporate FP&A': {
    Accounting: 'high',
    'EV / Equity Value / Capital Structure': 'medium',
    Valuation: 'medium',
    'M&A': 'low',
    'LBO / Sponsors': 'low',
    'Financial Modeling / Excel Logic': 'high',
    'Corporate Finance / Markets': 'low',
    Brainteasers: 'low',
    'Behavioral / Practical Judgment': 'high',
  },
  'Sales & Trading': {
    Accounting: 'medium',
    'EV / Equity Value / Capital Structure': 'medium',
    Valuation: 'medium',
    'M&A': 'low',
    'LBO / Sponsors': 'low',
    'Financial Modeling / Excel Logic': 'low',
    'Corporate Finance / Markets': 'high',
    Brainteasers: 'high',
    'Behavioral / Practical Judgment': 'high',
  },
}

export const priorityFor = (role: Role, chapter: Chapter): Priority =>
  chapter === 'Industry / Deal Judgment' ? 'varies' : P[role][chapter]

// Topics in order of how much they matter for a role (core first), otherwise in their usual order.
const RANK: Record<Priority, number> = { high: 0, medium: 1, low: 2, varies: 3 }
export const chaptersFor = (role: Role) =>
  [...CHAPTERS].sort((a, b) => RANK[priorityFor(role, a)] - RANK[priorityFor(role, b)])

// Behavioral questions count toward a role's Behavioral readiness (data/behavioral), so Technical
// readiness is measured on the other topics only.
export const BEHAVIORAL_CHAPTER: Chapter = 'Behavioral / Practical Judgment'
export const technicalChaptersFor = (role: Role): Chapter[] =>
  chaptersFor(role).filter((c) => c !== BEHAVIORAL_CHAPTER)
