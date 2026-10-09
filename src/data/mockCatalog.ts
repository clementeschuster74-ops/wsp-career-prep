import type { Chapter, Role } from './curriculum'
import type { MockSetup } from './mock'

// The mock interviews suggested for each role: real recruiting experiences (a first round, a
// technical screen, a deal walkthrough), not knowledge domains. The role is the career being
// prepared for and is shown once at the top of the page, so titles don't repeat it. Each draws its
// questions from the Question Bank's topics underneath. The first few are the headline set; the
// rest sit under "More interviews".

export type CatalogInterview = {
  id: string
  title: string
  // How long it runs, as the card shows it ("25–30 min").
  time: string
  detail: string
  // What picking it says to the coordinator.
  prompt: string
  setup: Partial<MockSetup>
  // Under "More interviews".
  more?: true
}

const ACC: Chapter = 'Accounting'
const EV: Chapter = 'EV / Equity Value / Capital Structure'
const VAL: Chapter = 'Valuation'
const MA: Chapter = 'M&A'
const LBO: Chapter = 'LBO / Sponsors'
const MOD: Chapter = 'Financial Modeling / Excel Logic'
const CF: Chapter = 'Corporate Finance / Markets'
const BT: Chapter = 'Brainteasers'
const IND: Chapter = 'Industry / Deal Judgment'
const BEH: Chapter = 'Behavioral / Practical Judgment'

// Questions run about 2.5 minutes each, so a card's time sets how many it asks.
const ask = (count: number) => ({ count })

const firstRound = (detail: string, topics: Chapter[] = []): CatalogInterview => ({
  id: 'first-round',
  title: 'First round',
  time: '25–30 min',
  detail,
  prompt: 'Give me a realistic first-round interview.',
  setup: { mix: 'full', topics, difficulty: 'adaptive', ...ask(11) },
})
const behavioral = (detail: string): CatalogInterview => ({
  id: 'behavioral',
  title: 'Behavioral & fit',
  time: '20 min',
  detail,
  prompt: 'Let’s practice behavioral and fit questions.',
  setup: { mix: 'behavioral', difficulty: 'adaptive', ...ask(8) },
})
const topic = (
  id: string,
  title: string,
  time: string,
  detail: string,
  topics: Chapter[],
  count: number,
  extra: Partial<MockSetup> & { more?: true } = {},
): CatalogInterview => {
  const { more, ...setup } = extra
  // Mid-sentence, a sentence-case title drops its capital (acronyms like LBO keep theirs).
  const spoken = /^[A-Z][a-z]/.test(title) ? title[0].toLowerCase() + title.slice(1) : title
  // A title that already ends in "interview" ("Case interview") isn't said twice.
  const kind = /\binterview$/i.test(spoken) ? spoken : `${spoken} interview`
  return {
    id,
    title,
    time,
    detail,
    prompt: `Let’s do the ${kind}.`,
    setup: { mix: 'technical', topics, difficulty: 'adaptive', ...ask(count), ...setup },
    ...(more ? { more } : {}),
  }
}

