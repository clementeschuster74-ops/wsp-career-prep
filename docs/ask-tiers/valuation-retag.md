# Valuation retag pilot

The first category re-rated against the agreed sizes: de-duplicated the way Accounting was, then
every remaining question rated for all six roles with a reason. A pilot for the method; nothing
else changed. Written for a finance reviewer to check before the same pass runs on the other nine
categories.

- **Branch:** `claude/retag-valuation-f7373c`
- **Files:** `src/data/variants/val-theory.json`, `val-intrinsic.json`, `val-relative.json` (new;
  they replace the section files in `src/data/questions/`, which stay as they were);
  `src/data/askTiers/valuation.json` (every rating rewritten); `src/data/concepts/valuation.json`
  (merged questions' tags removed).
- **Answers:** untouched. A merged question's wording becomes a variant of the one kept, and its
  number an alias, so old links and student history still find it.
- **Last updated:** October 9, 2026

## Counts per role

220 questions before, 205 after (15 merged). "Prep" is always + usually asked; "sometimes" is
extra practice (labeled Rarely asked). Before counts include the 15 merged questions.

| Role      | Prep before | Prep after | Always after | Sometimes before | Sometimes after | Never before | Never after |
| --------- | ----------: | ---------: | -----------: | ---------------: | --------------: | -----------: | ----------: |
| IB        |          49 |         66 |            6 |              165 |              25 |            6 |         114 |
| PE        |          36 |         51 |            6 |              158 |              22 |           26 |         132 |
| RX        |          32 |         30 |            4 |              127 |              15 |           61 |         160 |
| HF / ER   |          45 |         63 |            5 |              145 |              22 |           30 |         120 |
| Corp FP&A |          10 |         25 |            1 |              119 |              13 |           91 |         167 |
| S&T       |           3 |          3 |            0 |               68 |              12 |          149 |         190 |

Targets were roughly 50–70 prep and 15–25 sometimes for IB, PE and HF/ER, fewer for the others.

- **Prep grew** for IB (49 to 66), PE (36 to 51), HF/ER (45 to 63) and FP&A (10 to 25). The old
  ratings put most of the Red Book's standard valuation questions (mid-year convention, cost of
  debt, industry beta, LTM, trailing vs forward multiples) at sometimes. Bank-wide IB prep is now
  307, inside 250–350, but the other categories still need the same pass, so the per-category
  shares should be checked once they're done.
- **Sometimes shrank** from 120–165 to 12–25: each role's list was picked question by question
  (below). Everything not picked is never.
- **Never** now holds most of the bank for every role (114 to 190 of 205). Never-asked questions
  stay browsable in All Questions.

## How it was done

1. **Merges.** Two questions merge when a good answer to one is a good answer to the other. The kept
   question is the broader, more commonly asked wording, keeping its number and id;
   the dropped one's wording and any variants it had become variants, its number an alias. Applied
   wordings of the same idea (staples vs software for "DCF or comps?") count as the same question;
   calculations stay separate from the concept they drill.
2. **Ratings.** Each question was rated per role from the bank itself, the Red Book's Valuation
   chapter (it lists the most-asked questions first; used as a reference, none of its text is
   copied), and general knowledge of undergraduate front-office interviews. Always stays rare: the
   few you'd be surprised not to get.
3. **Sometimes is chosen, not left over.** For each role a short list of questions worth
   practicing beyond the prep: deeper follow-ups, judgment questions, sector cases, and a few
   calculation drills. Each role's list is below. Anything else is never.
4. **Cross-category duplicates** (the same question in LBO, Brainteasers or EV) are rated never here
   with the duplicate named in the reason, since merging across categories would touch files outside
   this pilot. See the list at the end.

## Merges

