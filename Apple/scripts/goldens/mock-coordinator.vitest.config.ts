import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native MockCoordinator parity test
// (Apple/Tests/MockCoordinatorTests.swift) from the web code itself, with the web tests' own setup
// (src/test/setup.ts). Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/mock-coordinator.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/mock-coordinator.goldens.tsx'],
    setupFiles: ['./src/test/setup.ts'],
    environment: 'jsdom',
    globals: true,
  },
})
