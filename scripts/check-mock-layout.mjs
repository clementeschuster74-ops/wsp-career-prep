import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';

const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
assert.ok(['127.0.0.1', 'localhost'].includes(new URL(origin).hostname), 'Local verification only');
const source = process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp');
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const output = 'output/playwright';
const app = `${origin}/WSP%20Interview%20Prep.html`;
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ headless: true });
const box = locator => locator.boundingBox();
const noOverflow = async page => assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false, 'No accidental page overflow');
async function roleControl(page) {
  const role = page.getByRole('combobox', { name: 'Role', exact: true });
  await role.waitFor();
  const measured = await role.evaluate(el => {
    const s = getComputedStyle(el), r = el.getBoundingClientRect();
    return { tag: el.tagName, height: r.height, align: s.alignItems, appearance: s.appearance, right: r.right, width: innerWidth };
  });
  assert.ok(measured.height >= 44, `Role target must be 44px, got ${measured.height}px`);
  assert.equal(measured.align, 'center', 'Native selected text stays vertically centered');
  assert.equal(measured.tag, 'SELECT', 'Role keeps native select semantics');
  assert.ok(['base-select', 'none'].includes(measured.appearance), 'Role keeps native supported or fallback styling');
  assert.ok(measured.right <= measured.width, 'Role stays inside viewport');
  return role;
}
try {
  for (const [width, height] of [[1440, 900], [896, 849], [320, 900], [390, 900], [430, 900], [720, 450]]) {
    for (const theme of ['light', 'dark']) {
      const label = `${width}x${height}-${theme}`;
      const context = await browser.newContext({ viewport: { width, height }, reducedMotion: 'reduce' });
      await context.addInitScript(theme => {
        if (!localStorage.getItem('theme')) localStorage.setItem('theme', theme);
      }, theme);
      const blocked = [];
      await context.route('**/*', route => {
        const request = route.request(), url = new URL(request.url());
        if (url.origin !== origin || !['GET', 'HEAD'].includes(request.method())) {
          blocked.push(`${request.method()} ${url.pathname}`);
          return route.abort();
        }
        return route.continue();
      });
      const page = await context.newPage();
      const errors = []; page.on('pageerror', e => errors.push(e.message));
      await page.goto(`${app}#/mock-interviews`);
      const start = page.getByRole('button', { name: 'Start a Mock Interview', exact: true });
      await start.waitFor();
      await roleControl(page);
      const cards = page.locator('.interview-suggestion');
      const card = cards.first();
      const background = () => card.evaluate(el => getComputedStyle(el).backgroundColor);
      assert.equal(await background(), theme === 'dark' ? 'rgb(29, 42, 34)' : 'rgba(0, 0, 0, 0)', 'Dark recommendations are visible before hover; light styling stays unchanged');
      if (theme === 'dark') {
        const a = await box(card), b = await box(cards.nth(1));
        assert.ok(a.x + a.width <= b.x || a.y + a.height <= b.y, 'Persistent card surfaces never overlap');
        assert.equal(await card.evaluate(el => getComputedStyle(el).paddingLeft), '16px', 'Colored phone cards retain inset text');
      }
      await card.hover();
      await card.evaluate(el => Promise.all(el.getAnimations().map(a => a.finished.catch(() => {}))));
      assert.equal(await background(), theme === 'dark' ? 'rgb(40, 54, 46)' : 'rgb(237, 242, 239)', 'Hover retains distinct feedback');
      await page.mouse.move(0, 0);
      await card.evaluate(el => Promise.all(el.getAnimations().map(a => a.finished.catch(() => {}))));
      const intro = await box(page.locator('.interview-welcome > p'));
      const primary = await box(start);
      assert.ok(primary.y >= intro.y + intro.height + 8, 'Start sits below its introduction, not detached to the right');
      assert.ok(Math.abs(primary.x - intro.x) <= 1, 'Start aligns with introduction');
      const browse = page.getByRole('button', { name: 'Browse all interviews', exact: true });
      assert.equal(await browse.evaluate(el => !!el.closest('.interview-start-actions')), true, 'Catalog action belongs with the primary path');
      const catalogButton = await box(browse);
      assert.ok(catalogButton.y + catalogButton.height <= height, 'Catalog action is visible without scrolling');
      assert.ok(catalogButton.height >= 44 && primary.height >= 44, 'Both entry actions are touch-sized');
      assert.ok(await browse.evaluate(el => parseFloat(getComputedStyle(el).borderTopWidth) >= 1), 'Catalog action has a visible boundary');
      if (width <= 700) {
        assert.ok(catalogButton.y >= primary.y + primary.height, 'Phone actions stack in task order');
        assert.ok(Math.abs(primary.width - intro.width) < 1 && Math.abs(catalogButton.width - primary.width) < 1, 'Phone actions use available width');
      }
      await noOverflow(page);
      if ([1440, 896, 390].includes(width)) await page.screenshot({ path: `${output}/mock-home-${label}.png` });

      await start.click();
      await page.getByRole('dialog', { name: 'What kind of interview would you like to run?' }).waitFor();
      await page.getByRole('button', { name: 'Back to Mock Interviews', exact: true }).click();
      await browse.focus();
      await page.keyboard.press('Enter');
      const showRecommendations = page.getByRole('button', { name: 'Show recommendations', exact: true });
      assert.equal(await showRecommendations.getAttribute('aria-expanded'), 'true');
      const search = page.getByRole('searchbox', { name: 'Find an interview' });
      await search.fill('A completely absent interview fixture');
      await page.getByRole('status').filter({ hasText: 'No interviews match' }).waitFor();
      assert.equal(await page.locator('.interview-suggestion').count(), 0);
      await search.fill('');
      assert.ok(await page.locator('.interview-suggestion').count() > 2, 'Full catalog is reachable');
      await search.fill('First Round');
      const firstRound = page.locator('.interview-suggestion').filter({ hasText: 'First Round' }).first();
      await firstRound.focus(); await page.keyboard.press('Enter');
      await page.getByRole('dialog', { name: 'Ready to begin?' }).waitFor();
      await page.getByRole('button', { name: /Start interview/ }).click();
      const answer = page.getByRole('textbox', { name: 'Your answer', exact: true });
      await answer.fill('Synthetic unsent saved interview draft');
      const mockUrl = page.url();
      await page.getByRole('button', { name: 'Back to Mock Interviews', exact: true }).click();
      const resume = page.getByRole('button', { name: 'Continue interview', exact: true });
      await resume.waitFor();
      await page.getByRole('button', { name: 'Start a new mock', exact: true }).click();
      await page.getByRole('dialog', { name: 'What kind of interview would you like to run?' }).waitFor();
      await page.getByRole('button', { name: 'Back to Mock Interviews', exact: true }).click();
      await resume.click();
      assert.equal(page.url(), mockUrl, 'Continue reopens the same saved interview');
      assert.equal(await answer.inputValue(), 'Synthetic unsent saved interview draft');
      await page.reload(); await answer.waitFor();
      assert.equal(await answer.inputValue(), 'Synthetic unsent saved interview draft', 'Draft survives reload');
      await page.getByRole('button', { name: 'Back to Mock Interviews', exact: true }).click();
      const role = await roleControl(page);
      await role.focus();
      for (const key of ['Space', 'ArrowDown', 'Enter']) await page.keyboard.press(key);
      const selected = await role.inputValue();
      assert.notEqual(selected, 'Investment Banking', 'Keyboard selects another role');
      await page.reload(); await role.waitFor();
      assert.equal(await role.inputValue(), selected, 'Role persists on reload');
      await role.selectOption('Hedge Fund / Equity Research');
      assert.ok(await role.evaluate(el => el.scrollHeight <= el.clientHeight + 1 && el.scrollWidth <= el.clientWidth + 1), 'Longest role wraps without clipping');
      await role.evaluate(el => el.style.setProperty('appearance', 'none', 'important'));
      await roleControl(page);
      await role.evaluate(el => el.style.removeProperty('appearance'));
      await role.selectOption('Investment Banking');
      const headers = [];
      for (const mode of ['Study', 'Ask Coach', 'Mock Interview']) {
        await page.getByRole('navigation', { name: 'AI Coach modes' }).getByRole('button', { name: mode, exact: true }).click();
        await roleControl(page);
        headers.push(await box(page.locator('.ai-workspace-header')));
        if (mode === 'Ask Coach') {
          const frame = await (await page.locator('iframe[title="Coach workspace"]').elementHandle()).contentFrame();
          const composer = frame.locator('.coach-composer').first(); await composer.waitFor();
          const bounds = await box(composer), frameBounds = await box(page.locator('iframe[title="Coach workspace"]'));
          assert.ok(bounds.y + bounds.height <= frameBounds.y + frameBounds.height + 1, 'Composer fits the retained content height');
        }
        await noOverflow(page);
        if (width === 896) await page.screenshot({ path: `${output}/mock-header-${mode.toLowerCase().replaceAll(' ', '-')}-${label}.png` });
      }
      assert.equal(new Set(headers.map(h => h.height)).size, 1, 'Mode header height is stable');
      for (const route of ['questions', 'report-card']) {
        await page.goto(`${app}#/${route}`); const sharedRole = await roleControl(page);
        await sharedRole.selectOption(selected); await page.reload(); await sharedRole.waitFor();
        assert.equal(await sharedRole.inputValue(), selected, `${route} retains shared role`);
        await noOverflow(page);
      }
      assert.deepEqual(errors, [], `${label}: no page errors`);
      assert.deepEqual(blocked.filter(request => !request.startsWith('GET ')), [], `${label}: no provider or mutation requests attempted`);
      console.log(`PASS ${label}: start/catalog/resume/draft, roles, mode headers and layout`);
      await context.close();
    }
  }
} finally { await browser.close(); }
