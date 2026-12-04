import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { existsSync, readdirSync, readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { dirname } from 'node:path'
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

// Each phosphor icon ships six weights, and a build keeps only the ones drawn: duotone (lesson
// icons, Home's stages ahead) and fill (status icons, earned badges, the stage you're on), plus
// light for Path's two pictures (PathMap). Another weight would draw nothing: add it here first.
// The curriculum's lesson icons, and Home's tiles and what's coming up, are only ever drawn in
// duotone, so an icon that only those files import goes without its fill (two thirds of them).
// Before drawing one of theirs filled, take its file out of DUOTONE_ONLY.
const LIGHT = new Set(['BookOpenUser', 'ChatsCircle'])
const DUOTONE_ONLY =
  /^(?:data[\\/]lessonIcons\.ts|components[\\/]home[\\/](?:HomeTiles|Upcoming)\.tsx)$/
function phosphorWeights(): Plugin {
  const filled = new Set<string>()
  let src = 'src'
  return {
    name: 'phosphor-weights',
    apply: 'build',
    configResolved(config) {
      src = `${config.root}/src`
    },
    buildStart() {
      // The icons some other file imports, which may draw them filled.
      for (const file of readdirSync(src, { recursive: true, encoding: 'utf8' })) {
        if (!/\.tsx?$/.test(file) || DUOTONE_ONLY.test(file)) continue
        const source = readFileSync(`${src}/${file}`, 'utf8')
        for (const [, names] of source.matchAll(
          /import\s*\{([^}]*)\}\s*from\s*'@phosphor-icons\/react'/g,
        ))
          for (const name of names.split(',')) filled.add(name.trim().split(/\s+/)[0])
      }
    },
    transform(code, id) {
      const icon = /@phosphor-icons[\\/]react[\\/]dist[\\/]defs[\\/](\w+)\.es\.js$/.exec(id)?.[1]
      if (!icon) return
      const fill = filled.has(`${icon}Icon`) || filled.has(icon)
      const keep = [
        'duotone',
        ...(fill ? ['fill'] : []),
        ...(LIGHT.has(icon) ? ['light'] : []),
      ].map((w) => new RegExp(`\\n  \\[\\n    "${w}",[\\s\\S]*?\\n  \\]`).exec(code)?.[0])
      const weights = /new Map\(\[[\s\S]*\n\]\)/
      if (keep.some((x) => !x) || !weights.test(code))
        this.error(`${icon}: a weight to keep is missing`)
      const map = `new Map([${keep.join(',')}\n])`
      // Asked for its fill all the same, an icon without one draws its duotone: the wrong
      // weight, never an empty space.
      return code.replace(weights, () =>
        fill ? map : `((m) => m.set("fill", m.get("duotone")))(${map})`,
      )
    },
  }
}