| Kept    | Kept wording                                                                                                        | Merged in                                                                                                             | Why                                                                                                                     |
| ------- | ------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| VAL-1   | What are the main ways to value a company?                                                                          | VAL-2: What's the difference between intrinsic and relative valuation?                                                | Both are answered by naming the two families, intrinsic and relative, and what each rests on.                           |
| VAL-61  | When would you rely more on a DCF than on comps, and vice versa?                                                    | VAL-152: Which method would you lean on for a mature consumer staples company versus an early-stage software company? | An applied wording of "when a DCF, when comps": stable cash flows favor a DCF, early-stage favors multiples.            |
| VAL-43  | What are the most important assumptions in a DCF?                                                                   | VAL-36: Which valuation method is most sensitive to assumptions, and which assumptions matter most?                   | Both come down to the DCF being driven by the discount rate and terminal value assumptions.                             |
| VAL-22  | Which valuation methodology usually gives the highest value, and why?                                               | VAL-18: Why do precedent transactions usually give higher values than trading comps?                                  | Both are answered by the control premium (and synergies) built into precedent transactions.                             |
| VAL-119 | What's the difference between a minority and a control valuation?                                                   | VAL-142: Why do trading comps give a minority, non-control value?                                                     | Why public trading prices are a minority value is the minority-vs-control answer.                                       |
| VAL-3   | What is free cash flow?                                                                                             | VAL-120: What is free cash flow meant to capture?                                                                     | Same definition: cash generated after operating costs, taxes and reinvestment.                                          |
| VAL-26  | What's the difference between CAGR and IRR?                                                                         | VAL-73: When are CAGR and IRR the same?                                                                               | When CAGR and IRR coincide (one cash flow in, one out) is the core of the CAGR-vs-IRR answer.                           |
| VAL-77  | What's the difference between a levered and an unlevered DCF, and why do bankers usually use the unlevered version? | VAL-62: Does an unlevered DCF give you enterprise value or equity value?                                              | An unlevered DCF giving enterprise value is the first half of the levered-vs-unlevered answer.                          |
| VAL-138 | Why is the dividend discount model a poor fit for many companies?                                                   | VAL-140: What kind of company is a dividend discount model best suited for?                                           | Where a DDM fits (steady dividend payers) is the flip side of where it does not (non-payers, growth companies).         |
| VAL-173 | How does a dividend discount model differ from a DCF?                                                               | VAL-52: What is the dividend discount model?                                                                          | Defining the DDM and contrasting it with a DCF give the same answer: dividends at the cost of equity give equity value. |
| VAL-33  | Why might two companies in the same industry trade at very different multiples?                                     | VAL-56: If a company trades at a higher multiple than its peers, what does that tell you?                             | Same drivers: growth, margins, risk and capital efficiency explain a premium multiple.                                  |
| VAL-33  | Why might two companies in the same industry trade at very different multiples?                                     | VAL-101: Why might a company trade at a discount to its peers?                                                        | Same drivers, read in reverse: slower growth, lower margins or more risk explain a discount.                            |
| VAL-33  | Why might two companies in the same industry trade at very different multiples?                                     | VAL-148: Why do different industries trade at different average multiples?                                            | Same drivers at the industry level: growth, profitability, capital intensity and risk.                                  |
| VAL-21  | How do you match the numerator and denominator of a valuation multiple?                                             | VAL-107: Why doesn't EV/Net Income or Price/EBITDA make sense?                                                        | EV/Net Income and P/EBITDA are the standard examples of a mismatched numerator and denominator.                         |
| VAL-60  | When is price-to-book value a useful multiple?                                                                      | VAL-186: When can price-to-book value be misleading?                                                                  | When P/B misleads (asset-light businesses) is the flip side of when it works (banks, insurers).                         |

Two cross-section merges: VAL-36 (Fundamentals) into VAL-43 (Intrinsic), VAL-18 (Relative) into
VAL-22 (Fundamentals). Their aliases live with the kept question; nothing else needed.

## What changed, per role

### IB

