// A stand-in for the AI provider, for checks and benchmarks: `node --import` this file and every
// fetch the process makes is answered here, with no network and no key. The reply is built from the
// JSON Schema in the request's instructions, so it passes the same checks a real one must, and is
// sent as the provider sends it: whole, or as server-sent events when the request asks to stream.
// It times our own code only; a real provider's thinking time is not in it.
//   STAND_IN_FIRST_MS  wait before the reply starts (default 0)
//   STAND_IN_HOLD_MS   wait after the first words of what is said, before the rest (default 0)
const first = Number(process.env.STAND_IN_FIRST_MS) || 0
const hold = Number(process.env.STAND_IN_HOLD_MS) || 0
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const SAID = 'Good start. Lead with net income, then walk it through the cash flow statement.'

function sample(schema, key) {
  if (schema.enum) return schema.enum[0]
  if (schema.type === 'string')
    return ['reply', 'explanation', 'overall'].includes(key) ? SAID : 'Stand-in.'
  if (schema.type === 'boolean') return false
  if (schema.type === 'array')
    return Array.from({ length: schema.minItems ?? 0 }, () => sample(schema.items))
  return Object.fromEntries(
    Object.entries(schema.properties ?? {}).map(([name, value]) => [name, sample(value, name)]),
  )
}

globalThis.fetch = async (_url, init) => {
  const request = JSON.parse(init.body)
  const instructions = request.messages[0].content
  const schema = JSON.parse(instructions.slice(instructions.lastIndexOf('\n{') + 1))
  const content = JSON.stringify(sample(schema))
  const usage = { prompt_tokens: 1, completion_tokens: 1 }
  await wait(first)
  if (!request.stream) return Response.json({ choices: [{ message: { content } }], usage })
  // In pieces of a few characters, as tokens arrive, pausing once the first words are out.
  const firstWords = content.indexOf(SAID) < 0 ? 0 : content.indexOf(SAID) + 12
  const encoder = new TextEncoder()
  const event = (chunk) => encoder.encode(`data: ${JSON.stringify(chunk)}\n\n`)
  return new Response(
    new ReadableStream({
      async start(controller) {
        for (let at = 0; at < content.length; at += 4) {
          if (hold && at >= firstWords && at < firstWords + 4) await wait(hold)
          controller.enqueue(
            event({ choices: [{ delta: { content: content.slice(at, at + 4) } }] }),
          )
        }
        controller.enqueue(event({ choices: [{ delta: {}, finish_reason: 'stop' }] }))
        controller.enqueue(event({ choices: [], usage }))
        controller.enqueue(encoder.encode('data: [DONE]\n\n'))
        controller.close()
      },
    }),
    { headers: { 'Content-Type': 'text/event-stream' } },
  )
}
