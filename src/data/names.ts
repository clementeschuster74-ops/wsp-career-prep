// The topic and role names on their own, apart from the curriculum's lessons and their icons
// (./curriculum, which re-exports these): the log-in and the saved-progress store need the names
// before the rest of the app has loaded.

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
