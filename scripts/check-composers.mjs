import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';
const source = process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp');
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
await mkdir('output/composers', { recursive: true });
const browser = await chromium.launch({ headless: true });
try {
  for (const width of [1440, 430, 390, 320]) for (const theme of ['light', 'dark']) {
    const context = await browser.newContext({ viewport: { width, height: 900 }, reducedMotion: 'reduce' });
    await context.addInitScript(theme => { localStorage.setItem('theme', theme); localStorage.setItem('drill-mode', 'chat'); }, theme);
    // Check real UI/persistence with the application's honest offline provider fallback.
    await context.route('**/api/**', route => route.fulfill({ status: 503, json: {} }));
    const page = await context.newPage();
    const errors = []; page.on('pageerror', error => errors.push(error.message));
    const open = async route => {
      await page.goto(`${origin}/WSP%20Interview%20Prep.html#${route}`);
      await page.locator('.app-sidebar').waitFor();
      const collapse = page.getByRole('button', { name: 'Collapse sidebar', exact: true });
      if (width < 800 && await collapse.count()) await collapse.click();
    };
    const check = async (label, name) => {
      const input = page.getByRole('textbox', { name, exact: true });
      await input.waitFor();
      await input.fill('Synthetic composer draft');
      await input.press('Shift+Enter');
      await input.press('x');
      assert.ok((await input.inputValue()).includes('\n'), `${label}: multiline draft`);
      const styles = await input.evaluate(element => {
        const inner = getComputedStyle(element), outer = getComputedStyle(element.closest('.ai-composer'));
        return { outline: inner.outlineStyle, border: inner.borderTopWidth, font: inner.fontSize, radius: outer.borderRadius, ring: outer.outlineStyle, ringColor: outer.outlineColor };
      });
      assert.equal(styles.outline, 'none'); assert.equal(styles.border, '0px');
      assert.equal(styles.radius, '22px'); assert.equal(styles.ring, 'none');
      assert.equal(styles.font, '16px');
      const box = await input.boundingBox();
      assert.ok(box.width >= 110 && box.x + box.width <= width + 1, `${label}: usable narrow field`);
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false, `${label}: no horizontal overflow`);
      await page.screenshot({ path: `output/composers/${label}-${width}-${theme}.png` });
      return input;
    };
    await open('/sessions/bh-s-2');
    const study = await check('study', 'Your response');
    await study.press('Enter');
    assert.equal(await study.inputValue(), '');
    await page.getByText('Synthetic composer draft x', { exact: true }).waitFor();
    await open('/mock-interviews/new');
    const modes=page.getByRole('navigation',{name:'AI Coach modes'});
    const modeBoxes=await modes.getByRole('button').evaluateAll(buttons=>buttons.map(button=>button.getBoundingClientRect().toJSON()));
    assert.equal(modeBoxes.length,3);
    assert.ok(Math.max(...modeBoxes.map(box=>box.width))-Math.min(...modeBoxes.map(box=>box.width))<1,'All three AI modes have equal width');
    assert.ok(modeBoxes.every(box=>box.height>=44),'AI mode controls remain touch sized');
    assert.equal(await modes.getByRole('button',{name:'Mock Interview',exact:true}).getAttribute('aria-current'),'page');
    const coordinator = await check('mock', 'Message the coordinator');
    assert.equal(await page.getByRole('navigation', { name: 'Interview mode' }).count(), 0);
    await page.getByRole('button', { name: 'Ask Coach', exact: true }).click();
    const embedded = page.frameLocator('iframe[title="Coach workspace"]');
    await embedded.locator('.coach-composer-input').first().waitFor();
    await page.getByRole('button', { name: 'Mock Interview', exact: true }).click();
    assert.ok((await coordinator.inputValue()).includes('Synthetic composer draft'), 'Mock draft survives explicit Coach round trip');
    await open('/questions/ACC-1?drill=1');
    await check('drill', 'Message');
    assert.deepEqual(errors, []);
    await context.close();
  }
  console.log('PASS: three equal AI modes and study/mock/drill composers match in both themes at320/390/430/1440, no nested outline/overflow, multiline/send and mock draft retention. No provider calls.');
} finally { await browser.close(); }
