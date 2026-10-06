import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";

export const QUESTION_BANK_SCHEMA_VERSION = 1;
export const PRIMARY_SOURCE_PATH = "src/data/questions.json";
export const BANK_QUESTION_INDEX_SOURCE_PATH = "src/data/bankQuestionIndex.generated.json";

export const REQUIRED_QUESTION_STRING_FIELDS = Object.freeze([
  "id",
  "difficulty",
  "section",
  "sheet",
  "subtopic",
  "concept",
  "question",
  "answer",
  "must",
  "notes",
]);

export const ALLOWED_DIFFICULTIES = Object.freeze(["Easy", "Medium", "Hard"]);
export const CANONICAL_SECTIONS = Object.freeze([
  "Accounting",
  "EV / Equity Value / Capital Structure",
  "Valuation",
  "M&A",
  "LBO / Sponsors",
  "Financial Modeling / Excel Logic",
  "Corporate Finance / Markets",
  "Brainteasers",
  "Industry / Deal Judgment",
  "Behavioral / Practical Judgment",
]);

const ALLOWED_QUESTION_FIELDS = new Set([...REQUIRED_QUESTION_STRING_FIELDS, "bank"]);
const ALLOWED_DIFFICULTY_SET = new Set(ALLOWED_DIFFICULTIES);
const CANONICAL_SECTION_SET = new Set(CANONICAL_SECTIONS);

