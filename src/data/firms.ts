// The banks the application tracker lists before the student adds anything: the bulge brackets,
// the elite boutiques and the main middle-market banks, then better-known regional, international
// and specialist banks under More banks (folded at first). Names only, A to Z in each group; the
// first three groups follow Wall Street Prep's own lists (wallstreetprep.com/knowledge: bulge
// bracket, investment banking, middle-market banks), without firms since merged away (Credit
// Suisse, Greenhill); More banks adds other banks with US investment banking teams. A firm the
// student adds that isn't here goes under Your firms.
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
      'Centerview Partners',
      'Evercore',
      'Lazard',
      'Moelis & Company',
      'Perella Weinberg Partners',
      'PJT Partners',
      'Qatalyst Partners',
      'Rothschild & Co',
    ],
  },
  {
    id: 'middle-market',
    label: 'Middle Market',
    firms: [
      'Baird',
      'Harris Williams',
      'Houlihan Lokey',
      'Jefferies',
      'KeyBanc Capital Markets',
      'Lincoln International',
      'Piper Sandler',
      'Raymond James',
      'Stifel',
      'William Blair',
    ],
  },
  {
    id: 'more',
    label: 'More banks',
    firms: [
      'Allen & Company',
      'Ardea Partners',
      'B. Riley Securities',
      'BMO Capital Markets',
      'BNP Paribas',
      'Brown Gibbons Lang & Company',
      'Canaccord Genuity',
      'Cantor Fitzgerald',
      'CIBC Capital Markets',
      'Citizens',
      'Crédit Agricole CIB',
      'D.A. Davidson',
      'Ducera Partners',
      'Fifth Third Securities',
      'FT Partners',
      'Guggenheim Securities',
      'HSBC',
      'Huntington Capital Markets',
      'ING',
      'Leerink Partners',
      'LionTree',
      'M. Klein and Company',
      'Macquarie',
      'Mizuho',
      'MUFG',
      'Natixis',
      'Needham & Company',
      'Nomura',
      'Oppenheimer & Co.',
      'PNC Capital Markets',
      'Raine Group',
      'RBC Capital Markets',
      'Regions Securities',
      'Santander',
      'Scotiabank',
      'SMBC',
      'Société Générale',
      'Solomon Partners',
      'Stephens',
      'Stout',
      'TD Securities',
      'Truist Securities',
      'Union Square Advisors',
      'Wells Fargo',
    ],
  },
] as const

export type FirmGroupId = (typeof FIRM_GROUPS)[number]['id'] | 'yours'
export const ALL_FIRMS: readonly string[] = FIRM_GROUPS.flatMap((g) => g.firms)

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
