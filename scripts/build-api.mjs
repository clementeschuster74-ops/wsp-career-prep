import { build } from 'vite'
import { execFileSync } from 'node:child_process'
let sha = process.env.RENDER_GIT_COMMIT || ''
if (!sha) {
  try {
    sha = execFileSync('git', ['rev-parse', 'HEAD'], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim()
  } catch {
    /* Source archives may omit Git metadata. */
  }
}
await build({
  configFile: false,
  publicDir: false,
  define: {
    'process.env.WSP_BUILD_SHA': JSON.stringify(sha),
    'process.env.WSP_BUILD_TIME': JSON.stringify(new Date().toISOString()),
  },
  build: {
    ssr: 'scripts/serve-api.mjs',
    target: 'node22',
    outDir: 'dist-api',
    rolldownOptions: { output: { entryFileNames: 'server.mjs' } },
  },
})
