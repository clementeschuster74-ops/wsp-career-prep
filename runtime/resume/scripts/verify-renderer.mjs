// Exercise the actual production driver and its origin guard on Linux.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const check = fileURLToPath(new URL('../check-chromium-renderer.mjs', import.meta.url));
for (let attempt = 0; attempt < 5; attempt++) process.stdout.write(execFileSync(process.execPath, [check]));
console.log('Five isolated Chromium render jobs passed.');
