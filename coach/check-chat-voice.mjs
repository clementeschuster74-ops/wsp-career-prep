import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

// The AI Coach Chat composer inside the app (/ask): the recorder takes the whole bar, Send while
// dictating sends in one press (with the recognizer's late last phrase), and GPT-Live voice runs
// from the Coach's own voice button, saving each delegated turn in the open chat. Speech, the mic
// and the Coach's answer stream are faked; GPT-Live is faked except one real, keyless start
// against the local gateway, which must say voice is unavailable. No provider is contacted.
const source = process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume');
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
assert.ok(['localhost', '127.0.0.1'].includes(new URL(origin).hostname));
const output = resolve('output/chat-composer');
await mkdir(output, { recursive: true });
const UNAVAILABLE = "Voice isn't available right now. You can keep typing.";
const REPLY = '**EBITDA** is earnings before interest, taxes, depreciation and amortization.';

// Installed in every frame before its scripts (so before coach/embedded.js wraps them).
function fakes() {
  // The browser's recognizer: hears window.__heard while recording, and one late phrase after stop().
  window.__heard = ['What is EBITDA'];
  window.__late = 'and how is it used';
  class Recognition extends EventTarget {
    start() {
      setTimeout(() => {
        this.onstart?.();
        for (const text of window.__heard) setTimeout(() => this.say(text), 150);
      }, 30);
    }
    say(text) {
      const result = [{ transcript: text, confidence: 0.9 }];
      result.isFinal = true;
      const event = new Event('result');
      Object.assign(event, { resultIndex: 0, results: [result] });
      this.onresult?.(event);
      this.dispatchEvent(event);
    }
    stop() {
      setTimeout(() => {
        if (window.__late) this.say(window.__late);
        const event = new Event('end');
        this.onend?.(event);
        this.dispatchEvent(event);
      }, 300);
    }
    abort() { this.stop(); }
  }
  window.SpeechRecognition = window.webkitSpeechRecognition = Recognition;
  // A tone for the mic, so the waveform has a level.
  navigator.mediaDevices.getUserMedia = async () => {
    const context = new AudioContext(), tone = context.createOscillator(), out = context.createMediaStreamDestination();
    tone.connect(out);
    tone.start();
    return out.stream;
  };
  // The Coach's answer stream, answering at once.
  window.__coachRequests = [];
  const fetchOriginal = window.fetch.bind(window);
  window.fetch = async (input, options) => {
    const url = new URL(input instanceof Request ? input.url : input, location.href);
    if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST') return fetchOriginal(input, options);
    const request = JSON.parse(options.body);
    window.__coachRequests.push(options.body);
    const encoder = new TextEncoder();
    const body = new ReadableStream({ start(controller) {
      const push = event => controller.enqueue(encoder.encode(JSON.stringify(event) + '\n'));
      push({ type: 'start', requestId: request.requestId, messageId: `synthetic-${window.__coachRequests.length}` });
      setTimeout(() => {
        push({ type: 'delta', text: '**EBITDA** is earnings before interest, taxes, depreciation and amortization.' });
        push({ type: 'done', finishReason: 'complete' });
        controller.close();
      }, 150);
    } });
    return new Response(body, { headers: { 'Content-Type': 'application/x-ndjson' } });
  };
}

// GPT-Live, driven by the check: it keeps the delegate and reports what the check sets.
function fakeVoice() {
  window.wspLiveVoice = {
    voiceUnavailable: () => false,
    LiveVoice: class {
      constructor(options) {
        window.__voice = this;
        this.mode = options.mode;
        this.listeners = new Set();
        this.snap = { status: 'idle', muted: false, error: null, notice: null, transcript: [] };
      }
      setDelegate(delegate) { this.delegate = delegate; }
      subscribe(listener) { this.listeners.add(listener); return () => this.listeners.delete(listener); }
      getSnapshot() { return this.snap; }
      set(patch) { this.snap = { ...this.snap, ...patch }; this.listeners.forEach(listener => listener()); }
      start() { this.set({ status: 'connecting' }); }
      setMuted(muted) { this.set({ muted }); }
      sendText(text) { this.typed = this.delegate(text); }
      end() { this.set({ status: 'closing' }); setTimeout(() => this.set({ status: 'ended' }), 100); }
    },
  };
}