function isPlainObject(value) {
  if (value === null || typeof value !== "object" || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  return prototype === Object.prototype || prototype === null;
}

function assertValidId(id, path) {
  if (
    typeof id !== "string"
    || id.length < 1
    || id.length > 128
    || id.trim() !== id
    || !/^[\x20-\x7e]+$/.test(id)
  ) {
    throw new Error(`${path} must be a trimmed printable ASCII string between 1 and 128 characters`);
  }
}

export function validateQuestionRecord(value, path = "question") {
  if (!isPlainObject(value)) {
    throw new Error(`${path} must be an object`);
  }

  for (const field of REQUIRED_QUESTION_STRING_FIELDS) {
    if (typeof value[field] !== "string") {
      throw new Error(`${path}.${field} must be a string`);
    }
  }
  if (Object.hasOwn(value, "bank") && typeof value.bank !== "string") {
    throw new Error(`${path}.bank must be a string when present`);
  }
  for (const field of ["question", "answer"]) {
    if (value[field].trim().length === 0) {
      throw new Error(`${path}.${field} must not be blank`);
    }
  }

  const unexpectedFields = Object.keys(value).filter((field) => !ALLOWED_QUESTION_FIELDS.has(field));
  if (unexpectedFields.length > 0) {
    throw new Error(`${path} contains unexpected fields: ${unexpectedFields.sort().join(", ")}`);
  }

  assertValidId(value.id, `${path}.id`);
  if (!ALLOWED_DIFFICULTY_SET.has(value.difficulty)) {
    throw new Error(`${path}.difficulty must be one of ${ALLOWED_DIFFICULTIES.join(", ")}`);
  }
  if (!CANONICAL_SECTION_SET.has(value.section)) {
    throw new Error(`${path}.section must be one of the canonical sections`);
  }
  return value;
}

function normalizeTextForHash(value) {
  return value
    .replace(/\r\n?/g, "\n")
    .split("\n")
    .map((line) => line.replace(/[\t ]+$/g, ""))
    .join("\n")
    .trim();
}

function sortJsonValue(value) {
  if (Array.isArray(value)) return value.map(sortJsonValue);
  if (!isPlainObject(value)) return value;
  return Object.fromEntries(
    Object.keys(value)
      .sort()
      .map((key) => [key, sortJsonValue(value[key])]),
  );
}

export function stableJson(value, space) {
  return JSON.stringify(sortJsonValue(value), null, space);
}

export function serializeGeneratedJson(value) {
  return `${stableJson(value, 2)}\n`;
}

export function writeFileIfChanged(path, bytes) {
  let current = null;
  try {
    current = readFileSync(path, "utf8");
  } catch (error) {
    if (error?.code !== "ENOENT") throw error;
  }
  if (current === bytes) return false;
  writeFileSync(path, bytes, "utf8");
  return true;
}

function sha256(value) {
  return `sha256:${createHash("sha256").update(stableJson(value), "utf8").digest("hex")}`;
}

function normalizeQuestionForHash(question) {
  const normalized = {};
  for (const field of REQUIRED_QUESTION_STRING_FIELDS) {
    normalized[field] = normalizeTextForHash(question[field]);
  }
  if (Object.hasOwn(question, "bank")) {
    normalized.bank = normalizeTextForHash(question.bank);
  }
  return normalized;
}

function buildQuestionRevisions(question) {
  const normalized = normalizeQuestionForHash(question);
  const metadata = {
    difficulty: normalized.difficulty,
    section: normalized.section,
    sheet: normalized.sheet,
    subtopic: normalized.subtopic,
    concept: normalized.concept,
    notes: normalized.notes,
  };
  if (Object.hasOwn(normalized, "bank")) metadata.bank = normalized.bank;

  return {
    promptRevision: sha256({ question: normalized.question }),
    answerRevision: sha256({ answer: normalized.answer, must: normalized.must }),
    metadataRevision: sha256(metadata),
  };
}

function validateBankIndex(bankIndex, canonicalIds) {
  if (!isPlainObject(bankIndex) || !isPlainObject(bankIndex.questionIdsByBank)) {
    throw new Error("bankIndex must be an object with a questionIdsByBank object");
  }
  if (!Array.isArray(bankIndex.banks)) {
    throw new Error("bankIndex.banks must be an array");
  }
  const bankIds = new Set(bankIndex.banks.map((bank) => bank?.id));
  for (const [bankId, questionIds] of Object.entries(bankIndex.questionIdsByBank)) {
    if (!bankIds.has(bankId)) {
      throw new Error(`bankIndex.questionIdsByBank.${bankId} does not reference a declared bank`);
    }
    if (!Array.isArray(questionIds)) {
      throw new Error(`bankIndex.questionIdsByBank.${bankId} must be an array`);
    }
    for (const [index, questionId] of questionIds.entries()) {
      assertValidId(questionId, `bankIndex.questionIdsByBank.${bankId}[${index}]`);
      if (!canonicalIds.has(questionId)) {
        throw new Error(`bankIndex.questionIdsByBank.${bankId} references missing ID ${questionId}`);
      }
      if (index > 0 && questionIds[index - 1] >= questionId) {
        throw new Error(`bankIndex.questionIdsByBank.${bankId} must be sorted and unique`);
      }
    }
    const profile = bankIndex.banks.find((bank) => bank?.id === bankId);
    if (profile?.questionCount !== questionIds.length) {
      throw new Error(`bankIndex bank ${bankId} questionCount must match its tagged ID count`);
    }
  }
}

function skipJsonWhitespace(source, index) {
  let cursor = index;
  while (/\s/.test(source[cursor] ?? "")) cursor += 1;
  return cursor;
}

function readJsonStringToken(source, index) {
  let cursor = index + 1;
  while (cursor < source.length) {
    if (source[cursor] === "\\") {
      cursor += 2;
      continue;
    }
    if (source[cursor] === '"') {
      const end = cursor + 1;
      return { end, value: JSON.parse(source.slice(index, end)) };
    }
    cursor += 1;
  }
  throw new Error("Unterminated JSON string");
}

function skipJsonValue(source, index) {
  let cursor = skipJsonWhitespace(source, index);
  if (source[cursor] === '"') return readJsonStringToken(source, cursor).end;
  if (source[cursor] === "{") return readJsonObject(source, cursor).end;
  if (source[cursor] === "[") {
    cursor = skipJsonWhitespace(source, cursor + 1);
    if (source[cursor] === "]") return cursor + 1;
    while (cursor < source.length) {
      cursor = skipJsonWhitespace(source, skipJsonValue(source, cursor));
      if (source[cursor] === "]") return cursor + 1;
      cursor = skipJsonWhitespace(source, cursor + 1);
    }
  }
  while (cursor < source.length && !/[\s,}\]]/.test(source[cursor])) cursor += 1;
  return cursor;
}

function readJsonObject(source, index, collectKeys = false) {
  const keys = [];
  let cursor = skipJsonWhitespace(source, index + 1);
  if (source[cursor] === "}") return { end: cursor + 1, keys };
  while (cursor < source.length) {
    const token = readJsonStringToken(source, cursor);
    if (collectKeys) keys.push(token.value);
    cursor = skipJsonWhitespace(source, token.end);
    cursor = skipJsonWhitespace(source, cursor + 1);
    cursor = skipJsonWhitespace(source, skipJsonValue(source, cursor));
    if (source[cursor] === "}") return { end: cursor + 1, keys };
    cursor = skipJsonWhitespace(source, cursor + 1);
  }
  return { end: cursor, keys };
}

export function parseQuestionAliases(source, path = "question aliases") {
  let aliases;
  try {
    aliases = JSON.parse(source);
  } catch (error) {
    throw new Error(`${path} must contain valid JSON: ${error.message}`, { cause: error });
  }

  const firstToken = skipJsonWhitespace(source, 0);
  if (source[firstToken] !== "{") return aliases;
  const { keys } = readJsonObject(source, firstToken, true);
  const seen = new Set();
  for (const key of keys) {
    if (seen.has(key)) {
      throw new Error(`Ambiguous question aliases in ${path}: duplicate key ${key}`);
    }
    seen.add(key);
  }
  return aliases;
}

