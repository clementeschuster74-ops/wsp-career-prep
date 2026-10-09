// One DeepSeek JSON call, shared by the AI Coach's study sessions, mock interviews and study plan.
// The reply must be one JSON object that passes `check`; a reply that doesn't is retried once with
// a reminder, then the call throws and the caller falls back to its scripted or rule-based path.
// The key stays on the server.

const DEEPSEEK_API_URL = 'https://api.deepseek.com/chat/completions'
// The Coach's "expert" model (DEEPSEEK_MODELS.expert in runtime/coach/scripts/deepseek-coach.mjs).
const DEEPSEEK_MODEL = 'deepseek-v4-pro'
const MAX_REPLY_BYTES = 256 * 1024

export const deepseekConfigured = () => !!process.env.DEEPSEEK_API_KEY

type Options = { maxTokens?: number; retry?: string; timeoutMs?: number }

async function call(
  system: string,
  input: string,
  retry: string | null,
  maxTokens: number,
  signal: AbortSignal,
) {
  const response = await fetch(DEEPSEEK_API_URL, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${process.env.DEEPSEEK_API_KEY}`,
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
    body: JSON.stringify({
      model: DEEPSEEK_MODEL,
      messages: [
        { role: 'system', content: system },
        { role: 'user', content: input },
        ...(retry ? [{ role: 'system', content: retry }] : []),
      ],
      stream: false,
      temperature: 0,
      thinking: { type: 'disabled' },
      response_format: { type: 'json_object' },
      max_tokens: maxTokens,
      user_id: 'wsp_local',
    }),
    redirect: 'error',
    signal,
  })
  const declared = Number(response.headers.get('content-length') ?? 0)
  if (!response.ok || declared > MAX_REPLY_BYTES)
    throw new Error(`DeepSeek replied ${response.status}.`)
  const body = await response.text()
  if (body.length > MAX_REPLY_BYTES) throw new Error('DeepSeek reply too large.')
  const content = JSON.parse(body)?.choices?.[0]?.message?.content
  return typeof content === 'string' ? (JSON.parse(content) as unknown) : null
}

export async function askDeepSeek<T>(
  system: string,
  input: string,
  check: (value: unknown) => T | null,
  {
    maxTokens = 2000,
    retry = 'Your previous reply broke the required JSON format. Reply again with one JSON object that follows every rule.',
    timeoutMs = 75_000,
  }: Options = {},
): Promise<T> {
  const signal = AbortSignal.timeout(timeoutMs)
  for (let attempt = 0; attempt < 2; attempt++) {
    const value = await call(system, input, attempt ? retry : null, maxTokens, signal).catch(
      (error: unknown) => {
        if (signal.aborted) throw error
        return null
      },
    )
    const checked = value === null ? null : check(value)
    if (checked !== null) return checked
  }
  throw new Error('DeepSeek did not return a valid reply.')
}

// The JSON Schema subset the app's prompts use: objects (properties, required, no extra keys),
// strings (optionally an enum), booleans and arrays. Anything else fails closed.
type Schema = Record<string, unknown>
export function matches(schema: Schema, value: unknown): boolean {
  switch (schema.type) {
    case 'string':
      return (
        typeof value === 'string' &&
        (!Array.isArray(schema.enum) || (schema.enum as unknown[]).includes(value))
      )
    case 'boolean':
      return typeof value === 'boolean'
    case 'array':
      return Array.isArray(value) && value.every((v) => matches(schema.items as Schema, v))
    case 'object': {
      if (!value || typeof value !== 'object' || Array.isArray(value)) return false
      const props = schema.properties as Record<string, Schema>
      const record = value as Record<string, unknown>
      return (
        ((schema.required as string[] | undefined) ?? []).every((k) => k in record) &&
        Object.entries(record).every(([k, v]) => k in props && matches(props[k], v))
      )
    }
    default:
      return false
  }
}

// askDeepSeek with a JSON Schema: the schema goes in the instructions, and the reply must match it.
export const askDeepSeekJson = <T>(system: string, input: string, schema: Schema) =>
  askDeepSeek<T>(
    `${system}\n\nReply with one JSON object only, matching this JSON Schema exactly (every required key, no others):\n${JSON.stringify(schema)}`,
    input,
    (value) => (matches(schema, value) ? (value as T) : null),
    { timeoutMs: 28_000 },
  )