// Named imports from the icon packages become imports of each icon's own file. A package's index
// file imports every icon, so in the module graph a module that names one icon reaches them all:
// the app's frame (appShell, below) then held every icon that any page draws. Types stay imports
// from the index, which leave nothing behind. A name with no file of its own stops the build.
function iconFiles(): Plugin {
  // Each package's folder of icon files, found the way an import finds the package.
  let phosphor = ''
  // Lucide's index, read once: each name (and alias) and the icon's file it is the default of.
  const lucide = new Map<string, string>()
  return {
    name: 'icon-files',
    apply: 'build',
    enforce: 'pre',
    configResolved(config) {
      const require = createRequire(`${config.root}/`)
      phosphor = `${dirname(require.resolve('@phosphor-icons/react'))}/csr`
      const index = readFileSync(
        `${dirname(require.resolve('lucide-react'))}/../esm/lucide-react.mjs`,
        'utf8',
      )
      for (const [, names, icon] of index.matchAll(
        /^export \{([^}]*)\} from '\.\/icons\/([\w-]+\.mjs)'/gm,
      ))
        for (const [, name] of names.matchAll(/default as (\w+)/g)) lucide.set(name, icon)
    },
    transform(code, id) {
      if (id.includes('node_modules') || !/\.[jt]sx?$/.test(id)) return
      const out = code.replace(
        /\b(import|export)\s*\{([^}]*)\}\s*from\s*['"](lucide-react|@phosphor-icons\/react)['"]/g,
        (all: string, kind: string, names: string, pkg: string) =>
          names
            .replace(/\/\/.*|\/\*[\s\S]*?\*\//g, '')
            .split(',')
            .map((x) => x.trim())
            .filter(Boolean)
            .map((spec) => {
              if (spec.startsWith('type ')) return `${kind} type { ${spec.slice(5)} } from '${pkg}'`
              const [name, , local = name] = spec.split(/\s+/)
              if (pkg === 'lucide-react') {
                const path = `lucide-react/dist/esm/icons/${lucide.get(name)}`
                if (!lucide.has(name))
                  this.error(`${id}: lucide-react has no icon file for ${name}`)
                return kind === 'import'
                  ? `import ${local} from '${path}'`
                  : `export { default as ${local} } from '${path}'`
              }
              const icon = name.replace(/Icon$/, '')
              if (!existsSync(`${phosphor}/${icon}.es.js`))
                this.error(`${id}: @phosphor-icons/react has no icon file for ${name}`)
              return `${kind} { ${name} as ${local} } from '${pkg}/dist/csr/${icon}'`
            })
            .join(';') +
          // The lines below keep their numbers.
          '\n'.repeat(all.split('\n').length - 1),
      )
      return out === code ? undefined : { code: out, map: null }
    },
  }
}

// The first file to run and the app's frame: everything the page (src/boot.ts) and src/App.tsx
// import without an import(), each in one file (the 'boot' and 'app' groups below), as '$initial'
// is for the log-in (src/main.tsx, an entry of its own). Boot stays small and waits for nothing
// (scripts/check-bundle.mjs holds it to that). The frame
// loads behind the log-in, and it must not wait for the question data: a module the frame shares
// with that data (the curriculum) belongs here.
//
// The modules Home shares with the other pages that read the question data (a mock interview's
// suggestions, the student model, a menu) are one file, 'homeShared', not a dozen: each file is
// a request, a browser makes six at a time, and Home's small files queued behind the frame's,
// the last of them arriving up to 0.2 s after everything else on a slow connection. What Home
// shares with a file that doesn't wait for the question data (Applications, a study session,
// the lesson icons) stays apart, so that file still doesn't.
const boot = new Set<string>()
const shell = new Set<string>()
const homeShared = new Set<string>()
const HOME = 'src/components/home/Home.tsx'
// The question data: the 'questionIndex' group below.
const QUESTION_DATA =
  /src[\\/]data[\\/](?:(?:questionIndex|questionCatalog|focus|relevance|placement|plan)\.ts$|(?:tiers|placement)[\\/])|virtual:wsp-data\/(?:index|tags|quick)$/
function appShell(): Plugin {
  return {
    name: 'app-shell',
    apply: 'build',
    buildEnd(error) {
      if (error) return // The build's own failure is the one to report.
      const ids = [...this.getModuleIds()]
      // Every module these import without an import().
      const reach = (roots: string[], modules = new Set<string>()) => {
        for (let id; (id = roots.pop());) {
          if (modules.has(id)) continue
          modules.add(id)
          roots.push(...(this.getModuleInfo(id)?.importedIds ?? []))
        }
        return modules
      }
      const module = (file: string) =>
        ids.find((id) => id.endsWith(`/${file}`)) ?? this.error(`${file} is not in the build`)
      for (const [file, modules] of [
        ['index.html', boot],
        ['src/App.tsx', shell],
      ] as const) {
        modules.clear()
        reach([module(file)], modules)
      }
      // Every file asked for with an import(), by whether it waits for the question data.
      const data = reach(ids.filter((id) => QUESTION_DATA.test(id)))
      const pages = new Set(
        ids.flatMap((id) => this.getModuleInfo(id)?.dynamicallyImportedIds ?? []),
      )
      const [heavy, light] = [new Set<string>(), new Set<string>()]
      for (const page of pages) {
        const needs = reach([page])
        const waits = [...needs].some((id) => QUESTION_DATA.test(id))
        if (page !== module(HOME)) for (const id of needs) (waits ? heavy : light).add(id)
      }
      homeShared.clear()
      for (const id of reach([module(HOME)]))
        if (heavy.has(id) && ![boot, data, light].some((set) => set.has(id))) homeShared.add(id)
    },
  }
}

