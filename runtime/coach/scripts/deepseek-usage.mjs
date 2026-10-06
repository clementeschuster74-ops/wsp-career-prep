function isPlainObject(value) {
  if (value === null || typeof value !== "object" || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  return prototype === Object.prototype || prototype === null;
}

export function parseDeepSeekUsage(value, { requireCache = false } = {}) {
  if (!isPlainObject(value)) return null;
  const inputTokens = value.prompt_tokens;
  const outputTokens = value.completion_tokens;
  const totalTokens = value.total_tokens;
  if (![inputTokens, outputTokens, totalTokens].every((count) => Number.isSafeInteger(count) && count >= 0)) {
    return null;
  }

  const hitPresent = Object.hasOwn(value, "prompt_cache_hit_tokens");
  const missPresent = Object.hasOwn(value, "prompt_cache_miss_tokens");
  if (!hitPresent && !missPresent) {
    return { inputTokens, outputTokens, totalTokens, cacheHitTokens: null, cacheMissTokens: null };
  }

  const cacheHitTokens = value.prompt_cache_hit_tokens;
  const cacheMissTokens = value.prompt_cache_miss_tokens;
  const validCache = hitPresent
    && missPresent
    && [cacheHitTokens, cacheMissTokens].every((count) => Number.isSafeInteger(count) && count >= 0)
    && cacheHitTokens + cacheMissTokens <= inputTokens;
  if (!validCache) {
    return requireCache
      ? null
      : { inputTokens, outputTokens, totalTokens, cacheHitTokens: null, cacheMissTokens: null };
  }
  return { inputTokens, outputTokens, totalTokens, cacheHitTokens, cacheMissTokens };
}

export function mergeDeepSeekUsage(total, next) {
  if (next === null) return total;
  if (total === null) return next;
  const inputTokens = total.inputTokens + next.inputTokens;
  const outputTokens = total.outputTokens + next.outputTokens;
  const totalTokens = total.totalTokens + next.totalTokens;
  if (![inputTokens, outputTokens, totalTokens].every(Number.isSafeInteger)) return null;

  const cacheAvailable = total.cacheHitTokens !== null
    && total.cacheMissTokens !== null
    && next.cacheHitTokens !== null
    && next.cacheMissTokens !== null;
  if (!cacheAvailable) {
    return { inputTokens, outputTokens, totalTokens, cacheHitTokens: null, cacheMissTokens: null };
  }
  const cacheHitTokens = total.cacheHitTokens + next.cacheHitTokens;
  const cacheMissTokens = total.cacheMissTokens + next.cacheMissTokens;
  if (![cacheHitTokens, cacheMissTokens].every(Number.isSafeInteger)) return null;
  return { inputTokens, outputTokens, totalTokens, cacheHitTokens, cacheMissTokens };
}

export function deepSeekCacheLogFields(usage) {
  if (usage == null || usage.cacheHitTokens === null || usage.cacheMissTokens === null) {
    return { cacheHitTokens: null, cacheMissTokens: null, cacheHitRate: null };
  }
  const denominator = usage.cacheHitTokens + usage.cacheMissTokens;
  return {
    cacheHitTokens: usage.cacheHitTokens,
    cacheMissTokens: usage.cacheMissTokens,
    cacheHitRate: denominator === 0 ? null : Number((usage.cacheHitTokens / denominator).toFixed(4)),
  };
}
