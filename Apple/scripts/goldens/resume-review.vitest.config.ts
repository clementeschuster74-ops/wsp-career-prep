import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'

// Writes the golden fixtures for the native Resume Review parity test
// (Apple/Tests/ResumeReviewGoldenTests.swift) from the web code itself.
// Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/resume-review.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  test: {
    root,
    include: ['Apple/scripts/goldens/resume-review.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
