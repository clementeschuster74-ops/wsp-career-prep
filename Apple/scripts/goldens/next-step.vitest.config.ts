import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native next step (Apple/Tests/NextStepTests.swift)
// from src/data/nextStep.ts itself, in jsdom so its stores run as in the browser. Kept out of the
// regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/next-step.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/next-step.goldens.ts'],
    environment: 'jsdom',
    globals: true,
    setupFiles: './src/test/setup.ts',
  },
})
