// The server's output schemas and the browser's reply checks share this plain-data contract.
// Prompt schemas stay identical; browser limits only reject unusable transport payloads.
export type ReplySchema = {
  type: string
  enum?: readonly unknown[]
  minItems?: number
  maxItems?: number
  items?: ReplySchema
  properties?: Record<string, ReplySchema>
  required?: string[]
  additionalProperties?: boolean
}
const string = { type: 'string' }
const boolean = { type: 'boolean' }
const choice = (values: readonly string[]): ReplySchema => ({ type: 'string', enum: values })
const array = (items: ReplySchema): ReplySchema => ({ type: 'array', items })
// Every property is required unless named in `optional`.
const object = (properties: Record<string, ReplySchema>, optional: string[] = []): ReplySchema => ({
  type: 'object',
  properties,
  required: Object.keys(properties).filter((key) => !optional.includes(key)),
  additionalProperties: false,
})
const results = (count: number) => ({
  type: 'array',
  minItems: count,
  maxItems: count,
  items: choice(['hit', 'partial', 'missed']),
})
export const drillAttemptReply = (fragmentable: boolean, count: number) =>
  object(
    {
      quality: choice([
        'strong',
        'partial',
        'wrong',
        'non_answer',
        ...(fragmentable ? ['fragment'] : []),
      ]),
      results: results(count),
      notes: { type: 'array', minItems: count, maxItems: count, items: string },
      fell_into_trap: boolean,
      takeaway: string,
      missed: array(string),
      delivery: choice(['pass', 'fail']),
      delivery_note: string,
      reply: string,
      // Asked for, but a reply without them still scores on content (no delivery cap) rather than
      // falling back to the rules.
    },
    ['delivery', 'delivery_note'],
  )
export const drillExplainReply = object({ explanation: string })
export const drillChatReply = object({ reply: string, off_topic: boolean, wants_retry: boolean })
// For the model, each mark also says whether the tutor had to correct or explain the concept; the
// server caps that at shaky and drops the flag, so the browser never sees it.
export const sessionReply = (ids: string[], forModel = false) =>
  object({
    reply: string,
    current: choice([...ids, 'done']),
    updates: array(
      object({
        concept: choice(ids),
        status: choice(['understood', 'shaky']),
        ...(forModel && { explained: boolean }),
      }),
    ),
  })
export const interviewSummaryReply = object({
  overall: string,
  strengths: array(string),
  improve: array(string),
})
export const interviewFollowUpReply = (count: number) =>
  object({ results: results(count), takeaway: string, reply: string })
export const interviewAnswerReply = (count: number) =>
  object(
    {
      results: results(count),
      takeaway: string,
      // Asked for, but a reply without it still scores on content, as in a drill.
      delivery: choice(['pass', 'fail']),
      follow_up: string,
      reply: string,
    },
    ['delivery'],
  )
export const coordinatorReply = (roles: string[], topics: string[]) => {
  const unchanged = (values: string[]) => choice([...values, 'unchanged'])
  return object({
    role: unchanged(roles),
    mix: unchanged(['full', 'technical', 'behavioral']),
    topics_changed: boolean,
    topics: array(choice(topics)),
    difficulty: unchanged(['standard', 'advanced', 'adaptive']),
    length: unchanged(['quick', 'interview', 'superday']),
    source: unchanged(['all', 'needs-work', 'starred', 'not-tried']),
    all_of_list: boolean,
    start: boolean,
    reply: string,
    note: string,
  })
}

export function validReply(schema: ReplySchema, value: unknown): boolean {
  if (schema.enum && !schema.enum.includes(value)) return false
  if (schema.type === 'string') return typeof value === 'string' && value.length <= 65_536
  if (schema.type === 'boolean') return typeof value === 'boolean'
  if (schema.type === 'array')
    return (
      Array.isArray(value) &&
      value.length <= (schema.maxItems ?? 200) &&
      value.length >= (schema.minItems ?? 0) &&
      value.every((item) => validReply(schema.items!, item))
    )
  if (schema.type !== 'object' || !value || typeof value !== 'object' || Array.isArray(value))
    return false
  const record = value as Record<string, unknown>,
    properties = schema.properties!
  return (
    schema.required!.every((key) => Object.hasOwn(record, key)) &&
    Object.entries(record).every(
      ([key, item]) => Object.hasOwn(properties, key) && validReply(properties[key], item),
    )
  )
}
