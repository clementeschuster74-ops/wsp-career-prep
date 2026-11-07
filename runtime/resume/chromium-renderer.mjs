// App-only Chromium rendering over its native pipe: no resident Playwright server.
import { spawn } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { mkdtemp, rm } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { homedir, tmpdir } from 'node:os';
import { dirname, join } from 'node:path';

export function browserPath() {
  const require = createRequire(import.meta.url);
  const root = dirname(require.resolve('playwright-core/package.json'));
  const revision = JSON.parse(readFileSync(join(root, 'browsers.json'))).browsers.find(item => item.name === 'chromium-headless-shell').revision;
  const platform = process.platform === 'linux' && process.arch === 'x64' ? 'linux64'
    : process.platform === 'darwin' ? `mac-${process.arch === 'arm64' ? 'arm64' : 'x64'}` : null;
  if (!platform) throw new Error('This renderer supports the existing macOS workspace and Linux x64 deployment.');
  const cache = process.env.PLAYWRIGHT_BROWSERS_PATH === '0' ? join(root, '.local-browsers')
    : process.env.PLAYWRIGHT_BROWSERS_PATH || (process.platform === 'darwin' ? join(homedir(), 'Library/Caches/ms-playwright') : join(homedir(), '.cache/ms-playwright'));
  const path = join(cache, `chromium_headless_shell-${revision}`, `chrome-headless-shell-${platform}`, 'chrome-headless-shell');
  if (!existsSync(path)) throw new Error('The pinned Chromium renderer is not installed.');
  return path;
}