- **Into the prep:** VAL-7 Why do you discount future cash flows in a DCF?; VAL-42 What is the mid-year convention, and why use it?; VAL-46 How do you estimate a company's cost of debt?; VAL-78 A company is 60% equity and 40% debt. Its cost of equity is 12%, its pre-tax cost of debt is 6%, and its tax rate is 25%. What's the WACC?; VAL-50 What's the difference between systematic and unsystematic risk, and why does only systematic risk affect the cost of equity?; VAL-79 What's the formula for unlevering beta?; VAL-81 Why would you use an industry beta instead of the company's own regression beta?; VAL-82 What happens to a company's levered beta if it takes on more debt?; VAL-87 How do you sanity-check a terminal value?; VAL-135 Why do you discount terminal value back to the present?; VAL-90 Where does the multiple for the exit multiple method come from, and what's the catch?; VAL-92 What happens to a DCF valuation if the corporate tax rate is cut?; VAL-96 How would you value an early-stage startup where a DCF doesn't work well?; VAL-54 Should you use trailing or forward multiples in trading comps?; VAL-55 How do you calculate last-twelve-months figures?; VAL-100 The peer median EV/EBITDA is 9.0x. Your target has EBITDA of 50, net debt of 100 and 20 million diluted shares. What's the implied share price?; VAL-103 What are the pros and cons of precedent transactions?; VAL-185 Two companies have identical operations, but one has much more debt. How do their EV/EBITDA and P/E multiples compare?; VAL-69 EBIT is 100, the tax rate is 25%, D&A is 20, CapEx is 30 and net working capital increases by 10. What's unlevered free cash flow?; VAL-234 Why is WACC described as an opportunity cost?
- **Out of the prep:** VAL-232 Which company is worth more: one with $100 of assets or one with $200 of assets? (now sometimes)
- **Extra practice (sometimes):** VAL-116 What is a sum-of-the-parts valuation, and when would you use it?; VAL-117 When would you use a liquidation valuation?; VAL-190 How would you value a cyclical company, like a steel producer or a chipmaker?; VAL-119 What's the difference between a minority and a control valuation?; VAL-232 Which company is worth more: one with $100 of assets or one with $200 of assets?; VAL-113 Should you add back stock-based compensation when calculating free cash flow for a DCF?; VAL-26 What's the difference between CAGR and IRR?; VAL-76 How would you check whether the output of your DCF is reasonable?; VAL-47 Should you use book values or market values to weight debt and equity in WACC?; VAL-132 What is WACC for a company with no debt?; VAL-80 The median unlevered beta of a company's peers is 0.8. Your target has a debt-to-equity ratio of 50% and a 25% tax rate. What's its levered beta?; VAL-134 Which would you expect to have the higher beta: a regulated electric utility or a young technology company?; VAL-208 Why can't the perpetual growth rate be higher than WACC, and why should it be well below it?; VAL-171 Should you use the effective or the marginal tax rate in a DCF?; VAL-93 How do you account for net operating losses in a DCF?; VAL-94 Why don't you use a standard unlevered DCF to value a bank?; VAL-175 Why does a standard DCF break down for a deeply distressed company?; VAL-53 Why do you usually focus on the median rather than the mean of a comps set?; VAL-98 What is calendarization, and why do you need it in comps?; VAL-115 One of your comps trades at 30x EBITDA while the rest are around 10x. What do you do?; VAL-178 How do you calculate a control premium? Give an example.; VAL-60 When is price-to-book value a useful multiple?; VAL-108 When would you use EV/EBIT instead of EV/EBITDA?; VAL-146 What are some industry-specific valuation multiples?; VAL-213 How should operating leases be treated consistently in a DCF?

### PE

