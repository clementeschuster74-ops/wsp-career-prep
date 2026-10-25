import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixtures the native parity tests read (Apple/Tests/*ParityTests.swift), from
// the web code itself (Apple/docs/questions-spec.md §11). Kept out of the regular web test run.
// Run from the repo root:
//   npx vitest run --config Apple/scripts/goldens/relevance-matching.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/relevance-matching.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