// The page asks for the log-in's file (src/main.tsx's) and what it imports as it is read, beside
// the entry, though only the entry is a script of its: every visit needs them, and they would
// otherwise wait a round trip for the entry to arrive and ask. Not in the one-file build, which
// has nothing to ask for (scripts/build-single.mjs).
function preloadLogin(): Plugin {
  let base = '/'
  return {
    name: 'preload-login',
    apply: (config, { command }) => command === 'build' && config.build?.modulePreload !== false,
    configResolved(config) {
      base = config.base
    },
    transformIndexHtml: {
      order: 'post',
      handler(_html, { bundle }) {
        const chunks = Object.values(bundle ?? {}).filter((x) => x.type === 'chunk')
        const main = chunks.find((x) => /src[\\/]main\.tsx$/.test(x.facadeModuleId ?? ''))
        if (!main) return this.error('src/main.tsx has no file of its own')
        // Not the page's own script, which the log-in's file imports back.
        const page = chunks.find((x) => x.facadeModuleId?.endsWith('index.html'))?.fileName
        return [main.fileName, ...main.imports.filter((file) => file !== page)].map((file) => ({
          tag: 'link',
          attrs: { rel: 'modulepreload', crossorigin: true, href: base + file },
          injectTo: 'head' as const,
        }))
      },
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
  for (const key of ['DEEPSEEK_API_KEY', 'DRILL_MODEL', 'AI_DISABLED', 'AI_MAX_INFLIGHT']) {
    if (env[key] && !process.env[key]) process.env[key] = env[key]
  }
  return {
    plugins: [
      questionData(),
      phosphorWeights(),
      iconFiles(),
      appShell(),
      preloadLogin(),
      react(),
      tailwindcss(),
      drillApi(),
    ],
    build: {
      manifest: true,
      rolldownOptions: {
        // The log-in is an entry beside the page's own (src/boot.ts), which asks for it.
        input: { index: 'index.html', login: 'src/main.tsx' },
        output: {
          codeSplitting: {
            groups: [
              {
                name: 'react-vendor',
                test: /node_modules[\\/](?:react|react-dom|scheduler)[\\/]/,
                priority: 2,
              },
              // The first screen's modules in one file, and the question data the other pages load
              // after it in another, rather than one file per shared piece.
              { name: 'boot', test: (id: string) => boot.has(id), priority: 2 },
              { name: 'login', tags: ['$initial'], priority: 1 },
              // With the frame, the small modules its lighter pages (a study session,
              // Applications) share with the question data, so those pages never wait for it:
              // scripts/check-bundle.mjs fails the build if they would.
              {
                name: 'app',
                test: (id: string) =>
                  shell.has(id) ||
                  /src[\\/](?:data[\\/]activity|lib[\\/](?:ownerFetch|withLearner|wording))\.ts$/.test(
                    id,
                  ),
                priority: 1,
              },
              // Those modules and no others: not what they import from a lighter page's files.
              {
                name: 'homeShared',
                test: (id: string) => homeShared.has(id),
                priority: 1,
                includeDependenciesRecursively: false,
              },
              // The few small icons that pages outside the frame share, in one file and not one each.
              { name: 'icons', test: /node_modules[\\/]lucide-react[\\/]/, minShareCount: 2 },
              { name: 'questionIndex', test: QUESTION_DATA },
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