- **Into the prep:** VAL-41 How many years do you usually project in a DCF, and why?; VAL-76 How would you check whether the output of your DCF is reasonable?; VAL-77 What's the difference between a levered and an unlevered DCF, and why do bankers usually use the unlevered version?; VAL-78 A company is 60% equity and 40% debt. Its cost of equity is 12%, its pre-tax cost of debt is 6%, and its tax rate is 25%. What's the WACC?; VAL-30 Why do you unlever and relever beta?; VAL-79 What's the formula for unlevering beta?; VAL-31 Final-year free cash flow is 100, the long-term growth rate is 2%, and WACC is 10%. What's the terminal value, and what is it worth today if the projection period is five years?; VAL-88 Terminal value makes up 85% of your DCF. Is that a problem?; VAL-14 When would a DCF not be the right valuation method?; VAL-100 The peer median EV/EBITDA is 9.0x. Your target has EBITDA of 50, net debt of 100 and 20 million diluted shares. What's the implied share price?; VAL-19 What's the difference between trading comps and transaction comps?; VAL-21 How do you match the numerator and denominator of a valuation multiple?; VAL-34 When would you use EV/Revenue instead of EV/EBITDA?; VAL-66 How would you value a company with negative earnings?; VAL-69 EBIT is 100, the tax rate is 25%, D&A is 20, CapEx is 30 and net working capital increases by 10. What's unlevered free cash flow?; VAL-156 Why does it matter whether capital expenditures are for maintenance or growth?; VAL-26 What's the difference between CAGR and IRR?; VAL-230 If depreciation goes up by $10, what happens to a DCF and to enterprise value? Assume a 25% tax rate.
- **Out of the prep:** VAL-72 You invest 100 and receive 300 five years later, with nothing in between. What's your IRR? (now never); VAL-39 What's the difference between IRR and MOIC? (now never)
- **Extra practice (sometimes):** VAL-190 How would you value a cyclical company, like a steel producer or a chipmaker?; VAL-119 What's the difference between a minority and a control valuation?; VAL-232 Which company is worth more: one with $100 of assets or one with $200 of assets?; VAL-113 Should you add back stock-based compensation when calculating free cash flow for a DCF?; VAL-154 Do acquisitions belong in free cash flow?; VAL-124 What is free cash flow conversion?; VAL-158 Would you rather have a 30% IRR over one year or a 20% IRR over five years?; VAL-75 Where do the projections in a DCF come from?; VAL-46 How do you estimate a company's cost of debt?; VAL-81 Why would you use an industry beta instead of the company's own regression beta?; VAL-82 What happens to a company's levered beta if it takes on more debt?; VAL-87 How do you sanity-check a terminal value?; VAL-90 Where does the multiple for the exit multiple method come from, and what's the catch?; VAL-92 What happens to a DCF valuation if the corporate tax rate is cut?; VAL-93 How do you account for net operating losses in a DCF?; VAL-96 How would you value an early-stage startup where a DCF doesn't work well?; VAL-54 Should you use trailing or forward multiples in trading comps?; VAL-99 What adjustments do you make to comps' financials before calculating multiples?; VAL-103 What are the pros and cons of precedent transactions?; VAL-108 When would you use EV/EBIT instead of EV/EBITDA?; VAL-185 Two companies have identical operations, but one has much more debt. How do their EV/EBITDA and P/E multiples compare?; VAL-111 Which multiples would you use to value a subscription software company?

### RX

