import { isIP } from "node:net";

const ENDPOINT = "https://api.search.brave.com/res/v1/web/search";
const MAX_RESPONSE_BYTES = 512 * 1024;

// Search only the typed message; never send attachments, memory, or history to search.
export function coachWebSearchQuery(content) {
  let message = content;
  if (message.startsWith("WSP_COACH_LOCAL_FILES_V1\n")) {
    const marker = "\nWSP_COACH_LEARNER_MESSAGE\n";
    const offset = message.indexOf(marker);
    if (offset < 0) throw new Error("Invalid search message");
    message = message.slice(offset + marker.length);
  }
  const query = message.replace(/\s+/gu, " ").trim();
  if (!query || query.length > 2000) throw new Error("Search query must be between 1 and 2000 characters");
  return query;
}

export function createCoachWebSearch(apiKey, fetchSearch = globalThis.fetch) {
  if (typeof apiKey !== "string" || !apiKey.trim()) return null;
  return async (content, signal) => {
    if (/^(1|true|yes)$/i.test(process.env.AI_DISABLED?.trim() ?? "")) throw new Error("Web search unavailable");
    signal.throwIfAborted();
    const url = new URL(ENDPOINT);
    url.searchParams.set("q", coachWebSearchQuery(content));
    url.searchParams.set("count", "5");
    url.searchParams.set("text_decorations", "false");
    url.searchParams.set("safesearch", "moderate");
    const boundedSignal = AbortSignal.any([signal, AbortSignal.timeout(15_000)]);
    const response = await fetchSearch(url, {
      headers: { Accept: "application/json", "X-Subscription-Token": apiKey },
      redirect: "error",
      signal: boundedSignal,
    });
    if (!response.ok || response.redirected || !response.headers.get("content-type")?.startsWith("application/json")) {
      await response.body?.cancel();
      throw new Error("Web search unavailable");
    }
    const reader = response.body?.getReader();
    if (!reader) throw new Error("Missing search response");
    const cancel = () => { void reader.cancel().catch(() => undefined); };
    boundedSignal.addEventListener("abort", cancel, { once: true });
    let length = 0;
    const chunks = [];
    try {
      while (true) {
        boundedSignal.throwIfAborted();
        const { done, value } = await reader.read();
        boundedSignal.throwIfAborted();
        if (done) break;
        length += value.byteLength;
        if (length > MAX_RESPONSE_BYTES) throw new Error("Search response too large");
        chunks.push(value);
      }
    } finally {
      boundedSignal.removeEventListener("abort", cancel);
      await reader.cancel().catch(() => {});
      reader.releaseLock();
    }
    const payload = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(Buffer.concat(chunks)));
    if (payload === null || typeof payload !== "object" || Array.isArray(payload)) throw new Error("Invalid search response");
    if (!Array.isArray(payload.web?.results)) {
      if (payload.type === "search" && payload.web === undefined) return [];
      throw new Error("Invalid search response");
    }
    const results = [];
    const seen = new Set();
    for (const result of payload.web.results.slice(0, 20)) {
      if (typeof result?.title !== "string" || typeof result.description !== "string" || typeof result.url !== "string") continue;
      let link;
      try { link = new URL(result.url); } catch { continue; }
      if (!['https:', 'http:'].includes(link.protocol) || link.username || link.password
        || isIP(link.hostname) || !link.hostname.includes('.') || /\.(local|localhost|internal)$/iu.test(link.hostname)
        || /[<>\s]/u.test(result.url) || seen.has(link.href)) continue;
      seen.add(link.href);
      results.push({
        title: result.title.replace(/<[^>]*>/gu, "").replace(/\s+/gu, " ").trim().slice(0, 180),
        url: link.href,
        excerpt: result.description.replace(/<[^>]*>/gu, "").slice(0, 2000),
      });
      if (results.length === 5) break;
    }
    return results;
  };
}
