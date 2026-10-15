import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native Coach modes (Apple/Tests/CoachModeTests.swift) from
// src/lib/coachMode.ts itself, in jsdom so its storage and history run as in the browser. Kept out
// of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/coach-mode.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/coach-mode.goldens.ts'],
    environment: 'jsdom',
    globals: true,
    setupFiles: './src/test/setup.ts',
  },
})
