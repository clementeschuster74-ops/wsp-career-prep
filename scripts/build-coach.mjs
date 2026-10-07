import assert from 'node:assert/strict';
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { resolve, dirname, basename } from 'node:path';
import { fileURLToPath } from 'node:url';
import { homedir } from 'node:os';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const source = resolve(process.argv[2] || process.env.WSP_COACH_SOURCE || resolve(homedir(), '.codex/worktrees/4ae7/WSP - HTML'));
const input = await readFile(resolve(source, 'WSP Interview Prep.html'), 'utf8');
const sha256 = value => createHash('sha256').update(value).digest('hex');
const expected = '76f5084d189d3abb039245abb13a6d089ac3776a0389d351a49273ae8c1fbf6b';
assert.equal(sha256(input), expected, 'Source release changed. Reconcile the 4194 provenance before packaging.');
const configs = [...input.matchAll(/globalThis\.__WSP_(?:COACH__|GEMINI_LIVE__)\s*=\s*Object\.freeze\([\s\S]*?\);/g)].map(([block]) => block);
assert.ok(configs.length >= 2 && configs.every(block => !/(?:["']?apiKey["']?)\s*:/.test(block)), 'Only the verified keyless Coach release may be packaged.');
// Wrap the verified release through a repeatable packaging transform. Never patch its bundle.
const publication = /<script>globalThis\.__WSP_EMBEDDED_BOOKS__ = Object\.freeze\([\s\S]*?<\/script>/g;
assert.equal([...input.matchAll(publication)].length, 1, 'Books publication boundary changed; review before packaging.');
const leanInput = input.replace(publication, '');
assert(!/globalThis\.__WSP_(?:EMBEDDED_BOOKS|EMBEDDED_BOOK_PACKS|BOOK_KNOWLEDGE)__ =/.test(leanInput), 'All Books payloads must be excluded.');
const output = leanInput.replace(/<script\b/, '<script src="/coach/embedded.js"></script><script src="/coach/voice-bridge.js"></script><script')
  .replace('</head>', '<link rel="stylesheet" href="/coach/embedded.css"></head>');
assert.notEqual(output, input);
await mkdir(resolve(root, 'coach'), { recursive: true });
await writeFile(resolve(root, 'coach/index.html'), output);
await writeFile(resolve(root, 'coach/provenance.json'), JSON.stringify({ source: basename(source), revision: 'e99e7d79a6f07fd5727017e08e7309968c20a5ad', sourceSha256: expected, packagedSha256: sha256(output), bytes: Buffer.byteLength(output), evidence: 'output/playwright/plasma-merge-4194/HANDOFF.md', includes: ['original Coach engine and single microphone pipeline', 'embedded question corpus'], excludes: ['Books PDFs, packs and knowledge payload', 'private credential variant', 'browser storage', 'server secrets'] }, null, 2) + '\n');
console.log(`Packaged verified keyless Coach release (${(Buffer.byteLength(output) / 1048576).toFixed(1)} MiB).`);
