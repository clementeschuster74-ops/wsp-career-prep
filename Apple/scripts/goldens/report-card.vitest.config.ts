import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native Progress page parity test (Apple/Tests/ReportCardViewTests.swift)
// from the web code itself, in UTC so the fixture doesn't depend on the machine's zone. Kept out of
// the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/report-card.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/report-card.goldens.tsx'],
    environment: 'jsdom',
    globals: true,
    setupFiles: './src/test/setup.ts',
    env: { TZ: 'UTC' },
  },
})
