import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native Coach student context (Apple/Tests/CoachContextTests.swift)
// from src/lib/coachContext.ts itself, in jsdom so its stores run as in the browser. Kept out of the
// regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/coach-context.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/coach-context.goldens.ts'],
    environment: 'jsdom',
    globals: true,
    setupFiles: './src/test/setup.ts',
  },
})
