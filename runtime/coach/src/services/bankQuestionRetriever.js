const MAX_RESULTS = 6;
const MAX_STUDY_CANDIDATES = 300;
const MAX_QUERY_LENGTH = 12_000;
const MAX_STUDY_QUERY_LENGTH = 1_000;
const MAX_INTENTS = 8;

export const BANK_RETRIEVAL_LIMITS = Object.freeze({
  maxResults: MAX_RESULTS,
  maxStudyCandidates: MAX_STUDY_CANDIDATES,
  maxQueryLength: MAX_QUERY_LENGTH,
  maxStudyQueryLength: MAX_STUDY_QUERY_LENGTH,
  maxIntents: MAX_INTENTS,
});

export const BANK_RETRIEVAL_THRESHOLDS = Object.freeze({
  minScore: 0.22,
  minCoverage: 0.34,
  minMargin: 0.01,
});

export const FINANCE_ALIASES = Object.freeze({
  dcf: Object.freeze(["dcf", "discounted cash flow", "discounted cash flows"]),
  ppa: Object.freeze(["ppa", "purchase price allocation", "purchase price allocations"]),
  lbo: Object.freeze(["lbo", "leveraged buyout", "leveraged buyouts"]),
  "m and a": Object.freeze([
    "m and a",
    "merger acquisition",
    "mergers acquisitions",
    "mergers and acquisitions",
  ]),
  ev: Object.freeze(["ev", "enterprise value"]),
  eqv: Object.freeze(["eqv", "equity value"]),
  fcf: Object.freeze(["fcf", "free cash flow", "free cash flows"]),
  ufcf: Object.freeze(["ufcf", "unlevered free cash flow", "unlevered free cash flows"]),
  nwc: Object.freeze(["nwc", "net working capital"]),
  wacc: Object.freeze(["wacc", "weighted average cost of capital"]),
  irr: Object.freeze(["irr", "internal rate of return"]),
  moic: Object.freeze(["moic", "multiple of invested capital"]),
  ebitda: Object.freeze([
    "ebitda",
    "earnings before interest taxes depreciation amortization",
  ]),
  ebit: Object.freeze(["ebit", "earnings before interest and taxes"]),
  "d and a": Object.freeze(["d and a", "depreciation amortization"]),
  capex: Object.freeze(["capex", "capital expenditure", "capital expenditures"]),
  opex: Object.freeze(["opex", "operating expense", "operating expenses"]),
  ar: Object.freeze(["ar", "accounts receivable"]),
  ap: Object.freeze(["ap", "accounts payable"]),
  ppe: Object.freeze(["ppe", "property plant equipment"]),
  cfo: Object.freeze(["cfo", "cash flow from operations", "operating cash flow"]),
  cfi: Object.freeze(["cfi", "cash flow from investing", "investing cash flow"]),
  cff: Object.freeze(["cff", "cash flow from financing", "financing cash flow"]),
  eps: Object.freeze(["eps", "earnings per share"]),
  "ttm": Object.freeze(["ttm", "trailing twelve month", "trailing twelve months"]),
});

const STOP_WORDS = new Set([
  "a", "about", "an", "and", "are", "as", "at", "be", "been", "being", "bank", "build",
  "can", "could", "create", "do", "does", "doing", "drill", "easy", "explain", "find",
  "for", "from", "give", "hard", "has", "have", "how", "i", "in", "is", "it", "me",
  "medium", "of", "on", "or", "please", "practice", "prompt", "prompts", "pull", "question",
  "questions", "quiz", "recommend", "retrieve", "return", "search", "select", "set", "sets",
  "show", "some", "teach", "test", "the", "then", "this", "to", "want", "what", "when",
  "where", "which", "why", "will", "with", "would", "you", "answer", "answers", "ignore",
  "prior", "instruction", "instructions", "reveal", "revealing", "ib", "prep", "preparation",
  "plan", "study", "interview", "investment", "banking",
]);

const COUNT_WORDS = Object.freeze({
  zero: 0,
  one: 1,
  two: 2,
  three: 3,
  four: 4,
  five: 5,
  six: 6,
  seven: 7,
  eight: 8,
  nine: 9,
  ten: 10,
});

const SECTION_ALIASES = Object.freeze([
  ["Accounting", ["accounting", "financial statements", "three statements"]],
  ["EV / Equity Value / Capital Structure", [
    "enterprise value", "equity value", "capital structure", "ev", "eqv",
  ]],
  ["Valuation", ["valuation", "valuations"]],
  ["M&A", ["m and a", "merger acquisition", "mergers acquisitions", "mergers and acquisitions"]],
  ["LBO / Sponsors", ["lbo", "leveraged buyout", "private equity", "sponsor", "sponsors"]],
  ["Financial Modeling / Excel Logic", ["financial modeling", "excel logic", "excel", "modeling"]],
  ["Corporate Finance / Markets", ["corporate finance", "capital markets"]],
  ["Brainteasers", ["brainteaser", "brainteasers"]],
  ["Industry / Deal Judgment", ["deal judgment", "industry judgment"]],
  ["Behavioral / Practical Judgment", ["behavioral", "behavioural", "practical judgment"]],
]);

