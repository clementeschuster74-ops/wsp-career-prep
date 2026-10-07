import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';

const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
assert.ok(['localhost', '127.0.0.1'].includes(new URL(origin).hostname), 'Local check only');
const { chromium } = await import(pathToFileURL(resolve(process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp'), 'node_modules/playwright/index.mjs')));
const browser = await chromium.launch({ headless: true });
await mkdir('output/sidebar-rotation', { recursive: true });
try {
  for (const width of [1440, 390]) for (const theme of ['light', 'dark']) for (const reducedMotion of ['no-preference', 'reduce']) {
    const page = await browser.newPage({ viewport: { width, height: 900 }, reducedMotion });
    await page.addInitScript(theme => localStorage.setItem('theme', theme), theme);
    await page.route('**/*', route => new URL(route.request().url()).origin === origin && route.request().method() === 'GET' ? route.continue() : route.abort());
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/resume-builder`);
    await page.frameLocator('iframe[title="Resume Builder workspace"]').getByRole('heading', { name: 'Your resumes', exact: true }).waitFor();
    await page.getByRole('heading', { name: /^Opening / }).waitFor({ state: 'hidden' });
    const toggle = page.locator('.sidebar-toggle');
    await toggle.waitFor();
    const check = async open => {
      assert.equal(await toggle.getAttribute('aria-expanded'), String(open));
      await toggle.locator('svg').evaluate(el => Promise.all(el.getAnimations().map(animation => animation.finished.catch(() => {}))));
      const icon = await toggle.locator('svg').evaluate(el => ({ transform: getComputedStyle(el).transform, duration: getComputedStyle(el).transitionDuration, name: el.getAttribute('class') }));
      if (width > 900) {
        assert.equal(icon.transform, open ? 'matrix(1, 0, 0, 1, 0, 0)' : 'matrix(0, 1, -1, 0, 0, 0)');
        assert.equal(icon.duration, reducedMotion === 'reduce' ? '0s' : '0.24s');
        const target = await toggle.boundingBox(), glyph = await toggle.locator('svg').boundingBox();
        assert.equal(target.width, 44); assert.equal(target.height, 44);
        assert.equal(glyph.width, 28); assert.equal(glyph.height, 28);
        assert.equal(target.x + target.width / 2, 28, 'Control stays centered in the 56px collapsed rail');
        const logo = await page.locator('.sidebar-logo').boundingBox();
        if (open) assert.ok(target.x + target.width <= logo.x, 'Larger target stays clear of the logo');
      } else {
        assert.equal(icon.transform, 'none', 'Phone Menu/Close symbols stay unchanged');
        assert.ok(icon.name.includes(open ? 'lucide-x' : 'lucide-menu'));
      }
    };
    const initialOpen = width > 900;
    await check(initialOpen);
    await toggle.focus(); await page.keyboard.press('Enter'); await check(!initialOpen);
    assert.equal(await toggle.evaluate(el => el === document.activeElement), true);
    // Interrupt the transition with repeated clicks, ending back at the initial state.
    await toggle.click();
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
    await toggle.click(); await toggle.click();
    await check(initialOpen);
    if (width > 900 && reducedMotion === 'no-preference') {
      await page.screenshot({ path: `output/sidebar-rotation/open-${theme}.png` });
      await toggle.click(); await check(false);
      await page.screenshot({ path: `output/sidebar-rotation/collapsed-${theme}.png` });
    }
    console.log(`PASS ${width}/${theme}/${reducedMotion}: orientation, timing, keyboard focus and interruption`);
    await page.close();
  }
} finally { await browser.close(); }
