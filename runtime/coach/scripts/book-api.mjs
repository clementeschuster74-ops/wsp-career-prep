import { createHash } from "node:crypto";
import { trustedLoopbackOrigin as trustedOrigin } from "./local-request-origin.mjs";
import { validateBookKnowledgeAuthority } from "../src/features/books/bookKnowledgeRuntime.js";

const PUBLIC_MANIFEST_KEYS = [
  "schemaVersion",
  "bookId",
  "title",
  "revision",
  "corpusRevision",
  "byteLength",
  "pageCount",
  "preparedAt",
];
const ERROR_BODY = { schemaVersion: 1, status: "rejected", code: "invalid_request" };
const MAX_REQUEST_BYTES = 16 * 1024;
const MAX_RESPONSE_BYTES = 64 * 1024;
const SELECTION_KEYS = ["endOffset", "page", "selectedText", "startOffset"];
const RESERVED_RESPONSE_HEADERS = new Set([
  "allow",
  "cache-control",
  "content-length",
  "content-type",
  "etag",
  "location",
  "referrer-policy",
  "x-content-type-options",
  "x-frame-options",
  "x-wsp-release",
]);

function sendJson(response, statusCode, value, responseHeaders, extraHeaders = {}) {
  const body = Buffer.from(JSON.stringify(value), "utf8");
  response.writeHead(statusCode, {
    "Cache-Control": "no-store",
    "Content-Length": String(body.length),
    "Content-Type": "application/json",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "X-WSP-Release": "dist",
    ...responseHeaders,
    ...extraHeaders,
  });
  response.end(body);
}

function publicManifest(manifest) {
  return Object.fromEntries(PUBLIC_MANIFEST_KEYS.map((key) => [key, manifest[key]]));
}

function digest(value) {
  return `sha256:${createHash("sha256").update(value, "utf8").digest("hex")}`;
}

function baseHeaders(responseHeaders) {
  return {
    "Cache-Control": "no-store",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "X-WSP-Release": "dist",
    ...responseHeaders,
  };
}

function drainRequest(request) {
  if (request.destroyed || request.readableEnded) return;
  const ignoreError = () => {};
  const cleanup = () => request.off("error", ignoreError);
  request.on("error", ignoreError);
  request.once("close", cleanup);
  request.once("end", cleanup);
  request.resume();
}

function reject(request, response, statusCode, responseHeaders, extraHeaders = {}) {
  drainRequest(request);
  sendJson(response, statusCode, ERROR_BODY, responseHeaders, extraHeaders);
}

function splitQuotedHeader(value, separator) {
  const parts = [];
  let start = 0;
  let quoted = false;
  let escaped = false;
  for (let index = 0; index < value.length; index += 1) {
    const character = value[index];
    if (escaped) {
      escaped = false;
    } else if (quoted && character === "\\") {
      escaped = true;
    } else if (character === '"') {
      quoted = !quoted;
    } else if (!quoted && character === separator) {
      parts.push(value.slice(start, index));
      start = index + 1;
    }
  }
  if (quoted || escaped) return null;
  parts.push(value.slice(start));
  return parts;
}

function parseAcceptParameter(value) {
  const parameter = value.trim();
  const equalsIndex = parameter.indexOf("=");
  const name = (equalsIndex < 0 ? parameter : parameter.slice(0, equalsIndex)).trim().toLowerCase();
  const parameterValue = equalsIndex < 0 ? null : parameter.slice(equalsIndex + 1).trim();
  const tokenPattern = /^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$/;
  if (!tokenPattern.test(name)) return null;
  if (parameterValue !== null
    && !tokenPattern.test(parameterValue)
    && !/^"(?:[^"\\]|\\.)*"$/.test(parameterValue)) return null;
  return { name, value: parameterValue };
}

