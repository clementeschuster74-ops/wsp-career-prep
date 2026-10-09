import { fileURLToPath } from 'node:url'
import { defineConfig, loadEnv } from 'vite'

// The QA agents (npm run qa): simulated students run real drills and study sessions against Claude,
// rule checks catch hard failures, and a judge grades each transcript. Calls the live API, so it's
// kept out of the regular test run. Reports go to qa/reports/.
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, fileURLToPath(new URL('..', import.meta.url)), '')
  for (const key of ['ANTHROPIC_API_KEY', 'ANTHROPIC_WORKSPACE_ID', 'DRILL_MODEL', 'DRILL_EFFORT'])
    if (env[key] && !process.env[key]) process.env[key] = env[key]
  return {
    resolve: { alias: { '@': fileURLToPath(new URL('../src', import.meta.url)) } },
    test: {
      root: fileURLToPath(new URL('..', import.meta.url)),
      include: ['qa/**/*.qa.ts'],
      environment: 'node',
      globals: true,
      testTimeout: 600_000,
      hookTimeout: 600_000,
      maxConcurrency: 6,
    },
  }
})
