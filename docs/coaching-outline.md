# Coaching Outline

> **Historical (the first planning outline).** The app has moved on; the current study sessions are
> in `src/data/chapters/` and described in [CURRENT_STATE.md](CURRENT_STATE.md#product-and-navigation).
> The section is called **Study Sessions**, not Coaching. There are **10 topics** (adding EV, Modeling,
> Brainteasers and Behavioral, and renaming LBO / Sponsors, Corporate Finance / Markets and Industry
> / Deal Judgment) and **107 sessions in 26 sections**, not 74. Behavioral is now a topic (8 sessions).
> The per-chapter High/Medium/Low line is switched off; the role drives each student's list instead.
> The Accounting, M&A, LBO and Capital Markets session titles below still match. Two other topics
> differ: Valuation has 12 sessions, not 14 (Equity Value vs. Enterprise Value and Capital Allocation
> moved to the EV topic, and CAGR, IRR & Valuation Brainteasers is now "CAGR vs. IRR"), and
> Industry has 14, not 10 (the 10 industry checks plus 4 deal-judgment sessions: Would You Do This
> Deal?, Evaluating a Business Model, Pitching an Acquisition Target, Walking Through a Deal You
> Followed). The chapter tabs and the 74 total below are the original plan; the 10 topics are
> `CHAPTERS` in [`src/data/curriculum.ts`](../src/data/curriculum.ts) and the sessions are in
> [`src/data/chapters/`](../src/data/chapters/).

Source: _WSP Red Book: Interview Prep_ (285 pages, ~900 questions). This outline groups the
technical questions into short coaching sessions (5–10 minutes, roughly 5–12 questions each) that
map 1:1 to Question Bank topics. Built into the app under **Coaching**.

## How the app would be structured

- **Chapter tabs** (replace the IB / PE / Markets tabs): Accounting · Valuation · M&A · LBOs ·
  Capital Markets · Industry. These are the Red Book's chapters.
- **Rows** inside each tab are the Red Book's sections (e.g. _Financial Statement Analysis_).
- **Cards** are the coaching sessions below.
- **Role selector** ("Preparing for: Investment Banking ▾") uses the Red Book's role table (p. 10)
  to mark each chapter High / Medium / Low priority for that role. Roles: Investment Banking,
  Private Equity, Restructuring, Hedge Fund / Equity Research, Corporate FP&A, Sales & Trading.
- **Behavioral** is not a coaching topic. It lives in the Question Bank and Mock Interviews.

Question counts are approximate (extracted from the PDF text).

---

## 1. Accounting — 12 sessions (~106 questions)

### Financial Statements & Accrual Concepts (pp. 13–26)

| Session                           | Covers                                                                                | e.g.                                                                      |
| --------------------------------- | ------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| The Three Financial Statements    | 10-K/10-Q, walking through the IS, BS and CFS, how they connect                       | "How are the three financial statements connected?"                       |
| Accrual Accounting Principles     | Revenue recognition, matching, capitalize vs. expense, going concern, historical cost | "When do you capitalize vs. expense items?"                               |
| Depreciation, Capex & Intangibles | Depreciation methods, flow-through of D&A, growth vs. maintenance capex, goodwill     | "How would a $10 increase in depreciation flow through the statements?"   |
| Working Capital Line Items        | A/R, deferred revenue, A/P, inventory, LIFO vs. FIFO                                  | "Why is deferred revenue a liability while A/R is an asset?"              |
| Equity, Dividends & EPS           | Retained earnings, dividends, retention ratio, EPS, share issuance and buybacks       | "What happens to the three statements if a company initiates a dividend?" |

### Financial Statement Analysis (pp. 27–34)

| Session                                | Covers                                                                                            | e.g.                                                    |
| -------------------------------------- | ------------------------------------------------------------------------------------------------- | ------------------------------------------------------- |
| Margins, EBITDA & Non-Recurring Items  | Profitability margins, above/below the line, EBITDA as a cash proxy, organic vs. inorganic growth | "Is EBITDA a good proxy for operating cash flow?"       |
| Working Capital Analysis & Forecasting | NWC, negative working capital, cash conversion cycle, forecasting WC, capex, D&A, PP&E            | "Is negative working capital a bad signal?"             |
| Returns & Efficiency Ratios            | ROA, ROE, ROIC, asset/inventory/receivables/payables turnover                                     | "If ROA is 10% with 50/50 debt-to-equity, what is ROE?" |
| Liquidity & Credit Ratios              | Current and quick ratios, DSCR, FCCR, how a profitable firm goes bankrupt                         | "How can a profitable firm go bankrupt?"                |

### Advanced Accounting (pp. 35–43)

| Session                           | Covers                                                                                                      | e.g.                                                                         |
| --------------------------------- | ----------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| Taxes: DTLs, DTAs & NOLs          | Effective vs. marginal rate, deferred taxes, NOLs                                                           | "What are deferred tax liabilities?"                                         |
| Write-Downs, Leases & Investments | Write-downs vs. write-offs, finance/operating leases, restricted and trapped cash, intercompany investments | "How would a $100 inventory write-down impact the statements?"               |
| PIK Interest, OID & Share Count   | PIK interest and toggles, original issue discount, circularities, forecasting shares and EPS, pensions      | "If a company incurs $100 of PIK interest, how are the statements impacted?" |

## 2. Valuation — 14 sessions (~95 questions)

### Corporate Finance Theory (pp. 45–53)

| Session                            | Covers                                                                                                | e.g.                                                         |
| ---------------------------------- | ----------------------------------------------------------------------------------------------------- | ------------------------------------------------------------ |
| Equity Value vs. Enterprise Value  | Diluted shares, net debt, the EV-to-equity bridge, minority interest                                  | "If a company raises $250M in debt, how does its EV change?" |
| Valuation Approaches               | Intrinsic vs. relative, choosing a method, sum-of-the-parts, private vs. public, illiquidity discount | "How do you determine which valuation method to use?"        |
| Free Cash Flow                     | What FCF represents, what's excluded and why                                                          | "Why are periodic acquisitions excluded from FCF?"           |
| Capital Allocation                 | Debt vs. equity, buybacks vs. dividends                                                               | "Why might a company prefer buybacks to a dividend?"         |
| CAGR, IRR & Valuation Brainteasers | CAGR vs. IRR, buy vs. rent, valuing a painting                                                        | "How would you value a painting?"                            |

### Intrinsic Valuation (pp. 54–64)

| Session                          | Covers                                                                                  | e.g.                                                                      |
| -------------------------------- | --------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| Walk Me Through a DCF            | The DCF steps, unlevered vs. levered, mid-year convention, what drives value            | "Walk me through a DCF."                                                  |
| WACC & the Cost of Capital       | WACC formula, cost of equity and debt, risk-free rate, rate environment                 | "If a company carries no debt, what is its WACC?"                         |
| Beta & Risk                      | Systematic vs. unsystematic risk, industry vs. regression beta, levering and unlevering | "What is the impact of leverage on beta?"                                 |
| Terminal Value                   | Growth vs. exit multiple, discounting, sanity checks                                    | "If 80% of the value comes from the terminal value, what should be done?" |
| Diluted Shares & DCF Adjustments | Options, RSUs, convertibles, leases, tax rate changes                                   | "How would you handle convertible bonds in the share count?"              |
| When a DCF Breaks Down & the DDM | Startups, extra debt, dividend discount model                                           | "Why is a DCF not used to value early-stage startups?"                    |

### Relative Valuation (pp. 65–71)

| Session                     | Covers                                                                      | e.g.                                                             |
| --------------------------- | --------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| Trading Comps               | Peer groups, pros and cons, why companies trade at different multiples      | "Why might one company trade at a higher multiple than another?" |
| Transaction Comps           | What they tell you, key questions about a precedent deal                    | "What do transaction comps tell you that trading comps cannot?"  |
| Choosing the Right Multiple | EV vs. equity multiples, P/E, PEG, P/B, revenue vs. EBITDA, calendarization | "Why is it wrong to use EV with net income?"                     |

## 3. M&A — 10 sessions (~64 questions)

### M&A Concepts (pp. 73–80)

| Session                              | Covers                                                                        | e.g.                                                      |
| ------------------------------------ | ----------------------------------------------------------------------------- | --------------------------------------------------------- |
| M&A Fundamentals & Deal Rationale    | Merger vs. acquisition, deal types, why deals happen and fail, winner's curse | "Why do M&A deals fail to create value?"                  |
| The Sale Process                     | Auctions vs. negotiated sales, teasers, CIMs, LOIs, no-shops, MACs, holdbacks | "What are the typical components of an LOI?"              |
| Hostile Takeovers & Defenses         | Tender offers, staggered boards, preventive and active defenses               | "What preventive measures block a hostile takeover?"      |
| Divestitures, Spin-Offs & Carve-Outs | Divestitures, carve-outs, spin-offs, reverse mergers, S-4, 13-D vs. 13-G      | "How does an equity carve-out differ from a divestiture?" |

### Accretion/Dilution Modeling (pp. 81–89)

| Session                                | Covers                                                                       | e.g.                                                        |
| -------------------------------------- | ---------------------------------------------------------------------------- | ----------------------------------------------------------- |
| Walk Me Through a Merger Model         | Accretion/dilution, offer value, control premium, transaction value          | "Walk me through a simple M&A model."                       |
| Cash vs. Stock Consideration           | Financing mix, exchange ratios, what buyers and sellers prefer               | "When would an acquirer prefer to pay in stock?"            |
| Purchase Accounting & Deal Adjustments | Balance sheet and IS adjustments, goodwill impairment, fees, incremental D&A | "What causes incremental D&A in M&A deals?"                 |
| Synergies & Fairness Opinions          | Revenue vs. cost synergies, premiums paid, fairness opinions                 | "Would you prefer $100 of revenue or cost synergies?"       |
| Taxes in M&A                           | NOLs and DTLs in transactions                                                | "What happens to a target's existing NOLs?"                 |
| Earnouts, Seller Notes & WC Pegs       | Structuring and modeling earnouts, seller notes, working capital pegs        | "How would an earn-out be modeled on the three statements?" |

## 4. LBOs — 7 sessions (~61 questions)

### Private Equity Investing (pp. 91–103)

| Session                         | Covers                                                                                    | e.g.                                                 |
| ------------------------------- | ----------------------------------------------------------------------------------------- | ---------------------------------------------------- |
| LBO Fundamentals                | What an LBO is, why debt, typical capital structure, returns levers                       | "What are the main levers that drive LBO returns?"   |
| What Makes a Good LBO Candidate | Ideal attributes and industries, diligence questions, B2B vs. B2C, customer concentration | "What attributes make an ideal LBO candidate?"       |
| Debt Capacity                   | Debt and purchase price, maximum leverage, term loans vs. sub notes                       | "How is the maximum leverage in an LBO determined?"  |
| Exits & Value Creation          | Exit routes, secondary buyouts, dividend recaps, multiple expansion, add-ons and roll-ups | "Why is multiple expansion a less-than-ideal lever?" |
| PE Fund Economics               | 2 and 20, waterfalls, clawbacks, MBOs, rollover equity, deal sourcing                     | "What is a distribution waterfall?"                  |

### LBO Modeling (pp. 104–110)

| Session                     | Covers                                                          | e.g.                                     |
| --------------------------- | --------------------------------------------------------------- | ---------------------------------------- |
| Building an LBO Model       | Model mechanics, sources & uses, fees, cash sweep, minimum cash | "Walk me through building an LBO model." |
| IRR, MoM & Returns Analysis | IRR vs. MoM, sensitivities, gross vs. net IRR, the J-curve      | "Why look at both IRR and MoM?"          |

_LBO Modeling Tests (p. 110) are left out here; see note 2._

## 5. Capital Markets — 21 sessions (~214 questions)

### Debt & Leveraged Finance (pp. 112–121)

| Session                              | Covers                                                                                                  |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------- |
| Bonds, Loans & Seniority             | Bonds vs. leveraged loans, IG vs. HY, liens, secured/unsecured, unitranche, mezzanine                   |
| Coupons, Yields & Rates              | Loan pricing, SOFR, coupon vs. yield, discount/par/premium, fixed vs. floating, YTM                     |
| Duration & Convexity                 | Macaulay vs. modified duration, coupon relationship, convexity                                          |
| Revolvers, Amortization & Prepayment | Revolvers, commitment fees, ABL vs. cash flow revolvers, call features, refinancing and prepayment risk |
| Covenants                            | Maintenance vs. incurrence covenants                                                                    |
| Bridge Loans & Financing Commitments | Bridge loans, staple financing, commitment letters, commercial paper, money markets, munis              |

### Equity Financing (pp. 122–132)

| Session                                | Covers                                                                                      |
| -------------------------------------- | ------------------------------------------------------------------------------------------- |
| Venture Capital Rounds & Growth Equity | Bootstrapping, funding stages, power law, pre/post-money, up/down rounds, growth equity     |
| VC Terms                               | Preferred stock, liquidation preferences, anti-dilution, ratchets, ROFR, option pools       |
| IPOs & Underwriting                    | IPO process, underwriting syndicates, roadshows, red herring vs. S-1, lockups, best efforts |
| Other Equity Offerings                 | SEOs, rights offerings, direct listings, SPACs, private placements, shelf offerings, PIPEs  |

### General Market Knowledge (pp. 133–139)

| Session                            | Covers                                                                                        |
| ---------------------------------- | --------------------------------------------------------------------------------------------- |
| The Fed & Monetary Policy          | FOMC, fed funds and discount rates, QE, open market operations, repo                          |
| Rates, the Yield Curve & Inflation | Yield curve shape and inversion, bond prices vs. rates, CPI, TIPS, deflation, liquidity traps |

### Hedge Fund Investing Strategies (pp. 140–154)

| Session                        | Covers                                                                             |
| ------------------------------ | ---------------------------------------------------------------------------------- |
| Pitching a Stock               | Business model, growth strategy, sustainability of cash flows, risks               |
| Hedge Fund Strategies          | Long/short, market neutral, exposure, merger arb, activism, global macro, momentum |
| Portfolio Theory & Performance | MPT, Sharpe ratio, benchmarking, diversification, EMH, passive investing           |
| Shorting & Special Situations  | How shorting works, index vs. alpha shorts, shorts vs. puts, special situations    |
| Value Investing                | Margin of safety, moats, value traps, GARP, dollar-cost averaging                  |

### Sales & Trading (pp. 155–164)

| Session                    | Covers                                                                                |
| -------------------------- | ------------------------------------------------------------------------------------- |
| Market Structure & Trading | Role of S&T, order books, routing, indices, ETFs, mutual funds, Volcker Rule, bid-ask |
| Options & the Greeks       | Calls and puts, premiums, implied volatility, VIX, theta, delta and gamma             |
| Forwards, Futures & Swaps  | Forwards vs. futures, margin, clearing houses, spot vs. forward FX, CDS               |
| Securitized Products       | Securitization, CDOs, MBS, ABS, CLOs                                                  |

## 6. Industry — 10 sessions (optional)

One check per industry: TMT · SaaS · FIG · Healthcare · Consumer & Retail · Restructuring ·
REIT · REPE · Industrials · Oil & Gas. FIG (~55 questions) and Restructuring (~53) are large
enough to split in two later.

**Total: 74 coaching sessions.**

---

## Notes and open questions

1. **Dated content in the source.** A few questions won't age well as coaching topics and may
   need an editorial pass in the Red Book itself: current-events questions ("What did the S&P
   close at last night?", "When is the next FOMC meeting?"), "Joe Biden's proposed tax plans",
   "COVID-19 Tax Relief", "SOFR, the expected replacement of LIBOR", and the 2017 tax reform. The
   outline leaves the current-events questions out of coaching entirely; they fit a daily
   market brief or the Question Bank better.
2. **Modeling tests** (Paper LBO, p. 110) are exercises, not conversation. They fit Mock
   Interviews better than a Socratic check.
3. **Behavioral** (pp. 260–285) is excluded from coaching, as above.
4. **Card descriptions** would be written fresh from each check's scope in the same "We'll…"
   style as today.
