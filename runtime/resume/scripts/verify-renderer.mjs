// Fail the Linux image build if Chromium or its OS libraries cannot run.
import assert from 'node:assert/strict';
import { chromium } from 'playwright';
for (let attempt = 0; attempt < 5; attempt++) {
 const browser = await chromium.launch({ headless: true, args: ['--js-flags=--max-old-space-size=96 --max-semi-space-size=4'] });
 try {
  const page = await browser.newPage();
  await page.setContent('<p>Resume renderer</p>');
  assert.ok((await page.screenshot()).length > 100);
  assert.ok((await page.pdf()).subarray(0, 5).equals(Buffer.from('%PDF-')));
 } finally { await browser.close(); }
}
console.log('Five Chromium launches, screenshots and PDFs passed with the production options.');
