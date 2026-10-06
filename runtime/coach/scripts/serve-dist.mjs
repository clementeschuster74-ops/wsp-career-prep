import { createReadStream, existsSync, realpathSync } from "node:fs";
import { readFile, realpath, stat } from "node:fs/promises";
import http from "node:http";
import { isIP } from "node:net";
import path from "node:path";
import { pipeline } from "node:stream/promises";
import { fileURLToPath } from "node:url";
import {
  constants as zlibConstants,
  createBrotliCompress,
  createGzip,
} from "node:zlib";
import { createCoachWebSearch } from "./coach-web-search.mjs";
import { createBookApiHandler } from "./book-api.mjs";
import { loadPublicationCatalog } from "./publication-catalog.mjs";
import { bookKnowledgeAuthority } from "../src/features/books/bookKnowledgeRuntime.js";
import { loadQuestionBankRetrieval } from "./question-bank-retrieval.mjs";
import { createStudyPlaylistHandlers } from "./study-playlist-generation.mjs";
import {
  createTextCoachHandler,
  readTextCoachCredential,
  resolveTextCoachProvider,
  servedTextCoachRuntimeConfig,
} from "./text-coach-provider.mjs";

const scriptDirectory = path.dirname(fileURLToPath(import.meta.url));
const configuredDistRoot = path.resolve(scriptDirectory, "..", "dist");
const indexPath = path.join(configuredDistRoot, "index.html");

if (!existsSync(indexPath)) {
  console.error(`Wall Street Prep release server: missing ${indexPath}; run npm run build first.`);
  process.exit(1);
}

const distRoot = realpathSync(configuredDistRoot);
const distPrefix = `${distRoot}${path.sep}`;
const reportingPath = "/api/question-reports";
const coachPath = "/api/coach";
const coachConfigPath = "/coach-config.js";
const maxReportingRequestBytes = 8 * 1024;
const maxReportingResponseBytes = 16 * 1024;
const reportingUpstreamTimeoutMs = 12_000;
const hashedAssetPattern = /^assets\/.+-[A-Za-z0-9_-]{8,}\.[A-Za-z0-9]+$/;
const compressibleExtensions = new Set([".css", ".html", ".js", ".json", ".mjs", ".svg", ".txt"]);
const mimeTypes = new Map([
  [".css", "text/css; charset=utf-8"],
  [".html", "text/html; charset=utf-8"],
  [".ico", "image/x-icon"],
  [".jpeg", "image/jpeg"],
  [".jpg", "image/jpeg"],
  [".js", "text/javascript; charset=utf-8"],
  [".json", "application/json; charset=utf-8"],
  [".map", "application/json; charset=utf-8"],
  [".mjs", "text/javascript; charset=utf-8"],
  [".pdf", "application/pdf"],
  [".png", "image/png"],
  [".svg", "image/svg+xml; charset=utf-8"],
  [".txt", "text/plain; charset=utf-8"],
  [".webp", "image/webp"],
  [".woff", "font/woff"],
  [".woff2", "font/woff2"],
]);
const contentSecurityPolicy = [
  "default-src 'self'",
  "script-src 'self'",
  "style-src 'self' 'unsafe-inline'",
  "font-src 'self' data:",
  "img-src 'self' data:",
  "connect-src 'self'",
  "object-src 'none'",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-src blob:",
  "frame-ancestors 'none'",
  "worker-src 'self'",
  "manifest-src 'none'",
  "media-src 'none'",
].join("; ");
const securityHeaders = {
  "Content-Security-Policy": contentSecurityPolicy,
  "X-Content-Type-Options": "nosniff",
  "X-Frame-Options": "DENY",
};
let textCoachProvider;
try {
  textCoachProvider = resolveTextCoachProvider();
} catch (error) {
  console.error(`Wall Street Prep release server: ${error.message}`);
  process.exit(1);
}
const deepSeekApiKey = readTextCoachCredential(process.env, textCoachProvider);
const searchWeb = createCoachWebSearch(process.env.BRAVE_SEARCH_API_KEY);

