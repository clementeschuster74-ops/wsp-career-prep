import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native shell and study library (Apple/Tests/AppShellTests.swift)
// from src/data/curriculum.ts and src/data/nav.ts themselves. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/app-shell.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/app-shell.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
