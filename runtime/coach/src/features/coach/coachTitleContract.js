export const COACH_GENERATED_TITLE_LIMIT = 32;
export const COACH_TITLE_OUTPUT_TOKENS = 32;
export const COACH_TITLE_SYSTEM_PROMPT = "Name the learner's specific topic with a concrete noun phrase of at most 32 characters. Aim for roughly 3 to 5 words, but use the clearest natural length. Avoid vague labels such as Providing Information or General Assistance. For a greeting, use Casual Coach Greeting. Do not copy the message or use a question, command, pronoun, quote, markdown, or ending punctuation. Return plain text only.";

function normalizeTitleText(value) {
  return value
    .normalize("NFC")
    .replace(/\s+/gu, " ")
    .trim();
}

export function provisionalCoachThreadTitle(value, characterLimit = COACH_GENERATED_TITLE_LIMIT) {
  const normalized = normalizeTitleText(value.replace(/[\u0000-\u001f\u007f-\u009f]+/gu, " "));
  if (normalized === "") return null;
  const characters = Array.from(normalized);
  if (characters.length <= characterLimit) return normalized;
  const clipped = characters.slice(0, characterLimit - 1).join("").trimEnd();
  const boundary = clipped.lastIndexOf(" ");
  return `${(boundary > 0 ? clipped.slice(0, boundary) : clipped).trimEnd()}…`;
}

export function normalizeGeneratedCoachThreadTitle(value, firstLearnerMessage) {
  if (
    typeof value !== "string"
    || /[\u0000-\u001f\u007f-\u009f]/u.test(value)
    || /["“”*_`#~|[\]<>]/u.test(value)
    || /[.!?,;:…]\s*$/u.test(value)
  ) return null;
  let title = normalizeTitleText(value);
  if (title === "" || !/[\p{L}\p{N}]/u.test(title)) return null;
  const copiedMessage = normalizeTitleText(firstLearnerMessage.replace(/[.!?,;:…]+\s*$/u, ""));
  if (title.toLocaleLowerCase("en-US") === copiedMessage.toLocaleLowerCase("en-US")) return null;
  while (Array.from(title).length > COACH_GENERATED_TITLE_LIMIT) {
    const boundary = title.lastIndexOf(" ");
    if (boundary < 1) return null;
    title = title.slice(0, boundary).trimEnd();
  }
  return title;
}
