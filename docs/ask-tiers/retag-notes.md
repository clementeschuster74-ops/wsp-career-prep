# Retag to the content targets

TODO item 8: every category retagged to each role's content targets (HOME_AND_BADGES.md, Content
targets per role), using the per-category shares in [shares.md](shares.md). Written for a finance
reviewer to check.

- **Branch:** `claude/sharp-mayer-nmdc0a` (not merged)
- **Files:** `src/data/askTiers/*.json` (every rating rewritten), `src/data/variants/*.json`
  (merges: a merged question's wording is a variant of the one kept and its number an alias, so old
  links and student history still find it), `src/data/concepts/*.json` (merged questions' tags
  removed). Answers untouched.
- **Last updated:** October 14, 2026

## Where every role landed

Always / prep (always + often) / rarely, per category. 1,982 questions before, 1,852 after (130
merged).

| Category     | IB             | PE             | RX             | HF / ER        | Corp FP&A      | S&T            |
| ------------ | -------------- | -------------- | -------------- | -------------- | -------------- | -------------- |
| Accounting   | 14/38/20       | 12/34/14       | 10/28/14       | 11/33/20       | 12/33/28       | 2/12/9         |
| Behavioral   | 5/22/13        | 5/21/12        | 5/21/12        | 5/23/13        | 5/21/19        | 5/22/17        |
| Brainteasers | 0/2/4          | 0/0/4          | 0/2/3          | 1/10/8         | 0/2/4          | 8/24/24        |
| EV           | 8/25/14        | 6/19/12        | 10/31/20       | 5/17/10        | 2/7/9          | 1/5/7          |
| Industry     | 1/5/5          | 1/6/5          | 8/20/12        | 3/14/10        | 0/4/6          | 0/2/5          |
| LBO          | 6/20/12        | 17/48/30       | 3/11/8         | 0/3/3          | 0/2/4          | 0/1/2          |
| M&A          | 10/32/18       | 3/14/10        | 1/8/6          | 2/8/7          | 0/4/5          | 0/3/4          |
| Markets      | 1/7/6          | 0/6/5          | 7/22/14        | 7/22/16        | 0/5/7          | 17/51/46       |
| Modeling     | 3/12/6         | 4/17/8         | 2/10/8         | 3/11/5         | 9/30/25        | 0/2/4          |
| Valuation    | 15/46/26       | 10/35/18       | 7/21/15        | 12/37/24       | 4/16/15        | 0/5/8          |
| **Total**    | **63/209/124** | **58/200/118** | **53/174/112** | **49/178/116** | **32/124/122** | **33/127/126** |
| Target       | 65/~200/80–120 | 65/~200/80–120 | 56/~170/80–120 | 55/~180/80–120 | 36/~120/80–120 | 36/~120/80–120 |

- **Prep** is within target for every role.
- **Always** is within IB's 60–80. The other roles' always targets (about a third of technical
  prep, Behavioral held at 5) come in a little under: PE 58 of 65, RX 53 of 56, HF / ER 49 of 55,
  FP&A 32 of 36, S&T 33 of 36. The second-opinion reviews demoted more than they promoted; topping
  up would mean promoting questions a reviewer judged "often", not "always".
- **Rarely** is 112–126 per role, at or a little over the top of 80–120 for FP&A and S&T.

## How it was done

1. **Merges** (one agent per category): two questions merge when a good answer to one is a good
   answer to the other; the kept question is the broader, more commonly asked wording. Within a
   category only. Questions the code or tests use by number were never merged away.
2. **Ratings** (one agent per category per role, 60 in all): every question rated for the role to
   land the category's share, with a short reason. Rarely asked is chosen, not left over. Topics a
   role never asks stay hidden for it.