export async function openRenderer(origin, viewport, { allowData = false, timeout = 45000 } = {}) {
  if (!/^http:\/\/127\.0\.0\.1:\d{1,5}$/.test(origin) || Number(new URL(origin).port) > 65535 || !Number(new URL(origin).port)) throw new Error('Invalid private render origin.');
  const executable = browserPath();
  const profile = await mkdtemp(join(tmpdir(), 'wsp-chromium-'));
  const child = spawn(executable, [
    '--headless', '--hide-scrollbars', '--mute-audio', '--no-sandbox',
    '--disable-background-networking', '--disable-background-timer-throttling',
    '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding',
    '--disable-back-forward-cache', '--disable-breakpad', '--disable-component-update',
    '--disable-default-apps', '--disable-extensions', '--disable-dev-shm-usage',
    '--no-first-run', '--no-default-browser-check', '--force-color-profile=srgb',
    '--export-tagged-pdf', '--enable-features=CDPScreenshotNewSurface',
    '--blink-settings=primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4',
    '--js-flags=--max-old-space-size=96 --max-semi-space-size=4',
    // The existing loopback HTTP server rejects foreign Host/CONNECT requests.
    // This also confines dedicated workers, which page interception alone misses.
    `--proxy-server=${origin}`, '--proxy-bypass-list=<-loopback>', '--disable-quic',
    `--user-data-dir=${profile}`, '--remote-debugging-pipe', '--no-startup-window',
  ], { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'] });
  const exited = new Promise(resolve => { child.once('exit', resolve); child.once('error', resolve); });
  const pending = new Map();
  let sequence = 0, session, buffer = '', failed;
  function fail() {
    failed = new Error('The isolated Chromium renderer stopped.');
    for (const request of pending.values()) request.reject(failed);
    pending.clear();
  }
  child.on('error', fail);
  child.on('exit', fail);
  child.stdio[3].on('error', fail);
  child.stdio[4].setEncoding('utf8');
  child.stdio[4].on('data', chunk => {
    buffer += chunk;
    let end;
    while ((end = buffer.indexOf('\0')) !== -1) {
      const message = JSON.parse(buffer.slice(0, end));
      buffer = buffer.slice(end + 1);
      if (message.id) {
        const request = pending.get(message.id);
        if (!request) continue;
        pending.delete(message.id);
        if (message.error) request.reject(new Error(`Chromium rejected ${request.method}.`));
        else request.resolve(message.result);
      } else if (message.method === 'Fetch.requestPaused') {
        let allowed = false;
        try {
          const url = new URL(message.params.request.url);
          allowed = url.origin === origin || (allowData && ['blob:', 'data:'].includes(url.protocol));
        } catch { /* Invalid locations must not escape the origin guard. */ }
        send(allowed ? 'Fetch.continueRequest' : 'Fetch.failRequest',
          { requestId: message.params.requestId, ...(!allowed && { errorReason: 'BlockedByClient' }) }, message.sessionId)
          .catch(() => { fail(); child.kill('SIGTERM'); });
      }
    }
  });
  function send(method, params = {}, target = session) {
    if (failed) return Promise.reject(failed);
    return new Promise((resolve, reject) => {
      const id = ++sequence;
      const timer = setTimeout(() => { pending.delete(id); reject(new Error(`Chromium timed out during ${method}.`)); }, timeout);
      pending.set(id, { resolve: value => { clearTimeout(timer); resolve(value); }, reject: error => { clearTimeout(timer); reject(error); }, method });
      child.stdio[3].write(JSON.stringify({ id, method, params, ...(target && { sessionId: target }) }) + '\0');
    });
  }
  async function evaluate(fn, argument) {
    const result = await send('Runtime.evaluate', { expression: `(${fn})(${JSON.stringify(argument) ?? 'undefined'})`, awaitPromise: true, returnByValue: true });
    if (result.exceptionDetails) throw new Error('The document page could not complete its render operation.');
    return result.result.value;
  }
  async function waitFor(fn, argument) {
    const deadline = Date.now() + timeout;
    while (!await evaluate(fn, argument)) {
      if (Date.now() >= deadline) throw new Error('The document page did not become ready.');
      await new Promise(resolve => setTimeout(resolve, 50));
    }
  }
  async function setViewport(size) {
    await send('Emulation.setDeviceMetricsOverride', { ...size, deviceScaleFactor: 1, mobile: false });
  }
  async function close() {
    try {
     if (!failed && child.exitCode === null && child.signalCode === null) {
      // Chrome may close its pipe before acknowledging Browser.close. Never wait
      // longer than the shutdown grace for an unresponsive protocol connection.
      await Promise.race([send('Browser.close', {}, null).catch(() => {}), new Promise(resolve => setTimeout(resolve, 300))]);
      await Promise.race([exited, new Promise(resolve => setTimeout(resolve, 300))]);
     }
     if (child.pid && child.exitCode === null && child.signalCode === null) { child.kill('SIGKILL'); await exited; }
    } finally {
      fail();
      await rm(profile, { recursive: true, force: true });
    }
  }
  try {
    const { browserContextId } = await send('Target.createBrowserContext', {}, null);
    const { targetId } = await send('Target.createTarget', { url: 'about:blank', browserContextId }, null);
    session = (await send('Target.attachToTarget', { targetId, flatten: true }, null)).sessionId;
    await send('Page.enable');
    await send('Runtime.enable');
    await send('Fetch.enable', { patterns: [{ urlPattern: '*' }] });
    await setViewport(viewport);
    return {
      evaluate, waitFor, setViewport, close,
      async initScript(fn, argument) { await send('Page.addScriptToEvaluateOnNewDocument', { source: `(${fn})(${JSON.stringify(argument)})` }); },
      async goto(url) {
        if (new URL(url).origin !== origin) throw new Error('Render navigation must stay in the private app.');
        if ((await send('Page.navigate', { url })).errorText) throw new Error('The private render page could not open.');
        await waitFor(url => location.href === url && document.readyState === 'complete', url);
      },
      async pressEscape() {
        for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, key: 'Escape', code: 'Escape', windowsVirtualKeyCode: 27 });
      },
      async addStyle(content) { await evaluate(css => { const style = document.createElement('style'); style.textContent = css; document.head.append(style); }, content); },
      async screenshot(selector) {
        const clip = await evaluate(selector => {
          const box = document.querySelector(selector)?.getBoundingClientRect();
          return box && { x: box.x + scrollX, y: box.y + scrollY, width: box.width, height: box.height, scale: 1 };
        }, selector);
        if (!clip?.width || !clip?.height) throw new Error('The complete document image is not ready.');
        return Buffer.from((await send('Page.captureScreenshot', { format: 'png', clip, captureBeyondViewport: true, fromSurface: true })).data, 'base64');
      },
      async pdf() { return Buffer.from((await send('Page.printToPDF', { preferCSSPageSize: true, printBackground: true, marginTop: 0, marginBottom: 0, marginLeft: 0, marginRight: 0, generateTaggedPDF: true })).data, 'base64'); },
    };
  } catch (error) { await close(); throw error; }
}
