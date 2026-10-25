import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixtures for the native questionMeta, questionOrder and stable-sort parity tests
// (Apple/Tests/QuestionMetaParityTests.swift, QuestionOrderParityTests.swift,
// StableSortParityTests.swift) from the web code itself (Apple/docs/questions-spec.md §11). Kept
// out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/meta-order.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/meta-order.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
