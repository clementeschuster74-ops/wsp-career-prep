import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'

// Writes the golden fixtures for the native Networking parity test (Apple/Tests/NetworkingTests.swift)
// from the web code itself (resume-builder/app/crm-state.mjs). Kept out of the regular web test run.
// From the repo root:
//   npx vitest run --config Apple/scripts/goldens/crm.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  test: { root, include: ['Apple/scripts/goldens/crm.goldens.ts'], environment: 'node' },
})
