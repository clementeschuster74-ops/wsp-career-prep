import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'

// Writes the golden fixture for the native Welcome parity test (Apple/Tests/WelcomeViewTests.swift)
// from the web code itself, rendered in UTC so the fixture doesn't depend on the machine's zone.
// Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/welcome.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  resolve: { alias: { '@': fileURLToPath(new URL('../../../src', import.meta.url)) } },
  test: {
    root,
    include: ['Apple/scripts/goldens/welcome.goldens.tsx'],
    environment: 'jsdom',
    globals: true,
    setupFiles: './src/test/setup.ts',
    env: { TZ: 'UTC' },
  },
})
