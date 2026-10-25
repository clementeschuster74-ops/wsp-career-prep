import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixtures for the native weak lessons parity test
// (Apple/Tests/WeakLessonsTests.swift) from the web code itself (src/lib/weakLessons.ts). Kept out
// of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/weak-lessons.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/weak-lessons.goldens.ts'],
    environment: 'jsdom',
    globals: true,
  },
})
