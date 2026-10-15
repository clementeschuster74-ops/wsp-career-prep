import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixtures for the native mock interview parity test (Apple/Tests/MockTests.swift)
// from the web code itself (src/data/mock.ts). Kept out of the regular web test run. From the repo
// root:
//   npx vitest run --config Apple/scripts/goldens/mock.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/mock.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