function parseReportingUpstream(value) {
  if (value === undefined || value === "") return null;
  let url;
  try {
    url = new URL(value);
  } catch {
    throw new Error("WSP_QUESTION_REPORTS_UPSTREAM must be an absolute URL");
  }
  const loopbackHttp = url.protocol === "http:"
    && (url.hostname === "127.0.0.1" || url.hostname === "[::1]" || url.hostname === "::1");
  if (
    (url.protocol !== "https:" && !loopbackHttp)
    || url.username
    || url.password
    || url.hash
    || url.search
    || !url.pathname.endsWith("/functions/v1/question-reports")
  ) {
    throw new Error("WSP_QUESTION_REPORTS_UPSTREAM must be the HTTPS question-reports function URL");
  }
  return url;
}

let reportingUpstream;
try {
  reportingUpstream = parseReportingUpstream(process.env.WSP_QUESTION_REPORTS_UPSTREAM);
} catch (error) {
  console.error(`Wall Street Prep release server: ${error.message}`);
  process.exit(1);
}

function printUsage() {
  console.log("Usage: node scripts/serve-dist.mjs [--host HOST] [--port PORT] [--standalone]");
}

function parseOptions(argumentsList) {
  let host = "127.0.0.1";
  let port = 4175;
  let standalone = false;

  for (let index = 0; index < argumentsList.length; index += 1) {
    const argument = argumentsList[index];
    if (argument === "--standalone") { standalone = true; continue; }
    if (argument === "--help" || argument === "-h") {
      printUsage();
      process.exit(0);
    }

    const [flag, inlineValue] = argument.split("=", 2);
    if (flag !== "--host" && flag !== "--port") {
      throw new Error(`Unknown option: ${argument}`);
    }

    const value = inlineValue ?? argumentsList[index + 1];
    if (value === undefined || value.startsWith("--")) {
      throw new Error(`${flag} requires a value`);
    }
    if (inlineValue === undefined) index += 1;

    if (flag === "--host") {
      if (value.trim().length === 0) throw new Error("--host cannot be empty");
      host = value;
    } else {
      if (value.trim().length === 0) throw new Error("--port cannot be empty");
      const parsedPort = Number(value);
      if (!Number.isInteger(parsedPort) || parsedPort < 0 || parsedPort > 65_535) {
        throw new Error(`Invalid port: ${value}`);
      }
      port = parsedPort;
    }
  }

  return { host, port, standalone };
}

function sendText(request, response, statusCode, message, extraHeaders = {}) {
  const body = Buffer.from(`${message}\n`, "utf8");
  response.writeHead(statusCode, {
    "Cache-Control": "no-store",
    "Content-Length": String(body.length),
    "Content-Type": "text/plain; charset=utf-8",
    "X-WSP-Release": "dist",
    ...extraHeaders,
    ...securityHeaders,
  });
  response.end(request.method === "HEAD" ? undefined : body);
}

function sendJson(response, statusCode, value, extraHeaders = {}) {
  const body = Buffer.from(JSON.stringify(value), "utf8");
  response.writeHead(statusCode, {
    "Cache-Control": "no-store",
    "Content-Length": String(body.length),
    "Content-Type": "application/json",
    "X-WSP-Release": "dist",
    ...extraHeaders,
    ...securityHeaders,
  });
  response.end(body);
}

function sendCoachConfig(request, response) {
  const body = Buffer.from(
    `globalThis.__WSP_COACH__ = Object.freeze(${JSON.stringify(
      servedTextCoachRuntimeConfig(textCoachProvider, deepSeekApiKey.length > 0 && searchWeb !== null),
    )});`,
    "utf8",
  );
  response.writeHead(200, {
    "Cache-Control": "no-store",
    "Content-Length": String(body.length),
    "Content-Type": "text/javascript; charset=utf-8",
    "X-WSP-Release": "dist",
    ...securityHeaders,
  });
  response.end(request.method === "HEAD" ? undefined : body);
}