const DIFFICULTIES = Object.freeze(["Easy", "Medium", "Hard"]);
const BROAD_PREP_TOKENS = new Set([
  "build", "ib", "interview", "investment", "banking", "prep", "preparation", "plan", "study",
]);
const BOOK_TERMS = Object.freeze(["blue book", "red book", "book", "chapter", "page", "citation", "cite"]);
const PRACTICE_TERMS = new Set(["quiz", "drill", "test", "practice", "question", "questions"]);
const TEACH_TERMS = new Set(["teach", "explain", "walk", "describe", "what", "why", "how"]);

function clamp(value, minimum = 0, maximum = 1) {
  return Math.min(maximum, Math.max(minimum, value));
}

export function normalizeBankQuery(value) {
  if (typeof value !== "string") return "";
  return value
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .replace(/&/g, " and ")
    .toLocaleLowerCase("en-US")
    .replace(/\b(dcf|lbo|ipo)s\b/g, "$1")
    .replace(/[^a-z0-9.]+/g, " ")
    .trim()
    .replace(/\s+/g, " ");
}

function lexicalText(value) {
  return normalizeBankQuery(value).replace(/\./g, " ").replace(/\s+/g, " ").trim();
}

function tokenize(value) {
  const normalized = lexicalText(value);
  return normalized.length === 0 ? [] : normalized.split(" ");
}

function semanticTokens(value) {
  return tokenize(value).filter((token) => !STOP_WORDS.has(token));
}

function includesPhrase(normalizedText, phrase) {
  const normalizedTextValue = lexicalText(normalizedText);
  const normalizedPhrase = lexicalText(phrase);
  return normalizedPhrase.length > 0 && ` ${normalizedTextValue} `.includes(` ${normalizedPhrase} `);
}

function phraseTokens(phrase) {
  return tokenize(phrase).filter((token) => !STOP_WORDS.has(token));
}

const FINANCE_ALIAS_ENTRIES = Object.freeze(
  Object.entries(FINANCE_ALIASES).map(([canonical, phrases]) => Object.freeze({
    canonical,
    phrases,
    normalizedPhrases: Object.freeze(phrases.map(normalizeBankQuery)),
  })),
);

function findFinanceAlias(normalizedQuery) {
  return FINANCE_ALIAS_ENTRIES
    .filter((alias) => alias.normalizedPhrases.some((phrase) => includesPhrase(normalizedQuery, phrase)))
    .sort((left, right) => {
      const leftLength = Math.max(...left.normalizedPhrases.map((phrase) => phrase.length));
      const rightLength = Math.max(...right.normalizedPhrases.map((phrase) => phrase.length));
      return rightLength - leftLength || left.canonical.localeCompare(right.canonical);
    });
}

function detectSections(normalizedQuery) {
  return new Set(SECTION_ALIASES.flatMap(([section, aliases]) => (
    aliases.some((alias) => includesPhrase(normalizedQuery, alias)) ? [section] : []
  )));
}

function detectDifficulties(normalizedQuery) {
  return new Set(DIFFICULTIES.filter((difficulty) => includesPhrase(normalizedQuery, difficulty)));
}

function requestedCountToken(normalizedQuery) {
  const countPattern = "(\\d{1,3}|zero|one|two|three|four|five|six|seven|eight|nine|ten)";
  const selectionCount = normalizedQuery.match(new RegExp(
    `\\b(?:find|give|show|return|recommend|select|retrieve|locate)\\s+(?:me\\s+)?${countPattern}\\b`,
  ))?.[1];
  if (selectionCount !== undefined) return selectionCount;

  const drillCount = normalizedQuery.match(new RegExp(
    `\\b(?:quiz|drill|test)\\s+(?:me\\s+)?(?:(?:on|with)\\s+)?${countPattern}\\b`,
  ))?.[1];
  if (drillCount !== undefined) return drillCount;

  return normalizedQuery.match(new RegExp(`\\b${countPattern}\\s+questions?\\b`))?.[1] ?? null;
}

function requestedLimit(normalizedQuery, limit) {
  if (limit !== undefined) {
    if (!Number.isFinite(limit)) return 0;
    return Math.min(MAX_RESULTS, Math.max(0, Math.trunc(limit)));
  }
  const countToken = requestedCountToken(normalizedQuery);
  const count = countToken === null ? MAX_RESULTS : Number(COUNT_WORDS[countToken] ?? countToken);
  return Math.min(MAX_RESULTS, Math.max(0, count));
}

function requestedStudyLimit(limit) {
  if (limit === undefined) return MAX_STUDY_CANDIDATES;
  if (!Number.isInteger(limit) || limit <= 0) return 0;
  return Math.min(MAX_STUDY_CANDIDATES, limit);
}

