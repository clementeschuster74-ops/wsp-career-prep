// Isolated browser and synthetic audio only; never accesses a microphone or provider.
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { mkdir } from 'node:fs/promises';

const source = process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp');
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const browser = await chromium.launch({ headless: true });
const failures = [];
const check = (condition, message) => {
  if (!condition) { failures.push(message); console.error(`FAIL: ${message}`); }
};
try {
  const context = await browser.newContext({ viewport: { width: 1366, height: 1000 } });
  await context.addInitScript(() => {
    const state = window.__voiceCheck = { requests: 0, tracks: [], sockets: [], audio: [], worklets: [], timers: new Set(), pending: null, hold: true };
    const originalTimeout = window.setTimeout.bind(window), originalClear = window.clearTimeout.bind(window);
    window.setTimeout = (callback, delay, ...args) => {
      const voiceTimer = new Error().stack.includes('/voice.mjs:');
      const id = originalTimeout(() => { state.timers.delete(id); callback(...args); }, delay);
      if (voiceTimer) state.timers.add(id);
      return id;
    };
    window.clearTimeout = id => { state.timers.delete(id); originalClear(id); };
    Object.defineProperty(navigator, 'mediaDevices', { value: { getUserMedia: async () => {
      state.requests++;
      const track = { enabled: true, stopped: false, stop() { this.stopped = true; }, addEventListener() {} };
      state.tracks.push(track);
      const stream = { getTracks: () => [track], getAudioTracks: () => [track] };
      if (state.hold) return new Promise(resolve => { state.pending = () => { state.pending = null; resolve(stream); }; });
      return stream;
    } }, configurable: true });
    const node = () => ({ connect() {}, disconnect() { this.disconnected = true; }, gain: { value: 1 }, port: {}, frequencyBinCount: 1024, getByteFrequencyData(a) { a.fill(0); }, getFloatTimeDomainData(a) { a.fill(0); } });
    window.AudioContext = class {
      constructor() {
        this.state = 'running'; this.sampleRate = 48000; this.currentTime = 0;
        this.audioWorklet = { addModule: async url => {
          // Fetch the real asset without running audio hardware; assert its URL/status below.
          const response = await fetch(url);
          state.worklets.push({ url: new URL(url, location.href).href, status: response.status });
        } };
        state.audio.push(this);
      }
      async resume() {}
      async close() { this.state = 'closed'; }
      createMediaStreamSource() { return node(); }
      createGain() { return node(); }
      createAnalyser() { return node(); }
    };
    window.AudioWorkletNode = class { constructor() { return node(); } };
    window.WebSocket = class {
      static OPEN = 1;
      constructor(url) {
        this.url = url; this.readyState = 0; this.bufferedAmount = 0; this.sent = [];
        state.sockets.push(this);
        queueMicrotask(() => { if (this.readyState === 0) { this.readyState = 1; this.onopen?.(); } });
      }
      send(data) {
        const message = JSON.parse(data); this.sent.push(message);
        if (message.setup) queueMicrotask(() => this.onmessage?.({ data: JSON.stringify({ setupComplete: {} }) }));
      }
      close() { this.readyState = 3; }
    };
  });
  let tokenCalls = 0;
  await context.route('**/*', async route => {
    const url = new URL(route.request().url());
    if (url.origin !== origin) return route.abort();
    if (url.pathname === '/api/bootstrap') {
      const response = await route.fetch();
      const body = await response.json();
      body.voice = { ...body.voice, configured: true };
      return route.fulfill({ response, json: body });
    }
    if (url.pathname === '/api/voice/live') {
      tokenCalls++;
      return route.fulfill({ json: { token: 'auth_tokens/synthetic-check', setup: { model: 'models/synthetic-check' } } });
    }
    if (url.pathname.startsWith('/api/')) return route.fulfill({ status: 503, json: { error: { message: 'Provider requests disabled in voice regression.' } } });
    return route.continue();
  });
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(`${origin}/WSP%20Interview%20Prep.html#/resume-builder`);
  const frame = page.frameLocator('iframe[title="Resume Builder workspace"]');
  await frame.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 });
  await frame.locator('[data-library-open]').first().click();
  await frame.locator('#tab-ai').click();
  const input = frame.locator('#coach-input');
  await input.fill('Synthetic unsent draft stays here.');
  await mkdir(resolve('output/playwright'), { recursive: true });
  const capture = async name => {
    for (const theme of ['light', 'dark']) {
      await page.setViewportSize({ width: 1200, height: 1000 });
      const expand = page.getByRole('button', { name: 'Expand sidebar', exact: true });
      if (await expand.isVisible()) await expand.click();
      await page.locator('.sidebar-frame[data-resizing="false"]').waitFor();
      const themeSwitch = page.getByRole('switch', { name: 'Dark theme' });
      if ((await themeSwitch.getAttribute('aria-checked') === 'true') !== (theme === 'dark')) await themeSwitch.click();
      await frame.locator(`html[data-wsp-theme="${theme}"]`).waitFor();
      for (const width of [1200, 390]) {
        if (width === 390) await page.getByRole('button', { name: 'Collapse sidebar', exact: true }).click();
        await page.locator('.sidebar-frame[data-resizing="false"]').waitFor();
        await page.setViewportSize({ width, height: 1000 });
        await frame.locator('body').evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
        await page.screenshot({ path: resolve(`output/playwright/voice-${name}-${width}-${theme}.png`), animations: 'disabled' });
        check(await frame.locator('body').evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${name} ${width}px ${theme} has no horizontal page overflow`);
      }
    }
    await page.setViewportSize({ width: 1366, height: 1000 });
    await page.getByRole('button', { name: 'Expand sidebar', exact: true }).click();
    await page.locator('.sidebar-frame[data-resizing="false"]').waitFor();
  };
  const state = () => frame.locator('body').evaluate(() => ({
    requests: __voiceCheck.requests, sockets: __voiceCheck.sockets.length,
    tracks: __voiceCheck.tracks.map(track => ({ enabled: track.enabled, stopped: track.stopped })),
    audio: __voiceCheck.audio.map(audio => audio.state), socketStates: __voiceCheck.sockets.map(socket => socket.readyState),
    timers: __voiceCheck.timers.size, worklets: __voiceCheck.worklets,
  }));
  let snapshot = await state();
  check(snapshot.requests === 0 && snapshot.sockets === 0 && snapshot.audio.length === 0 && tokenCalls === 0, 'Voice stays off before explicit activation');
  check(!await frame.locator('#coach-live-session').isVisible(), 'Idle orb is hidden and the text composer is the default');
  await capture('default-off');
  await frame.locator('#coach-live').click();
  await frame.locator('#coach-live-end').waitFor({ state: 'visible' });
  check(await frame.locator('#coach-live-session').isVisible(), 'Voice activation reveals its orb and pending controls');
  await frame.locator('#coach-live-mute').click();
  await frame.locator('body').evaluate(() => __voiceCheck.pending());
  await frame.locator('#coach-live-label').filter({ hasText: 'Microphone muted' }).waitFor();
  snapshot = await state();
  check(snapshot.tracks[0].enabled === false, 'Mute during permission startup applies to the late-acquired track');
  check(await frame.locator('#coach-live-mute').getAttribute('aria-label') === 'Unmute microphone', 'Muted control exposes its correct accessible action');
  await capture('live-muted');
  await frame.locator('#coach-live-mute').click();
  check((await state()).tracks[0].enabled, 'Unmute enables the existing microphone track');
  check(await frame.locator('#coach-live-mute').getAttribute('aria-label') === 'Mute microphone', 'Unmuted control exposes its correct accessible action');
  await frame.locator('#coach-live-mute').click();
  check(!(await state()).tracks[0].enabled, 'Mute disables the existing microphone track');
  await frame.locator('#coach-live-mute').click();
  check(await input.inputValue() === 'Synthetic unsent draft stays here.', 'Voice controls preserve the text draft');
  await frame.locator('#coach-live-end').click();
  await frame.locator('#coach-live').waitFor({ state: 'visible' });
  snapshot = await state();
  check(snapshot.tracks.every(track => track.stopped) && snapshot.audio.every(value => value === 'closed') && snapshot.socketStates.every(value => value === 3) && snapshot.timers === 0, 'End releases tracks, socket, audio and voice timers');
  check(!await frame.locator('#coach-live-session').isVisible(), 'End hides the orb and restores the text composer');
  check(await input.inputValue() === 'Synthetic unsent draft stays here.', 'End preserves the unsent draft');
  await capture('ended');
  await frame.locator('body').evaluate(() => { __voiceCheck.hold = false; });
  await frame.locator('#coach-live').click();
  await frame.locator('#coach-live-label').filter({ hasText: /^Listening$/ }).waitFor();
  snapshot = await state();
  check(snapshot.requests === 2 && snapshot.sockets === 2 && snapshot.tracks[1].enabled && !snapshot.tracks[1].stopped, 'Voice after End creates a fresh usable session');
  await page.getByRole('button', { name: 'Report Card', exact: true }).click();
  await page.getByRole('heading', { name: 'Report Card', exact: true }).waitFor();
  snapshot = await state();
  check(snapshot.tracks.every(track => track.stopped) && snapshot.audio.every(value => value === 'closed') && snapshot.socketStates.every(value => value === 3) && snapshot.timers === 0, 'Sidebar navigation releases all voice resources');
  await page.getByRole('button', { name: 'Resume Builder', exact: true }).click();
  check(await input.isVisible() && await input.inputValue() === 'Synthetic unsent draft stays here.', 'Returning to Resume Builder preserves the text composer and draft');
  check((await state()).requests === 2 && !await frame.locator('#coach-live-session').isVisible(), 'Returning to Resume Builder never restarts voice automatically');
  check(snapshot.worklets.length === 2 && snapshot.worklets.every(item => item.url === `${origin}/resume-builder/voice-capture.worklet.js` && item.status === 200), 'Voice loads the real relative worklet successfully through the gateway');
  check(tokenCalls === 2, 'Only two explicit synthetic voice starts request tokens');
  check(errors.length === 0, `No browser exceptions: ${errors.join('; ')}`);
  assert.deepEqual(failures, [], 'Voice lifecycle regression failures');
  console.log('PASS: default-off, preserved draft, explicit start, pending-permission mute, mute/unmute, End cleanup, fresh restart, navigation cleanup, relative worklet 200. Synthetic audio/providers and isolated storage only.');
} finally {
  await browser.close();
}