async function readBoundedRequestBody(request) {
  const declaredLength = request.headers["content-length"];
  if (declaredLength !== undefined) {
    const value = Array.isArray(declaredLength) ? declaredLength[0] : declaredLength;
    if (!/^\d+$/.test(value) || Number(value) > maxReportingRequestBytes) return null;
  }
  const chunks = [];
  let total = 0;
  for await (const chunk of request) {
    total += chunk.length;
    if (total > maxReportingRequestBytes) return null;
    chunks.push(chunk);
  }
  return Buffer.concat(chunks, total);
}

async function readBoundedUpstreamBody(upstreamResponse) {
  const declaredLength = upstreamResponse.headers.get("content-length");
  if (declaredLength !== null && (!/^\d+$/.test(declaredLength) || Number(declaredLength) > maxReportingResponseBytes)) {
    return null;
  }
  if (!upstreamResponse.body) return Buffer.alloc(0);
  const reader = upstreamResponse.body.getReader();
  const chunks = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxReportingResponseBytes) {
        await reader.cancel();
        return null;
      }
      chunks.push(Buffer.from(value));
    }
  } finally {
    reader.releaseLock();
  }
  return Buffer.concat(chunks, total);
}

function upstreamResponseHeaders(upstreamResponse) {
  const headers = {};
  const retryAfter = upstreamResponse.headers.get("retry-after");
  if (retryAfter) headers["Retry-After"] = retryAfter;
  const cookies = typeof upstreamResponse.headers.getSetCookie === "function"
    ? upstreamResponse.headers.getSetCookie().filter((value) => (
      value.startsWith("__Host-wsp-report-subject=")
    ))
    : [];
  if (cookies.length > 0) headers["Set-Cookie"] = cookies;
  return headers;
}

async function proxyQuestionReport(request, response) {
  if (request.method !== "POST") {
    sendJson(response, 400, { status: "rejected", code: "validation" });
    return;
  }
  if (!reportingUpstream) {
    request.resume();
    sendJson(response, 503, { status: "retryable", code: "provider_failure" });
    return;
  }
  const body = await readBoundedRequestBody(request);
  if (body === null) {
    sendJson(response, 400, { status: "rejected", code: "validation" });
    return;
  }

  const headers = new Headers();
  for (const name of ["accept", "authorization", "content-type", "cookie", "idempotency-key", "user-agent"]) {
    const value = request.headers[name];
    if (typeof value === "string") headers.set(name, value);
  }
  const remoteAddress = request.socket.remoteAddress;
  if (remoteAddress) headers.set("x-forwarded-for", remoteAddress.replace(/^::ffff:/, ""));

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), reportingUpstreamTimeoutMs);
  timeout.unref();
  let upstreamResponse;
  try {
    upstreamResponse = await fetch(reportingUpstream, {
      method: "POST",
      headers,
      body,
      redirect: "manual",
      signal: controller.signal,
    });
  } catch {
    sendJson(response, 503, { status: "retryable", code: "provider_failure" });
    return;
  } finally {
    clearTimeout(timeout);
  }

  const extraHeaders = upstreamResponseHeaders(upstreamResponse);
  if ([400, 422].includes(upstreamResponse.status)) {
    await upstreamResponse.body?.cancel();
    sendJson(response, upstreamResponse.status, { status: "rejected", code: "validation" }, extraHeaders);
    return;
  }
  if (upstreamResponse.status === 401 || upstreamResponse.status === 403) {
    await upstreamResponse.body?.cancel();
    sendJson(response, upstreamResponse.status, { status: "rejected" }, extraHeaders);
    return;
  }
  if (upstreamResponse.status >= 500) {
    await upstreamResponse.body?.cancel();
    sendJson(response, upstreamResponse.status, { status: "retryable", code: "provider_failure" }, extraHeaders);
    return;
  }
  if (![200, 201, 409, 429].includes(upstreamResponse.status)) {
    await upstreamResponse.body?.cancel();
    sendJson(response, 502, { status: "retryable", code: "provider_failure" }, extraHeaders);
    return;
  }

  const upstreamBody = await readBoundedUpstreamBody(upstreamResponse);
  if (upstreamBody === null) {
    sendJson(response, 502, { status: "retryable", code: "provider_failure" }, extraHeaders);
    return;
  }
  response.writeHead(upstreamResponse.status, {
    "Cache-Control": "no-store",
    "Content-Length": String(upstreamBody.length),
    "Content-Type": "application/json",
    "X-WSP-Release": "dist",
    ...extraHeaders,
    ...securityHeaders,
  });
  response.end(upstreamBody);
}

