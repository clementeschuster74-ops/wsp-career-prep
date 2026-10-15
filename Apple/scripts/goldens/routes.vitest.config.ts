import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native routes parity test (Apple/Tests/RoutesTests.swift) from
// src/lib/routes.ts itself. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/routes.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/routes.goldens.ts'],
    environment: 'jsdom',
    globals: true,
  },
})