- **Into the prep:** VAL-46 How do you estimate a company's cost of debt?; VAL-93 How do you account for net operating losses in a DCF?; VAL-14 When would a DCF not be the right valuation method?; VAL-15 Walk me through how you build a set of trading comps.; VAL-17 Walk me through a precedent transactions analysis.
- **Out of the prep:** VAL-86 What long-term growth rate would you use in the perpetuity growth method? (now never); VAL-16 How do you choose the companies for a peer group? (now never); VAL-32 What are the pros and cons of trading comps? (now never); VAL-33 Why might two companies in the same industry trade at very different multiples? (now never); VAL-20 Why is EV/EBITDA used more often than P/E? (now sometimes); VAL-34 When would you use EV/Revenue instead of EV/EBITDA? (now sometimes); VAL-23 What are the pros and cons of a DCF? (now sometimes)
- **Extra practice (sometimes):** VAL-23 What are the pros and cons of a DCF?; VAL-64 How would you value a private company differently from a public one?; VAL-150 How is an LBO analysis used as a valuation method?; VAL-151 How would you value a company whose value is mostly in hard assets, like a REIT or an oil and gas producer?; VAL-194 How should a large underfunded pension plan be handled in a free cash flow-based valuation?; VAL-77 What's the difference between a levered and an unlevered DCF, and why do bankers usually use the unlevered version?; VAL-30 Why do you unlever and relever beta?; VAL-88 Terminal value makes up 85% of your DCF. Is that a problem?; VAL-166 Can you use a negative terminal growth rate?; VAL-213 How should operating leases be treated consistently in a DCF?; VAL-183 How should distressed sales be treated in a precedent transactions set?; VAL-34 When would you use EV/Revenue instead of EV/EBITDA?; VAL-227 Why are airlines and retailers often valued on EV/EBITDAR?; VAL-20 Why is EV/EBITDA used more often than P/E?; VAL-19 What's the difference between trading comps and transaction comps?

### HF / ER

- **Into the prep:** VAL-76 How would you check whether the output of your DCF is reasonable?; VAL-161 How do you project the main line items that feed unlevered free cash flow?; VAL-78 A company is 60% equity and 40% debt. Its cost of equity is 12%, its pre-tax cost of debt is 6%, and its tax rate is 25%. What's the WACC?; VAL-30 Why do you unlever and relever beta?; VAL-79 What's the formula for unlevering beta?; VAL-31 Final-year free cash flow is 100, the long-term growth rate is 2%, and WACC is 10%. What's the terminal value, and what is it worth today if the projection period is five years?; VAL-87 How do you sanity-check a terminal value?; VAL-92 What happens to a DCF valuation if the corporate tax rate is cut?; VAL-96 How would you value an early-stage startup where a DCF doesn't work well?; VAL-173 How does a dividend discount model differ from a DCF?; VAL-100 The peer median EV/EBITDA is 9.0x. Your target has EBITDA of 50, net debt of 100 and 20 million diluted shares. What's the implied share price?; VAL-19 What's the difference between trading comps and transaction comps?; VAL-34 When would you use EV/Revenue instead of EV/EBITDA?; VAL-60 When is price-to-book value a useful multiple?; VAL-185 Two companies have identical operations, but one has much more debt. How do their EV/EBITDA and P/E multiples compare?; VAL-146 What are some industry-specific valuation multiples?; VAL-111 Which multiples would you use to value a subscription software company?; VAL-190 How would you value a cyclical company, like a steel producer or a chipmaker?; VAL-113 Should you add back stock-based compensation when calculating free cash flow for a DCF?; VAL-230 If depreciation goes up by $10, what happens to a DCF and to enterprise value? Assume a 25% tax rate.
- **Out of the prep:** VAL-184 Company A trades at 20x earnings with 10% expected growth. Company B trades at 30x with 20% growth. Which looks cheaper? (now never)
- **Extra practice (sometimes):** VAL-22 Which valuation methodology usually gives the highest value, and why?; VAL-192 How can you use a DCF to test the market's expectations instead of estimating value?; VAL-232 Which company is worth more: one with $100 of assets or one with $200 of assets?; VAL-112 Why do you tax EBIT instead of using the company's actual tax expense in unlevered FCF?; VAL-153 Why do you exclude non-recurring items when projecting free cash flow?; VAL-121 Is negative free cash flow always a bad sign?; VAL-75 Where do the projections in a DCF come from?; VAL-134 Which would you expect to have the higher beta: a regulated electric utility or a young technology company?; VAL-207 How does operating leverage affect beta?; VAL-208 Why can't the perpetual growth rate be higher than WACC, and why should it be well below it?; VAL-90 Where does the multiple for the exit multiple method come from, and what's the catch?; VAL-211 How does return on invested capital affect terminal value?; VAL-94 Why don't you use a standard unlevered DCF to value a bank?; VAL-138 Why is the dividend discount model a poor fit for many companies?; VAL-217 How would you value a biotech company whose value depends on whether its drug gets approved?; VAL-97 What do you do if there aren't any good comparable companies?; VAL-99 What adjustments do you make to comps' financials before calculating multiples?; VAL-115 One of your comps trades at 30x EBITDA while the rest are around 10x. What do you do?; VAL-220 How can a regression of multiples against growth help position the target within its comps?; VAL-226 If a company borrows money to buy back shares, what happens to its P/E?; VAL-188 What are the limitations of EV/Revenue multiples?; VAL-228 How is price-to-book value related to return on equity?