function resolveTarget(rawUrl) {
  let pathname;
  try {
    const requestTarget = String(rawUrl || "/");
    if (
      !requestTarget.startsWith("/")
      || requestTarget.startsWith("//")
      || requestTarget.includes("#")
    ) {
      return { error: 400, message: "Bad request" };
    }
    const rawPathname = requestTarget.split("?", 1)[0];
    if (/%(?:2f|5c)/i.test(rawPathname)) {
      return { error: 400, message: "Bad request" };
    }
    const decodedRawPathname = decodeURIComponent(rawPathname);
    if (
      decodedRawPathname.includes("\0")
      || decodedRawPathname.includes("\\")
      || decodedRawPathname.split("/").some((segment) => segment === "." || segment === "..")
    ) {
      return { error: 400, message: "Bad request" };
    }
    pathname = new URL(requestTarget, "http://wsp.local").pathname;
    pathname = decodeURIComponent(pathname);
  } catch {
    return { error: 400, message: "Bad request" };
  }

  if (pathname.includes("\0") || pathname.includes("\\")) {
    return { error: 400, message: "Bad request" };
  }

  const relativePath = pathname === "/" ? "index.html" : pathname.replace(/^\/+/, "");
  const candidatePath = path.resolve(distRoot, relativePath);
  if (candidatePath !== distRoot && !candidatePath.startsWith(distPrefix)) {
    return { error: 403, message: "Forbidden" };
  }

  return {
    candidatePath,
    relativePath: relativePath.split(path.sep).join("/"),
  };
}

function parseAcceptEncoding(headerValue) {
  const preferences = new Map();

  for (const part of headerValue.split(",")) {
    const [rawEncoding, ...parameters] = part.trim().split(";");
    const encoding = rawEncoding.trim().toLowerCase();
    if (!encoding) continue;

    const qualityParameter = parameters.find((parameter) => /^\s*q\s*=/i.test(parameter));
    const rawQuality = qualityParameter?.replace(/^\s*q\s*=\s*/i, "") ?? "1";
    const validQuality = /^(?:0(?:\.\d{0,3})?|1(?:\.0{0,3})?)$/.test(rawQuality);
    preferences.set(encoding, validQuality ? Number(rawQuality) : 0);
  }

  return preferences;
}

function selectEncoding(request, canCompress) {
  const rawHeader = request.headers["accept-encoding"];
  if (rawHeader === undefined || String(rawHeader).trim() === "") {
    return { encoding: null, acceptable: true };
  }

  const preferences = parseAcceptEncoding(String(rawHeader));
  const wildcardQuality = preferences.get("*") ?? 0;
  const candidates = canCompress
    ? ["br", "gzip"].map((encoding) => ({
      encoding,
      quality: preferences.has(encoding) ? preferences.get(encoding) : wildcardQuality,
    })).filter(({ quality }) => quality > 0)
    : [];
  candidates.sort((left, right) => right.quality - left.quality);

  const preferred = candidates[0];
  const explicitIdentityQuality = preferences.get("identity");
  if (
    explicitIdentityQuality !== undefined
    && explicitIdentityQuality > 0
    && explicitIdentityQuality > (preferred?.quality ?? 0)
  ) {
    return { encoding: null, acceptable: true };
  }
  if (preferred) return { encoding: preferred.encoding, acceptable: true };

  const identityQuality = explicitIdentityQuality ?? (wildcardQuality === 0 && preferences.has("*") ? 0 : 1);
  return { encoding: null, acceptable: identityQuality > 0 };
}

