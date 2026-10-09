import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
assert.ok(['127.0.0.1', 'localhost'].includes(new URL(origin).hostname), 'Local verification only');
const source = process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume');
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
      // Mock interview's page: AI Coach / Mock interview, the composer with its chip, then the
      // interviews. Phones set the role on the start screen instead (the breadcrumb has no room).
      await page.getByRole('heading', { name: 'Practice for the real conversation.' }).waitFor();
      if (width > 600) await roleControl(page);
      const setUp = async () => {
        await page.getByLabel('Coach actions').click();
        await page.getByRole('button', { name: 'Set up an interview step by step', exact: true }).click();
        await page.getByRole('dialog', { name: 'What kind of interview would you like to run?' }).waitFor();
      };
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
      const browse = page.getByRole('button', { name: 'Browse all interviews', exact: true });
      assert.ok((await box(browse)).height >= 44, 'Catalog action is touch-sized');
      assert.ok((await box(page.getByRole('button', { name: 'Remove Mock interview' }))).height >= (width <= 600 ? 44 : 36), 'Chip removal is touch-sized');
      await noOverflow(page);
      if ([1440, 896, 390].includes(width)) await page.screenshot({ path: `${output}/mock-home-${label}.png` });

      await setUp();
      await page.getByRole('button', { name: 'Back to Mock interview', exact: true }).click();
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
      await page.getByRole('button', { name: 'Back to Mock interview', exact: true }).click();
      const resume = page.getByRole('region', { name: 'Continue' }).getByRole('button');
      await resume.waitFor();
      await setUp();
      await page.getByRole('button', { name: 'Back to Mock interview', exact: true }).click();
      await resume.click();
      assert.equal(page.url(), mockUrl, 'Continue reopens the same saved interview');
      assert.equal(await answer.inputValue(), 'Synthetic unsent saved interview draft');
      await page.reload(); await answer.waitFor();
      assert.equal(await answer.inputValue(), 'Synthetic unsent saved interview draft', 'Draft survives reload');
      await page.goto(`${app}#/coach`);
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
      // Ask's chat: the Coach's composer fits under its breadcrumb bar
      await page.evaluate(() => { location.hash = '#/ask' });
      const frame = await (await page.locator('iframe[title="Coach workspace"]').elementHandle()).contentFrame();
      const composer = frame.locator('.coach-composer').first(); await composer.waitFor();
      const bounds = await box(composer), frameBounds = await box(page.locator('iframe[title="Coach workspace"]'));
      assert.ok(bounds.y + bounds.height <= frameBounds.y + frameBounds.height + 1, 'Composer fits the retained content height');
      await noOverflow(page);
      if (width === 896) await page.screenshot({ path: `${output}/ask-${label}.png` });
      for (const route of ['questions', 'progress']) {
        await page.goto(`${app}#/${route}`); const sharedRole = await roleControl(page);
        await sharedRole.selectOption(selected); await page.reload(); await sharedRole.waitFor();
        assert.equal(await sharedRole.inputValue(), selected, `${route} retains shared role`);
        await noOverflow(page);
      }
      assert.deepEqual(errors, [], `${label}: no page errors`);
      assert.deepEqual(blocked.filter(request => !request.startsWith('GET ')), [], `${label}: no provider or mutation requests attempted`);
      console.log(`PASS ${label}: start/catalog/resume/draft, roles, Ask height and layout`);
      await context.close();
    }
  }
} finally { await browser.close(); }
