// Fail the Linux image build if Chromium or its OS libraries cannot run.
import assert from 'node:assert/strict';
import { chromium } from 'playwright';
const browser = await chromium.launch({ headless: true });
try {
  const page = await browser.newPage();
  await page.setContent('<p>Resume renderer</p>');
  assert.ok((await page.screenshot()).length > 100);
  assert.ok((await page.pdf()).subarray(0, 5).equals(Buffer.from('%PDF-')));
  console.log('Chromium screenshot and PDF renderer passed.');
} finally { await browser.close(); }
