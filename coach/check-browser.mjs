import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
const source = process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp');
const workspaceOrigin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18897';
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));

const output = fileURLToPath(new URL('./evidence/', import.meta.url));
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ headless: true, args: ['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'] });
try {
  const context = await browser.newContext({ viewport: { width: 1078, height: 768 }, permissions: ['microphone'], hasTouch: true });
  const page = await context.newPage();
  await page.addInitScript(() => {
    window.voiceTracks = [];
    const get = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
    navigator.mediaDevices.getUserMedia = async options => {
      const stream = await get(options); window.voiceTracks.push(...stream.getTracks()); return stream;
    };
    class MockSocket extends EventTarget {
      static CONNECTING = 0; static OPEN = 1; static CLOSING = 2; static CLOSED = 3;
      readyState = 0;
      constructor() { super(); setTimeout(() => { this.readyState = 1; this.onopen?.(new Event('open')); }, 5); }
      send() { setTimeout(() => { this.readyState = 3; this.onclose?.(new CloseEvent('close', { code: 1011, reason: 'Synthetic billing quota failure' })); }, 10); }
      close() { this.readyState = 3; }
    }
    window.WebSocket = MockSocket;
  });
  await page.route('**/coach-api/voice-token', route => route.fulfill({ json: { token: 'auth_tokens/synthetic' } }));
  await page.goto(`${workspaceOrigin}/coach/?view=coach`);
  await page.locator('.app-shell[data-app-ready="true"]').waitFor();
  assert.equal(await page.evaluate(() => globalThis.__WSP_GEMINI_LIVE__.endpoint), `${workspaceOrigin.replace(/^http/, 'ws')}/api/coach/voice`);
  await page.locator('[data-coach-voice-trigger]').click();
  await page.locator('#wsp-coach-voice-recovery').waitFor();
  assert.ok((await page.locator('#wsp-coach-voice-recovery').innerText()).includes('billing or quota'));
  await page.screenshot({ path: output + 'voice-billing-recovery-synthetic.png' });
  await page.getByRole('button', { name: 'Keep typing', exact: true }).click();
  await page.locator('.coach-voice-panel').waitFor({ state: 'hidden' });
  assert.equal(await page.evaluate(() => window.voiceTracks.length), 1, 'One existing microphone pipeline');
  assert.equal(await page.evaluate(() => window.voiceTracks.every(track => track.readyState === 'ended')), true);
  assert.equal(await page.evaluate(() => Object.values(localStorage).some(value => String(value).includes('auth_tokens/'))), false);
  await page.goto(`${workspaceOrigin}/coach/?view=practice`);
  await page.locator('.app-shell[data-app-ready="true"]').waitFor();
  await page.locator('.workspace-tab[data-view="coach"]').click();
  assert.equal(await page.locator('.brand-strip').isVisible(), true, 'Practice tools navigation stays reachable');
  await page.locator('.workspace-tab[data-view="practice"]').click();
  await page.locator('.workspace-tab[data-view="practice"][aria-current="page"]').waitFor();
  await page.locator('[data-motion-phase="idle"] .practice-layout:not([hidden])').waitFor();
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
  await page.screenshot({ path: output + 'practice-laptop.png' });
  const lifecyclePage = await context.newPage();
  let coachLoads = 0;
  lifecyclePage.on('request', request => { if (new URL(request.url()).pathname === '/coach/') coachLoads++; });
  await lifecyclePage.addInitScript(() => {
    if (window === top) { window.testTracks = []; window.testSockets = []; return; }
    const get = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
    navigator.mediaDevices.getUserMedia = async options => {
      const stream = await get(options); top.testTracks.push(...stream.getTracks()); return stream;
    };
    class ActiveSocket extends EventTarget {
      static CONNECTING = 0; static OPEN = 1; static CLOSING = 2; static CLOSED = 3;
      readyState = 0;
      constructor() { super(); top.testSockets.push(this); setTimeout(() => { this.readyState = 1; this.onopen?.(new Event('open')); }, 5); }
      send(data) { if (JSON.parse(data).setup) setTimeout(() => this.onmessage?.(new MessageEvent('message', { data: JSON.stringify({ setupComplete: {} }) })), 5); }
      close() { this.readyState = 3; }
    }
    window.WebSocket = ActiveSocket;
  });
  await lifecyclePage.route('**/coach-api/voice-token', route => route.fulfill({ json: { token: 'auth_tokens/synthetic' } }));
  await lifecyclePage.setViewportSize({ width: 320, height: 900 });
  await lifecyclePage.goto(`${workspaceOrigin}/WSP%20Interview%20Prep.html#/coach`);
  const frame = lifecyclePage.frameLocator('iframe[title="Coach workspace"]');
  for (const width of [320, 390]) {
    await lifecyclePage.setViewportSize({ width, height: 900 });
    const preDraft = `Synthetic existing chat draft ${width}`;
    const voiceDraft = `Synthetic unsent voice draft ${width}`;
    await frame.locator('.coach-composer-input').fill(preDraft);
    await frame.locator('[data-coach-voice-trigger]').click();
    await frame.locator('.coach-voice-panel[data-lifecycle="live"]').waitFor();
    await frame.locator('.coach-voice-input').fill(voiceDraft);
    const geometry = await frame.locator('.coach-voice-composer').evaluate(el => ({
      radius: getComputedStyle(el).borderRadius, padding: getComputedStyle(el).padding,
      box: el.getBoundingClientRect().toJSON(),
      controls: [...el.querySelectorAll('button')].map(button => ({ name: button.getAttribute('aria-label'), box: button.getBoundingClientRect().toJSON() })),
      overflow: document.documentElement.scrollWidth > innerWidth,
    }));
    assert.equal(geometry.radius, '28px'); assert.equal(geometry.padding, '4px 8px'); assert.equal(geometry.overflow, false);
    assert.deepEqual(geometry.controls.map(({ name }) => name), ['Mute microphone', 'Send message', 'End voice and return to Coach']);
    for (const { box } of geometry.controls) assert.ok(box.width === 44 && box.height === 44 && box.left >= geometry.box.left && box.right <= geometry.box.right);
    for (let i = 0; i < geometry.controls.length; i++) for (let j = i + 1; j < geometry.controls.length; j++) {
      const a = geometry.controls[i].box, b = geometry.controls[j].box;
      assert.ok(a.right <= b.left || b.right <= a.left || a.bottom <= b.top || b.bottom <= a.top, 'Live voice controls do not overlap');
    }
    assert.equal(await lifecyclePage.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
    await lifecyclePage.screenshot({ path: output + `voice-typed-end-${width}.png` });
    await frame.getByRole('button', { name: 'End voice and return to Coach', exact: true }).tap();
    await frame.locator('.coach-voice-panel').waitFor({ state: 'hidden' });
    const combined = `${preDraft}\n\n${voiceDraft}`;
    assert.equal(await frame.locator('.coach-composer-input').inputValue(), combined, 'End preserves both existing chat and unsent voice drafts');
    assert.equal(await lifecyclePage.evaluate(() => testTracks.every(track => track.readyState === 'ended') && testSockets.every(socket => socket.readyState === 3)), true);
    await frame.locator('[data-coach-voice-trigger]').click();
    await frame.locator('.coach-voice-panel[data-lifecycle="live"]').waitFor();
    assert.equal(await frame.locator('.coach-voice-input').inputValue(), '');
    await frame.getByRole('button', { name: 'End voice and return to Coach', exact: true }).tap();
    await frame.locator('.coach-voice-panel').waitFor({ state: 'hidden' });
    assert.equal(await frame.locator('.coach-composer-input').inputValue(), combined, 'Ending a blank restarted session preserves the combined draft');
    assert.equal(await lifecyclePage.evaluate(() => testTracks.every(track => track.readyState === 'ended') && testSockets.every(socket => socket.readyState === 3)), true);
  }
  await lifecyclePage.setViewportSize({ width: 1078, height: 768 });
  await frame.locator('[data-coach-voice-trigger]').click();
  await frame.locator('.coach-voice-panel[data-lifecycle="live"]').waitFor();
  assert.deepEqual(await lifecyclePage.evaluate(() => ({ tracks: testTracks.map(track => track.readyState), sockets: testSockets.map(socket => socket.readyState) })), { tracks: ['ended', 'ended', 'ended', 'ended', 'live'], sockets: [3, 3, 3, 3, 1] });
  const menu = lifecyclePage.getByRole('button', { name: /^(Menu|Expand sidebar)$/ });
  if (await menu.isVisible()) await menu.click();
  await lifecyclePage.getByRole('button', { name: 'Question Bank', exact: true }).click();
  await lifecyclePage.locator('iframe[title="Coach workspace"]').waitFor({ state: 'hidden' });
  await lifecyclePage.waitForFunction(() => testTracks.every(track => track.readyState === 'ended') && testSockets.every(socket => socket.readyState === 3));
  assert.deepEqual(await lifecyclePage.evaluate(() => ({ tracks: testTracks.map(track => track.readyState), sockets: testSockets.map(socket => socket.readyState) })), { tracks: Array(5).fill('ended'), sockets: Array(5).fill(3) });
  await lifecyclePage.getByRole('button', { name: 'AI Coach', exact: true }).click();
  await frame.locator('.coach-composer-input').first().waitFor();
  assert.equal(coachLoads, 1, 'Returning to Coach reuses the view instead of loading it again');
  assert.equal(await frame.locator('.coach-voice-panel').count(), 0, 'Returning never restarts voice');
  console.log('PASS: runtime config, simulated quota recovery, Keep typing, one fake microphone per session, no token storage, laptop navigation, 320/390 live voice Send+End geometry and draft retention/restart, and active voice→outer Question Bank releases track AND socket. No physical microphone or provider request.');
} finally { await browser.close(); }
