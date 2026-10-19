import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native Search parity test (Apple/Tests/SearchViewTests.swift)
// from the web's SearchDialog itself, rendered in jsdom. Kept out of the regular web test run.
// From the repo root:
//   npx vitest run --config Apple/scripts/goldens/search-dialog.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/search-dialog.goldens.tsx'],
    environment: 'jsdom',
    setupFiles: ['src/test/setup.ts'],
    globals: true,
    env: { TZ: 'UTC' },
  },
})
