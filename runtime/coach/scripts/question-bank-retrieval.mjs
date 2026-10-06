import { readFile as readFileSource } from "node:fs/promises";
import {
  assertCatalogLock,
  buildQuestionArtifacts,
  parseQuestionAliases,
  stableJson,
  validateQuestionRecord,
} from "./question-bank-core.mjs";
import {
  BANK_RETRIEVAL_LIMITS,
  createBankQuestionRetriever,
} from "../src/services/bankQuestionRetriever.js";

const SOURCE_URLS = Object.freeze({
  questions: new URL("../src/data/questions.json", import.meta.url),
  manifest: new URL("../src/data/questionBankManifest.generated.json", import.meta.url),
  lock: new URL("../src/data/questionBankCatalog.lock.json", import.meta.url),
  bankIndex: new URL("../src/data/bankQuestionIndex.generated.json", import.meta.url),
  aliases: new URL("../src/data/questionBankAliases.json", import.meta.url),
});

export const MAX_RETRIEVAL_RESULTS = BANK_RETRIEVAL_LIMITS.maxResults;
export const MAX_STUDY_PLAYLIST_CANDIDATES = BANK_RETRIEVAL_LIMITS.maxStudyCandidates;

function parseJson(source, label) {
  try {
    return JSON.parse(source);
  } catch (error) {
    throw new Error(`${label} must contain valid JSON`, { cause: error });
  }
}

export function createQuestionBankRetrievalIndex(sources) {
  if (!Array.isArray(sources?.questions)) {
    throw new Error("questions.json must contain an array");
  }
  sources.questions.forEach((question, index) => {
    validateQuestionRecord(question, `questions[${index}]`);
  });

  const artifacts = buildQuestionArtifacts({
    primary: sources.questions,
    tailored: sources.bankIndex,
    aliases: sources.aliases,
  });
  if (stableJson(artifacts.manifest) !== stableJson(sources.manifest)) {
    throw new Error("Question bank manifest does not match canonical sources");
  }
  assertCatalogLock(sources.manifest, sources.lock);

  return createBankQuestionRetriever({
    questions: sources.questions,
    aliases: sources.aliases,
    catalogVersion: artifacts.manifest.catalogVersion,
    revisions: artifacts.revisions,
  });
}

export function createQuestionBankRetrievalLoader({ readFile = readFileSource } = {}) {
  if (typeof readFile !== "function") throw new TypeError("readFile must be a function");
  let loaded = null;
  return Object.freeze({
    load() {
      if (loaded === null) {
        loaded = Promise.all(Object.entries(SOURCE_URLS).map(async ([key, url]) => {
          const label = url.pathname.split("/").at(-1);
          const source = await readFile(url, "utf8");
          return [
            key,
            key === "aliases"
              ? parseQuestionAliases(source, label)
              : parseJson(source, label),
          ];
        })).then((entries) => createQuestionBankRetrievalIndex(Object.fromEntries(entries)));
      }
      return loaded;
    },
  });
}

const defaultLoader = createQuestionBankRetrievalLoader();

export function loadQuestionBankRetrieval() {
  return defaultLoader.load();
}
