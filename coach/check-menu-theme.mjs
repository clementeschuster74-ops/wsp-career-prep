import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';

const source = process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp');
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
assert.ok(['localhost', '127.0.0.1'].includes(new URL(origin).hostname));
const rgb = value => value.startsWith('#')
  ? (value.length === 4 ? value.slice(1).split('').map(part => part + part).join('') : value.slice(1)).match(/../g).map(part => parseInt(part, 16))
  : value.match(/[\d.]+/g).slice(0, 3).map(part => Number(part) * (value.startsWith('color(srgb') ? 255 : 1));
const luminance = value => rgb(value).map(part => part / 255).map(part => part <= .04045 ? part / 12.92 : ((part + .055) / 1.055) ** 2.4)
  .reduce((sum, part, index) => sum + part * [.2126, .7152, .0722][index], 0);
const contrast = (a, b) => (Math.max(luminance(a), luminance(b)) + .05) / (Math.min(luminance(a), luminance(b)) + .05);
await mkdir('output/coach-menu', { recursive: true });
const browser = await chromium.launch({ headless: true });
try {
  for (const width of [1440, 390]) for (const theme of ['dark', 'light']) {
    const context = await browser.newContext({ viewport: { width, height: 900 } });
    await context.route('**/*', route => new URL(route.request().url()).origin !== origin || route.request().method() === 'POST' ? route.abort() : route.continue());
    await context.addInitScript(() => {
      const originalFetch = window.fetch.bind(window);
      window.fetch = async (input, options) => {
        const url = new URL(input instanceof Request ? input.url : input, location.href);
        if (url.pathname !== '/coach-api/coach' || options?.method !== 'POST') return originalFetch(input, options);
        const request = JSON.parse(options.body);
        return new Response([
          { type: 'start', requestId: request.requestId, messageId: 'synthetic-menu-response' },
          { type: 'delta', text: 'Start with the cash flows, then discount them to today.' },
          { type: 'done', finishReason: 'complete' },
        ].map(event => JSON.stringify(event) + '\n').join(''), { headers: { 'Content-Type': 'application/x-ndjson' } });
      };
    });
    await context.addInitScript(theme => localStorage.setItem('theme', theme), theme);
    const host = await context.newPage();
    await host.goto(`${origin}/WSP%20Interview%20Prep.html#/coach`);
    await host.locator('iframe[src*="/coach/"]').waitFor();
    const page = await host.locator('iframe[src*="/coach/"]').elementHandle().then(element => element.contentFrame());
    await page.locator('.coach-composer-input').first().waitFor();
    await page.waitForFunction(theme => document.querySelector('.app-shell').dataset.theme === theme, theme);
    await page.locator('.coach-composer-input').first().fill('Explain this synthetic example.');
    await page.locator('.coach-send').click();
    await page.locator('.coach-message[data-status="complete"][data-role="assistant"]').waitFor();
    const trigger = page.locator('.coach-response-menu-wrap > button');
    await trigger.click();
    const menu = page.locator('.coach-response-menu');
    await menu.waitFor();
    const checkMenu = async (locator, label) => {
      const colors = await locator.evaluate(element => {
        const style = getComputedStyle(element);
        return { background: style.backgroundColor, surface: style.getPropertyValue('--shell').trim() };
      });
      assert.deepEqual(rgb(colors.background), rgb(colors.surface), `${label} uses the neutral theme surface`);
      for (const item of await locator.locator('[role="menuitem"]:not(:disabled):not([aria-disabled="true"])').all()) {
        const ink = await item.evaluate(element => getComputedStyle(element).color);
        assert.ok(contrast(ink, colors.background) >= 4.5, `${label} readable text: ${ink} on ${colors.background}`);
      }
      return colors.background;
    };
    const background = await checkMenu(menu, 'Response menu');
    const timestamp = await menu.locator('time').evaluate(element => getComputedStyle(element).color);
    assert.ok(contrast(timestamp, background) >= 4.5, 'Timestamp has readable contrast');
    const item = menu.getByRole('menuitem').first();
    await item.hover();
    await page.waitForTimeout(200);
    const hover = await item.evaluate(element => ({ background: getComputedStyle(element).backgroundColor, color: getComputedStyle(element).color, surface: getComputedStyle(element).getPropertyValue('--surface-3').trim() }));
    assert.deepEqual(rgb(hover.background), rgb(hover.surface), 'Response hover uses neutral theme surface');
    assert.ok(contrast(hover.color, hover.background) >= 4.5);
    await item.focus();
    await host.keyboard.press('ArrowDown');
    assert.ok(await menu.evaluate(element => element.contains(document.activeElement)), 'Keyboard remains inside response menu');
    await host.screenshot({ path: `output/coach-menu/response-${width}-${theme}.png` });
    await host.keyboard.press('Escape');
    await menu.waitFor({ state: 'detached' });
    assert.ok(await trigger.evaluate(element => element === document.activeElement), 'Escape restores response trigger focus');
    await page.locator('.coach-add-context').click();
    const attachment = page.locator('.coach-attachment-popover');
    await attachment.waitFor();
    await checkMenu(attachment, 'Attachment menu');
    await attachment.getByRole('menuitem').filter({ hasText: 'Attach question' }).click();
    await attachment.locator('.coach-question-chooser').waitFor();
    await checkMenu(attachment, 'Nested question chooser');
    await host.keyboard.press('Escape');
    await attachment.waitFor({ state: 'detached' });
    const historyToggle = page.locator('.coach-control-rail > button[aria-controls="coach-chat-list"]').first();
    if (await historyToggle.getAttribute('aria-expanded') !== 'true') await historyToggle.click();
    const historyTrigger = page.locator('.coach-history-menu-trigger').first();
    await historyTrigger.click();
    const history = page.locator('.coach-history-menu');
    await history.waitFor();
    await checkMenu(history, 'History menu');
    await host.keyboard.press('Escape');
    await history.waitFor({ state: 'detached' });
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
    console.log(`PASS ${width}px ${theme}: neutral response/history/attachment menus, nested chooser, readable text/hover, keyboard/Escape; synthetic response only`);
    await context.close();
  }
} finally { await browser.close(); }