const CATALOG: Record<Role, CatalogInterview[]> = {
  'Investment Banking': [
    firstRound(
      'A realistic first-round mix of fit, accounting, valuation and core technical questions.',
    ),
    topic(
      'technical-screen',
      'Technical screen',
      '20 min',
      'A concentrated technical interview across accounting, equity value and capital structure, valuation, M&A and LBO fundamentals.',
      [ACC, EV, VAL, MA, LBO],
      8,
      { difficulty: 'standard' },
    ),
    {
      id: 'superday',
      title: 'Superday',
      time: '30–45 min',
      detail:
        'Broader and more demanding, with deeper follow-ups, judgment questions and less predictable topics.',
      prompt: 'Run me through a Superday interview.',
      setup: { mix: 'full', topics: [], difficulty: 'advanced', length: 'interview' },
    },
    behavioral(
      'Your story, why banking, why this firm, leadership, failure, teamwork and other fit questions.',
    ),
    topic(
      'deep-dive',
      'Technical deep dive',
      '30 min',
      'Harder technical questions with multi-step follow-ups, to show whether you really understand the concepts.',
      [],
      12,
      { difficulty: 'advanced' },
    ),
    topic(
      'accounting',
      'Accounting & statements',
      '15–20 min',
      'Financial statements, how they link, working capital and common accounting changes.',
      [ACC],
      7,
      { more: true },
    ),
    topic(
      'valuation',
      'Valuation',
      '20 min',
      'Valuation methods, enterprise and equity value, comps, precedents and DCF.',
      [VAL, EV],
      8,
      { more: true },
    ),
    topic(
      'm-and-a',
      'M&A',
      '20 min',
      'Accretion/dilution, synergies, purchase accounting, financing and deal logic.',
      [MA],
      8,
      { more: true },
    ),
    topic(
      'lbo',
      'LBO fundamentals',
      '20 min',
      'How an LBO works, returns, leverage and paper LBOs.',
      [LBO],
      8,
      { more: true },
    ),
    topic(
      'brainteasers',
      'Brainteasers & mental math',
      '15 min',
      'Quick math and logic problems, worked out loud.',
      [BT],
      6,
      { more: true },
    ),
    topic(
      'judgment',
      'Practical judgment',
      '20 min',
      'Deal and on-the-job judgment calls, and how you’d handle them.',
      [IND, BEH],
      8,
      { mix: 'full', more: true },
    ),
  ],
  'Private Equity': [
    firstRound('LBO fundamentals, deal experience, investment judgment and fit.', [LBO, IND, BEH]),
    topic(
      'lbo-technical',
      'LBO technical',
      '20 min',
      'Returns, leverage, debt paydown, entry and exit assumptions, and sensitivities.',
      [LBO],
      8,
    ),
    topic(
      'investment-judgment',
      'Investment judgment',
      '20 min',
      'Business quality, forming a thesis, risks, diligence and downside cases.',
      [IND],
      8,
    ),
    topic(
      'deal-walkthrough',
      'Deal walkthrough',
      '20 min',
      'Walk through a transaction and defend the thesis, valuation, risks and your contribution.',
      [IND, LBO, BEH],
      8,
      { mix: 'full', difficulty: 'advanced' },
    ),
    behavioral('Why PE, why this fund, deal experience, career goals and investing mindset.'),
    {
      id: 'advanced',
      title: 'Advanced interview',
      time: '30–45 min',
      detail:
        'A tougher adaptive interview combining LBO mechanics, investment judgment and deal discussion.',
      prompt: 'Give me a tough, advanced interview.',
      setup: {
        mix: 'full',
        topics: [LBO, IND, VAL, BEH],
        difficulty: 'adaptive',
        length: 'interview',
      },
    },
  ],
  Restructuring: [
    firstRound('A realistic first-round mix of fit, accounting, capital structure and valuation.'),
    topic(
      'rx-technical',
      'Restructuring technical',
      '20 min',
      'Accounting, capital structure, valuation and how distress changes the numbers.',
      [ACC, EV, VAL, CF],
      8,
    ),
    topic(
      'distressed',
      'Distressed credit',
      '20 min',
      'Debt, credit and what happens when a company can’t pay, with follow-ups.',
      [CF, EV],
      8,
      { difficulty: 'advanced' },
    ),
    topic(
      'waterfall',
      'Capital structure & waterfall',
      '20 min',
      'Who gets paid in what order, recoveries and how the capital structure fits together.',
      [EV, CF],
      8,
    ),
    topic(
      'case',
      'Case interview',
      '30 min',
      'Work through a situation like a live restructuring and defend your judgment.',
      [IND, EV, BEH],
      12,
      { mix: 'full', difficulty: 'advanced' },
    ),
    behavioral('Why restructuring, your story, teamwork and judgment under pressure.'),
  ],
  'Hedge Fund / Equity Research': [
    topic(
      'stock-pitch',
      'Stock pitch',
      '20 min',
      'Pitch an idea and defend it: the thesis, valuation, catalysts and what could go wrong.',
      [IND, VAL, BEH],
      8,
      { mix: 'full', difficulty: 'advanced' },
    ),
    topic(
      'thesis',
      'Investment thesis',
      '20 min',
      'Business quality, drivers, risks and how you’d form a view on a company.',
      [IND, VAL],
      8,
    ),
    topic(
      'earnings',
      'Earnings & valuation',
      '20 min',
      'Reading financial statements, earnings drivers, multiples and valuation.',
      [ACC, VAL, EV],
      8,
    ),
    topic(
      'markets',
      'Markets',
      '15 min',
      'Rates, the economy, current markets and how they move stocks.',
      [CF],
      6,
    ),
    firstRound('A realistic first-round mix of fit, accounting, valuation and market questions.'),
    behavioral('Why investing, how you think about stocks, your story and fit.'),
  ],
  'Corporate FP&A': [
    firstRound('A realistic first-round mix of fit, accounting, modeling and corporate finance.'),
    topic(
      'accounting',
      'Accounting & statements',
      '15–20 min',
      'Financial statements, how they link, working capital and common accounting changes.',
      [ACC],
      7,
    ),
    topic(
      'modeling',
      'Modeling & Excel logic',
      '20 min',
      'Building and checking a model, forecasting and the logic behind the formulas.',
      [MOD, ACC],
      8,
    ),
    topic(
      'corp-fin',
      'Corporate finance',
      '20 min',
      'Budgeting, capital allocation, cost of capital and valuation basics.',
      [CF, VAL],
      8,
    ),
    behavioral('Why FP&A, working with the business, your story and fit.'),
  ],
  'Sales & Trading': [
    firstRound('A realistic first-round mix of fit, markets and quick math.', [CF, BT, BEH]),
    topic(
      'markets',
      'Markets',
      '20 min',
      'Rates, the economy, current markets and how products are priced.',
      [CF],
      8,
    ),
    topic(
      'brainteasers',
      'Brainteasers & mental math',
      '15 min',
      'Quick math and logic problems, worked out loud.',
      [BT],
      6,
    ),
    topic(
      'markets-pressure',
      'Markets under pressure',
      '20 min',
      'Markets and math questions at a faster pace, with follow-ups.',
      [CF, BT],
      8,
      { difficulty: 'advanced' },
    ),
    behavioral('Why trading, how you handle pressure, your story and fit.'),
  ],
}

export const catalogFor = (role: Role) => CATALOG[role]
