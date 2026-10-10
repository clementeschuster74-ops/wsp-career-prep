import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
// The editor adaptations in embedded.mjs/embedded.css: every item menu opens on a safe first item
// (never Delete), focus sent to an item moved into a closed menu lands on its "…", Download keeps the
// editor (or Review) pane beside the paper, and section actions stay on the title line at every
// width. Isolated contexts on the demo library; writes are refused.
const source = process.env.WSP_RESUME_SOURCE || resolve(import.meta.dirname, '../.workspace-runtime/resume');
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const browser = await chromium.launch({ headless: true });
const open = async ({ width = 1440, height = 900, touch = false, editorWidth } = {}) => {
  const context = await browser.newContext({ viewport: { width, height }, hasTouch: touch, isMobile: touch, reducedMotion: 'reduce' });
  await context.route('**/*', route => route.request().method() === 'POST' ? route.abort() : route.continue());
  if (editorWidth) await context.addInitScript(editor => localStorage.setItem('ai-resume-builder:layout:v1', JSON.stringify({ editor, inspector: 360 })), editorWidth);
  const page = await context.newPage();
  const errors = []; page.on('pageerror', error => errors.push(error.message));
  await page.goto(`${origin}/resume-builder/?theme=light`);
  await page.locator('#startup-status').waitFor({ state: 'hidden', timeout: 30000 });
  return { context, page, errors };
};
const openEditor = async (page, touch) => {
  await page.locator('[data-library-open]').first().click();
  await page.locator('.section-editor-row').first().waitFor();
  if (touch) await page.locator('button[data-workspace-view="content"]:visible').first().click();
};
const focusIs = (page, selector) => page.evaluate(selector => document.activeElement?.matches(selector), selector);
try {
  {
    const { context, page, errors } = await open();
    // Library cards and the open resume's editor rows (rendered behind the library) all have menus.
    const firsts = await page.locator('.item-action-menu').evaluateAll(menus => menus.map(menu => menu.querySelector('button:not(:disabled)')).filter(Boolean).map(item => item.dataset.action || item.dataset.libraryAction));
    assert.ok(firsts.length > 20 && !firsts.some(action => ['remove', 'delete'].includes(action)), `No menu opens on Delete: ${[...new Set(firsts)]}`);
    // A card shows Tailor for job (only with AI on), Preview and "…"; Duplicate opens its menu. The
    // demo library holds examples only, and examples are never Default.
    const card = page.locator('.resume-library-card').first();
    assert.match(await card.locator('.library-card-actions > button').evaluateAll(items => items.map(item => item.dataset.libraryAction || item.dataset.action).join()), /^(tailor,)?preview,item-options$/);
    await card.locator('.library-card-more').focus();
    await page.keyboard.press('Enter');
    assert.ok(await focusIs(page, '.library-action-menu:popover-open > [data-library-action="copy"]'), 'A card menu opens on Duplicate');
    await page.keyboard.press('Escape');

    await openEditor(page);
    // Show/Hide moved into the section menu: its re-render focuses the row's "…", not a closed menu.
    const row = page.locator('.section-editor-row').first();
    await row.locator(':scope > .item-actions > [data-action="item-options"]').focus();
    await page.keyboard.press('Enter');
    assert.ok(await focusIs(page, ':popover-open > [data-action="rename-section"]'), 'Section menu opens on Rename section');
    await page.keyboard.press('Tab');
    assert.ok(await focusIs(page, ':popover-open > [data-action="toggle-hidden"]'));
    await page.keyboard.press('Enter');
    await page.waitForFunction(() => document.querySelector('.section-editor-row')?.matches('.is-hidden'));
    assert.ok(await page.evaluate(() => document.activeElement === document.querySelector('.section-editor-row > .item-actions > [data-action="item-options"]')), 'Hiding a section returns focus to its "…"');

    for (const view of ['content', 'inspector']) {
      const mode = view === 'content' ? 'editor' : 'inspector';
      await page.locator(`button[data-workspace-view="${view}"]:visible`).first().click();
      await page.waitForFunction(mode => document.body.dataset.workspaceMode === mode, mode);
      await page.locator('#toggle-download').click();
      assert.equal(await page.locator('#toggle-download').getAttribute('aria-expanded'), 'true');
      assert.equal(await page.evaluate(() => document.body.dataset.workspaceMode), mode, `Download keeps the ${mode} pane open`);
      assert.ok(await page.locator(mode === 'editor' ? '#workspace-editor' : '#workspace-tab-inspector').isVisible());
      await page.keyboard.press('Escape');
    }
    assert.deepEqual(errors, []);
    await context.close();
  }
  for (const layout of [{ editorWidth: 300 }, { width: 390, height: 844, touch: true }, { width: 320, height: 700, touch: true }]) {
    const { context, page, errors } = await open(layout);
    await openEditor(page, layout.touch);
    const rows = await page.locator('.section-editor-row').evaluateAll(rows => rows.map(row => {
      const title = row.querySelector(':scope > details > summary > strong').getBoundingClientRect();
      const actions = row.querySelector(':scope > .item-actions').getBoundingClientRect();
      return { title: row.querySelector('strong').textContent.trim(), titleTop: title.top, actionsTop: actions.top, beside: actions.left >= title.right };
    }));
    for (const row of rows) assert.ok(row.beside && row.actionsTop - row.titleTop < 24, `${JSON.stringify(layout)}: "${row.title}" actions stay on its title line`);
    assert.deepEqual(errors, []);
    console.log(`PASS ${layout.editorWidth ? `1440 with a ${layout.editorWidth}px editor` : `${layout.width} touch`}: ${rows.length} section rows keep their actions on the title line.`);
    await context.close();
  }
  console.log('PASS: menus open on a safe first item, moved items return focus to "…", Download keeps the editor and Review panes open.');
} finally {
  await browser.close();
}
