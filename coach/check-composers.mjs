import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';

const { chromium } = await import(pathToFileURL(resolve(process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp'), 'node_modules/playwright/index.mjs')));
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
const output = resolve('output/composers');
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ headless: true });
try {
  for (const width of [1200, 390]) {
    const context = await browser.newContext({ viewport: { width, height: 900 } });
    // Never contact a generation/voice provider during this visual check.
    await context.route('**/*', route => route.request().method() === 'POST' && /\/(?:coach|voice|proposals|intake)(?:\/|$)/.test(new URL(route.request().url()).pathname) ? route.abort() : route.continue());
    const page = await context.newPage();
    for (const surface of ['coach', 'resume']) {
      await page.goto(`${origin}/${surface === 'coach' ? 'coach/?view=coach' : 'resume-builder/'}`);
      if (surface === 'resume') {
        await page.locator('#startup-status').waitFor({ state: 'hidden' });
        await page.locator('[data-library-open]').first().click();
        await page.locator('#tab-ai').click();
      }
      const input = page.locator(surface === 'coach' ? '.coach-composer-input' : '#coach-input').first();
      const composer = page.locator('.coach-composer').filter({ has: input });
      const send = page.locator(surface === 'coach' ? '.coach-send' : '#coach-send').first();
      await input.waitFor();
      await input.fill('');
      assert.equal(await send.isDisabled(), true, `${surface}: blank send disabled`);
      assert.deepEqual(await send.evaluate(el => { const s = getComputedStyle(el); return [s.width, s.height, s.borderRadius]; }), ['40px', '40px', '10px']);
      for (const theme of ['dark', 'light']) {
        await page.evaluate(theme => window.postMessage({ type: 'wsp-theme', theme }, location.origin), theme);
        await page.waitForFunction(({ surface, theme }) => surface === 'resume' ? document.documentElement.dataset.wspTheme === theme : document.querySelector('.app-shell').dataset.theme === theme, { surface, theme });
        await input.fill('Synthetic composer check');
        await input.press('Shift+Enter');
        await input.press('x');
        assert.ok((await input.inputValue()).includes('\n'), 'Shift+Enter keeps a multiline draft');
        const styles = await input.evaluate(el => {
          const s = getComputedStyle(el), outer = getComputedStyle(el.closest('.coach-composer'));
          return { border: s.borderTopWidth, outline: s.outlineStyle, shadow: s.boxShadow, font: s.fontSize, radius: outer.borderRadius, ring: outer.outlineStyle, ringColor: outer.outlineColor, muted: outer.getPropertyValue(el.id === 'coach-input' ? '--color-muted-foreground' : '--muted').trim() };
        });
        assert.equal(styles.border, '0px');
        assert.equal(styles.outline, 'none');
        assert.equal(styles.shadow, 'none');
        assert.equal(styles.font, width === 390 ? '16px' : '15px');
        assert.equal(styles.radius, '12px');
        assert.equal(styles.ring, 'solid');
        await composer.screenshot({ path: resolve(output, `${surface}-${width}-${theme}.png`) });
        console.log(JSON.stringify({ surface, width, theme, ...styles, draftSendDisabled: await send.isDisabled() }));
      }
    }
    await context.close();
  }
  console.log('PASS: isolated Coach and Resume composers, dark/light, 390/1200, blank-send gating, multiline drafts, single neutral focus ring. No provider submissions.');
} finally {
  await browser.close();
}
