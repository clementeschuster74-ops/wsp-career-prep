const RAW_FINANCE_CONCEPTS = [
  ["enterprise-value", "enterprise value", ["ev", "tev", "total enterprise value", "enterprise value"]],
  ["equity-value", "equity value", ["eqv", "equity value"]],
  ["valuation", "valuation", ["valuation"], ["value"]],
  ["free-cash-flow", "free cash flow", ["fcf", "free cash flow", "free cash flows"]],
  ["unlevered-free-cash-flow", "unlevered free cash flow", ["ufcf", "unlevered free cash flow", "unlevered free cash flows"]],
  ["levered-free-cash-flow", "levered free cash flow", ["lfcf", "levered free cash flow", "levered free cash flows"]],
  ["net-working-capital", "net working capital", ["nwc", "net working capital"]],
  ["purchase-price-allocation", "purchase price allocation", ["ppa", "purchase accounting", "purchase price allocation", "purchase price allocations"]],
  ["accretion-dilution", "accretion dilution", ["a d", "a and d", "accretion dilution", "accretion and dilution"]],
  ["depreciation-amortization", "depreciation and amortization", ["d and a", "depreciation amortization", "depreciation and amortization"]],
  ["capital-expenditures", "capital expenditures", ["capex", "capital expenditure", "capital expenditures"]],
  ["leveraged-buyout", "leveraged buyout", ["lbo", "leveraged buyout", "leveraged buyouts"]],
  ["private-equity-sponsor", "private equity sponsor", ["sponsor", "sponsors", "private equity sponsor", "private equity sponsors"]],
  ["restructuring", "restructuring", ["rx", "restructuring", "financial restructuring"]],
  ["discounted-cash-flow", "discounted cash flow", ["dcf", "discounted cash flow", "discounted cash flows"]],
  ["weighted-average-cost-of-capital", "weighted average cost of capital", ["wacc", "weighted average cost of capital"]],
  ["comparable-companies", "comparable companies", ["comps", "comparable companies", "comparable company"]],
  ["precedent-transactions", "precedent transactions", ["comparable acquisition analysis", "comparable transactions", "precedents", "precedent transaction", "precedent transactions", "transaction comps"]],
  ["mergers-acquisitions", "mergers and acquisitions", ["m and a", "merger acquisition", "mergers acquisitions", "mergers and acquisitions"]],
  ["ebitda", "ebitda", ["ebitda", "earnings before interest taxes depreciation amortization"]],
  ["ebit", "ebit", ["ebit", "earnings before interest and taxes"]],
  ["eps", "earnings per share", ["eps", "earnings per share"]],
  ["irr", "internal rate of return", ["irr", "internal rate of return"]],
  ["moic", "multiple on invested capital", ["moic", "multiple on invested capital", "multiple of invested capital"]],
  ["debt-paydown", "debt paydown", ["debt paydown", "deleveraging", "paid down debt", "pay down debt", "paying down debt"]],
  ["deferred-tax-liability", "deferred tax liability", ["deferred tax liability", "deferred tax liabilities", "dtl", "dtls"]],
  ["terminal-value", "terminal value", ["terminal value", "tv"]],
];

export function normalizeFinanceText(value) {
  return String(value ?? "")
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .replace(/&/gu, " and ")
    .toLocaleLowerCase("en-US")
    .replace(/[^a-z0-9]+/gu, " ")
    .trim()
    .replace(/\s+/gu, " ");
}

function includesPhrase(text, phrase) {
  return phrase.length > 0 && ` ${text} `.includes(` ${phrase} `);
}

function tokens(value) {
  const normalized = normalizeFinanceText(value);
  return normalized === "" ? [] : normalized.split(" ").filter((token) => token.length > 1);
}

export const FINANCE_CONCEPTS = Object.freeze(RAW_FINANCE_CONCEPTS.map(([
  id, canonical, aliases, standaloneAliases = [],
]) => Object.freeze({
  id,
  canonical,
  aliases: Object.freeze([...new Set([canonical, ...aliases])]),
  standaloneAliases: Object.freeze([...new Set(standaloneAliases.map(normalizeFinanceText))]),
})));

export function buildFinanceQuerySignals(value) {
  const normalized = normalizeFinanceText(value);
  const literalTokens = [...new Set(tokens(normalized))];
  const concepts = FINANCE_CONCEPTS.filter((concept) => (
    concept.aliases.map(normalizeFinanceText).some((alias) => includesPhrase(normalized, alias))
    || concept.standaloneAliases.includes(normalized)
  ));
  const canonicalPhrases = [...new Set(concepts.map(({ canonical }) => normalizeFinanceText(canonical)).filter(Boolean))];
  const expandedTokens = [...new Set([...literalTokens, ...canonicalPhrases.flatMap(tokens)])];
  return Object.freeze({
    normalized,
    literalTokens: Object.freeze(literalTokens),
    conceptIds: Object.freeze(concepts.map(({ id }) => id)),
    canonicalPhrases: Object.freeze(canonicalPhrases),
    expandedTokens: Object.freeze(expandedTokens),
  });
}

export function expandFinanceQuery(value) {
  const source = typeof value === "string" ? value : "";
  const signals = buildFinanceQuerySignals(source);
  if (signals.canonicalPhrases.length === 0) return source;
  return `${source}\n${signals.canonicalPhrases.join("\n")}`.normalize("NFC");
}