3. **Second opinion** (one agent per category): each always-asked list re-checked ("would a
   first-round interviewer really ask it?"), plus consistency across roles and every "dup of"
   call. Its changes were applied over the raters'.
4. **Behavioral's always list is fixed** at five per role: Tell me about yourself (BEH-2), Walk me
   through your resume (BEH-1), the role's "Why ___?", Why our firm (BEH-11) and "Do you have any
   questions for me?" (BEH-10). Home's Your Story stage is built from these. The four story
   questions (leadership, teamwork, failure, conflict) are often asked for every role.
5. **Reasons:** each question's one-line reason comes from the role that asks it most often; a
   reason that only names a duplicate is never used, and a rating the review changed takes the
   reviewer's reason.

## Who owns a question that lives in two categories

The copy in the other category is never for every role (or for the roles named), its note naming
the owner.

- **LBO:** IRR, MOIC, returns drivers, exit timing, dividend recaps (Valuation's VAL-39, 72, 74,
  114, 126, 158, 195 are never).
- **Brainteasers:** quick IRR / CAGR / Rule-of-72 mental math for HF / ER and S&T (BT-24, BT-11,
  BT-59); LBO-14 is the paper-LBO version for IB, PE and RX.
- **Valuation:** WACC, cost of capital, why debt is cheaper (VAL-45; EV-8 is never), beta,
  levered vs unlevered DCF, matching multiples, rates and valuation (MKT-153 is never), DCF
  sensitivity tables (FM-14 is never).
- **EV:** equity value vs EV, the bridge, diluted shares, capital structure seniority, buyback EPS
  (EV-21).
- **Accounting:** statement walk-throughs (Modeling's FM-23, 24, 25, 27, 42, 80 are never),
  Debt/EBITDA and coverage, ROIC, operating leverage, working capital, PIK basics (ACC-67).
- **Markets:** covenants, loans vs bonds, credit spreads, "what's going on in the markets" (MKT-34;
  BEH-160 is never).
- **Modeling:** circularity (FM-6, FM-7; ACC-69 and LBO-67 are never), the revolver in a model
  (FM-20), Excel.
- **Industry:** Chapter 11, DIP, 363 sales, fulcrum security, 13-week cash flow.
- **M&A:** accretion / dilution, synergies, deal structure, NOLs and DTLs in an acquisition
  (MA-27, MA-82; ACC-113 and ACC-114 are their aliases).

## Borderline calls for a finance reviewer

1. **Soft always picks:** IB ACC-6 (PP&E purchase walk) and VAL-22 (which method gives the highest
   value); HF ACC-11 (basic vs diluted EPS), ACC-230 (quality of earnings) and FM-47 (defensible
   assumptions); PE IND-21 (a deal you've followed); RX LBO-22 (LBO walk-through); S&T BT-8 (15% tip).
2. **Possible doubles inside one role's prep:** RX has both EV-44 (seniority in bankruptcy) and
   IND-38 (absolute priority rule) as always, and two revolver questions (FM-20, MKT-6); PE has
   both MKT-1 and MKT-40 (loans vs bonds); IB and PE have both VAL-150 and LBO-11 (LBO as a
   valuation method). Merge or trim.
3. **Half-applied older merges:** ACC-93 and ACC-217 are still questions of their own and also
   aliases on FM-5 and IND-104. PIK lives in three places (ACC-67, EV-86, MKT-115).
4. **Uneven across roles:** BEH-158 (an obstacle you overcame), IND-204 (a recent sector trend),
   ACC-13 (margins: never for IB and PE, always for FP&A).
5. **Thin by design:** FP&A has no market-awareness question (MKT-34 and BEH-160 both never); HF /
   ER has no IRR-vs-MoM question (LBO owns it, never for HF).
6. **Brainteasers for RX:** BT-10 and BT-83 are often asked on thin grounds.

## Per category

Before → after per role, with the target (prep / always / rarely) from shares.md.

### Accounting

Merged and first rated in [accounting-retag.md](accounting-retag.md) (16 merges, 207 to 191), then re-run to its share. Re-run counts (always / prep / rarely, before → after; target from
shares.md):

| Role      | Always  | Prep    | Rarely  | Target prep / always / rarely |
| --------- | ------- | ------- | ------- | ----------------------------- |
| IB        | 11 → 14 | 33 → 38 | 15 → 20 | 40 / 14 / ~20                 |
| PE        | 11 → 12 | 34 → 34 | 15 → 14 | 36 / 13 / ~18                 |
| RX        | 9 → 10  | 28 → 28 | 14 → 14 | 31 / 11 / ~18                 |
| HF / ER   | 9 → 11  | 32 → 33 | 17 → 20 | 36 / 12 / ~20                 |
| Corp FP&A | 10 → 12 | 29 → 33 | 16 → 28 | 34 / 12 / ~28                 |
| S&T       | 2 → 2   | 12 → 12 | 9 → 9   | 10 / 2 / ~8                   |

### Valuation

Merged in the pilot ([valuation-retag.md](valuation-retag.md), 15 merges), re-rated here to its share:

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 6 → 15                | 66 → 46             | 25 → 26               | 114 → 133            | 44 / 15 / ~22                 |
| PE        | 6 → 10                | 51 → 35             | 22 → 18               | 132 → 152            | 34 / 11 / ~17                 |
| RX        | 4 → 7                 | 30 → 21             | 15 → 15               | 160 → 169            | 20 / 7 / ~12                  |
| HF / ER   | 5 → 12                | 63 → 37             | 22 → 24               | 120 → 144            | 36 / 12 / ~20                 |
| Corp FP&A | 1 → 4                 | 25 → 16             | 13 → 15               | 167 → 174            | 14 / 4 / ~12                  |
| S&T       | 0 → 0                 | 3 → 5               | 12 → 8                | 190 → 192            | 6 / 1 / ~5                    |

### EV

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 2 → 8                 | 35 → 25             | 101 → 14              | 2 → 91               | 24 / 9 / ~12                  |
| PE        | 2 → 6                 | 28 → 19             | 101 → 12              | 9 → 99               | 20 / 7 / ~10                  |
| RX        | 6 → 10                | 27 → 31             | 86 → 20               | 25 → 79              | 31 / 11 / ~18                 |
| HF / ER   | 3 → 5                 | 28 → 17             | 108 → 10              | 2 → 103              | 18 / 6 / ~10                  |
| Corp FP&A | 0 → 2                 | 14 → 7              | 62 → 9                | 62 → 114             | 7 / 2 / ~6                    |
| S&T       | 0 → 1                 | 7 → 5               | 83 → 7                | 48 → 118             | 5 / 1 / ~4                    |

<details><summary>8 merges</summary>

| Kept                                                                                                                              | Merged in                                                                                                                                           | Why                                                                                                                                                                                                                       |
| --------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| EV-5 A company raises $100 million of debt and holds the proceeds as cash. What happens to its enterprise value and equity value? | EV-35 A company uses $100 million of cash to repay debt. What happens to enterprise value and equity value?                                         | Raising debt into cash and using cash to repay debt are the same move in reverse: debt and cash change together, net debt is unchanged, so neither EV nor equity value moves.                                             |
| EV-60 A company borrows $100 million and uses it to buy back shares. What happens to enterprise value and equity value?           | EV-63 A company borrows $100 million and pays it out as a special dividend. What happens to enterprise value and equity value?                      | Borrowing to buy back shares and borrowing to pay a special dividend have the same answer: debt rises, cash goes to shareholders, equity value falls by the amount and EV is unchanged.                                   |
| EV-62 A company issues $200 million of new shares to acquire another company. What happens to enterprise value and equity value?  | EV-83 A company issues $100 million of shares and uses all of the proceeds to buy new equipment. What happens to equity value and enterprise value? | Issuing shares to buy a company and issuing shares to buy equipment are the same mechanic: equity value rises with the new shares and EV rises by the operating assets acquired, both by the same amount at a fair price. |
| EV-96 Is enterprise value truly independent of capital structure?                                                                 | EV-77 If a company adds debt to its capital structure, can enterprise value change in practice? Explain.                                            | Both come down to EV being independent of capital structure only in theory: the interest tax shield adds value at moderate debt and distress costs subtract it at high debt.                                              |
| EV-17 If debt is cheaper than equity, why don't companies finance themselves entirely with debt?                                  | EV-68 Why does WACC typically fall and then rise as a company adds leverage?                                                                        | Why companies don't go all-debt is answered by why WACC falls then rises: cheap after-tax debt helps at first, then rising costs of equity and debt and distress costs outweigh it.                                       |
| EV-20 When would a company choose to raise equity rather than debt?                                                               | EV-38 What are the advantages of financing with equity rather than debt?                                                                            | When to raise equity rather than debt is answered by equity's advantages: no fixed payments or default risk, no covenants, and preserved borrowing capacity when leverage is high or cash flows volatile.                 |
| EV-30 What is a non-operating asset, and why is it subtracted when calculating enterprise value?                                  | EV-126 A company owns a large portfolio of real estate unrelated to its core operations. How should you handle it in the valuation?                 | Unrelated real estate is a non-operating asset, so the answer is the general rule: value it separately and subtract it in the bridge so EV reflects only the operations.                                                  |
| EV-64 How does a company's industry affect how much debt it should carry?                                                         | EV-67 Why would a fast-growing tech company carry very little debt?                                                                                 | A fast-growing tech company is the applied case of how industry drives debt capacity: volatile cash flows and intangible assets support little debt, stable cash flows and hard assets support more.                      |

</details>

### M&A

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 4 → 10                | 34 → 32             | 96 → 18               | 48 → 116             | 30 / 10 / ~15                 |
| PE        | 0 → 3                 | 12 → 14             | 82 → 10               | 84 → 142             | 14 / 4 / ~7                   |
| RX        | 0 → 1                 | 5 → 8               | 40 → 6                | 133 → 152            | 7 / 2 / ~4                    |
| HF / ER   | 0 → 2                 | 9 → 8               | 67 → 7                | 102 → 151            | 7 / 2 / ~4                    |
| Corp FP&A | 0 → 0                 | 1 → 4               | 29 → 5                | 148 → 157            | 2 / 0 / ~2                    |
| S&T       | 0 → 0                 | 0 → 3               | 11 → 4                | 167 → 159            | 1 / 0 / ~1                    |

<details><summary>12 merges</summary>

| Kept                                                                          | Merged in                                                                                             | Why                                                                                                                                                                               |
| ----------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| MA-25 How do you compare the cost of cash, debt, and stock in an acquisition? | MA-71 Which is usually cheapest for an acquirer: cash, debt, or stock?                                | Comparing the after-tax cost of cash (foregone interest), debt (new interest) and stock (earnings yield) is exactly how you show cash is usually cheapest, then debt, then stock. |
| MA-19 What's the difference between a stock purchase and an asset purchase?   | MA-15 What's the difference between a stock deal and an asset deal from a tax perspective?            | The stock-vs-asset answer already covers the tax side: carryover basis in a stock deal, a stepped-up basis for the buyer in an asset deal, and extra tax for a C-corp seller.     |
| MA-19 What's the difference between a stock purchase and an asset purchase?   | MA-47 Why does a buyer usually prefer an asset deal?                                                  | Why a buyer prefers an asset deal (limited liability exposure plus a tax step-up) is the buyer half of the stock-vs-asset answer.                                                 |
| MA-19 What's the difference between a stock purchase and an asset purchase?   | MA-83 Why would a C corporation seller prefer a stock sale over an asset sale?                        | Why a C-corp seller prefers a stock sale (avoiding double taxation, a clean exit) is the seller half of the stock-vs-asset answer.                                                |
| MA-16 What is an earnout?                                                     | MA-48 Why would a buyer and seller agree to an earnout?                                               | An earnout is contingent purchase price paid on hitting targets, and explaining it means saying it bridges a valuation gap between a seller's projections and a buyer's caution.  |
| MA-50 What is a working capital peg?                                          | MA-142 Why does a working capital peg matter for the buyer?                                           | The peg exists so the buyer gets a normal level of working capital instead of a business drained of receivables and inventory, which is why it matters to the buyer.              |
| MA-10 Why would an acquirer pay with stock instead of cash?                   | MA-73 What does it signal when an acquirer pays with stock?                                           | The reasons to pay with stock (shares richly valued, wanting the target to share the risk) are the same things paying with stock signals to the market.                           |
| MA-11 What is an exchange ratio and how do you calculate it?                  | MA-102 How do you find the implied offer price per share from an exchange ratio?                      | The exchange ratio is offer price divided by acquirer share price, so the implied offer price is just the ratio times the acquirer's share price.                                 |
| MA-72 What's the difference between a fixed and a floating exchange ratio?    | MA-130 In a fixed exchange ratio deal, what happens if the acquirer's stock falls 20% before closing? | An applied wording of fixed vs floating: with a fixed ratio the share count is locked, so a 20% drop in the acquirer's stock cuts the value target holders receive by about 20%.  |
| MA-81 How would you justify the premium paid in an acquisition?               | MA-53 Why might a buyer rationally pay more than a target's standalone intrinsic value?               | Both are answered by the premium being worth paying up to the present value of synergies the buyer can capture, plus strategic scarcity or defensive value.                       |
| MA-81 How would you justify the premium paid in an acquisition?               | MA-167 How do synergies set the maximum price an acquirer should pay?                                 | Standalone value plus net synergies is the price ceiling, the same test as synergies exceeding the premium paid.                                                                  |
| MA-46 What is a fairness opinion?                                             | MA-136 What analyses typically support a fairness opinion?                                            | A fairness opinion is defined by the valuation work behind it (comps, precedents, DCF, premiums paid) showing the price falls within a reasonable range.                          |

</details>

### LBO

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 3 → 6                 | 24 → 20             | 118 → 12              | 25 → 116             | 20 / 6 / ~10                  |
| PE        | 10 → 17               | 58 → 48             | 109 → 30              | 0 → 70               | 50 / 18 / ~25                 |
| RX        | 1 → 3                 | 16 → 11             | 94 → 8                | 57 → 129             | 10 / 3 / ~6                   |
| HF / ER   | 0 → 0                 | 2 → 3               | 98 → 3                | 67 → 142             | 2 / 0 / ~1                    |
| Corp FP&A | 0 → 0                 | 2 → 2               | 76 → 4                | 89 → 142             | 2 / 0 / ~2                    |
| S&T       | 0 → 0                 | 0 → 1               | 25 → 2                | 142 → 145            | 1 / 0 / ~1                    |

<details><summary>19 merges</summary>

| Kept                                                                                          | Merged in                                                                                                                                                                     | Why                                                                                                                                                     |
| --------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| LBO-3 What are the main drivers of returns in an LBO?                                         | LBO-155 How would you break down the sources of return in an LBO?                                                                                                             | Breaking down LBO returns means splitting them into the same three levers: EBITDA growth, debt paydown and multiple expansion.                          |
| LBO-7 How does paying down debt create value for equity holders?                              | LBO-148 Can an LBO generate a decent return if EBITDA doesn't grow and the exit multiple equals the entry multiple?                                                           | A deal with flat EBITDA and the same exit multiple still earns a return only because paying down debt shifts enterprise value from lenders to equity.   |
| LBO-49 What is multiple expansion, and why shouldn't a sponsor underwrite a deal around it?   | LBO-36 Why do sponsors often assume the exit multiple equals the entry multiple?                                                                                              | Assuming exit equals entry multiple is the same point as not underwriting multiple expansion: it depends on markets the sponsor can't control.          |
| LBO-4 What makes a company a good LBO candidate?                                              | LBO-50 What would make a company a poor LBO candidate?                                                                                                                        | A poor LBO candidate is the flip side of a good one: volatile cash flow, heavy capex or working capital, concentration and too much existing debt.      |
| LBO-4 What makes a company a good LBO candidate?                                              | LBO-51 Would a fast-growing, cash-burning tech startup make a good LBO candidate?                                                                                             | An applied wording of what makes a good candidate: a cash-burning startup lacks the stable free cash flow needed to support debt.                       |
| LBO-4 What makes a company a good LBO candidate?                                              | LBO-92 Would a mature, slow-growing business with strong cash flow be a good LBO candidate?                                                                                   | An applied wording of what makes a good candidate: stable, strong cash flow matters more than growth because it supports and repays debt.               |
| LBO-73 How does working capital affect debt paydown in an LBO model?                          | LBO-116 Why does working capital intensity matter for an LBO candidate?                                                                                                       | Both come down to working capital growth consuming cash that would otherwise repay debt.                                                                |
| LBO-158 What's the difference between gross IRR and net IRR for a fund?                       | LBO-143 Why are the returns LPs actually earn lower than the deal-level IRR and MoM a sponsor reports?                                                                        | LPs earn less than the deal-level figures because net returns are after management fees, fund expenses and carry, which is the gross-vs-net IRR answer. |
| LBO-13 What is the multiple of money, and how do you calculate it?                            | LBO-111 What is cash-on-cash return?                                                                                                                                          | Cash-on-cash return is another name for the multiple of money: cash received divided by cash invested.                                                  |
| LBO-24 Why do private equity firms look at both IRR and MoM?                                  | LBO-170 Why might a very high IRR on a quick exit not be good news for a fund?                                                                                                | A high IRR on a quick exit can mean little absolute profit, which is the reason funds look at MoM alongside IRR.                                        |
| LBO-14 What IRR does 2x in 5 years imply, and what about 3x in 5 years?                       | LBO-141 What's the approximate IRR on 2.5x over four years?                                                                                                                   | Same mechanic with different numbers: convert a multiple and hold period into an IRR via (1+r)^n = MoM.                                                 |
| LBO-14 What IRR does 2x in 5 years imply, and what about 3x in 5 years?                       | LBO-48 What MoM corresponds to a 20% IRR over five years?                                                                                                                     | Same IRR-MoM benchmark conversion run the other way; 20% over five years is the roughly 2.5x benchmark.                                                 |
| LBO-25 Walk me through a simple paper LBO.                                                    | LBO-87 Walk me through a paper LBO: $50M of EBITDA bought at 8x with 5x leverage, EBITDA growing 10% per year, $20M of annual debt paydown, and exit at 8x after three years. | A paper LBO with different numbers: price, debt and equity, project EBITDA and paydown, exit equity, then MoM and IRR.                                  |
| LBO-25 Walk me through a simple paper LBO.                                                    | LBO-81 Walk me through a paper LBO: buy $80M of EBITDA at 10x with 50% debt, generate $40M of free cash flow per year for five years, grow EBITDA to $100M, and exit at 10x.  | A paper LBO with different numbers: price, debt and equity, project EBITDA and paydown, exit equity, then MoM and IRR.                                  |
| LBO-16 What happens to IRR if the purchase price increases, holding everything else constant? | LBO-108 If the sponsor has to fund a larger equity check, what happens to returns?                                                                                            | Both are answered by a bigger equity check for the same exit proceeds lowering MoM and IRR.                                                             |
| LBO-61 What is a buy-and-build strategy?                                                      | LBO-119 Why might a sponsor be attracted to a company in a fragmented industry?                                                                                               | A fragmented industry appeals because it enables buy-and-build: a platform plus cheaper add-ons gaining scale and multiple arbitrage.                   |
| LBO-83 How would you use a downside case in an LBO returns analysis?                          | LBO-110 Why do sponsors model multiple cases like base, upside, and downside?                                                                                                 | Both are answered by showing the range of outcomes, with the downside case testing debt service and the return floor.                                   |
| LBO-26 What happens to IRR and MoM if you increase leverage?                                  | LBO-147 Does adding more debt always increase an LBO's IRR?                                                                                                                   | More leverage raises IRR and MoM only while the return on the business beats the after-tax cost of the extra debt.                                      |
| LBO-26 What happens to IRR and MoM if you increase leverage?                                  | LBO-175 In an LBO returns analysis, why might a strategy of lower leverage produce a higher expected IRR than higher leverage?                                                | Lower leverage can win when incremental debt costs more than the business returns, which is the caveat in the leverage-and-returns answer.              |

</details>

### Modeling

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 0 → 3                 | 24 → 12             | 111 → 6               | 15 → 122             | 10 / 3 / ~5                   |
| PE        | 0 → 4                 | 24 → 17             | 85 → 8                | 41 → 115             | 16 / 5 / ~8                   |
| RX        | 0 → 2                 | 17 → 10             | 68 → 8                | 65 → 122             | 10 / 3 / ~6                   |
| HF / ER   | 0 → 3                 | 17 → 11             | 51 → 5                | 82 → 124             | 13 / 4 / ~7                   |
| Corp FP&A | 5 → 9                 | 47 → 30             | 89 → 25               | 14 → 85              | 30 / 10 / ~25                 |
| S&T       | 0 → 0                 | 0 → 2               | 21 → 4                | 129 → 134            | 1 / 0 / ~1                    |

<details><summary>10 merges</summary>

| Kept                                                                                                | Merged in                                                                                                                                           | Why                                                                                                                                                                            |
| --------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| FM-10 Why do many modelers prefer INDEX/MATCH over VLOOKUP?                                         | FM-63 A VLOOKUP was working fine, but after someone inserted a column it started returning the wrong values. Why?                                   | VLOOKUP's hardcoded column index number breaking when a column is inserted is the core reason modelers prefer INDEX/MATCH.                                                     |
| FM-11 What's the difference between relative and absolute cell references, and when does it matter? | FM-108 Give an example of when you'd use a mixed reference like $A1 or A$1.                                                                         | Mixed references that lock only the row or the column, used when a formula is copied both across and down, are part of the relative-vs-absolute answer.                        |
| FM-13 How do you set up a two-variable data table in Excel?                                         | FM-88 In a two-variable data table, what goes in the top-left corner cell?                                                                          | Linking the output you want to sensitize in the top-left corner is the first step of setting up a two-variable data table.                                                     |
| FM-64 Why does a data table need its input cells on the same sheet?                                 | FM-144 The input you want to sensitize lives on an assumptions sheet, but you need the data table on a separate output sheet. How do you handle it? | Both are answered by Excel requiring data table input cells on the same sheet, with the workaround of a local input cell on the output sheet that the assumption links to.     |
| FM-56 How do you build a balance check in a model?                                                  | FM-84 What should the balance check show, and how much of a difference is acceptable?                                                               | A balance check is total assets minus liabilities and equity, which should be zero every period, rounded or given a tolerance for floating-point noise.                        |
| FM-56 How do you build a balance check in a model?                                                  | FM-149 Your balance check shows 0.0000001 instead of zero. Is that a problem, and how do you handle it?                                             | A 0.0000001 difference is floating-point rounding, which is why the balance check is wrapped in ROUND or a tolerance.                                                          |
| FM-8 Your balance sheet doesn't balance. What do you do?                                            | FM-135 You've inherited a large model from someone else and the balance sheet doesn't balance. How do you approach it?                              | Same process for any model: find the first period the check fails, match the size of the gap to a line item, then trace every balance sheet change to the cash flow statement. |
| FM-54 How can the size of the imbalance help you find the error?                                    | FM-104 The difference is exactly twice the change in accounts payable. What's likely wrong?                                                         | An imbalance of exactly twice a line item, here the change in payables, points to a sign error on that item on the cash flow statement.                                        |
| FM-46 How do you forecast capex and depreciation, and how do you keep them consistent?              | FM-125 You're reviewing a model where revenue grows 8% a year but capex falls below D&A in every forecast year. What's the issue?                   | The capex/D&A consistency check is that a growing business needs capex above depreciation, otherwise PP&E shrinks and the forecast does not hold together.                     |
| FM-51 What is a circuit breaker in a model with a circular reference, and how do you build one?     | FM-134 The model has a circular reference, and now the balance check and many cells show errors. What happened, and how do you fix it?              | An error caught in the circular loop keeps circulating, and flipping the circuit breaker off, fixing the cause and turning it back on clears it.                               |

</details>

### Markets

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 0 → 1                 | 22 → 7              | 122 → 6               | 235 → 344            | 6 / 2 / ~3                    |
| PE        | 0 → 0                 | 21 → 6              | 144 → 5               | 214 → 346            | 4 / 1 / ~2                    |
| RX        | 0 → 7                 | 28 → 22             | 85 → 14               | 266 → 321            | 20 / 7 / ~12                  |
| HF / ER   | 3 → 7                 | 32 → 22             | 183 → 16              | 164 → 319            | 23 / 8 / ~13                  |
| Corp FP&A | 0 → 0                 | 0 → 5               | 62 → 7                | 317 → 345            | 5 / 1 / ~4                    |
| S&T       | 6 → 17                | 58 → 51             | 212 → 46              | 109 → 260            | 50 / 18 / ~42                 |

<details><summary>22 merges</summary>

| Kept                                                                                             | Merged in                                                                                                     | Why                                                                                                                                                                                    |
| ------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| MKT-5 What is duration?                                                                          | MKT-193 Why do investors and banks care about duration?                                                       | Defining duration as a bond's price sensitivity to rates already says why investors and banks care: it is the main measure of interest rate risk they manage.                          |
| MKT-64 What is convexity?                                                                        | MKT-231 Why is positive convexity valuable to a bondholder?                                                   | Explaining convexity as the curvature of the price-yield line is explaining why positive convexity helps the holder: gains from falling yields exceed losses from equal rises.         |
| MKT-233 What is DV01, and how would you calculate it?                                            | MKT-302 What is DV01, and how would you use it for an interest rate swap?                                     | Same answer: DV01 is the dollar change for a one basis point move, roughly value times modified duration times 0.0001, whether the position is a bond or a swap.                       |
| MKT-8 What's the difference between maintenance and incurrence covenants?                        | MKT-195 How do covenant packages typically differ between high yield bonds and bank loans?                    | The covenant difference between bonds and loans is the maintenance-versus-incurrence answer: bonds carry incurrence covenants only, traditional loans add quarterly maintenance tests. |
| MKT-9 What is a bridge loan?                                                                     | MKT-129 Why would an acquirer need a bridge commitment in an M&A deal?                                        | A bridge loan is defined by why acquirers need one: committed financing that gives the seller certainty of funds until permanent bonds or loans can be issued.                         |
| MKT-69 What is commercial paper?                                                                 | MKT-197 Which companies can issue commercial paper?                                                           | Defining commercial paper as short-term unsecured debt of highly rated issuers answers who can issue it: large companies and institutions with top short-term ratings.                 |
| MKT-46 Why are IPOs typically priced at a discount, and why do they often pop on the first day?  | MKT-206 What does 'money left on the table' mean in an IPO?                                                   | Money left on the table is the cost of the IPO discount and first-day pop, which is the core of why IPOs are underpriced and pop.                                                      |
| MKT-142 What is a greenshoe, or overallotment option?                                            | MKT-335 Explain how underwriters use the greenshoe to stabilize the stock price after an IPO.                 | Explaining the greenshoe means explaining the 15% overallotment short and how underwriters cover it in the market or with the option to stabilize the price.                           |
| MKT-203 What's the difference between a firm commitment and a best-efforts underwriting?         | MKT-131 What's the difference between an underwritten and a best-efforts debt syndication?                    | Same idea in equity and debt: in a firm commitment or underwritten deal the banks bear the risk of unsold securities, in best efforts the issuer does.                                 |
| MKT-79 What is a direct listing, and how does it differ from an IPO?                             | MKT-256 What are the pros and cons of a direct listing for a company?                                         | How a direct listing differs from an IPO (no new money, no underwriters or discount, no lockup, auction price discovery) is the list of its pros and cons.                             |
| MKT-159 How would you value the company you're pitching?                                         | MKT-266 What's your price target and how did you get there?                                                   | Both are answered by the valuation method and multiple applied to your estimates that produce a specific price target and time frame.                                                  |
| MKT-90 What does event-driven investing mean?                                                    | MKT-98 What are special situations, and why do investors focus on them?                                       | Event-driven investing and special situations are the same thing: investing around corporate events like mergers, spin-offs, restructurings and index changes that cause a re-pricing. |
| MKT-28 What are the main risks of short selling?                                                 | MKT-280 Why is shorting harder than going long?                                                               | Why shorting is harder than going long is the list of short-selling risks: unlimited loss versus capped gain, positions that grow against you, borrow costs, recalls and squeezes.     |
| MKT-170 What is a value trap?                                                                    | MKT-188 How do you tell a genuinely undervalued stock from a value trap?                                      | A value trap is a cheap-looking stock in structural decline, and telling it apart means checking whether earnings power is stable or shrinking.                                        |
| MKT-160 What would make you exit the position?                                                   | MKT-172 When should a value investor sell?                                                                    | Same three sell triggers: the price reaches your target or intrinsic value, the thesis breaks, or a better opportunity appears.                                                        |
| MKT-49 How does a Fed rate hike work its way through the economy?                                | MKT-155 How does the Fed fight inflation?                                                                     | The Fed fights inflation by raising rates and tightening financial conditions, and the answer is the transmission chain through borrowing costs, asset prices and demand.              |
| MKT-342 Why might long-term Treasury yields rise even when the Fed is cutting rates?             | MKT-347 Why can long-term yields fall even while the Fed is aggressively hiking?                              | Same mechanic in reverse: long yields reflect expected future short rates, inflation and the term premium, not today's policy move.                                                    |
| MKT-85 Why does the yield curve normally slope upward?                                           | MKT-154 What determines the shape of the yield curve?                                                         | Both come down to the two drivers of the curve: expected future short rates and the term premium, which normally makes it slope upward.                                                |
| MKT-34 How do you follow the markets, and how would you answer 'What's going on in the markets?' | MKT-383 Where are the VIX, credit spreads, the dollar, oil and gold right now, and what are they telling you? | Answering what's going on in the markets is giving the levels and direction of the VIX, spreads, the dollar, oil and gold and tying them into one story.                               |
| MKT-109 What is an interest rate swap?                                                           | MKT-297 Why would a company enter into a fixed-for-floating interest rate swap? Give an example.              | An interest rate swap exchanges fixed and floating payments on a notional, and the standard explanation is a company swapping a floating loan to fixed to lock in its cost.            |
| MKT-39 What is securitization?                                                                   | MKT-112 Why do banks and other lenders securitize loans?                                                      | Explaining securitization covers why lenders do it: pooling loans into securities moves them off balance sheet, frees capital and provides cheaper funding.                            |
| MKT-61 What's the difference between fixed and floating rate debt?                               | MKT-228 Why would an investor prefer floating rate loans if they expect rates to rise?                        | The fixed-versus-floating answer includes who bears rate risk: floating coupons reset higher as rates rise, so the price stays near par while fixed-rate bonds lose value.             |

</details>

### Behavioral

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 5 → 5                 | 29 → 22             | 126 → 13              | 7 → 114              | 20 / 5 / ~10                  |
| PE        | 6 → 5                 | 22 → 21             | 129 → 12              | 11 → 116             | 20 / 5 / ~10                  |
| RX        | 5 → 5                 | 29 → 21             | 127 → 12              | 6 → 116              | 19 / 5 / ~11                  |
| HF / ER   | 6 → 5                 | 32 → 23             | 117 → 13              | 13 → 113             | 22 / 5 / ~12                  |
| Corp FP&A | 5 → 5                 | 28 → 21             | 97 → 19               | 37 → 109             | 20 / 5 / ~17                  |
| S&T       | 5 → 5                 | 33 → 22             | 97 → 17               | 32 → 110             | 20 / 5 / ~17                  |

<details><summary>13 merges</summary>

| Kept                                                                                        | Merged in                                                                                                                  | Why                                                                                                                                                                 |
| ------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| BEH-2 Tell me about yourself.                                                               | BEH-44 Give me the 30-second version of your background.                                                                   | The 30-second version is the same self-introduction cut to its headline: who you are, the through-line of your background, and why you're here.                     |
| BEH-11 Why our firm?                                                                        | BEH-103 What do you think sets our firm apart from its competitors?                                                        | Both are answered with two or three researched, firm-specific differentiators (sector strength, deals, culture you saw firsthand), not generic praise.              |
| BEH-13 Why should we hire you over the other candidates?                                    | BEH-107 What sets you apart from other people in your class?                                                               | Both ask for your two or three relevant, evidence-backed differentiators versus the other candidates.                                                               |
| BEH-21 What is your greatest weakness?                                                      | BEH-137 Okay, give me another weakness.                                                                                    | The follow-up wants the same thing as the original: a genuine, non-fatal weakness plus what you're doing about it, so you prepare two.                              |
| BEH-21 What is your greatest weakness?                                                      | BEH-80 What's a skill you're actively working to improve right now?                                                        | A skill you're working to improve is the softened weakness question: name a real, job-relevant gap and the concrete steps you're taking.                            |
| BEH-21 What is your greatest weakness?                                                      | BEH-138 What would your harshest critic say about you?                                                                     | What your harshest critic would say is the weakness question through someone else's eyes: a fair, real critique and how you're addressing it.                       |
| BEH-5 What are your greatest strengths?                                                     | BEH-54 What would your previous manager say about you?                                                                     | What your manager would say is a strengths question: two or three job-relevant qualities, each backed by a concrete example the manager would confirm.              |
| BEH-14 Your MD and your VP both give you urgent tasks due at the same time. What do you do? | BEH-15 You've been given two assignments from two deal teams with the same deadline. How do you prioritize?                | Same conflicting-deadlines answer: weigh the stakes of each, tell both requesters right away, and let the seniors agree the order rather than silently picking one. |
| BEH-14 Your MD and your VP both give you urgent tasks due at the same time. What do you do? | BEH-109 An associate asks you to drop everything for a new request while you're finishing your VP's model. What do you do? | An associate's new request against your VP's model is the same two-seniors conflict: ask about urgency, be transparent with both, and get them to settle priority.  |
| BEH-35 How do you balance speed and accuracy?                                               | BEH-111 When time is short, how do you decide what "good enough" looks like?                                               | Both are answered by keeping the key numbers and client-facing content exact while trimming polish and secondary work when time is short.                           |
| BEH-34 How would you tell your MD that you made an error?                                   | BEH-115 After your MD has praised your analysis, you discover a mistake in it. What do you do?                             | Finding a mistake after praise gets the same answer as telling the MD about any error: raise it promptly and plainly, with the impact and the corrected version.    |
| BEH-55 Tell me about a piece of critical feedback you received and what you did with it.    | BEH-62 Tell me about a time your work came back covered in corrections.                                                    | Work returned covered in corrections is a critical-feedback story: take it without defensiveness, understand the comments, fix them and change how you work.        |
| BEH-70 Tell me about a time you failed.                                                     | BEH-139 Tell me about a goal you set and didn't achieve.                                                                   | A goal you set and missed is a failure story: real stakes, your own share of it, and what you learned and changed.                                                  |

</details>

### Industry

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 1 → 1                 | 14 → 5              | 184 → 5               | 3 → 181              | 4 / 1 / ~2                    |
| PE        | 2 → 1                 | 12 → 6              | 164 → 5               | 25 → 180             | 4 / 1 / ~2                    |
| RX        | 4 → 8                 | 22 → 20             | 53 → 12               | 126 → 159            | 20 / 7 / ~12                  |
| HF / ER   | 0 → 3                 | 11 → 14             | 158 → 10              | 32 → 167             | 14 / 4 / ~8                   |
| Corp FP&A | 0 → 0                 | 5 → 4               | 58 → 6                | 138 → 181            | 4 / 1 / ~3                    |
| S&T       | 0 → 0                 | 0 → 2               | 29 → 5                | 172 → 184            | 2 / 1 / ~2                    |

<details><summary>10 merges</summary>

| Kept                                                                                                         | Merged in                                                                                      | Why                                                                                                                                                                                      |
| ------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| IND-200 How would you build a 13-week cash flow forecast, and what would you look for when reviewing one?    | IND-135 What is a 13-week cash flow model and why is it used in restructuring?                 | Both are answered by explaining the week-by-week receipts-and-disbursements forecast that shows whether a distressed company runs out of cash, and how it is built.                      |
| IND-71 Why would you use mid-cycle earnings to value a cyclical industrial company?                          | IND-179 Why might a cyclical company look expensive on a P/E basis at the bottom of the cycle? | Same mechanic: a cyclical's earnings at any point sit above or below the sustainable level, so trough earnings inflate the P/E and investors value it on normalized, mid-cycle earnings. |
| IND-72 What is operating leverage and why does it matter for industrials?                                    | IND-153 How does a company's cost structure affect its risk?                                   | Both are answered by operating leverage: a mostly fixed cost base makes profits rise and fall much faster than revenue, so it raises risk.                                               |
| IND-14 What are synergies, and which type is more credible?                                                  | IND-115 What synergies would you highlight in an acquisition pitch?                            | An applied wording of the same answer: cost synergies are the concrete, credible ones to lead with and revenue synergies are less certain.                                               |
| IND-87 Why does it matter how a deal was financed?                                                           | IND-148 How does the way a deal is financed affect whether you'd do it?                        | Same answer: cash or debt is cheaper and avoids dilution but adds leverage, while stock shares risk and upside with the seller and dilutes the buyer.                                    |
| IND-185 How would you think about antitrust risk when evaluating a deal?                                     | IND-157 How would you address antitrust risk when pitching an acquisition?                     | Same answer whether evaluating or pitching the deal: combined market shares and overlap in each relevant market, industry concentration, precedent rulings and possible remedies.        |
| IND-29 If you were pitching a company to a private equity firm, what would make it an attractive LBO target? | IND-46 If a private equity firm asked whether it should buy a company, what would you look at? | Both are answered by what makes a good LBO candidate: stable cash flows that support debt, a defensible market position, value-creation levers and a price that allows a good exit.      |
| IND-49 Why does customer concentration matter when evaluating a business?                                    | IND-151 The target gets 40% of its revenue from one customer. Would you still do the deal?     | An applied wording of customer concentration: losing a big customer hurts earnings and gives it bargaining power, so you check contract terms and tenure and price the risk in.          |
| IND-21 Walk me through a deal you've followed.                                                               | IND-22 What details should you know about a deal before discussing it in an interview?         | The details you should know (parties, price and multiples, premium, consideration and financing, rationale, reaction) are exactly the structure of walking through a deal.               |
| IND-53 How should you choose which deal to talk about in an interview?                                       | IND-118 How can you connect the deal you discuss to the group you're interviewing for?         | Both are answered by picking a deal in the group's sector or product area and emphasizing what that group cares about.                                                                   |

</details>

### Brainteasers

| Role      | Always before → after | Prep before → after | Rarely before → after | Never before → after | Target prep / always / rarely |
| --------- | --------------------- | ------------------- | --------------------- | -------------------- | ----------------------------- |
| IB        | 0 → 0                 | 1 → 2               | 78 → 4                | 116 → 169            | 2 / 0 / ~1                    |
| PE        | 0 → 0                 | 5 → 0               | 57 → 4                | 133 → 171            | 2 / 0 / ~1                    |
| RX        | 0 → 0                 | 0 → 2               | 36 → 3                | 159 → 170            | 2 / 0 / ~1                    |
| HF / ER   | 0 → 1                 | 4 → 10              | 162 → 8               | 29 → 157             | 9 / 2 / ~5                    |
| Corp FP&A | 0 → 0                 | 1 → 2               | 104 → 4               | 90 → 169             | 2 / 1 / ~2                    |
| S&T       | 2 → 8                 | 48 → 24             | 118 → 24              | 29 → 127             | 24 / 8 / ~20                  |

<details><summary>20 merges</summary>

| Kept                                                                                                                                     | Merged in                                                                                                                    | Why                                                                                                                                                                       |
| ---------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| BT-39 You flip a fair coin until you get heads. What's the expected number of flips?                                                     | BT-99 On average, how many rolls of a die does it take to get a 6?                                                           | Same geometric-waiting-time puzzle with a different probability: the expected number of tries until the first success is 1/p (2 flips for heads, 6 rolls for a 6).        |
| BT-75 Whenever you see "at least one" in a probability question, how should you approach it? Show me with three dice and at least one 6. | BT-68 What's the probability of rolling at least one 6 in four rolls of a die?                                               | Both are solved by the complement, 1 minus (5/6)^n, so the three-dice demonstration and the four-rolls version are the same answer with a different n.                    |
| BT-11 What's the Rule of 72, and how long does it take money to double at 8% a year?                                                     | BT-81 At 6% a year, about how long does it take an investment to double? To triple?                                          | Same Rule of 72 doubling-time calculation at a different rate (72/6 = 12 years); the tripling add-on is the same idea with 114.                                           |
| BT-11 What's the Rule of 72, and how long does it take money to double at 8% a year?                                                     | BT-150 An account earns 1% per month, compounded monthly. About how long does it take to double?                             | Same Rule of 72 doubling-time calculation, just in monthly units (72/1 = 72 months).                                                                                      |
| BT-11 What's the Rule of 72, and how long does it take money to double at 8% a year?                                                     | BT-110 If inflation runs at 3% a year, how long until money loses half its purchasing power?                                 | Losing half your purchasing power means prices doubling, so it is the Rule of 72 at 3% (about 24 years).                                                                  |
| BT-24 A private equity investment doubles over 5 years. What's the approximate IRR?                                                      | BT-25 An investment returns 3x its money over 5 years. What's the approximate IRR?                                           | Same multiple-to-IRR conversion with a different multiple: solve (1+r)^5 = 3, about 25%.                                                                                  |
| BT-24 A private equity investment doubles over 5 years. What's the approximate IRR?                                                      | BT-26 An LBO returns 2.5x over 5 years. Roughly what IRR is that?                                                            | Same multiple-to-IRR conversion with a different multiple: 2.5x over 5 years is about 20%.                                                                                |
| BT-24 A private equity investment doubles over 5 years. What's the approximate IRR?                                                      | BT-82 An investment doubles in 3 years. What's the annualized return?                                                        | Same doubling-to-annual-return conversion over a different period: the cube root of 2, about 26%.                                                                         |
| BT-24 A private equity investment doubles over 5 years. What's the approximate IRR?                                                      | BT-85 What annual return do you need to turn an investment into 4x over 6 years?                                             | Same multiple-to-IRR conversion: 4x over 6 years is one doubling every 3 years, about 26%.                                                                                |
| BT-24 A private equity investment doubles over 5 years. What's the approximate IRR?                                                      | BT-87 Someone claims a deal earned a 30% IRR by returning 2x over 4 years. Does that sound right?                            | Checking the claim means converting 2x over 4 years to an IRR (about 19%), the same calculation as the kept question.                                                     |
| BT-59 A company's revenue grew from $50 million to $100 million over 6 years. What's the CAGR?                                           | BT-181 Revenue triples from $100 million to $300 million over 10 years. Estimate the CAGR.                                   | Same CAGR-from-start-and-end calculation with different numbers: solve (1+g)^n = ending/starting.                                                                         |
| BT-58 Your money doubles every 7 years. How much will $10,000 be worth in 21 years?                                                      | BT-151 You invest $10,000 at 7% a year for 30 years. Roughly what's it worth?                                                | Both are answered by counting doublings (about three, so roughly 8x); the 7% version just needs the Rule of 72 first to get the doubling time.                            |
| BT-83 What's the present value of $1,000 received in 3 years, at a 10% discount rate?                                                    | BT-113 What's the present value of $1 received in 10 years at a 7% discount rate?                                            | Same present-value discounting of a single future amount, divide by (1+r)^n, with different numbers.                                                                      |
| BT-10 A stock falls 20% and then rises 20%. Is it back where it started?                                                                 | BT-86 One year a fund returns +50%, and the next year -50%. What's the average return, and what did investors actually earn? | Same lesson with bigger numbers: equal percentage gains and losses multiply to a net loss (1.5 x 0.5 = 0.75), so the arithmetic average overstates what investors earned. |
| BT-10 A stock falls 20% and then rises 20%. Is it back where it started?                                                                 | BT-79 A company raises prices 10%, and unit volume falls 10%. What happens to revenue?                                       | Price up 10% and volume down 10% is the same up-x/down-x mechanic as the stock question: 1.1 x 0.9 = 0.99, a 1% drop.                                                     |
| BT-9 What's 17 times 23?                                                                                                                 | BT-22 What's 48 times 52?                                                                                                    | Both are the difference-of-squares trick around a round midpoint: (a-b)(a+b) = a^2 - b^2.                                                                                 |
| BT-8 Your dinner bill is $86. What's a 15% tip?                                                                                          | BT-146 What's 8.25% sales tax on a $240 purchase?                                                                            | Same mental-math method: split the percentage into easy pieces anchored on 10% or 1% and add them up.                                                                     |
| BT-8 Your dinner bill is $86. What's a 15% tip?                                                                                          | BT-144 What's 3.5% of 2.4 billion?                                                                                           | Same mental-math method: split 3.5% into 3% plus 0.5%, anchored on 1%, just with a large number.                                                                          |
| BT-15 How would you value a painting?                                                                                                    | BT-97 How would you value a rare baseball card?                                                                              | Both are collectibles with no cash flows, valued from comparable auction sales adjusted for condition or grade, rarity, provenance and demand.                            |
| BT-159 How would you value a film before it is released?                                                                                 | BT-157 How would you value a Broadway show before it opens?                                                                  | Both are hit-driven entertainment projects valued before launch with a probability-weighted cash flow model across flop, moderate and hit scenarios.                      |

</details>
