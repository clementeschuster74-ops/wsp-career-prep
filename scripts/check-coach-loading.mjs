import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';

const source = process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp');
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
await mkdir('output/playwright', { recursive: true });
const browser = await chromium.launch({ headless: true });
try {
  for (const width of [1440, 390]) {
    const context = await browser.newContext({ viewport: { width, height: 900 } });
    let release;
    const gate = new Promise(resolve => { release = resolve; });
    let requests = 0;
    await context.route('**/*', async route => {
      const url = new URL(route.request().url());
      if (/^\/(api|coach-api)\//.test(url.pathname) ||
          ['api.deepseek.com', 'generativelanguage.googleapis.com'].includes(url.hostname)) {
        return route.fulfill({ status: 503, json: {} });
      }
      if (url.origin === origin && url.pathname === '/coach/') {
        requests++;
        await gate;
      }
      return route.continue();
    });
    await context.addInitScript(() => {
      window.__coachReadyChecks = [];
      window.addEventListener('message', event => {
        const frame = document.querySelector('iframe[title="Coach workspace"]');
        if (event.origin !== location.origin || event.source !== frame?.contentWindow ||
            event.data?.type !== 'wsp-coach-ready') return;
        window.__coachReadyChecks.push({
          composer: !!frame.contentDocument?.querySelector('.coach-composer-input'),
          hidden: getComputedStyle(frame).visibility === 'hidden',
          inert: frame.inert,
        });
      });
    });
    const page = await context.newPage();
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/coach`);
    await page.getByRole('status', { name: 'Loading Coach' }).waitFor();
    const iframe = page.locator('iframe[title="Coach workspace"]');
    assert.deepEqual(await iframe.evaluate(element => ({ hidden: getComputedStyle(element).visibility === 'hidden', inert: element.inert })), { hidden: true, inert: true });
    release();
    await page.locator('.module-workspace:not([data-loading]) iframe').waitFor({ state: 'visible' });
    assert.deepEqual(await page.evaluate(() => window.__coachReadyChecks), [{ composer: true, hidden: true, inert: true }]);
    await page.evaluate(() => {
      window.__coachFrame = document.querySelector('iframe[title="Coach workspace"]');
      window.__coachWindow = window.__coachFrame.contentWindow;
    });
    const input = page.frameLocator('iframe[title="Coach workspace"]').locator('.coach-composer-input').first();
    const draft = `Synthetic retained Coach draft ${width}`;
    await input.fill(draft);
    const warmMs = [];
    for (let cycle = 0; cycle < 3; cycle++) {
      await page.getByRole('button', { name: 'Mock Interview', exact: true }).click();
      assert.equal(await iframe.count(), 1, 'Visited Coach iframe stays mounted');
      assert.equal(await iframe.evaluate(element => element.inert && element.closest('section').hidden && element.closest('section').inert), true);
      await page.getByRole('button', { name: 'Ask Coach', exact: true }).evaluate(button => {
        window.__coachReturnMs = null;
        button.addEventListener('click', () => {
          const start = performance.now();
          const measure = () => {
            const frame = document.querySelector('iframe[title="Coach workspace"]');
            const composer = frame?.contentDocument?.querySelector('.coach-composer-input');
            if (!frame?.inert && !frame.closest('section').hidden && composer?.getBoundingClientRect().height > 0 && getComputedStyle(frame).visibility === 'visible') {
              requestAnimationFrame(() => { window.__coachReturnMs = performance.now() - start; });
            } else requestAnimationFrame(measure);
          };
          requestAnimationFrame(measure);
        }, { once: true });
      });
      await page.getByRole('button', { name: 'Ask Coach', exact: true }).click();
      await page.waitForFunction(() => window.__coachReturnMs !== null);
      warmMs.push(Math.round(await page.evaluate(() => window.__coachReturnMs)));
      assert.equal(await page.evaluate(() => window.__coachFrame === document.querySelector('iframe[title="Coach workspace"]') && window.__coachWindow === window.__coachFrame.contentWindow), true, 'Same iframe and browsing context return');
      assert.equal(await input.inputValue(), draft, 'Draft survives each return');
      assert.equal(requests, 1, 'Warm return does not request the Coach document');
      assert.equal(await page.locator('.coach-loading-skeleton').count(), 0);
    }
    const checkPill = async expected => {
      const bounds = await page.locator('.ai-workspace-modes').evaluate(nav => {
        const pill = getComputedStyle(nav, '::before');
        const active = nav.querySelector('[aria-current="page"]').getBoundingClientRect();
        const x = nav.getBoundingClientRect().x + parseFloat(getComputedStyle(nav).borderLeftWidth) + parseFloat(pill.left) + new DOMMatrix(pill.transform).m41;
        return { selected: nav.dataset.mode, dx: x - active.x, dw: parseFloat(pill.width) - active.width, duration: pill.transitionDuration };
      });
      assert.equal(bounds.selected, expected);
      assert.ok(Math.abs(bounds.dx) < 1 && Math.abs(bounds.dw) < 1, 'Selection pill matches its button');
      return bounds;
    };
    await page.waitForTimeout(200);
    await checkPill('1');
    await page.locator('.ai-workspace-modes').evaluate(nav => {
      const buttons = nav.querySelectorAll('button');
      buttons[0].click();
      setTimeout(() => buttons[2].click(), 45);
    });
    await page.waitForTimeout(300);
    await checkPill('2');
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.getByRole('button', { name: 'Ask Coach', exact: true }).click();
    assert.equal((await checkPill('1')).duration, '0s');
    assert.equal(requests, 1);
    await page.screenshot({ path: `output/playwright/coach-warm-return-${width}.png` });
    console.log(JSON.stringify({ width, warmReturnMs: warmMs, coachDocumentRequests: requests, readiness: 'PASS', iframeIdentity: 'PASS', draft: 'PASS', modePill: 'PASS' }));
    if (width === 1440) {
      const failed = await context.newPage();
      await failed.route('**/coach/?view=coach', route => route.fulfill({ status: 503, contentType: 'text/plain', body: 'Synthetic unavailable Coach' }));
      await failed.clock.install();
      await failed.goto(`${origin}/WSP%20Interview%20Prep.html#/coach`);
      await failed.getByRole('status', { name: 'Loading Coach' }).waitFor();
      assert.equal(await failed.locator('iframe[title="Coach workspace"]').evaluate(element => element.inert && getComputedStyle(element).visibility === 'hidden'), true);
      await failed.clock.fastForward(15001);
      await failed.getByRole('heading', { name: 'Coach is not connected', exact: true }).waitFor();
      assert.equal(await failed.locator('iframe[title="Coach workspace"]').evaluate(element => element.inert && getComputedStyle(element).visibility === 'hidden'), true);
      console.log('PASS: failed Coach keeps the loading skeleton, then offers timeout recovery without revealing its iframe.');
      await failed.close();
    }
    await context.close();
  }
} finally {
  await browser.close();
}