export function validateAliases(ids, aliases) {
  if (!(ids instanceof Set)) throw new Error("Canonical question IDs must be a Set");
  if (!isPlainObject(aliases)) throw new Error("Question aliases must be an object");

  const sortedEntries = [];
  for (const alias of Object.keys(aliases).sort()) {
    const target = aliases[alias];
    assertValidId(alias, `Alias ${JSON.stringify(alias)}`);
    assertValidId(target, `Alias target for ${JSON.stringify(alias)}`);
    if (ids.has(alias)) {
      throw new Error(`Question alias collision: ${alias} is already a canonical question ID`);
    }
    sortedEntries.push([alias, target]);
  }
  const sortedAliases = Object.fromEntries(sortedEntries);

  for (const alias of Object.keys(sortedAliases)) {
    const visited = new Set();
    let current = alias;
    while (Object.hasOwn(sortedAliases, current)) {
      if (visited.has(current)) {
        throw new Error(`Question alias cycle detected from ${alias}`);
      }
      visited.add(current);
      current = sortedAliases[current];
    }
    if (!ids.has(current)) {
      throw new Error(`Question alias ${alias} has missing target ${current}`);
    }
  }
  return sortedAliases;
}

export function buildQuestionArtifacts({ primary, tailored, aliases }) {
  if (!Array.isArray(primary)) throw new Error("primary must be an array");

  const primaryRows = primary.map((record, index) => ({ record, path: `primary[${index}]` }));
  for (const row of primaryRows) validateQuestionRecord(row.record, row.path);
  const allQuestions = [...primaryRows]
    .map(({ record }) => record)
    .sort(({ id: first }, { id: second }) => (first < second ? -1 : first > second ? 1 : 0));
  for (let index = 1; index < allQuestions.length; index += 1) {
    if (allQuestions[index - 1].id === allQuestions[index].id) {
      throw new Error(`Duplicate question ID: ${allQuestions[index].id}`);
    }
  }

  const ids = allQuestions.map(({ id }) => id);
  validateBankIndex(tailored, new Set(ids));
  const validatedAliases = validateAliases(new Set(ids), aliases);
  const revisions = Object.fromEntries(
    allQuestions.map((question) => [question.id, buildQuestionRevisions(question)]),
  );
  const sectionCounts = Object.fromEntries(CANONICAL_SECTIONS.map((section) => [section, 0]));
  for (const question of allQuestions) sectionCounts[question.section] += 1;

  const manifest = {
    schemaVersion: QUESTION_BANK_SCHEMA_VERSION,
    generatedFrom: [PRIMARY_SOURCE_PATH, BANK_QUESTION_INDEX_SOURCE_PATH],
    primaryCount: primaryRows.length,
    bankTailoredCount: 0,
    reviewableCount: allQuestions.length,
    sections: sectionCounts,
    ids,
    aliases: validatedAliases,
    catalogVersion: sha256(ids),
    contentVersion: sha256(allQuestions.map(normalizeQuestionForHash)),
    bankIndexVersion: sha256(tailored),
  };

  return { manifest, revisions };
}

function validateAcceptedIds(acceptedIds) {
  if (!Array.isArray(acceptedIds)) {
    throw new Error("Question catalog lock acceptedIds must be an array");
  }
  for (const [index, id] of acceptedIds.entries()) {
    assertValidId(id, `Question catalog lock acceptedIds[${index}]`);
    if (index > 0 && acceptedIds[index - 1] >= id) {
      throw new Error("Question catalog lock acceptedIds must be sorted and unique");
    }
  }
}

export function assertCatalogLock(manifest, lock) {
  if (!isPlainObject(manifest) || !Array.isArray(manifest.ids)) {
    throw new Error("Question catalog manifest is invalid");
  }
  if (!isPlainObject(lock) || lock.schemaVersion !== QUESTION_BANK_SCHEMA_VERSION) {
    throw new Error(`Question catalog lock must use schemaVersion ${QUESTION_BANK_SCHEMA_VERSION}`);
  }
  validateAcceptedIds(lock.acceptedIds);

  const acceptedCatalogVersion = sha256(lock.acceptedIds);
  if (lock.catalogVersion !== acceptedCatalogVersion) {
    throw new Error("Question catalog lock mismatch: catalogVersion does not match acceptedIds");
  }
  if (
    manifest.catalogVersion !== lock.catalogVersion
    || stableJson(manifest.ids) !== stableJson(lock.acceptedIds)
  ) {
    throw new Error("Question catalog lock mismatch: observed IDs differ from the accepted catalog");
  }
}
