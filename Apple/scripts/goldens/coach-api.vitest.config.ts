import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vite'

// Writes the golden fixture for Apple/Tests/CoachWorkspaceTests.swift from the Coach server's own question
// index and title rules. Kept out of the regular web test run. From the repo root:
//   npx vitest run --config Apple/scripts/goldens/coach-api.vitest.config.ts
const root = fileURLToPath(new URL('../../..', import.meta.url))

export default defineConfig({
  root,
  test: {
    root,
    include: ['Apple/scripts/goldens/coach-api.goldens.ts'],
    environment: 'node',
    globals: true,
  },
})
