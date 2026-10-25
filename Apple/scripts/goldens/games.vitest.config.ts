import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'
import { questionData } from '../../../scripts/question-data.mjs'

// Writes the golden fixture for the native daily-games parity test (Apple/Tests/GamesParityTests.swift)
// from the web code itself, in UTC so the fixture doesn't depend on the machine's zone. Kept out of
// the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/games.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  plugins: [questionData()],
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/games.goldens.ts'],
    environment: 'jsdom',
    globals: true,
    env: { TZ: 'UTC' },
  },
})
