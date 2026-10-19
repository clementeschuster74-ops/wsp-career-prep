import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixtures for the native SessionItems parity test
// (Apple/Tests/SessionItemsTests.swift) from the web code itself.
// Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/session-items.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/session-items.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