const box = locator => locator.evaluate(el => el.getBoundingClientRect().toJSON());
const browser = await chromium.launch({ headless: true, args: ['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'] });
try {
  const runs = [[320, 'light'], [320, 'dark'], [390, 'light'], [390, 'dark'], [430, 'light'], [430, 'dark'], [1440, 'light'], [1440, 'dark'], [390, 'light', 'reduce']];
  for (const [width, theme, reducedMotion = 'no-preference'] of runs) {
    const label = `${width}-${theme}${reducedMotion === 'reduce' ? '-reduced' : ''}`;
    const shoot = width === 390 || width === 1440;
    const context = await browser.newContext({ viewport: { width, height: 900 }, reducedMotion });
    await context.addInitScript(theme => { try { localStorage.setItem('theme', theme); } catch { /* frames without storage */ } }, theme);
    await context.addInitScript(fakes);
    // Only the real keyless voice start reaches the gateway; every other POST is stopped here.
    await context.route('**/*', route => {
      const request = route.request(), url = new URL(request.url());
      if (url.origin !== origin) return route.abort();
      if (request.method() === 'POST' && url.pathname !== '/coach-api/live/session') return route.abort();
      return route.continue();
    });
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(`${origin}/ask`);
    await page.locator('iframe[title="Coach workspace"]').waitFor();
    const frame = await (await page.locator('iframe[title="Coach workspace"]').elementHandle()).contentFrame();
    await frame.locator('.coach-composer-input').first().waitFor();
    await frame.waitForFunction(theme => document.querySelector('.app-shell')?.dataset.theme === theme && document.documentElement.dataset.embeddedReady, theme);
    const composer = frame.locator('.coach-session .coach-composer').first();
    const input = frame.locator('.coach-session .coach-composer-input').first();
    const send = frame.locator('.coach-session .coach-send').first();
    const trigger = frame.getByRole('button', { name: 'Start voice conversation', exact: true });
    const status = frame.locator('.wsp-voice-status');
    const noOverflow = async where => {
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false, `${label} ${where}: page overflow`);
      assert.equal(await frame.evaluate(() => document.documentElement.scrollWidth > innerWidth), false, `${label} ${where}: frame overflow`);
    };

    // Idle: the voice button is back, 44px, beside dictation and Send.
    assert.equal(await trigger.isVisible(), true, `${label}: voice button visible`);
    const triggerBox = await box(trigger);
    assert.ok(triggerBox.width >= 44 && triggerBox.height >= 44, `${label}: voice button 44px`);
    const idleHeight = (await box(composer)).height;
    if (shoot) await page.screenshot({ path: resolve(output, `idle-${label}.png`) });

    // Dictating: the recorder takes the whole bar and Stop has focus.
    await frame.getByRole('button', { name: 'Start dictation', exact: true }).click();
    await frame.locator('.coach-session .speech-dictation-listening[data-state="recording"] .wsp-composer-wave').waitFor();
    await page.waitForTimeout(400);
    for (const hidden of ['.coach-add-context', '.coach-composer-entry', '[data-coach-voice-trigger]']) assert.equal(await composer.locator(hidden).isVisible(), false, `${label}: ${hidden} steps aside`);
    const recorder = await composer.evaluate(el => {
      const rect = n => el.querySelector(n).getBoundingClientRect();
      const style = getComputedStyle(el);
      const inner = el.getBoundingClientRect().width - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight) - parseFloat(style.borderLeftWidth) - parseFloat(style.borderRightWidth);
      const gaps = parseFloat(getComputedStyle(el.querySelector('.coach-composer-actions')).columnGap) + parseFloat(getComputedStyle(el.querySelector('.speech-dictation-listening')).columnGap);
      return { inner, gaps, wave: rect('.wsp-composer-wave').toJSON(), stop: rect('.speech-dictation-stop').toJSON(), send: rect('.coach-send').toJSON(), focus: document.activeElement?.getAttribute('aria-label'), sendDisabled: el.querySelector('.coach-send').disabled };
    });
    assert.ok(recorder.wave.width >= recorder.inner - recorder.stop.width - recorder.send.width - recorder.gaps - 2, `${label}: waveform fills the bar (${recorder.wave.width} of ${recorder.inner})`);
    for (const control of ['stop', 'send']) assert.ok(recorder[control].width >= 44 && recorder[control].height >= 44, `${label}: ${control} 44px`);
    assert.ok(recorder.wave.right <= recorder.stop.left && recorder.stop.right <= recorder.send.left, `${label}: waveform, Stop, Send in order without overlap`);
    assert.equal(recorder.focus, 'Stop dictation', `${label}: Stop has focus`);
    assert.equal(recorder.sendDisabled, false, `${label}: Send ready while dictating`);
    assert.equal((await box(composer)).height, idleHeight, `${label}: the bar keeps its height while dictating`);
    await noOverflow('dictating');
    if (shoot || width === 320) await page.screenshot({ path: resolve(output, `dictating-${label}.png`) });

    // One press of Send stops, waits for the last phrase and sends it all.
    await send.click();
    await frame.waitForFunction(() => window.__coachRequests.length === 1);
    const sent = await frame.evaluate(() => window.__coachRequests[0]);
    assert.ok(sent.includes('What is EBITDA and how is it used'), `${label}: sent with the late phrase`);
    await frame.locator('.coach-message[data-role="user"]', { hasText: 'What is EBITDA and how is it used' }).waitFor();
    await frame.locator('.coach-message[data-role="assistant"]:not([data-status="streaming"])').first().waitFor();
    await frame.locator('.coach-session .coach-send').waitFor();

    // Nothing heard: Stop leaves Send as it was, and Send just stops and returns to the field.
    await frame.evaluate(() => { window.__heard = []; window.__late = ''; });
    for (const press of ['Stop dictation', 'Send']) {
      await frame.getByRole('button', { name: 'Start dictation', exact: true }).click();
      await frame.locator('.coach-session .speech-dictation-listening[data-state="recording"]').waitFor();
      await frame.locator('.coach-session').getByRole('button', { name: press, exact: true }).click();
      await frame.locator('.coach-session .speech-dictation-listening').waitFor({ state: 'detached' });
      await page.waitForTimeout(700);
      assert.equal(await send.isDisabled(), true, `${label}: ${press} with nothing heard leaves Send disabled`);
      assert.equal(await send.getAttribute('title'), 'Enter a message before sending.', `${label}: Send's reason is back`);
    }
    assert.equal(await frame.evaluate(() => window.__coachRequests.length), 1, `${label}: nothing heard sends nothing`);
    assert.equal(await input.evaluate(el => el === document.activeElement), true, `${label}: Send with nothing heard returns to the field`);

    // Voice, for real but keyless: the gateway says it isn't set up, and so does the status line.
    if (shoot && reducedMotion !== 'reduce') {
      await trigger.click();
      await frame.waitForFunction(text => document.querySelector('.wsp-voice-status')?.textContent === text, UNAVAILABLE, { timeout: 20000 });
      assert.equal(await frame.locator('.coach-voice-panel').count(), 0, `${label}: no Gemini panel`);
      assert.equal(await trigger.getAttribute('aria-disabled'), 'true', `${label}: unavailable voice is marked`);
      // Read once its color transition has finished.
      const ink = control => frame.locator(control).first().evaluate(async el => { await Promise.all(el.getAnimations().map(a => a.finished)); return getComputedStyle(el).color; });
      assert.notEqual(await ink('.coach-session [data-coach-voice-trigger]'), await ink('.coach-session .coach-dictation'), `${label}: unavailable voice is dimmed`);
      assert.equal(await trigger.isVisible(), true, `${label}: the voice button stays in place`);
      await noOverflow('voice unavailable');
      await page.screenshot({ path: resolve(output, `voice-unavailable-${label}.png`) });
    }

    // Voice, with GPT-Live faked.
    await page.evaluate(fakeVoice);
    await input.fill('My typed draft');
    // Dimmed (aria-disabled) after the keyless start, it still takes a press, which now finds voice ready.
    await trigger.click({ force: true });
    assert.equal(await page.evaluate(() => window.__voice.mode), 'chat');
    assert.equal(await status.textContent(), 'Connecting voice…', `${label}: connecting status`);
    const mute = frame.getByRole('button', { name: 'Mute microphone', exact: true });
    const end = frame.getByRole('button', { name: 'End voice', exact: true });
    for (const control of [mute, end]) {
      const b = await box(control);
      assert.ok(b.width === 44 && b.height === 44, `${label}: voice control 44px, like the bar's others`);
    }
    assert.equal(await end.evaluate(el => el === document.activeElement), true, `${label}: End has focus`);
    for (const hidden of ['Start dictation', 'Start voice conversation', 'Send']) assert.equal(await frame.locator('.coach-session').getByRole('button', { name: hidden, exact: true }).isVisible(), false, `${label}: ${hidden} gives way to voice`);
    await page.evaluate(() => window.__voice.set({ status: 'listening' }));
    assert.equal(await status.textContent(), '', `${label}: no status while live`);
    await noOverflow('voice');
    if (shoot) await page.screenshot({ path: resolve(output, `voice-live-${label}.png`) });
    // A spoken turn GPT-Live hands over is saved in the chat, and its answer comes back as plain text.
    const answer = await page.evaluate(() => window.__voice.delegate('What is enterprise value'));
    assert.equal(answer, REPLY.replaceAll('**', ''), `${label}: delegate returns the reply without markdown`);
    await frame.locator('.coach-message[data-role="user"]', { hasText: 'What is enterprise value' }).waitFor();
    assert.ok((await frame.evaluate(() => window.__coachRequests.at(-1))).includes('What is enterprise value'));
    assert.equal(await input.inputValue(), 'My typed draft', `${label}: the typed draft is kept`);
    // Typed while voice is on: Enter speaks it through the same path.
    await input.fill('Walk me through a DCF');
    await input.press('Enter');
    assert.equal(await page.evaluate(() => window.__voice.typed.then(reply => reply)), REPLY.replaceAll('**', ''));
    await frame.locator('.coach-message[data-role="user"]', { hasText: 'Walk me through a DCF' }).waitFor();
    await mute.click();
    assert.equal(await mute.getAttribute('aria-pressed'), 'true', `${label}: muted`);
    await page.mouse.move(0, 0);
    await page.waitForTimeout(200);
    assert.match(await mute.evaluate(el => getComputedStyle(el).backgroundColor), /^(rgb\(190, 82, 77\)|color\(srgb 0\.74\d* 0\.32 0\.3\))$/, `${label}: muted is solid Hard red`);
    if (shoot) await page.screenshot({ path: resolve(output, `voice-muted-${label}.png`) });
    await mute.click();
    assert.equal(await mute.getAttribute('aria-pressed'), 'false', `${label}: unmuted`);
    await end.click();
    assert.equal(await status.textContent(), 'Ending voice…');
    await trigger.waitFor();
    assert.equal(await trigger.evaluate(el => el === document.activeElement), true, `${label}: End returns focus to the voice button`);
    assert.equal(await mute.count(), 0);
    // A failure says so, and voice gives way to the composer.
    await trigger.click();
    await page.evaluate(message => window.__voice.set({ status: 'error', error: { code: 'network', message } }), "Couldn't reach voice. Check your connection and try again.");
    assert.equal(await status.textContent(), "Couldn't reach voice. Check your connection and try again.", `${label}: error status`);
    assert.equal(await trigger.isVisible(), true);
    assert.equal(await send.isVisible(), true);

    assert.deepEqual(errors, [], `${label}: no page errors`);
    console.log(JSON.stringify({ label, wave: Math.round(recorder.wave.width), bar: Math.round(recorder.inner) }));
    await context.close();
  }
  console.log('PASS: Chat composer in /ask at 320/390/430/1440, light and dark, plus reduced motion: the recorder fills the bar with the waveform (44px Stop and Send, Stop focused, no overflow); one Send press sends what was heard including the late phrase, and nothing heard sends nothing and keeps Send disabled; keyless GPT-Live says voice is unavailable; faked GPT-Live shows 44px Mute and End, the connecting and error lines, saves delegated and typed turns in the chat, keeps the draft, and End returns focus. No provider request.');
} finally {
  await browser.close();
}
