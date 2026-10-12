/// <reference types="vitest/config" />
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { defineConfig, loadEnv, type Plugin } from 'vite'
import { configDefaults } from 'vitest/config'
import { questionData } from './scripts/question-data.mjs'

// The same handlers and trust boundary as the packaged Node server.
function drillApi(): Plugin {
  return {
    name: 'drill-api',
    configureServer(server) {
      server.middlewares.use(async (req, res, next) => {
        if (!req.url?.startsWith('/api/') && req.url !== '/version') return next()
        const { handleNode, routes } = await import('./server/http.ts')
        if (!routes.has(req.url ?? '') && req.url !== '/version') return next()
        const address = server.httpServer?.address()
        if (!address || typeof address === 'string') return next()
        await handleNode(req, res, address.port)
      })
    },
  }
}

// https://vite.dev/config/
// Resume Builder, the Coach and their APIs live behind the workspace gateway (`npm run
// start:workspace`, which reads the Keychain key). The dev server forwards them there, so they work
// on this port too: WSP_WORKSPACE_ORIGIN, else this folder's .workspace-port, else 18898. Only this
// page's own requests pass the gateway's origin check; a request from another site keeps its Origin
// and is refused there.
function workspaceProxy() {
  let port = '18898'
  try {
    port = readFileSync('.workspace-port', 'utf8').trim() || port
  } catch {
    // No saved port yet: the launcher's first choice.
  }
  const target = process.env.WSP_WORKSPACE_ORIGIN || `http://127.0.0.1:${port}`
  const route = {
    target,
    changeOrigin: true,
    configure: (proxy: { on: (event: 'proxyReq', fn: ProxyReqHandler) => void }) =>
      proxy.on('proxyReq', (upstream, req) => {
        if (req.headers.origin === `http://${req.headers.host}`)
          upstream.setHeader('origin', target)
      }),
  }
  // Interview API routes (including /api/plan) stay with drillApi(), which runs
  // before the proxy.
  return Object.fromEntries(
    ['/api', '/coach-api', '/fonts', '/resume-builder/', '/coach/'].map((path) => [path, route]),
  )
}
type ProxyReqHandler = (
  upstream: { setHeader: (name: string, value: string) => void },
  req: { headers: Record<string, string | string[] | undefined> },
) => void

export default defineConfig(({ mode }) => {
  // Server-only secrets from .env (not exposed to the browser, which only sees VITE_ vars).
  const env = loadEnv(mode, process.cwd(), '')
  for (const key of [
    'DEEPSEEK_API_KEY',
    'DRILL_MODEL',
    'ELEVENLABS_API_KEY',
    'ELEVENLABS_VOICE_ID',
    'ELEVENLABS_MODEL',
    'AI_DISABLED',
    'AI_MAX_INFLIGHT',
  ]) {
    if (env[key] && !process.env[key]) process.env[key] = env[key]
  }
  return {
    plugins: [questionData(), react(), tailwindcss(), drillApi()],
    build: {
      manifest: true,
      rolldownOptions: {
        output: {
          codeSplitting: {
            groups: [
              { name: 'react-vendor', test: /node_modules[\\/](?:react|react-dom|scheduler)[\\/]/ },
            ],
          },
        },
      },
    },
    resolve: {
      alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) },
    },
    server: { port: Number(process.env.PORT) || 5173, proxy: workspaceProxy() },
    test: {
      environment: 'jsdom',
      globals: true,
      setupFiles: './src/test/setup.ts',
      // Agent worktrees hold stale copies of the test files.
      exclude: [...configDefaults.exclude, '.claude/**'],
    },
  }
})