function acceptsMedia(request, mediaType) {
  const header = request.headers.accept;
  if (header === undefined || String(header).trim() === "") return true;
  const ranges = splitQuotedHeader(String(header), ",");
  if (ranges === null) return false;
  const [desiredType] = mediaType.split("/");
  let bestSpecificity = -1;
  let bestQuality = 0;
  for (const item of ranges) {
    const parts = splitQuotedHeader(item, ";");
    if (parts === null) continue;
    const range = parts.shift().trim().toLowerCase();
    let quality = 1;
    let sawQuality = false;
    let hasUnsupportedMediaParameter = false;
    let valid = range !== "";
    for (const part of parts) {
      const parameter = parseAcceptParameter(part);
      if (parameter === null) {
        valid = false;
        break;
      }
      if (!sawQuality && parameter.name === "q") {
        if (parameter.value === null || !/^(?:0(?:\.\d{0,3})?|1(?:\.0{0,3})?)$/.test(parameter.value)) {
          valid = false;
          break;
        }
        quality = Number(parameter.value);
        sawQuality = true;
      } else if (!sawQuality) {
        hasUnsupportedMediaParameter = true;
      } else if (parameter.name === "q") {
        valid = false;
        break;
      }
    }
    if (!valid || hasUnsupportedMediaParameter) continue;
    const specificity = range === mediaType ? 2 : range === `${desiredType}/*` ? 1 : range === "*/*" ? 0 : -1;
    if (specificity > bestSpecificity || (specificity === bestSpecificity && quality > bestQuality)) {
      bestSpecificity = specificity;
      bestQuality = quality;
    }
  }
  return bestSpecificity >= 0 && bestQuality > 0;
}

function declaredBodyStatus(request) {
  const value = request.headers["content-length"];
  if (value === undefined) return null;
  const text = Array.isArray(value) ? value.join(",") : String(value);
  if (!/^\d+$/.test(text) || !Number.isSafeInteger(Number(text))) return 400;
  return Number(text) > MAX_REQUEST_BYTES ? 413 : null;
}

async function readRequestBody(request) {
  return new Promise((resolve) => {
    const chunks = [];
    let total = 0;
    let settled = false;
    const finish = (result) => {
      if (settled) return;
      settled = true;
      request.off("data", onData);
      request.off("end", onEnd);
      request.off("error", onError);
      request.off("aborted", onAborted);
      resolve(result);
    };
    const onData = (chunk) => {
      total += chunk.length;
      if (total > MAX_REQUEST_BYTES) {
        finish({ status: "too_large" });
        drainRequest(request);
        return;
      }
      chunks.push(chunk);
    };
    const onEnd = () => finish({ status: "ready", bytes: Buffer.concat(chunks, total) });
    const onError = () => finish({ status: "invalid" });
    const onAborted = () => finish({ status: "invalid" });
    request.on("data", onData);
    request.once("end", onEnd);
    request.once("error", onError);
    request.once("aborted", onAborted);
  });
}

function parseSelectionBody(bytes) {
  let value;
  try {
    value = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
  } catch {
    return null;
  }
  if (value === null || typeof value !== "object" || Array.isArray(value)
    || Object.getPrototypeOf(value) !== Object.prototype
    || JSON.stringify(Object.keys(value).toSorted()) !== JSON.stringify(SELECTION_KEYS)) {
    return null;
  }
  return value;
}

function hasValidFetchMetadata(request, origin, requirePostMetadata) {
  const requestOrigin = request.headers.origin;
  const fetchSite = request.headers["sec-fetch-site"];
  if (Array.isArray(requestOrigin) || Array.isArray(fetchSite)) return false;
  if (requirePostMetadata) return requestOrigin === origin && fetchSite === "same-origin";
  if (requestOrigin !== undefined && requestOrigin !== origin) return false;
  return fetchSite === undefined || fetchSite === "same-origin" || fetchSite === "none";
}

function hasValidCitationData(entry) {
  return entry.citations.every(({ id, location }) => {
    const page = entry.pages[location?.page - 1];
    const section = entry.outline.filter((item) => item.page <= location?.page).at(-1)?.title ?? null;
    return typeof id === "string" && id !== ""
      && location?.bookId === entry.manifest.bookId
      && location?.revision === entry.manifest.revision
      && page !== undefined
      && Number.isSafeInteger(location.startOffset)
      && Number.isSafeInteger(location.endOffset)
      && location.startOffset >= 0
      && location.endOffset > location.startOffset
      && location.endOffset <= page.text.length
      && page.text.slice(location.startOffset, location.endOffset) === location.excerpt
      && digest(location.excerpt) === location.digest
      && location.section === section;
  });
}

