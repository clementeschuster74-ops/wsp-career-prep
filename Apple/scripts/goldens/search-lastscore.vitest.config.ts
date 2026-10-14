import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixtures for the native normalize, search and lastScore parity tests
// (Apple/Tests/UtilsParityTests.swift, QuestionsParityTests.swift, DrillParityTests.swift,
// ProgressParityTests.swift) from the web code itself (Apple/docs/questions-spec.md §11). Kept out
// of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/search-lastscore.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/search-lastscore.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