function cacheControlFor(relativePath) {
  return hashedAssetPattern.test(relativePath) || relativePath.startsWith("assets/books/")
    ? "public, max-age=31536000, immutable"
    : "no-cache";
}

function byteRangeFor(headerValue, size) {
  if (headerValue === undefined) return null;
  const source = Array.isArray(headerValue) ? headerValue.join(",") : String(headerValue);
  const match = source.match(/^bytes=(\d*)-(\d*)$/);
  if (match === null || (match[1] === "" && match[2] === "")) return false;
  if (match[1] === "") {
    const suffixLength = Number(match[2]);
    if (!Number.isSafeInteger(suffixLength) || suffixLength < 1) return false;
    return { start: Math.max(0, size - suffixLength), end: size - 1 };
  }
  const start = Number(match[1]);
  const requestedEnd = match[2] === "" ? size - 1 : Number(match[2]);
  if (
    !Number.isSafeInteger(start)
    || !Number.isSafeInteger(requestedEnd)
    || start < 0
    || requestedEnd < start
    || start >= size
  ) return false;
  return { start, end: Math.min(requestedEnd, size - 1) };
}

function ifRangeMatches(headerValue, etag, modifiedAt) {
  if (headerValue === undefined) return true;
  const source = Array.isArray(headerValue) ? headerValue[0] : String(headerValue);
  if (source.startsWith('"') || source.startsWith("W/")) return source === etag;
  const date = Date.parse(source);
  return Number.isFinite(date) && Math.trunc(modifiedAt / 1_000) <= Math.trunc(date / 1_000);
}

function splitHeaderList(headerValue) {
  const values = [];
  let start = 0;
  let quoted = false;

  for (let index = 0; index < headerValue.length; index += 1) {
    const character = headerValue[index];
    if (character === '"') quoted = !quoted;
    if (character === "," && !quoted) {
      values.push(headerValue.slice(start, index).trim());
      start = index + 1;
    }
  }
  values.push(headerValue.slice(start).trim());
  return values;
}

function weakEntityTag(entityTag) {
  const trimmed = entityTag.trim();
  const normalized = trimmed.startsWith("W/") ? trimmed.slice(2) : trimmed;
  return normalized.startsWith('"') && normalized.endsWith('"') ? normalized : null;
}

function ifNoneMatchMatches(headerValue, etag) {
  if (headerValue === undefined) return false;
  const source = Array.isArray(headerValue) ? headerValue.join(",") : String(headerValue);
  if (source.trim() === "*") return true;
  const candidates = splitHeaderList(source);
  if (candidates.includes("*")) return false;
  const expected = weakEntityTag(etag);
  return candidates.some((candidate) => weakEntityTag(candidate) === expected);
}