function safeInjectedHeaders(headers) {
  return Object.fromEntries(Object.entries(headers).filter(([name]) => {
    const normalized = name.toLowerCase();
    return !RESERVED_RESPONSE_HEADERS.has(normalized) && !normalized.startsWith("access-control-");
  }));
}

export function createBookApiHandler({ catalog, knowledgeAuthority = null, responseHeaders = {} }) {
  responseHeaders = safeInjectedHeaders(responseHeaders);
  if (knowledgeAuthority !== null && validateBookKnowledgeAuthority(knowledgeAuthority) === null) {
    throw new TypeError("knowledgeAuthority is invalid");
  }
  const books = catalog.map(({ manifest }) => publicManifest(manifest));
  const entries = new Map(catalog.map((entry) => [`${entry.manifest.bookId}\0${entry.manifest.revision}`, entry]));
  return async function handleBookApi(request, response) {
    const rawUrl = String(request.url ?? "");
    if (rawUrl !== "/api/books" && !/^\/api\/books(?:\/|[?%#\\])/.test(rawUrl)) return false;
    if (rawUrl.includes("?") || rawUrl.includes("#") || rawUrl.includes("%") || rawUrl.includes("\\")
      || /[\0-\x20\x7f]/.test(rawUrl) || rawUrl.startsWith("//")
      || rawUrl.split("/").some((segment) => segment === "." || segment === "..")) {
      reject(request, response, 400, responseHeaders);
      return true;
    }
    const origin = trustedOrigin(request);
    if (origin === null) {
      reject(request, response, 400, responseHeaders);
      return true;
    }
    if (rawUrl === "/api/books") {
      if (request.method !== "GET") {
        reject(request, response, 405, responseHeaders, { Allow: "GET" });
        return true;
      }
      if (!hasValidFetchMetadata(request, origin, false)) {
        reject(request, response, 400, responseHeaders);
        return true;
      }
      if (!acceptsMedia(request, "application/json")) {
        reject(request, response, 406, responseHeaders);
        return true;
      }
      sendJson(response, 200, knowledgeAuthority === null
        ? { schemaVersion: 1, books }
        : { schemaVersion: 2, books, knowledge: knowledgeAuthority }, responseHeaders);
      return true;
    }
    const pdfRoute = /^\/api\/books\/(blue|red)\/(sha256:[0-9a-f]{64})\/pdf$/.exec(rawUrl);
    const selectionRoute = /^\/api\/books\/(blue|red)\/(sha256:[0-9a-f]{64})\/resolve-selection$/.exec(rawUrl);
    if (pdfRoute === null && selectionRoute === null) {
      reject(request, response, 404, responseHeaders);
      return true;
    }
    if (selectionRoute !== null) {
      if (request.method !== "POST") {
        reject(request, response, 405, responseHeaders, { Allow: "POST" });
        return true;
      }
      if (!hasValidFetchMetadata(request, origin, true)) {
        reject(request, response, 400, responseHeaders);
        return true;
      }
      if (!acceptsMedia(request, "application/json")) {
        reject(request, response, 406, responseHeaders);
        return true;
      }
      if (request.headers["content-type"] !== "application/json") {
        reject(request, response, 415, responseHeaders);
        return true;
      }
      const declaredStatus = declaredBodyStatus(request);
      if (declaredStatus !== null) {
        reject(request, response, declaredStatus, responseHeaders);
        return true;
      }
      const bodyResult = await readRequestBody(request);
      if (bodyResult.status === "too_large") {
        reject(request, response, 413, responseHeaders);
        return true;
      }
      if (bodyResult.status !== "ready") {
        reject(request, response, 400, responseHeaders);
        return true;
      }
      const body = parseSelectionBody(bodyResult.bytes);
      if (body === null) {
        reject(request, response, 400, responseHeaders);
        return true;
      }
      const entry = entries.get(`${selectionRoute[1]}\0${selectionRoute[2]}`);
      const page = entry?.pages[body.page - 1];
      if (entry === undefined || page === undefined
        || !Number.isSafeInteger(body.page) || body.page < 1
        || !Number.isSafeInteger(body.startOffset) || !Number.isSafeInteger(body.endOffset)
        || body.startOffset < 0 || body.endOffset <= body.startOffset || body.endOffset > page.text.length
        || typeof body.selectedText !== "string"
        || body.selectedText.trim() === ""
        || body.selectedText.normalize("NFC") !== body.selectedText
        || body.selectedText.includes("\r")
        || page.text.slice(body.startOffset, body.endOffset) !== body.selectedText) {
        reject(request, response, entry === undefined ? 404 : 400, responseHeaders);
        return true;
      }
      if (!hasValidCitationData(entry)) {
        reject(request, response, 400, responseHeaders);
        return true;
      }
      const citationIds = [];
      let section = null;
      let cursor = body.startOffset;
      for (const citation of entry.citations) {
        const { location } = citation;
        if (location.page !== body.page || location.endOffset <= body.startOffset || location.startOffset >= body.endOffset) continue;
        if (location.bookId !== entry.manifest.bookId || location.revision !== entry.manifest.revision
          || page.text.slice(location.startOffset, location.endOffset) !== location.excerpt
          || digest(location.excerpt) !== location.digest
          || (location.startOffset > cursor && page.text.slice(cursor, Math.min(location.startOffset, body.endOffset)).trim() !== "")) {
          reject(request, response, 400, responseHeaders);
          return true;
        }
        section ??= location.section;
        cursor = Math.max(cursor, Math.min(location.endOffset, body.endOffset));
        citationIds.push(citation.id);
      }
      if (citationIds.length === 0 || page.text.slice(cursor, body.endOffset).trim() !== "") {
        reject(request, response, 400, responseHeaders);
        return true;
      }
      const selectionDigest = digest(body.selectedText);
      const idSource = [entry.manifest.bookId, entry.manifest.revision, body.page, body.startOffset, body.endOffset, selectionDigest].join("\0");
      const result = {
        schemaVersion: 1,
        attachment: {
          id: `selection:${createHash("sha256").update(idSource, "utf8").digest("hex")}`,
          location: {
            bookId: entry.manifest.bookId,
            revision: entry.manifest.revision,
            page: body.page,
            startOffset: body.startOffset,
            endOffset: body.endOffset,
            section,
            excerpt: body.selectedText,
            digest: selectionDigest,
          },
          selectedText: body.selectedText,
        },
        citationIds,
      };
      if (Buffer.byteLength(JSON.stringify(result), "utf8") > MAX_RESPONSE_BYTES) {
        reject(request, response, 500, responseHeaders);
        return true;
      }
      sendJson(response, 200, result, responseHeaders);
      return true;
    }
    if (request.method !== "GET" && request.method !== "HEAD") {
      reject(request, response, 405, responseHeaders, { Allow: "GET, HEAD" });
      return true;
    }
    if (!hasValidFetchMetadata(request, origin, false)) {
      reject(request, response, 400, responseHeaders);
      return true;
    }
    if (!acceptsMedia(request, "application/pdf")) {
      reject(request, response, 406, responseHeaders);
      return true;
    }
    const entry = entries.get(`${pdfRoute[1]}\0${pdfRoute[2]}`);
    if (entry === undefined) {
      reject(request, response, 404, responseHeaders);
      return true;
    }
    const bytes = entry.fileBytes.get("book.pdf");
    response.writeHead(200, {
      ...baseHeaders(responseHeaders),
      "Content-Length": String(entry.manifest.byteLength),
      "Content-Type": "application/pdf",
      ETag: `"${entry.manifest.revision}"`,
    });
    response.end(request.method === "HEAD" ? undefined : bytes);
    return true;
  };
}
