import Anthropic from '@anthropic-ai/sdk'

// One structured Claude call shared by the drill and study sessions: `system` sets the persona and
// task, and the reply must match `schema`. A refusal falls back server-side to another model
// ("default" routing); if the whole chain declines, the caller falls back to local rules.

// The model and effort are overridable with DRILL_MODEL and DRILL_EFFORT. Effort defaults to low:
// short, well-specified turns that someone is waiting on mid-conversation.
type Effort = 'low' | 'medium' | 'high' | 'xhigh' | 'max'
const MODEL = () => process.env.DRILL_MODEL || 'claude-opus-5-5'
const EFFORT = () => (process.env.DRILL_EFFORT as Effort) || 'low'

export const aiConfigured = () => !!process.env.ANTHROPIC_API_KEY

let client: Anthropic | null = null

export async function askClaude<T>(
  system: string,
  input: string,
  schema: Record<string, unknown>,
  effort: Effort = EFFORT(),
  model = MODEL(),
): Promise<T> {
  // A key that isn't scoped to a workspace needs the workspace named on every request.
  const workspace = process.env.ANTHROPIC_WORKSPACE_ID
  client ??= new Anthropic(
    workspace ? { defaultHeaders: { 'anthropic-workspace-id': workspace } } : {},
  )
  const response = await client.beta.messages.create({
    model,
    max_tokens: 4000,
    betas: ['server-side-fallback-2026-07-01'],
    fallbacks: 'default',
    output_config: { effort, format: { type: 'json_schema', schema } },
    system,
    messages: [{ role: 'user', content: input }],
  })
  if (response.stop_reason === 'refusal') throw new Error('The model declined this request.')
  const text = response.content.find((b) => b.type === 'text')
  if (!text || text.type !== 'text') throw new Error('No reply from the model.')
  return JSON.parse(text.text) as T
}

export type Turn = { from: 'coach' | 'student'; text: string }

export const transcript = (history: Turn[], last = 12) =>
  history
    .slice(-last)
    .map((t) => `${t.from === 'coach' ? 'Coach' : 'Student'}: ${t.text}`)
    .join('\n')
