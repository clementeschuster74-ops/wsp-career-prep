import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { renderHook, waitFor } from '@testing-library/react'
import { format, resolveConfig } from 'prettier'
import { test } from 'vitest'
import type { useProgress } from '@/data/progress'
import { useWeakLessons } from '@/lib/weakLessons'

// Real outputs of src/lib/weakLessons.ts (the hook itself, rendered) for the native parity test
// (Apple/Tests/WeakLessonsTests.swift), over the seeded drill and study histories focus.goldens.ts
// wrote to focus.json, plus an empty history. Each answer is written as Object.entries, so its
// order (which the Weak spots panel and next steps read in) survives. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/weak-lessons.vitest.config.ts
const here = (name: string) => fileURLToPath(new URL(name, import.meta.url))
type Progress = ReturnType<typeof useProgress>

test('weak lessons goldens', async () => {
  const focus = JSON.parse(readFileSync(here('focus.json'), 'utf8')) as {
    scenarios: Pick<Progress, 'drills' | 'sessions'>[]
  }
  const histories = [{ drills: {}, sessions: {} }, ...focus.scenarios]
  const scenarios = []
  for (const { drills, sessions } of histories) {
    const { result } = renderHook(() => useWeakLessons({ drills, sessions } as Progress))
    // Empty until the question data loads; an empty history stays empty, so wait for the import.
    await import('@/data/focus')
    await waitFor(() => new Promise((r) => setTimeout(r, 0)))
    scenarios.push({ drills, sessions, weak: Object.entries(result.current) })
  }
  const filepath = here('weak-lessons.json')
  const options = await resolveConfig(filepath)
  writeFileSync(
    filepath,
    await format(JSON.stringify({ scenarios }), { ...options, filepath }),
  )
}, 300_000)