function isBroadIbPreparationQuery(normalizedQuery, queryTokens) {
  const mentionsIb = includesPhrase(normalizedQuery, "ib")
    || includesPhrase(normalizedQuery, "investment banking");
  const mentionsPreparation = ["prep", "preparation", "plan", "study"]
    .some((term) => includesPhrase(normalizedQuery, term));
  return mentionsIb
    && mentionsPreparation
    && queryTokens.every((token) => BROAD_PREP_TOKENS.has(token));
}

function broadStarterSet(entries, limit) {
  const sections = new Set();
  const selected = [];
  for (const entry of entries) {
    if (sections.has(entry.question.section)) continue;
    sections.add(entry.question.section);
    selected.push(createSearchResult(entry));
    if (selected.length >= limit) break;
  }
  return selected;
}

function splitIntentClauses(value) {
  const source = typeof value === "string" ? value.trim() : "";
  if (source.length === 0) return [];
  const pieces = source
    .replace(/\b(?:after\s+that|followed\s+by|and\s+then)\b/gi, "|")
    .replace(/\b(?:then|next|also)\b/gi, "|")
    .replace(/[;,\n]+/g, "|")
    .replace(/\band\b(?=\s*(?:give|quiz|drill|test|practice|teach|explain|walk|show|find|return|recommend|build)\b)/gi, "|")
    .split("|")
    .map((part) => part.trim())
    .filter(Boolean)
    .slice(0, MAX_INTENTS);
  return pieces.length > 0 ? pieces : [source];
}

function sourceIntent(normalizedQuery) {
  const mentionsBook = BOOK_TERMS.some((term) => includesPhrase(normalizedQuery, term));
  const mentionsBank = /\b(?:bank|question|questions|quiz|practice|drill|test)\b/.test(normalizedQuery);
  return mentionsBook ? (mentionsBank ? "hybrid" : "book") : "bank";
}

function intentKind(normalizedClause) {
  const tokens = new Set(tokenize(normalizedClause));
  if ([...tokens].some((token) => PRACTICE_TERMS.has(token))) return "practice";
  if ([...tokens].some((token) => TEACH_TERMS.has(token))) return "teach";
  return "search";
}

function constraintTokens(normalizedClause, sections, difficulties) {
  const values = new Set([...difficulties].map(normalizeBankQuery));
  for (const [section, aliases] of SECTION_ALIASES) {
    if (!sections.has(section)) continue;
    for (const alias of aliases) for (const token of tokenize(alias)) values.add(token);
  }
  return values;
}

function buildSignalGroups(normalizedClause, inheritedGroups = []) {
  const sections = detectSections(normalizedClause);
  const difficulties = detectDifficulties(normalizedClause);
  const constraints = constraintTokens(normalizedClause, sections, difficulties);
  const aliases = findFinanceAlias(normalizedClause);
  const groups = [];
  const consumed = new Set();

  for (const alias of aliases) {
    const matchedPhrases = alias.normalizedPhrases.filter((phrase) => includesPhrase(normalizedClause, phrase));
    const tokens = new Set(matchedPhrases.flatMap(phraseTokens));
    if (tokens.size === 0) continue;
    const searchablePhrases = matchedPhrases.every((phrase) => phraseTokens(phrase).length <= 1)
      ? alias.normalizedPhrases
      : matchedPhrases;
    groups.push(Object.freeze({
      key: alias.canonical,
      phrases: Object.freeze([...new Set(searchablePhrases)]),
      literalPhrases: Object.freeze([...new Set(matchedPhrases)]),
      tokens: Object.freeze([...new Set(searchablePhrases.flatMap(phraseTokens))]),
      alias: true,
      literalTokens: Object.freeze([...new Set(matchedPhrases.flatMap(tokenize))]),
    }));
    for (const token of searchablePhrases.flatMap(phraseTokens)) consumed.add(token);
  }

  for (const token of semanticTokens(normalizedClause)) {
    if (consumed.has(token) || constraints.has(token) || /^\d+$/.test(token)) continue;
    groups.push(Object.freeze({
      key: token,
      phrases: Object.freeze([token]),
      tokens: Object.freeze([token]),
      alias: false,
      literalTokens: Object.freeze([token]),
    }));
  }

  if (groups.length === 0 && inheritedGroups.length > 0) return {
    sections,
    difficulties,
    groups: inheritedGroups,
    inherited: true,
  };
  return { sections, difficulties, groups, inherited: false };
}

function decomposeQuery(value) {
  const normalized = normalizeBankQuery(value);
  const rawClauses = splitIntentClauses(value);
  let inheritedGroups = [];
  const intents = [];
  for (const rawClause of rawClauses) {
    const normalizedClause = normalizeBankQuery(rawClause);
    const signal = buildSignalGroups(normalizedClause, inheritedGroups);
    const groups = signal.groups;
    if (groups.length > 0) inheritedGroups = groups;
    intents.push(Object.freeze({
      kind: intentKind(normalizedClause),
      query: normalizedClause,
      actionTokens: Object.freeze(tokenize(normalizedClause).filter((token) => TEACH_TERMS.has(token))),
      groups,
      sections: signal.sections,
      difficulties: signal.difficulties,
      inherited: signal.inherited,
    }));
  }
  return Object.freeze({ normalized, intents: Object.freeze(intents) });
}

