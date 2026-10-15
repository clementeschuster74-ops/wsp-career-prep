import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test, vi } from 'vitest'
import { CHAPTERS, ROLES } from '@/data/curriculum'
import { TOPIC_QUESTIONS } from '@/data/questions'

// What src/lib/coachMode.ts actually does, for the native parity test: every mode's copy (the
// role line for every real role), what each remembered choice reads back for saved values valid
// and not, where openStart leaves the two choices and the address, and the address and history
// state openMockSetup and openStudy navigate with (a real bank question attached). Never edit the
// JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/coach-mode.vitest.config.ts
const out = (name: string, data: unknown) =>
  writeFileSync(fileURLToPath(new URL(name, import.meta.url)), JSON.stringify(data) + '\n')

const fresh = async () => {
  vi.resetModules()
  return import('@/lib/coachMode')
}
const address = () => window.location.pathname + window.location.search
const reset = () => window.history.replaceState(null, '', '/coach')

test('coachMode goldens', async () => {
  const lib = await fresh()
  const modes = (['ask', 'study', 'mock'] as const).map((mode) => {
    const m = lib.COACH_MODES[mode]
    return {
      mode,
      name: m.name,
      heading: m.heading,
      placeholder: m.placeholder,
      sub: ROLES.map((role) => ({ role, text: m.sub(role) })),
    }
  })

  const remembered = []
  for (const [key, values] of [
    ['coach-tab', [null, 'chat', 'sessions', '', 'Sessions', 'study']],
    ['coach-session-type', [null, 'study', 'mock', '', 'ask', 'Mock']],
  ] as const) {
    for (const saved of values) {
      localStorage.clear()
      if (saved !== null) localStorage.setItem(key, saved)
      const { coachTab, sessionType } = await fresh()
      remembered.push({ key, saved, value: (key === 'coach-tab' ? coachTab : sessionType).get() })
    }
  }

  const starts = []
  for (const mode of ['ask', 'study', 'mock'] as const) {
    localStorage.clear()
    localStorage.setItem('coach-tab', mode === 'ask' ? 'sessions' : 'chat')
    localStorage.setItem('coach-session-type', mode === 'study' ? 'mock' : 'study')
    window.history.replaceState(null, '', '/sessions/x?c=new')
    const m = await fresh()
    m.openStart(mode)
    starts.push({
      mode,
      before: { tab: mode === 'ask' ? 'sessions' : 'chat', type: mode === 'study' ? 'mock' : 'study' },
      tab: m.coachTab.get(),
      type: m.sessionType.get(),
      savedTab: localStorage.getItem('coach-tab'),
      savedType: localStorage.getItem('coach-session-type'),
      path: address(),
    })
  }

  const mocks = []
  const mockArgs: [string | undefined, string | undefined, boolean | undefined][] = [
    [undefined, undefined, undefined],
    ['needs-work', undefined, undefined],
    [undefined, 'A technical round on LBOs', undefined],
    [undefined, '', true],
    [undefined, '', false],
    [undefined, undefined, true],
    ['needs-work', 'Go deeper on WACC', true],
  ]
  for (const [start, message, voice] of mockArgs) {
    reset()
    lib.openMockSetup(start, message, voice)
    mocks.push({
      start: start ?? null,
      message: message ?? null,
      voice: voice ?? null,
      path: address(),
      state: window.history.state ?? null,
    })
  }

  const question = TOPIC_QUESTIONS[CHAPTERS[0]][0]
  const files = [{ name: 'notes.md', type: 'text/markdown', size: 11, content: '# WACC\nnotes' }]
  const studies = []
  for (const [message, withFiles, attached, voice] of [
    ['Explain terminal value', true, null, undefined],
    ['', false, { open: false, shown: true }, undefined],
    ['Walk me through it', false, { open: true, shown: false }, true],
  ] as const) {
    reset()
    const a = attached && { question, ...attached }
    if (voice === undefined) lib.openStudy(question.lesson, message, withFiles ? files : [], a)
    else lib.openStudy(question.lesson, message, withFiles ? files : [], a, voice)
    const state = window.history.state
    studies.push({
      lesson: question.lesson,
      message,
      files: withFiles ? files : [],
      attached: attached && { questionId: question.id, ...attached },
      voice: voice ?? null,
      path: address(),
      state: {
        message: state.message,
        files: state.files,
        attached: state.attached && {
          questionId: state.attached.question.id,
          open: state.attached.open,
          shown: state.attached.shown,
        },
        voice: state.voice,
      },
    })
  }

  out('coach-mode.json', { modes, remembered, starts, mocks, studies })
})
