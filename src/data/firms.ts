// The banks the application tracker lists, in four tiers, names only, A to Z in each. Bulge
// Bracket, Elite Boutique and Middle Market follow Trackr's US finance tracker (the-trackr.com,
// Summer Analyst 2028), which files every other investment bank under Middle Market; Wall Street
// Prep's own lists (wallstreetprep.com/knowledge) and Mergers & Inquisitions' tiers settled the
// edge cases. The owner's calls win over all of them: Raine Group and LionTree are elite
// boutiques, Rothschild & Co and FT Partners are not, and Regionals (the investment banks of
// regional commercial banks and smaller regional firms) is a tier Trackr lacks. KeyBanc Capital
// Markets stays Middle Market, where Wall Street Prep lists it, and foreign universal banks sit
// there too, as on Trackr. Left out: firms since merged away (Credit Suisse, Greenhill, Cowen). A
// listed name is never renamed: saved applications refer to it.
export const FIRM_GROUPS = [
  {
    id: 'bulge-bracket',
    label: 'Bulge Bracket',
    firms: [
      'Bank of America',
      'Barclays',
      'Citi',
      'Deutsche Bank',
      'Goldman Sachs',
      'J.P. Morgan',
      'Morgan Stanley',
      'UBS',
    ],
  },
  {
    id: 'elite-boutique',
    label: 'Elite Boutique',
    firms: [
      'Ardea Partners',
      'Centerview Partners',
      'Evercore',
      'Lazard',
      'LionTree',
      'M. Klein and Company',
      'Moelis & Company',
      'Perella Weinberg Partners',
      'PJT Partners',
      'Qatalyst Partners',
      'Raine Group',
    ],
  },
  {
    id: 'middle-market',
    label: 'Middle Market',
    firms: [
      'Allen & Company',
      'Baird',
      'BMO Capital Markets',
      'BNP Paribas',
      'Canaccord Genuity',
      'Cantor Fitzgerald',
      'CIBC Capital Markets',
      'Crédit Agricole CIB',
      'Ducera Partners',
      'Eastdil Secured',
      'FT Partners',
      'Guggenheim Securities',
      'Harris Williams',
      'Houlihan Lokey',
      'HSBC',
      'ING',
      'Jefferies',
      'KeyBanc Capital Markets',
      'Leerink Partners',
      'Lincoln International',
      'Macquarie',
      'Mizuho',
      'MUFG',
      'Natixis',
      'Needham & Company',
      'Nomura',
      'Oppenheimer & Co.',
      'Piper Sandler',
      'Raymond James',
      'RBC Capital Markets',
      'Rothschild & Co',
      'Santander',
      'Scotiabank',
      'SMBC',
      'Société Générale',
      'Solomon Partners',
      'Stephens',
      'Stifel',
      'Stout',
      'TD Securities',
      'Union Square Advisors',
      'Wells Fargo',
      'William Blair',
    ],
  },
  {
    id: 'regional',
    label: 'Regionals',
    firms: [
      'B. Riley Securities',
      'Brown Gibbons Lang & Company',
      'Capital One',
      'Citizens',
      'D.A. Davidson',
      'Fifth Third Securities',
      'Huntington Capital Markets',
      'Mesirow',
      'PNC Capital Markets',
      'Regions Securities',
      'Texas Capital',
      'Truist Securities',
      'Wedbush Securities',
      'Ziegler',
    ],
  },
] as const

export type FirmGroupId = (typeof FIRM_GROUPS)[number]['id']

// A firm's name as typed and as listed match when only case, spacing and punctuation differ
// ("JP Morgan" is J.P. Morgan, "Moelis and Company" is Moelis & Company).
export const firmKey = (name: string) =>
  name
    .normalize('NFKD')
    .toLowerCase()
    .replace(/&/g, 'and')
    .replace(/[^a-z0-9]/g, '')

const GROUP_OF = new Map(
  FIRM_GROUPS.flatMap((g) => g.firms.map((f) => [firmKey(f), { group: g.id, name: f }] as const)),
)
// The listed firm a name is, or null for one of the student's own.
export const listedFirm = (name: string) => GROUP_OF.get(firmKey(name)) ?? null