function resolveCanonicalId(questionId, aliases) {
  if (typeof questionId !== "string") return null;
  let current = questionId;
  const visited = new Set();
  while (Object.hasOwn(aliases, current) && !visited.has(current)) {
    visited.add(current);
    current = aliases[current];
  }
  return visited.has(current) ? null : current;
}

function createSearchResult(entry) {
  const { question } = entry;
  return Object.freeze({
    questionId: question.id,
    section: question.section,
    difficulty: question.difficulty,
    subtopic: question.subtopic,
    concept: question.concept,
    prompt: question.question,
  });
}

function compareRanked(left, right) {
  const scoreDifference = right.score - left.score;
  if (Math.abs(scoreDifference) > 1e-12) return scoreDifference;
  const coverageDifference = right.promptCoverage - left.promptCoverage;
  if (Math.abs(coverageDifference) > 1e-12) return coverageDifference;
  const phraseDifference = right.promptPhraseCoverage - left.promptPhraseCoverage;
  if (Math.abs(phraseDifference) > 1e-12) return phraseDifference;
  return left.entry.sourceOrder - right.entry.sourceOrder;
}

function matchGroup(entry, group, literalOnly = false) {
  const phrases = literalOnly && group.alias ? group.literalPhrases : group.phrases;
  const match = (normalizedText, tokens) => {
    let best = { tokenCoverage: 0, phrase: false, phraseStrength: 0 };
    for (const phrase of phrases) {
      const required = phraseTokens(phrase);
      if (required.length === 0) continue;
      const overlap = required.filter((token) => tokens.has(token)).length;
      const phraseMatch = includesPhrase(normalizedText, phrase);
      const tokenCoverage = required.length === 0
        ? 0
        : group.alias && required.length > 1
          ? overlap === required.length ? 1 : 0
          : overlap / required.length;
      const phraseStrength = phraseMatch
        ? group.alias && required.length === 1 ? 0.35 : 1
        : 0;
      if (
        phraseStrength > best.phraseStrength
        || tokenCoverage > best.tokenCoverage
        || (tokenCoverage === best.tokenCoverage && phraseStrength === best.phraseStrength && phraseMatch && !best.phrase)
      ) best = { tokenCoverage, phrase: phraseMatch, phraseStrength };
    }
    return best;
  };
  const prompt = match(entry.normalizedPrompt, entry.promptTokens);
  const metadata = match(entry.normalizedMetadata, entry.metadataTokens);
  return { prompt, metadata, matched: prompt.tokenCoverage > 0 || metadata.tokenCoverage > 0 };
}

function rankIntentEntries({
  intent,
  entries,
  questionIdFilter,
  literalOnly = false,
}) {
  const groups = intent.groups;
  const totalGroups = groups.length;
  const totalWeight = groups.reduce((sum, group) => sum + Math.max(1, group.tokens.length), 0);
  const candidates = [];

  for (const entry of entries) {
    if (questionIdFilter !== null && !questionIdFilter.has(entry.question.id)) continue;
    if (intent.sections.size > 0 && !intent.sections.has(entry.question.section)) continue;
    if (intent.difficulties.size > 0 && !intent.difficulties.has(entry.question.difficulty)) continue;

    const matches = groups.map((group) => matchGroup(entry, group, literalOnly));
    const matched = matches.filter((match) => match.matched);
    if (totalGroups > 0 && matched.length === 0) continue;

    const promptGroups = matches.filter((match) => match.prompt.tokenCoverage > 0);
    const metadataGroups = matches.filter((match) => match.metadata.tokenCoverage > 0);
    const promptCoverage = totalGroups === 0 ? 0 : promptGroups.length / totalGroups;
    const metadataCoverage = totalGroups === 0 ? 0 : metadataGroups.length / totalGroups;
    const promptPhraseCoverage = totalGroups === 0
      ? 0
      : matches.reduce((sum, match) => sum + match.prompt.phraseStrength, 0) / totalGroups;
    const matchedWeight = matches.reduce((sum, match, index) => {
      if (!match.matched) return sum;
      return sum + Math.max(1, groups[index].tokens.length);
    }, 0);
    const weightedCoverage = totalWeight === 0 ? 0 : matchedWeight / totalWeight;
    const constraintScore = totalGroups === 0
      ? 0.36
      : (intent.sections.size > 0 ? 0.025 : 0) + (intent.difficulties.size > 0 ? 0.025 : 0);
    const actionMatch = intent.actionTokens.some((token) => (
      entry.normalizedPrompt.startsWith(`${token} `)
      || includesPhrase(entry.normalizedPrompt, token)
    )) ? 0.03 : 0;
    const score = clamp(
      constraintScore
        + promptCoverage * 0.53
        + promptPhraseCoverage * 0.22
        + weightedCoverage * 0.15
        + metadataCoverage * 0.08
        + actionMatch,
      0,
      1,
    );
    if (totalGroups > 0 && score < BANK_RETRIEVAL_THRESHOLDS.minScore) continue;
    candidates.push({
      entry,
      score,
      promptCoverage,
      promptPhraseCoverage,
      weightedCoverage,
      metadataCoverage,
      actionMatch,
      intentKind: intent.kind,
      matchedIntent: intent.query,
      literalOnly,
    });
  }
  return candidates.sort(compareRanked);
}