### Corp FP&A

- **Into the prep:** VAL-7 Why do you discount future cash flows in a DCF?; VAL-43 What are the most important assumptions in a DCF?; VAL-161 How do you project the main line items that feed unlevered free cash flow?; VAL-9 How do you calculate the cost of equity?; VAL-44 Why do you use the after-tax cost of debt in WACC?; VAL-78 A company is 60% equity and 40% debt. Its cost of equity is 12%, its pre-tax cost of debt is 6%, and its tax rate is 25%. What's the WACC?; VAL-28 What happens to WACC if a company takes on more debt?; VAL-29 What happens to a DCF valuation if interest rates rise?; VAL-10 What is beta?; VAL-11 What is terminal value, and why do you need it in a DCF?; VAL-12 What are the two ways to calculate terminal value?; VAL-92 What happens to a DCF valuation if the corporate tax rate is cut?; VAL-157 What happens to free cash flow if a company starts paying its suppliers more slowly?; VAL-40 How are IRR and NPV related?; VAL-234 Why is WACC described as an opportunity cost?
- **Out of the prep:** none
- **Extra practice (sometimes):** VAL-61 When would you rely more on a DCF than on comps, and vice versa?; VAL-23 What are the pros and cons of a DCF?; VAL-24 What's the difference between unlevered and levered free cash flow?; VAL-121 Is negative free cash flow always a bad sign?; VAL-156 Why does it matter whether capital expenditures are for maintenance or growth?; VAL-26 What's the difference between CAGR and IRR?; VAL-76 How would you check whether the output of your DCF is reasonable?; VAL-130 What does a sensitivity table show in a DCF, and which inputs usually go on it?; VAL-230 If depreciation goes up by $10, what happens to a DCF and to enterprise value? Assume a 25% tax rate.; VAL-45 Why is the cost of equity higher than the cost of debt?; VAL-163 Why is it a problem to use one company-wide WACC to value very different divisions?; VAL-86 What long-term growth rate would you use in the perpetuity growth method?; VAL-15 Walk me through how you build a set of trading comps.

### S&T

- **Into the prep:** none
- **Out of the prep:** none
- **Extra practice (sometimes):** VAL-3 What is free cash flow?; VAL-70 What's the difference between EBITDA and free cash flow?; VAL-123 What is free cash flow yield?; VAL-6 Walk me through a DCF.; VAL-8 What is WACC, and how do you calculate it?; VAL-10 What is beta?; VAL-133 What do a beta of 1, a beta of 0, and a negative beta mean?; VAL-84 Can a stock with very high price volatility have a low beta?; VAL-33 Why might two companies in the same industry trade at very different multiples?; VAL-20 Why is EV/EBITDA used more often than P/E?; VAL-59 What is the PEG ratio, and why use it?; VAL-226 If a company borrows money to buy back shares, what happens to its P/E?

## Borderline calls for a finance reviewer

