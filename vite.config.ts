/// <reference types="vitest/config" />
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { defineConfig, loadEnv, type Plugin } from 'vite'
import { configDefaults } from 'vitest/config'

// The drill's AI endpoints, served by the dev server so API keys stay on this machine:
//   GET  /api/drill/status  whether AI is set up (a key in .env)
//   POST /api/drill         one drill turn (see server/drill.ts)
//   POST /api/session       one study-session turn (see server/session.ts)
//   POST /api/interview     one mock-interview turn (see server/interview.ts)
//   POST /api/plan/next     Progress's recommended next step (see server/nextStep.ts)
//   GET  /api/voice/status  whether the ElevenLabs voice is set up
//   POST /api/voice         the interviewer's line as streamed MP3 (see server/voice.ts)
// A hosted build would serve the same handler from a serverless function.
function drillApi(): Plugin {
  return {
    name: 'drill-api',
    configureServer(server) {
      server.middlewares.use('/api/voice', async (req, res) => {
        const { speak, voiceConfigured } = await import('./server/voice.ts')
        if (req.method === 'GET' && req.url?.startsWith('/status')) {
          res.setHeader('Content-Type', 'application/json')
          return res.end(JSON.stringify({ voice: voiceConfigured() }))
        }
        if (req.method !== 'POST' || !voiceConfigured()) {
          res.statusCode = voiceConfigured() ? 405 : 503
          return res.end()
        }
        let raw = ''
        for await (const chunk of req) raw += chunk
        try {
          const audio = await speak(String(JSON.parse(raw).text ?? ''))
          res.setHeader('Content-Type', 'audio/mpeg')
          // Pass the audio along as it arrives, so playback can start before it's all generated.
          for await (const chunk of audio.body as unknown as AsyncIterable<Uint8Array>)
            res.write(chunk)
          res.end()
        } catch (error) {
          server.config.logger.error(`[voice-api] ${String(error)}`)
          res.statusCode = 502
          res.end()
        }
      })
      // The hosted handler itself (the rest of /api/plan goes to the workspace gateway).
      server.middlewares.use('/api/plan/next', async (req, res) => {
        res.setHeader('Content-Type', 'application/json')
        if (req.method !== 'POST') {
          res.statusCode = 405
          return res.end('{}')
        }
        const { POST } = await import('./api/plan/next.ts')
        let raw = ''
        for await (const chunk of req) raw += chunk
        const reply = await POST(new Request('http://localhost/', { method: 'POST', body: raw }))
        res.statusCode = reply.status
        res.end(await reply.text())
      })
      server.middlewares.use('/api/interview', async (req, res) => {
        const { aiConfigured } = await import('./server/claude.ts')
        const { interviewTurn } = await import('./server/interview.ts')
        res.setHeader('Content-Type', 'application/json')
        if (req.method !== 'POST' || !aiConfigured()) {
          res.statusCode = aiConfigured() ? 405 : 503
          return res.end('{}')
        }
        let raw = ''
        for await (const chunk of req) raw += chunk
        try {
          res.end(JSON.stringify(await interviewTurn(JSON.parse(raw))))
        } catch (error) {
          server.config.logger.error(`[interview-api] ${String(error)}`)
          res.statusCode = 502
          res.end('{}')
        }
      })
      server.middlewares.use('/api/session', async (req, res) => {
        const { aiConfigured } = await import('./server/claude.ts')
        const { sessionTurn } = await import('./server/session.ts')
        res.setHeader('Content-Type', 'application/json')
        if (req.method !== 'POST' || !aiConfigured()) {
          res.statusCode = aiConfigured() ? 405 : 503
          return res.end('{}')
        }
        let raw = ''
        for await (const chunk of req) raw += chunk
        try {
          res.end(JSON.stringify(await sessionTurn(JSON.parse(raw))))
        } catch (error) {
          server.config.logger.error(`[session-api] ${String(error)}`)
          res.statusCode = 502
          res.end('{}')
        }
      })
      server.middlewares.use('/api/drill', async (req, res) => {
        // Loaded on first use, so the SDK stays out of test and build runs.
        const { aiConfigured, drillTurn } = await import('./server/drill.ts')
        const reply = (status: number, body: unknown) => {
          res.statusCode = status
          res.setHeader('Content-Type', 'application/json')
          res.end(JSON.stringify(body))
        }
        if (req.method === 'GET' && req.url?.startsWith('/status')) {
          return reply(200, { ai: aiConfigured() })
        }
        if (req.method !== 'POST') return reply(405, { error: 'Use POST.' })
        if (!aiConfigured()) return reply(503, { error: 'No ANTHROPIC_API_KEY in .env.' })
        let raw = ''
        for await (const chunk of req) raw += chunk
        try {
          reply(200, await drillTurn(JSON.parse(raw)))
        } catch (error) {
          server.config.logger.error(`[drill-api] ${String(error)}`)
          reply(502, { error: 'The AI request failed.' })
        }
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
  // /api/drill, /api/session, /api/interview, /api/plan/next and /api/voice stay with drillApi(), which runs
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
    'ANTHROPIC_API_KEY',
    'ANTHROPIC_WORKSPACE_ID',
    'DRILL_MODEL',
    'DRILL_EFFORT',
    'ELEVENLABS_API_KEY',
    'ELEVENLABS_VOICE_ID',
    'ELEVENLABS_MODEL',
  ]) {
    if (env[key] && !process.env[key]) process.env[key] = env[key]
  }
  return {
    plugins: [react(), tailwindcss(), drillApi()],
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
