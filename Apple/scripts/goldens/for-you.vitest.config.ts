import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native For you picks (Apple/Tests/ForYouTests.swift)
// from src/data/forYou.ts itself. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/for-you.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/for-you.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
