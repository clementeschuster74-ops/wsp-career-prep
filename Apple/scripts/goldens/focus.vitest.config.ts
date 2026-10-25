import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixtures for the native Focus Areas parity tests (Apple/Tests/FocusTests.swift)
// from the web code itself (src/data/focus.ts). Kept out of the regular web test run. From the
// repo root:
//   npx vitest run --config Apple/scripts/goldens/focus.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/focus.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
