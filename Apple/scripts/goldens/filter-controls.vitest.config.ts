import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native FilterControls parity test (Apple/Tests/FilterControlsTests.swift)
// from the web code itself. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/filter-controls.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/filter-controls.goldens.tsx'],
    environment: 'jsdom',
    globals: true,
  },
})