async function serveFile(request, response, target) {
  let filePath;
  let fileStats;
  try {
    filePath = await realpath(target.candidatePath);
    if (filePath !== distRoot && !filePath.startsWith(distPrefix)) {
      sendText(request, response, 403, "Forbidden");
      return;
    }
    fileStats = await stat(filePath);
  } catch {
    sendText(request, response, 404, "Not found");
    return;
  }

  if (!fileStats.isFile()) {
    sendText(request, response, 404, "Not found");
    return;
  }

  const extension = path.extname(filePath).toLowerCase();
  const contentType = mimeTypes.get(extension) || "application/octet-stream";
  const etag = `W/\"${fileStats.size.toString(16)}-${Math.trunc(fileStats.mtimeMs).toString(16)}\"`;
  const requestedRange = byteRangeFor(request.headers.range, fileStats.size);
  const range = requestedRange !== false
    && ifRangeMatches(request.headers["if-range"], etag, fileStats.mtimeMs)
    ? requestedRange
    : null;
  const canCompress = range === null && fileStats.size >= 1_024 && compressibleExtensions.has(extension);
  const negotiation = selectEncoding(request, canCompress);
  if (!negotiation.acceptable) {
    sendText(request, response, 406, "Not acceptable", { Vary: "Accept-Encoding" });
    return;
  }
  const { encoding } = negotiation;
  const headers = {
    "Cache-Control": cacheControlFor(target.relativePath),
    "Accept-Ranges": "bytes",
    "Content-Type": contentType,
    ETag: etag,
    "Last-Modified": fileStats.mtime.toUTCString(),
    "Referrer-Policy": "no-referrer",
    "X-WSP-Release": "dist",
    ...securityHeaders,
  };

  if (canCompress) headers.Vary = "Accept-Encoding";
  if (ifNoneMatchMatches(request.headers["if-none-match"], etag)) {
    response.writeHead(304, headers);
    response.end();
    return;
  }

  if (requestedRange === false) {
    response.writeHead(416, {
      ...headers,
      "Content-Length": "0",
      "Content-Range": `bytes */${fileStats.size}`,
    });
    response.end();
    return;
  }

  if (range !== null) {
    headers["Content-Length"] = String(range.end - range.start + 1);
    headers["Content-Range"] = `bytes ${range.start}-${range.end}/${fileStats.size}`;
  } else if (encoding) {
    headers["Content-Encoding"] = encoding;
  } else {
    headers["Content-Length"] = String(fileStats.size);
  }

  response.writeHead(range === null ? 200 : 206, headers);
  if (request.method === "HEAD") {
    response.end();
    return;
  }

  const source = createReadStream(filePath, range === null ? undefined : range);
  const encoder = encoding === "br"
    ? createBrotliCompress({
      params: { [zlibConstants.BROTLI_PARAM_QUALITY]: 5 },
    })
    : encoding === "gzip"
      ? createGzip({ level: 6 })
      : null;

  try {
    if (encoder) await pipeline(source, encoder, response);
    else await pipeline(source, response);
  } catch (error) {
    response.destroy(error);
  }
}

async function handleRequest(request, response) {
  if (options.standalone && ["/", "/WSP%20Interview%20Prep.html"].includes(request.url)) {
    if (!["GET", "HEAD"].includes(request.method)) {
      sendText(request, response, 405, "Method not allowed", { Allow: "GET, HEAD" });
      return;
    }
    const html = await readFile(path.join(scriptDirectory, "..", "WSP Interview Prep.html"));
    const policy = html.toString("utf8").match(/http-equiv="Content-Security-Policy"\s+content="([^"]+)"/)?.[1];
    if (!policy || /[\r\n]/u.test(policy)) {
      sendText(request, response, 503, "Rebuild the standalone preview.");
      return;
    }
    response.writeHead(200, {
      ...securityHeaders,
      "Content-Security-Policy": `${policy}; frame-ancestors 'none'`,
      "Content-Type": "text/html; charset=utf-8",
      "Content-Length": String(html.length),
      "Cache-Control": "no-store",
      "Referrer-Policy": "no-referrer",
      "X-WSP-Release": "standalone",
    });
    response.end(request.method === "HEAD" ? undefined : html);
    return;
  }
  if (request.url === coachConfigPath && (request.method === "GET" || request.method === "HEAD")) {
    sendCoachConfig(request, response);
    return;
  }
  if (request.url?.startsWith("/api/books")) {
    if (await bookApiHandler(request, response)) return;
  }
  if (request.url === "/api/study-playlists/status") {
    await studyPlaylistHandlers.handleStatus(request, response);
    return;
  }
  if (request.url === "/api/study-playlists/generate") {
    await studyPlaylistHandlers.handleGenerate(request, response);
    return;
  }
  if (request.url?.startsWith(coachPath)) {
    await coachHandler(request, response);
    return;
  }
  if (request.url === reportingPath) {
    await proxyQuestionReport(request, response);
    return;
  }
  if (request.method !== "GET" && request.method !== "HEAD") {
    sendText(request, response, 405, "Method not allowed", { Allow: "GET, HEAD" });
    return;
  }

  const target = resolveTarget(request.url);
  if (target.error) {
    sendText(request, response, target.error, target.message);
    return;
  }

  await serveFile(request, response, target);
}

let options;
try {
  options = parseOptions(process.argv.slice(2));
} catch (error) {
  console.error(`Wall Street Prep release server: ${error.message}`);
  printUsage();
  process.exit(1);
}

