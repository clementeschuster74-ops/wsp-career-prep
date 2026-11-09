import { fileURLToPath } from 'node:url'
import { defineConfig, loadEnv } from 'vite'
import { questionData } from '../scripts/question-data.mjs'

// The QA agents (npm run qa): simulated students run real drills and study sessions against
// DeepSeek, rule checks catch hard failures, and a judge grades each transcript. Calls the live API,
// so it's kept out of the regular test run. Reports go to qa/reports/.
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, fileURLToPath(new URL('..', import.meta.url)), '')
  for (const key of ['DEEPSEEK_API_KEY', 'DRILL_MODEL'])
    if (env[key] && !process.env[key]) process.env[key] = env[key]
  // Without a key every scenario fails with the same "Provider unavailable"; say why once instead.
  if (!process.env.DEEPSEEK_API_KEY)
    throw new Error(
      'npm run qa calls the live API: set DEEPSEEK_API_KEY in the environment or .env.',
    )
  return {
    plugins: [questionData()],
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
