// A short, standard name for a program, for tables: "Summer Analyst · FIG · London". The raw title
// ("Banking, Investment Banking - Financial Institution Group (FIG), Summer Analyst, London,
// United Kingdom 2027") stays the link's title and accessible name. Display only, nothing stored.
// Every word comes from the title: the role, one group and the cities are found in it, never
// guessed. The year (the tabs already say it), the country, the firm and "Investment Banking" (this
// whole app is about it) are dropped. A title with no recognizable role is shown as written,
// minus the year.

// The role, most specific first. A title gives one.
const ROLES: [RegExp, string | null][] = [
  [/off[- ]?cycle (?:\w+ )?intern/i, 'Off-cycle Intern'],
  [/off[- ]?cycle (?:\w+ )?analyst/i, 'Off-cycle Analyst'],
  [/off[- ]?cycle/i, 'Off-cycle'],
  [/spring (?:insight )?(?:week|program(?:me)?)|insight (?:day|week|program(?:me)?)s?/i, null],
  [/summer associate/i, 'Summer Associate'],
  [/summer (?:financial )?analyst/i, 'Summer Analyst'],
  [/full[- ]?time analyst/i, 'Full-Time Analyst'],
  [/new analyst/i, 'New Analyst'],
  [/financial analyst/i, 'Financial Analyst'],
  [/summer intern(?:ship)?/i, 'Summer Internship'],
  [/\bintern(?:ship)?\b/i, 'Internship'],
]

// The group, one per title, the first listed that the title mentions.
const GROUPS: [RegExp, string][] = [
  [/financial institutions? group|\bfig\b/i, 'FIG'],
  [/healthcare/i, 'Healthcare'],
  [/real estate, lodging & leisure/i, 'Real Estate, Lodging & Leisure'],
  [/real estate/i, 'Real Estate'],
  [/power, utilities & renewables/i, 'Power, Utilities & Renewables'],
  [/consumer retail/i, 'Consumer Retail'],
  [/\benergy\b/i, 'Energy'],
  [/\bm&a\b/i, 'M&A'],
  [/equity capital markets|\becm\b/i, 'ECM'],
  [/debt capital markets|\bdcm\b/i, 'DCM'],
  [/\btmt\b|technology, media (?:&|and) telecom/i, 'TMT'],
  [/restructuring/i, 'Restructuring'],
  [/capital solutions/i, 'Capital Solutions'],
  [/capital markets(?! strats)/i, 'Capital Markets'],
  [/latin america group/i, 'Latin America'],
  [/equity research/i, 'Equity Research'],
  [/quantitative strats/i, 'Quantitative Strats'],
  [/sales (?:&|and) trading/i, 'Sales & Trading'],
  [/global markets/i, 'Global Markets'],
]

const CITIES = [
  'London, New York, Hong Kong, Singapore, Tokyo, Frankfurt, Munich, Paris, Milan, Madrid, Amsterdam, Zurich, Geneva, Stockholm, Copenhagen, Oslo, Helsinki, Dublin, Edinburgh, Manchester, Birmingham, Luxembourg, Brussels, Vienna, Warsaw, Lisbon, Istanbul',
  'Dubai, Abu Dhabi, Doha, Riyadh, Tel Aviv, Johannesburg, Cape Town, Lagos, Nairobi, Mumbai, Bengaluru, Seoul, Taipei, Shanghai, Beijing, Sydney, Melbourne, Jakarta, Kuala Lumpur, Bangkok',
  'Boston, Chicago, San Francisco, Los Angeles, Houston, Dallas, Atlanta, Charlotte, Minneapolis, Washington, Miami, Denver, Philadelphia, Seattle, Austin, Menlo Park, Palo Alto, Salt Lake City, Toronto, Sao Paulo, Mexico City, Santiago',
]
  .join(', ')
  .split(', ')
// What each city is called, by its lowercase spelling in a title.
const NAMED = new Map([
  ...CITIES.map((c) => [c.toLowerCase(), c] as const),
  ['ny', 'New York'],
  ['sf', 'San Francisco'],
])
// Longest first, so "New York City" is New York and never New alone.
const CITY = new RegExp(
  `\\b(${[...CITIES, 'NY', 'SF'].sort((a, b) => b.length - a.length).join('|')})\\b`,
  'gi',
)

function titled(text: string) {
  return text.replace(/\b[a-z]/g, (c) => c.toUpperCase())
}

export function programName(title: string): string {
  const plain = title
    .replace(/\(?\bclass of\s*20\d\d\)?/gi, ' ')
    .replace(/\b20\d\d\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
  let role = ''
  for (const [re, label] of ROLES) {
    const m = re.exec(plain)
    if (m) {
      role = label ?? titled(m[0])
      break
    }
  }
  if (!role) return plain.replace(/^[\s|,;:–—-]+|[\s|,;:–—-]+$/g, '') || title.trim()
  const group = GROUPS.find(([re]) => re.test(plain))?.[1]
  const cities = new Set([...plain.matchAll(CITY)].map((m) => NAMED.get(m[1].toLowerCase())!))
  return [role, group, [...cities].join(' / ')].filter(Boolean).join(' · ')
}