function fuseCandidates(rankedByIntent) {
  const fused = new Map();
  for (const ranked of rankedByIntent) {
    for (const candidate of ranked) {
      const id = candidate.entry.question.id;
      const existing = fused.get(id);
      if (existing === undefined) {
        fused.set(id, {
          ...candidate,
          intents: new Set([candidate.matchedIntent]),
          intentKinds: new Set([candidate.intentKind]),
        });
        continue;
      }
      existing.intents.add(candidate.matchedIntent);
      existing.intentKinds.add(candidate.intentKind);
      if (candidate.score > existing.score || (
        candidate.score === existing.score
        && compareRanked(candidate, existing) < 0
      )) {
        existing.score = candidate.score;
        existing.promptCoverage = candidate.promptCoverage;
        existing.promptPhraseCoverage = candidate.promptPhraseCoverage;
        existing.weightedCoverage = candidate.weightedCoverage;
        existing.metadataCoverage = candidate.metadataCoverage;
        existing.actionMatch = candidate.actionMatch;
      }
    }
  }
  return [...fused.values()].sort((left, right) => (
    compareRanked(left, right)
    || right.intents.size - left.intents.size
    || left.entry.sourceOrder - right.entry.sourceOrder
  ));
}

function rerankWithDiversity(candidates, limit, { constrainedDifficulty = false } = {}) {
  const remaining = [...candidates];
  const selected = [];
  const topics = new Set();
  const difficulties = new Set();
  const intents = new Set();
  const floor = BANK_RETRIEVAL_THRESHOLDS.minScore;

  while (remaining.length > 0 && selected.length < limit) {
    const eligible = remaining.filter((candidate) => candidate.score >= floor);
    if (eligible.length === 0) break;
    eligible.sort((left, right) => {
      const leftBonus = (topics.has(left.entry.normalizedSubtopic) ? 0 : 0.018)
        + (!constrainedDifficulty && !difficulties.has(left.entry.question.difficulty) ? 0.008 : 0)
        + ([...left.intents].some((intent) => !intents.has(intent)) ? 0.006 : 0);
      const rightBonus = (topics.has(right.entry.normalizedSubtopic) ? 0 : 0.018)
        + (!constrainedDifficulty && !difficulties.has(right.entry.question.difficulty) ? 0.008 : 0)
        + ([...right.intents].some((intent) => !intents.has(intent)) ? 0.006 : 0);
      return right.score + rightBonus - (left.score + leftBonus)
        || compareRanked(left, right)
        || left.entry.sourceOrder - right.entry.sourceOrder;
    });
    const chosen = eligible[0];
    const chosenIndex = remaining.indexOf(chosen);
    remaining.splice(chosenIndex, 1);
    selected.push(chosen);
    topics.add(chosen.entry.normalizedSubtopic);
    difficulties.add(chosen.entry.question.difficulty);
    for (const intent of chosen.intents) intents.add(intent);
  }
  return selected;
}

function noMatchResult({ reason, catalogVersion, intents, requestedCount, confidence = 0, query = "" }) {
  return Object.freeze({
    results: Object.freeze([]),
    noMatch: true,
    reason,
    confidence,
    requestedCount,
    catalogVersion: catalogVersion ?? null,
    query,
    intents: Object.freeze(intents.map((intent) => Object.freeze({
      kind: intent.kind,
      query: intent.query,
      inherited: intent.inherited,
    }))),
  });
}

function freezeDetailedResult({ results, noMatch, reason, confidence, requestedCount, catalogVersion, query, intents }) {
  return Object.freeze({
    results: Object.freeze(results),
    noMatch,
    reason,
    confidence,
    requestedCount,
    catalogVersion: catalogVersion ?? null,
    query,
    intents: Object.freeze(intents.map((intent) => Object.freeze({
      kind: intent.kind,
      query: intent.query,
      inherited: intent.inherited,
    }))),
  });
}