function isLoopbackHost(host) {
  if (host === "::1") return true;
  return isIP(host) === 4 && host.split(".")[0] === "127";
}

if (options.standalone && !isLoopbackHost(options.host)) {
  console.error("Wall Street Prep release server: standalone preview requires a loopback host.");
  process.exit(1);
}

if (deepSeekApiKey.length > 0 && !isLoopbackHost(options.host)) {
  console.error("Wall Street Prep release server: DeepSeek Coach requires a loopback host.");
  process.exit(1);
}

const { catalog: bookCatalog, knowledge: bookKnowledge } = await loadPublicationCatalog();
if (bookCatalog.length > 0 && !isLoopbackHost(options.host)) {
  console.error("Wall Street Prep release server: Book Assistant requires a loopback host.");
  process.exit(1);
}

let questionBankRetrieval = null;
if (deepSeekApiKey.length > 0) {
  try {
    questionBankRetrieval = await loadQuestionBankRetrieval();
  } catch {
    console.error("Wall Street Prep release server: question-bank retrieval data failed validation.");
    process.exit(1);
  }
}
const deepSeekResponseHeaders = {
  "Content-Security-Policy": contentSecurityPolicy,
  "Referrer-Policy": "no-referrer",
  "X-Frame-Options": "DENY",
  "X-WSP-Release": "dist",
};
const coachHandler = createTextCoachHandler({
  searchWeb,
  apiKey: deepSeekApiKey,
  catalog: bookCatalog,
  bookKnowledge,
  questionBankRetrieval,
  responseHeaders: deepSeekResponseHeaders,
}, textCoachProvider);
const studyPlaylistHandlers = createStudyPlaylistHandlers({
  apiKey: deepSeekApiKey,
  questionBankRetrieval,
  responseHeaders: deepSeekResponseHeaders,
});
const bookApiHandler = createBookApiHandler({
  catalog: bookCatalog,
  knowledgeAuthority: bookKnowledgeAuthority(bookKnowledge),
  responseHeaders: deepSeekResponseHeaders,
});

const server = http.createServer((request, response) => {
  handleRequest(request, response).catch(() => {
    if (!response.headersSent) sendText(request, response, 500, "Internal server error");
    else response.destroy();
  });
});

server.keepAliveTimeout = 5_000;
server.headersTimeout = 10_000;
server.requestTimeout = 15_000;
server.on("clientError", (_error, socket) => {
  socket.end(
    "HTTP/1.1 400 Bad Request\r\n"
    + "Connection: close\r\n"
    + "Content-Length: 0\r\n"
    + `Content-Security-Policy: ${contentSecurityPolicy}\r\n`
    + "X-Content-Type-Options: nosniff\r\n"
    + "X-Frame-Options: DENY\r\n"
    + "X-WSP-Release: dist\r\n\r\n",
  );
});
server.on("error", (error) => {
  console.error(`Wall Street Prep release server: ${error.message}`);
  process.exitCode = 1;
});

server.listen(options.port, options.host, () => {
  const address = server.address();
  const activePort = typeof address === "object" && address ? address.port : options.port;
  const displayHost = isIP(options.host) === 6 ? `[${options.host}]` : options.host;
  console.log(`Wall Street Prep dist server listening at http://${displayHost}:${activePort}/`);
});

let shuttingDown = false;
function shutDown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;

  const forceTimer = setTimeout(() => {
    server.closeAllConnections?.();
    process.exit(1);
  }, 5_000);
  forceTimer.unref();

  server.close((error) => {
    clearTimeout(forceTimer);
    if (error) {
      console.error(`Wall Street Prep release server shutdown failed: ${error.message}`);
      process.exit(1);
    }
    console.log(`Wall Street Prep dist server stopped (${signal}).`);
    process.exit(0);
  });
  server.closeIdleConnections?.();
}

process.on("SIGINT", () => shutDown("SIGINT"));
process.on("SIGTERM", () => shutDown("SIGTERM"));