1. **Always is used sparingly:** VAL-1 (main ways to value), VAL-4 (unlevered FCF), VAL-6 (walk me
   through a DCF) and VAL-8 (WACC) for every role that covers valuation; VAL-12 (two terminal value
   methods) for IB, PE and HF/ER; VAL-15 (walk me through comps) for IB; VAL-24 (levered vs unlevered
   FCF) for PE. Should VAL-20 (EV/EBITDA vs P/E) or VAL-27 (EV to share price) be always for IB?
2. **IB prep is 66.** The ones most likely to be too much: VAL-48 risk-free rate, VAL-49 equity
   risk premium, VAL-55 LTM, VAL-135 why discount TV, VAL-234 WACC as opportunity cost, VAL-7 why
   discount cash flows. Each is short and in the Red Book, which is why they're in.
3. **Calculation drills in the prep** (VAL-69 UFCF, VAL-78 WACC, VAL-31 terminal value, VAL-100
   comps to share price): rated usually for IB, PE and HF/ER as practice of the formula, though an
   interviewer asks for the concept more often than these exact numbers.
4. **Restructuring:** comps, precedents and terminal value methods (VAL-15, VAL-17, VAL-85) moved
   up to usually; distressed DCF (VAL-175), distressed EV (VAL-233), liquidation (VAL-117) and NOLs
   (VAL-93) are usually. Is 30 prep right for RX valuation?
5. **Corporate FP&A** went from 10 to 25 prep, weighted to FCF, capital budgeting (VAL-231, VAL-40,
   VAL-131), WACC and growth rates. Is comps (VAL-15) as sometimes right for FP&A?
6. **S&T** keeps 3 prep (VAL-1, VAL-29 rates and valuation, VAL-147 high P/E) and 12 sometimes. Too
   thin, or right for a low-priority category?
7. **Merges that may be too aggressive:** VAL-52 into VAL-173 (what is a DDM vs how it differs from
   a DCF) and VAL-148 into VAL-33 (industry-level vs company-level multiples). Both kept answers
   cover the merged question, but less directly.
8. **Not merged, but close:** VAL-30 / VAL-79 (why vs how to unlever beta), VAL-66 / VAL-34
   (negative earnings vs EV/Revenue), VAL-175 / VAL-233 (why a DCF fails in distress vs how to value
   it), VAL-17 / VAL-19 (walk through precedents vs trading vs transaction comps). Kept apart
   because the answers differ; a reviewer may disagree.
9. **HF/ER emphasis:** multiples questions (P/E weaknesses, EV/EBIT, PEG, P/B, what drives
   EV/EBITDA) are usually for HF/ER and mostly never elsewhere.

## Cross-category duplicates to merge later

Rated never in Valuation, with the owner named in the reason. Merge them when that category is
re-tagged.

| Valuation                           | Duplicate of                 |
| ----------------------------------- | ---------------------------- |
| VAL-39 IRR vs MOIC                  | LBO-24                       |
| VAL-74 IRR from doubling your money | LBO-14, BT-82                |
| VAL-114 early exit and IRR/MOIC     | LBO-47, LBO-145              |
| VAL-126 why PE focuses on IRR       | LBO-12                       |
| VAL-195 dividend recap and IRR/MOIC | LBO-74                       |
| VAL-71 CAGR 100 to 200              | BT-59                        |
| VAL-72 IRR on 3x in five years      | BT-25                        |
| VAL-137 basic vs diluted shares     | EV's diluted share questions |

The other direction (Valuation keeps the question; the other category should merge into it):
EV-68 into VAL-28 (WACC and leverage), EV-137 into VAL-30 (unlever and relever beta), MA-29 vs
VAL-178 (control premium), IND-123 vs VAL-94 (valuing a bank).

## Not done here

- The "Occasionally asked" label became "Rarely asked" in a follow-up commit on this branch.
- No other category touched.
- The kept questions don't have a `title` field (Accounting's variants files do; the app drops it).