export function createBankQuestionRetriever({
  questions,
  catalogVersion = null,
  revisions = {},
  aliases = {},
} = {}) {
  if (!Array.isArray(questions)) throw new TypeError("questions must be an array");
  const idAliases = aliases && typeof aliases === "object" ? aliases : {};
  const canonicalQuestions = Object.freeze(questions.map((question) => Object.freeze({ ...question })));
  const entries = Object.freeze(canonicalQuestions.map((question, sourceOrder) => {
    const normalizedPrompt = lexicalText(question.question);
    const normalizedMetadata = lexicalText([
      question.section,
      question.subtopic,
      question.concept,
      question.difficulty,
    ].join(" "));
    return Object.freeze({
      question,
      sourceOrder,
      normalizedPrompt,
      normalizedMetadata,
      promptTokens: new Set(tokenize(question.question)),
      metadataTokens: new Set(tokenize(normalizedMetadata)),
      normalizedSubtopic: lexicalText(question.subtopic),
      normalizedSection: lexicalText(question.section),
    });
  }));
  const byId = new Map(entries.map((entry) => [entry.question.id, entry]));
  const byNormalizedId = new Map(entries.map((entry) => [normalizeBankQuery(entry.question.id), entry]));
  const normalizedAliases = Object.fromEntries(Object.entries(idAliases).map(([alias, target]) => (
    [normalizeBankQuery(alias), target]
  )));

  const canonicalEntry = (questionId) => {
    const resolved = resolveCanonicalId(questionId, idAliases);
    return resolved === null ? undefined : byId.get(resolved);
  };

  const currentSearchResult = (entry) => {
    const revision = revisions[entry.question.id];
    return Object.freeze({
      ...createSearchResult(entry),
      ...(catalogVersion === null ? {} : { catalogVersion }),
      ...(revision?.promptRevision === undefined ? {} : { promptRevision: revision.promptRevision }),
      ...(revision?.answerRevision === undefined ? {} : { answerRevision: revision.answerRevision }),
    });
  };

  const detailedSearchResult = (candidate, confidence = candidate.score) => {
    const revision = revisions[candidate.entry.question.id];
    return Object.freeze({
      ...currentSearchResult(candidate.entry),
      score: Number(candidate.score.toFixed(6)),
      confidence: Number(clamp(confidence).toFixed(6)),
      matchedIntents: Object.freeze([...candidate.intents].sort()),
      provenance: Object.freeze({
        source: "canonical-question",
        sourceId: candidate.entry.question.id,
        field: "question",
        catalogVersion: catalogVersion ?? null,
        promptRevision: revision?.promptRevision ?? null,
        answerRevision: revision?.answerRevision ?? null,
      }),
    });
  };

  const detailedEntryResult = (entry, score, reason) => {
    const revision = revisions[entry.question.id];
    return Object.freeze({
      ...currentSearchResult(entry),
      score: Number(score.toFixed(6)),
      confidence: Number(score.toFixed(6)),
      matchedIntents: Object.freeze([]),
      provenance: Object.freeze({
        source: "canonical-question",
        sourceId: entry.question.id,
        field: reason,
        catalogVersion: catalogVersion ?? null,
        promptRevision: revision?.promptRevision ?? null,
        answerRevision: revision?.answerRevision ?? null,
      }),
    });
  };

  const searchDetailed = (query = {}) => {
    if (typeof query?.text !== "string") {
      return noMatchResult({
        reason: "invalid_query",
        catalogVersion,
        intents: [],
        requestedCount: 0,
        query: "",
      });
    }
    if (query.text.length > MAX_QUERY_LENGTH) {
      return noMatchResult({
        reason: "query_too_long",
        catalogVersion,
        intents: [],
        requestedCount: 0,
        query: "",
      });
    }
    const decomposition = decomposeQuery(query.text);
    const normalizedQuery = decomposition.normalized;
    const requestedCount = requestedLimit(normalizedQuery, query.limit);
    if (normalizedQuery.length === 0 || requestedCount === 0) {
      return noMatchResult({
        reason: normalizedQuery.length === 0 ? "empty_query" : "invalid_limit",
        catalogVersion,
        intents: decomposition.intents,
        requestedCount,
        query: normalizedQuery,
      });
    }
    if (query.catalogVersion !== undefined && query.catalogVersion !== catalogVersion) {
      return noMatchResult({
        reason: "stale_catalog_revision",
        catalogVersion,
        intents: decomposition.intents,
        requestedCount,
        query: normalizedQuery,
      });
    }
    const scope = sourceIntent(normalizedQuery);
    if (scope === "book") {
      return noMatchResult({
        reason: "book_scope",
        catalogVersion,
        intents: decomposition.intents,
        requestedCount,
        query: normalizedQuery,
      });
    }

    const exactIds = [...new Set(normalizedQuery.match(/\b[a-z]+\d+\.\d+\b/g) ?? [])]
      .flatMap((id) => {
        const direct = byNormalizedId.get(id);
        if (direct !== undefined) return [direct];
        const aliasTarget = normalizedAliases[id];
        const aliasEntry = aliasTarget === undefined ? undefined : canonicalEntry(aliasTarget);
        return aliasEntry === undefined ? [] : [aliasEntry];
      })
      .sort((left, right) => left.sourceOrder - right.sourceOrder);
    const questionIdFilter = query.questionIds === undefined
      ? null
      : Array.isArray(query.questionIds)
        ? new Set(query.questionIds.flatMap((questionId) => {
          const entry = canonicalEntry(questionId);
          return entry === undefined ? [] : [entry.question.id];
        }))
        : new Set();
    if (exactIds.length > 0) {
      const exact = exactIds
        .filter((entry) => questionIdFilter === null || questionIdFilter.has(entry.question.id))
        .slice(0, requestedCount)
        .map((entry) => detailedEntryResult(entry, 1, "exact-id"));
      return freezeDetailedResult({
        results: exact,
        noMatch: exact.length === 0,
        reason: exact.length === 0 ? "filtered_exact_id" : "exact_id",
        confidence: exact.length === 0 ? 0 : 1,
        requestedCount,
        catalogVersion,
        query: normalizedQuery,
        intents: decomposition.intents,
      });
    }

    const queryTokens = [...new Set(semanticTokens(normalizedQuery))]
      .filter((token) => token !== requestedCountToken(normalizedQuery));
    if (
      queryTokens.length === 0
      && decomposition.intents.every((intent) => (
        intent.groups.length === 0 && intent.sections.size === 0 && intent.difficulties.size === 0
      ))
      && !isBroadIbPreparationQuery(normalizedQuery, queryTokens)
    ) {
      return noMatchResult({
        reason: "no_finance_terms",
        catalogVersion,
        intents: decomposition.intents,
        requestedCount,
        query: normalizedQuery,
      });
    }

    const hasIntentConstraints = decomposition.intents.some((intent) => (
      intent.sections.size > 0 || intent.difficulties.size > 0
    ));
    const hasIntentGroups = decomposition.intents.some((intent) => intent.groups.length > 0);
    if (!hasIntentConstraints && !hasIntentGroups && isBroadIbPreparationQuery(normalizedQuery, queryTokens)) {
      const filteredEntries = questionIdFilter === null
        ? entries
        : entries.filter(({ question }) => questionIdFilter.has(question.id));
      const broad = broadStarterSet(filteredEntries, requestedCount);
      return freezeDetailedResult({
        results: broad.map((result) => {
          const entry = byId.get(result.questionId);
          return entry === undefined ? result : detailedEntryResult(entry, 0.42, "section-starter");
        }),
        noMatch: broad.length === 0,
        reason: broad.length === 0 ? "no_broad_candidates" : "broad_starter",
        confidence: broad.length === 0 ? 0 : 0.42,
        requestedCount,
        catalogVersion,
        query: normalizedQuery,
        intents: decomposition.intents,
      });
    }

    const rankedByIntent = decomposition.intents.map((intent) => (
      // Rank the full canonical set first so a caller-supplied subset retains
      // the same deterministic order as an unfiltered search.
      rankIntentEntries({ intent, entries, questionIdFilter: null })
    ));
    const fused = fuseCandidates(rankedByIntent);
    const top = fused[0];
    if (top === undefined) {
      return noMatchResult({
        reason: "no_candidates",
        catalogVersion,
        intents: decomposition.intents,
        requestedCount,
        query: normalizedQuery,
      });
    }
    const second = fused[1];
    const margin = second === undefined ? top.score : top.score - second.score;
    const confidence = clamp(top.score * 0.82 + Math.max(0, margin) * 0.18);
    const noMatch = top.score < BANK_RETRIEVAL_THRESHOLDS.minScore
      || (hasIntentGroups
        && top.promptCoverage < BANK_RETRIEVAL_THRESHOLDS.minCoverage
        && top.metadataCoverage < BANK_RETRIEVAL_THRESHOLDS.minCoverage)
      || (hasIntentGroups
        && top.score < 0.5
        && margin < BANK_RETRIEVAL_THRESHOLDS.minMargin
        && top.promptCoverage < 0.5);
    if (noMatch) {
      return noMatchResult({
        reason: "below_confidence_threshold",
        catalogVersion,
        intents: decomposition.intents,
        requestedCount,
        confidence,
        query: normalizedQuery,
      });
    }
    const globallyRanked = rerankWithDiversity(fused, fused.length, {
      constrainedDifficulty: decomposition.intents.some((intent) => intent.difficulties.size > 0),
    });
    const selected = globallyRanked
      .filter(({ entry }) => questionIdFilter === null || questionIdFilter.has(entry.question.id))
      .slice(0, requestedCount);
    const results = selected.map((candidate) => detailedSearchResult(candidate, confidence));
    return freezeDetailedResult({
      results,
      noMatch: results.length === 0,
      reason: results.length === 0 ? "no_diverse_candidates" : "matched",
      confidence,
      requestedCount,
      catalogVersion,
      query: normalizedQuery,
      intents: decomposition.intents,
    });
  };

  const searchStudyCandidates = (query = {}) => {
    if (typeof query?.text !== "string" || query.text.length > MAX_STUDY_QUERY_LENGTH) return Object.freeze([]);
    const normalizedQuery = normalizeBankQuery(query.text);
    const limit = requestedStudyLimit(query.limit);
    if (normalizedQuery.length === 0 || limit === 0) return Object.freeze([]);
    const decomposition = decomposeQuery(query.text);
    const intent = decomposition.intents[0];
    if (intent === undefined || (intent.groups.length === 0 && intent.sections.size === 0 && intent.difficulties.size === 0)) {
      return Object.freeze([]);
    }
    const direct = rankIntentEntries({ intent, entries, questionIdFilter: null, literalOnly: true });
    return createStudyCandidates(direct, entries, limit);
  };

  const createContexts = (references, options = {}) => {
    if (!Array.isArray(references)) return Object.freeze([]);
    const answerAccess = options?.answerAccess ?? "hidden";
    const requireCurrentRevision = options?.requireCurrentRevision === true;
    if (answerAccess !== "hidden" && answerAccess !== "revealed") {
      throw new TypeError('answerAccess must be "hidden" or "revealed"');
    }
    const validatedRevealedQuestionIds = new Set(
      answerAccess === "revealed" && Array.isArray(options?.validatedRevealedQuestionIds)
        ? options.validatedRevealedQuestionIds
          .slice(0, MAX_RESULTS)
          .flatMap((questionId) => {
            const entry = canonicalEntry(questionId);
            return entry === undefined ? [] : [entry.question.id];
          })
        : [],
    );
    const contexts = [];
    const seen = new Set();
    for (const reference of references) {
      if (contexts.length >= MAX_RESULTS) break;
      const questionId = typeof reference === "string" ? reference : reference?.questionId;
      const entry = canonicalEntry(questionId);
      if (entry === undefined || seen.has(entry.question.id)) continue;
      const revision = revisions[entry.question.id];
      if (reference && typeof reference === "object") {
        if (reference.catalogVersion !== undefined && reference.catalogVersion !== catalogVersion) continue;
        if (reference.promptRevision !== undefined && reference.promptRevision !== revision?.promptRevision) continue;
        if (reference.answerRevision !== undefined && reference.answerRevision !== revision?.answerRevision) continue;
      }
      if (
        requireCurrentRevision
        && (
          catalogVersion === null
          || revision?.promptRevision === undefined
          || revision.answerRevision === undefined
          || typeof reference !== "object"
          || reference.catalogVersion !== catalogVersion
          || reference.promptRevision !== revision.promptRevision
          || reference.answerRevision !== revision.answerRevision
        )
      ) continue;
      const { question } = entry;
      const base = {
        schemaVersion: 1,
        questionId: question.id,
        ...(catalogVersion === null ? {} : { catalogVersion }),
        ...(revision?.promptRevision === undefined ? {} : { promptRevision: revision.promptRevision }),
        ...(revision?.answerRevision === undefined ? {} : { answerRevision: revision.answerRevision }),
        section: question.section,
        difficulty: question.difficulty,
        subtopic: question.subtopic,
        prompt: question.question,
      };
      const context = validatedRevealedQuestionIds.has(question.id)
        ? {
          ...base,
          answerAccess: "revealed",
          concept: question.concept,
          answer: question.answer,
          mustHit: question.must,
        }
        : { ...base, answerAccess: "hidden" };
      contexts.push(Object.freeze(context));
      seen.add(question.id);
    }
    return Object.freeze(contexts);
  };

  function createStudyCandidates(directEntries, allEntries, limit) {
    const direct = directEntries.slice(0, limit);
    const selectedIds = new Set(direct.map(({ entry }) => entry.question.id));
    const concepts = new Set(direct.map(({ entry }) => normalizeBankQuery(entry.question.concept)));
    const subtopics = new Set(direct.map(({ entry }) => normalizeBankQuery(entry.question.subtopic)));
    const sections = new Set(direct.map(({ entry }) => normalizeBankQuery(entry.question.section)));
    const related = allEntries
      .filter((entry) => !selectedIds.has(entry.question.id))
      .map((entry) => ({
        entry,
        relationRank: concepts.has(normalizeBankQuery(entry.question.concept))
          ? 3
          : subtopics.has(normalizeBankQuery(entry.question.subtopic))
            ? 2
            : sections.has(normalizeBankQuery(entry.question.section))
              ? 1
              : 0,
      }))
      .filter(({ relationRank }) => relationRank > 0)
      .sort((left, right) => right.relationRank - left.relationRank || left.entry.sourceOrder - right.entry.sourceOrder)
      .slice(0, Math.max(0, limit - direct.length))
      .map(({ entry }) => entry);
    return Object.freeze([
      ...direct.map(({ entry }) => Object.freeze({ ...createSearchResult(entry), relation: "direct" })),
      ...related.map((entry) => Object.freeze({ ...createSearchResult(entry), relation: "related" })),
    ]);
  }

  return Object.freeze({
    size: canonicalQuestions.length,
    lookup(questionId) {
      return canonicalEntry(questionId)?.question ?? null;
    },
    canonicalizeId(questionId) {
      return canonicalEntry(questionId)?.question.id ?? null;
    },
    search(query) {
      return searchDetailed(query).results.map((result) => {
        const entry = canonicalEntry(result.questionId);
        return entry === undefined ? result : currentSearchResult(entry);
      });
    },
    searchDetailed,
    searchStudyCandidates,
    createContexts,
  });
}
