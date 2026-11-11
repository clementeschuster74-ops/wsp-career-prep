import { mkdirSync, writeFileSync } from 'node:fs'
import { askDeepSeekJson, DEEPSEEK_MODELS, type Turn } from '../server/deepseek.ts'

// The QA agents: a simulated student who plays a persona, a judge who reviews a finished
// transcript against a rubric, the rule checks that need no judgment, and the report. The student
// and judge stay on the expert model whatever DRILL_MODEL is, so a cheaper app model is never
// graded by itself.
const QA_MODEL = DEEPSEEK_MODELS.expert

const STUDENT = `You are role-playing a student in a finance interview prep app, so the app's AI coach can be tested. Play the persona you're given exactly, including its mistakes; never break character or mention testing. You're speaking, not writing: plain words, no markdown, the way a real candidate talks.`

// What the student says next, given their persona, what they know, and the conversation.
export async function studentSays(persona: string, material: string, history: Turn[]) {
  const { say } = await askDeepSeekJson<{ say: string }>(
    STUDENT,
    `Your persona: ${persona}

What you know about the material (use it the way your persona would; don't recite it):
${material}

Conversation so far:
${history.map((t) => `${t.from === 'coach' ? 'Coach' : 'You'}: ${t.text}`).join('\n')}

What do you say next? Reply with just your words.`,
    {
      type: 'object',
      properties: { say: { type: 'string' } },
      required: ['say'],
      additionalProperties: false,
    },
    QA_MODEL,
  )
  return say
}

export type Issue = { where: string; rule: string; detail: string; severity: 'major' | 'minor' }
export type Verdict = { pass: boolean; summary: string; issues: Issue[] }

const JUDGE = `You are a meticulous QA reviewer for an AI coach in a finance interview prep app. You read one finished transcript, with the app's structured data for each coach turn, and check it against a rubric. Be specific and fair: flag real problems a candidate would notice or be misled by, quote the words at fault, and don't invent problems. Severity "major" means it breaks a rubric rule or would mislead or frustrate a real candidate; "minor" is a style nit. pass is true only when there are no major issues.`

export async function judge(rubric: string, scenario: string, record: string): Promise<Verdict> {
  return askDeepSeekJson<Verdict>(
    JUDGE,
    `Rubric:\n${rubric}\n\nScenario being tested: ${scenario}\n\nTranscript:\n${record}`,
    {
      type: 'object',
      properties: {
        pass: { type: 'boolean' },
        summary: { type: 'string' },
        issues: {
          type: 'array',
          items: {
            type: 'object',
            properties: {
              where: { type: 'string' },
              rule: { type: 'string' },
              detail: { type: 'string' },
              severity: { type: 'string', enum: ['major', 'minor'] },
            },
            required: ['where', 'rule', 'detail', 'severity'],
            additionalProperties: false,
          },
        },
      },
      required: ['pass', 'summary', 'issues'],
      additionalProperties: false,
    },
    QA_MODEL,
  )
}

// Rule checks on anything the coach says aloud.
const words = (s: string) => s.split(/\s+/).filter(Boolean).length
const SPELLED_AMOUNT =
  /\b(one|two|three|four|five|six|seven|eight|nine|ten|twenty|thirty|forty|fifty|hundred|thousand|million)\s+(dollars|percent)\b/i
export function spokenIssues(where: string, text: string, maxWords: number): Issue[] {
  const issues: Issue[] = []
  // A little slack over the prompt's limit before it counts as a break.
  if (words(text) > Math.round(maxWords * 1.2))
    issues.push({
      where,
      rule: 'length',
      detail: `${words(text)} words (limit ${maxWords})`,
      severity: 'major',
    })
  if (/\*\*|^#{1,6}\s|^\s*([-*•]|\d+\.)\s/m.test(text))
    issues.push({ where, rule: 'plain text', detail: 'Markdown or a list', severity: 'major' })
  if (SPELLED_AMOUNT.test(text))
    issues.push({
      where,
      rule: 'figures',
      detail: `Spelled-out amount: "${text.match(SPELLED_AMOUNT)![0]}"`,
      severity: 'minor',
    })
  return issues
}

export type Scenario = {
  name: string
  goal: string
  checks: Issue[]
  verdict: Verdict
  record: string
}

// A failing verdict fails the scenario even when the judge listed no major issue.
export const majors = (s: Scenario): Issue[] => {
  const found = [
    ...s.checks.filter((i) => i.severity === 'major'),
    ...s.verdict.issues.filter((i) => i.severity === 'major'),
  ]
  return found.length || s.verdict.pass
    ? found
    : [
        {
          where: 'verdict',
          rule: 'judge',
          detail: s.verdict.summary || 'Failed.',
          severity: 'major',
        },
      ]
}

// One markdown report per suite: a summary table, then each scenario's findings and transcript.
export function writeReport(suite: string, scenarios: Scenario[]) {
  const ok = (s: Scenario) => majors(s).length === 0
  const issueLine = (i: Issue) => `- **${i.severity}** · ${i.rule} · ${i.where}: ${i.detail}`
  const body = [
    `# QA: ${suite}`,
    `${new Date().toLocaleString()} · drill model ${process.env.DRILL_MODEL || DEEPSEEK_MODELS.flash}, judge ${QA_MODEL} · ${scenarios.filter(ok).length} of ${scenarios.length} passed`,
    '',
    '| Scenario | Result | Major | Minor |',
    '| --- | --- | --- | --- |',
    ...scenarios.map((s) => {
      const minor = [...s.checks, ...s.verdict.issues].filter((i) => i.severity === 'minor')
      return `| ${s.name} | ${ok(s) ? 'pass' : '**FAIL**'} | ${majors(s).length} | ${minor.length} |`
    }),
    '',
    ...scenarios.flatMap((s) => [
      `## ${s.name} · ${ok(s) ? 'pass' : 'FAIL'}`,
      `_${s.goal}_`,
      '',
      `**Judge:** ${s.verdict.summary}`,
      '',
      ...(s.checks.length ? ['**Rule checks**', ...s.checks.map(issueLine), ''] : []),
      ...(s.verdict.issues.length
        ? ['**Judge findings**', ...s.verdict.issues.map(issueLine), '']
        : []),
      '<details><summary>Transcript</summary>',
      '',
      '```',
      s.record,
      '```',
      '</details>',
      '',
    ]),
  ].join('\n')
  const dir = new URL('./reports/', import.meta.url)
  mkdirSync(dir, { recursive: true })
  writeFileSync(new URL(`${suite}.md`, dir), body)
  console.log(
    [
      `\nQA ${suite}: ${scenarios.filter(ok).length} of ${scenarios.length} passed (qa/reports/${suite}.md)`,
      ...scenarios.map(
        (s) => `  ${ok(s) ? 'pass' : 'FAIL'}  ${s.name}${ok(s) ? '' : `: ${majors(s)[0].detail}`}`,
      ),
    ].join('\n'),
  )
}
