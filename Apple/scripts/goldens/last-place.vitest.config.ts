import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native last-place parity test
// (Apple/Tests/LastPlaceTests.swift) from src/lib/lastPlace.ts itself. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/last-place.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/last-place.goldens.ts'],
    environment: 'jsdom',
    globals: true,
  },
})
