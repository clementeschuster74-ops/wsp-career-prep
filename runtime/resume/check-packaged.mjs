import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { spawn, execFileSync } from 'node:child_process';
import { once } from 'node:events';
import { cp, mkdtemp, symlink, rm } from 'node:fs/promises';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const runtime = fileURLToPath(new URL('./', import.meta.url));
const directory = await mkdtemp(resolve(tmpdir(), 'wsp-resume-packaged-'));
let child;
try {
  await cp(runtime, directory, { recursive: true, filter: source => !/\/(?:node_modules|__pycache__|tmp)(?:\/|$)/.test(source) });
  await cp(resolve(root, 'resume-builder/app'), directory, { recursive: true });
  for (const name of ['embedded.css', 'embedded.mjs']) await cp(resolve(root, 'resume-builder', name), resolve(directory, name));
  process.stdout.write(execFileSync(process.env.RESUME_PYTHON || 'python3', ['check-render-memory.py'], { cwd: directory }));
  process.stdout.write(execFileSync(process.env.RESUME_PYTHON || 'python3', ['check-document-memory.py'], { cwd: directory }));
  process.stdout.write(execFileSync(process.env.RESUME_PYTHON || 'python3', ['check-render-process.py'], { cwd: directory }));
  process.stdout.write(execFileSync(process.env.RESUME_PYTHON || 'python3', ['check-render-slots.py'], { cwd: directory }));
  await symlink(resolve(process.env.RESUME_TEST_NODE_MODULES || resolve(runtime, 'node_modules')), resolve(directory, 'node_modules'), 'dir');
  process.stdout.write(execFileSync(process.execPath, ['check-chromium-renderer.mjs'], { cwd: directory }));
  const probe = createServer();
  probe.listen(0, '127.0.0.1');
  await once(probe, 'listening');
  const port = probe.address().port;
  await new Promise(resolve => probe.close(resolve));
  const environment = Object.fromEntries(['PATH', 'HOME', 'TMPDIR', 'PLAYWRIGHT_BROWSERS_PATH'].filter(key => process.env[key]).map(key => [key, process.env[key]]));
  Object.assign(environment, { PORT: String(port), RESUME_BIND_HOST: '127.0.0.1', RESUME_PUBLIC_ORIGIN: 'https://packaged-check.example', RESUME_NODE: process.execPath, PYTHONDONTWRITEBYTECODE: '1' });
  const syntheticServer = `import runpy,sys,render_process
original=render_process.run_renderer
def diagnostic(*args,**kwargs):
 result=original(*args,**kwargs)
 if result.returncode: sys.stderr.write(result.stderr)
 return result
render_process.run_renderer=diagnostic
runpy.run_path('server.py',run_name='__main__')`;
  child = spawn(process.env.RESUME_PYTHON || 'python3', ['-c', syntheticServer], { cwd: directory, env: environment, stdio: ['ignore', 'ignore', 'pipe'] });
  let errors = '';
  child.stderr.on('data', bytes => { errors = (errors + bytes).slice(-8000); });
  const origin = `http://127.0.0.1:${port}`;
  let bootstrap;
  for (let attempt = 0; attempt < 100; attempt++) {
    assert.equal(child.exitCode, null, `Packaged server exited: ${errors}`);
    try {
      const response = await fetch(`${origin}/api/bootstrap`, { signal: AbortSignal.timeout(2000) });
      if (response.ok) { bootstrap = await response.json(); break; }
    } catch { /* The private listener is still starting. */ }
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  assert(bootstrap?.canonicalResume, 'Packaged bootstrap unavailable');
  assert.equal(bootstrap.checklistVersion, 'resume-checklist-2');
  const resume = bootstrap.canonicalResume;
  for (const asset of ['/wsp-navigation.mjs', '/wsp-ats-score.mjs', '/embedded.mjs', '/embedded.css', '/docs-render.html']) {
    // Read each body: Node's fetch can assert-crash when the server closes on an unread one.
    const response = await fetch(origin + asset);
    await response.arrayBuffer();
    assert.equal(response.status, 200, asset);
  }
  const post = (path, data) => fetch(origin + path, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Origin: origin }, body: JSON.stringify(data), signal: AbortSignal.timeout(90000),
  });
  const exports = {};
  let docx, standardPdf;
  for (const format of ['pdf', 'docx']) {
    const response = await post(`/api/${format}`, { resume });
    assert.equal(response.status, 200, `${format} export status`);
    const bytes = Buffer.from(await response.arrayBuffer());
    assert.equal(bytes.subarray(0, 2).toString(), format === 'pdf' ? '%P' : 'PK');
    exports[format] = bytes.length;
    if (format === 'docx') docx = bytes;
    else standardPdf = bytes;
  }
  const imported = await post('/api/import', { filename: 'synthetic-check.docx', mime: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', contentBase64: docx.toString('base64') });
  assert.equal(imported.status, 200);
  assert((await imported.json()).resume.sections.length > 0);
  const visual = JSON.parse(execFileSync(process.env.RESUME_PYTHON || 'python3', ['-c',
    `import sys,json
from resume_vision import capture_resume
try:
 print(json.dumps(capture_resume(json.load(sys.stdin))))
except ValueError as error:
 # Only the shipped synthetic fixture is used in this check. Production errors
 # remain sanitized; build failures need the actual worker diagnostic.
 sys.stderr.write(getattr(error.__cause__, 'stderr', '') or '')
 raise`],
    { cwd: directory, env: environment, input: JSON.stringify(resume), maxBuffer: 4_000_000 }));
  assert(visual.image.startsWith('data:image/png;base64,'), 'Visual Coach requires the actual HTML preview');
  assert(visual.width > 100 && visual.height > 100 && visual.bullets);
  const native = await post('/api/docs/pdf', { document: { data: docx.toString('base64'), revision: '1', sha256: createHash('sha256').update(docx).digest('hex') }, allowMultipage: true });
  assert.equal(native.status, 200, native.ok ? 'Native Chromium document PDF' : `Native Chromium document PDF: ${await native.text()}\nSynthetic server diagnostics: ${errors}`);
  const nativeBytes = Buffer.from(await native.arrayBuffer());
  assert.equal(nativeBytes.subarray(0, 5).toString(), '%PDF-');
  exports.nativePdf = nativeBytes.length;
  const image = await post('/api/docs/render', { document: { data: docx.toString('base64'), revision: '1', sha256: createHash('sha256').update(docx).digest('hex') }, image: true });
  assert.equal(image.status, 200, 'Native full-document Coach image');
  assert((await image.json()).image.startsWith('data:image/png;base64,'));
  const contentCheck = `import sys,json,base64,io,re,unicodedata
from docx import Document
import pdfplumber
data=json.load(sys.stdin)
doc=Document(io.BytesIO(base64.b64decode(data['docx'])))
paragraphs=[p.text for p in doc.paragraphs if p.text.strip()]
normalize=lambda s: re.sub(r'[^a-z0-9]','',unicodedata.normalize('NFKC',s).lower())
for format in ('standard','native'):
 with pdfplumber.open(io.BytesIO(base64.b64decode(data[format]))) as pdf:
  text=normalize(' '.join(p.extract_text() or '' for p in pdf.pages))
 for paragraph in paragraphs:
  assert normalize(paragraph) in text, format+' export lost document content'
print('Standard and native PDFs retain every exported DOCX paragraph.')`;
  process.stdout.write(execFileSync(process.env.RESUME_PYTHON || 'python3', ['-c', contentCheck], {
    input: JSON.stringify({ docx: docx.toString('base64'), standard: standardPdf.toString('base64'), native: nativeBytes.toString('base64') }), cwd: directory,
  }));
  const gmail = await post('/api/crm/gmail/status', {});
  assert.equal(gmail.status, 403, 'Hosted Gmail guard remains enabled');
  console.log(`Packaged Resume: synthetic bootstrap, PDF/DOCX, reimport, native Chromium PDF, adapter assets, and hosted Gmail guard passed. Bytes: ${JSON.stringify(exports)}`);
} finally {
  if (child && child.exitCode === null) { child.kill('SIGTERM'); await once(child, 'exit'); }
  await rm(directory, { recursive: true, force: true });
}
