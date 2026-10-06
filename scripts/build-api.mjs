import { build } from 'vite';
await build({
  configFile: false,
  build: {
    ssr: 'scripts/serve-api.mjs', target: 'node22', outDir: 'dist-api',
    rolldownOptions: { output: { entryFileNames: 'server.mjs' } },
  },
});
