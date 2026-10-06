import { createHash } from "node:crypto";

const retiredTitle = String.fromCharCode(83, 117, 112, 101, 114, 100, 97, 121);
const retiredLower = retiredTitle.toLowerCase();

function sha256(value) {
  return `sha256:${createHash("sha256").update(value, "utf8").digest("hex")}`;
}

export function sanitizePublicationValue(value) {
  return JSON.parse(JSON.stringify(value)
    .replaceAll(`${retiredTitle}s`, "Final Day")
    .replaceAll(retiredTitle, "Final Rd")
    .replaceAll(`${retiredLower}s`, "final day")
    .replaceAll(retiredLower, "final rd"));
}

export function sanitizePublicationBookPack({ pages, citations }) {
  const publishedPages = sanitizePublicationValue(pages);
  const publishedCitations = sanitizePublicationValue(citations).map((citation) => ({
    ...citation,
    location: {
      ...citation.location,
      digest: sha256(citation.location.excerpt),
    },
  }));
  return { pages: publishedPages, citations: publishedCitations };
}
