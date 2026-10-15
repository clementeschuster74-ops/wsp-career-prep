import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native session status (Apple/Tests/SessionStatusTests.swift)
// from src/data/sessionStatus.ts itself. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/session-status.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/session-status.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
