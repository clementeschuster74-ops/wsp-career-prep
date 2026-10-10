/// <reference types="vitest/config" />
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { fileURLToPath } from 'node:url'
import { defineConfig, loadEnv, type Plugin } from 'vite'
import { configDefaults } from 'vitest/config'

// The drill's AI endpoints, served by the dev server so API keys stay on this machine:
//   GET  /api/drill/status  whether AI is set up (a key in .env)
//   POST /api/drill         one drill turn (see server/drill.ts)
//   POST /api/session       one study-session turn (see server/session.ts)
//   POST /api/interview     one mock-interview turn (see server/interview.ts)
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
    server: { port: Number(process.env.PORT) || 5173 },
    test: {
      environment: 'jsdom',
      globals: true,
      setupFiles: './src/test/setup.ts',
      // Agent worktrees hold stale copies of the test files.
      exclude: [...configDefaults.exclude, '.claude/**'],
    },
  }
})
