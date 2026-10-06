import { createDeepSeekCoachHandler, DEEPSEEK_API_URL } from "./deepseek-coach.mjs";

export const TEXT_COACH_PROVIDER = "deepseek";

const providers = Object.freeze({
  deepseek: Object.freeze({
    id: "deepseek",
    displayName: "DeepSeek",
    serverAdapter: "deepseek-ndjson-v1",
    directMode: "direct-text-provider",
    endpoint: DEEPSEEK_API_URL,
    searchEndpoint: "https://api.deepseek.com/responses",
    credential: Object.freeze({
      environmentVariable: "DEEPSEEK_API_KEY",
      keychainService: "DeepSeek API Key (WSP - HTML)",
      keychainAccount: "codex-wsp-html",
    }),
    capabilities: Object.freeze({
      servedWebSearch: false,
      standaloneWebSearch: false,
    }),
    cspConnectSources: Object.freeze([
      DEEPSEEK_API_URL,
      "https://api.deepseek.com/responses",
    ]),
    errorMapping: "deepseek-chat-completions-v1",
    disclosure: "Text Coach sends the reviewed message and selected local context to DeepSeek for processing. Conversations stay in this browser on this device and are not synchronized to an account.",
  }),
});

export function resolveTextCoachProvider(id = TEXT_COACH_PROVIDER) {
  const provider = providers[id];
  if (provider === undefined) throw new Error(`Unsupported Text Coach provider: ${String(id)}`);
  return provider;
}

export function readTextCoachCredential(environment = process.env, provider = resolveTextCoachProvider()) {
  return String(environment[provider.credential.environmentVariable] ?? "");
}

export function createTextCoachHandler(options = {}, provider = resolveTextCoachProvider()) {
  if (provider.serverAdapter !== "deepseek-ndjson-v1") {
    throw new Error(`Unsupported Text Coach server adapter: ${provider.serverAdapter}`);
  }
  return createDeepSeekCoachHandler({ ...options, providerUrl: provider.endpoint });
}

function browserProviderMetadata(provider, webSearch) {
  return {
    id: provider.id,
    displayName: provider.displayName,
    disclosure: provider.disclosure,
    capabilities: { webSearch },
    errorMapping: provider.errorMapping,
  };
}

export function servedTextCoachRuntimeConfig(provider = resolveTextCoachProvider(), webSearch = false) {
  return {
    endpoint: "/api/coach",
    provider: browserProviderMetadata(provider, webSearch),
  };
}

export function standaloneTextCoachRuntimeConfig(apiKey, provider = resolveTextCoachProvider()) {
  if (typeof apiKey !== "string") throw new TypeError("Text Coach API key must be a string");
  return {
    mode: provider.directMode,
    endpoint: provider.endpoint,
    searchEndpoint: provider.searchEndpoint,
    apiKey,
    provider: browserProviderMetadata(provider, provider.capabilities.standaloneWebSearch),
  };
}
