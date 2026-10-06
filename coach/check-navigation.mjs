import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
const source = process.env.WSP_RESUME_SOURCE || resolve(homedir(), 'Desktop/render-deploy-wsp');
const workspaceOrigin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18897';
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright/index.mjs')));
const browser = await chromium.launch({ headless: true });
try {
  const page = await browser.newPage({ viewport: { width: 1126, height: 768 } });
  const errors = []; page.on('pageerror', e => errors.push(e.message));
  await page.route('**/coach-navigation-check', route => route.fulfill({ contentType: 'text/html', body: `<script>window.messages=[]; addEventListener('message',e=>messages.push(e.data));</script><button id="host-toggle">Host sidebar</button><iframe style="width:100%;height:740px;border:0" src="/coach/?view=paper-lbo"></iframe>` }));
  await page.goto(`${workspaceOrigin}/coach-navigation-check`);
  const frame = page.frameLocator('iframe');
  await frame.locator('.paper-lbo-practice').waitFor({timeout:60000});
  await page.waitForFunction(()=>messages.some(m=>m.type==='wsp-coach-ready'));
  assert.equal(await frame.locator('.brand-strip').isVisible(),false);
  assert.equal(await frame.locator('.paper-lbo-return').isVisible(),false,'Outer breadcrumb owns back navigation');
  assert.equal(await frame.locator('.paper-lbo-return button').getAttribute('aria-label'),'Back to questions');
  // The legacy control stays wired, although the combined parent now owns the visible back button.
  await frame.locator('.paper-lbo-return button').evaluate(el=>el.click());
  await page.waitForFunction(()=>messages.some(m=>m.type==='wsp-paper-lbo-back'));
  await frame.locator('.paper-lbo-practice').waitFor({state:'detached'});
  await page.evaluate(()=>document.querySelector('iframe').src='/coach/?view=coach');
  const starter = frame.getByRole('button',{name:'Run a mock drill',exact:true});
  await starter.waitFor({timeout:60000});
  await page.waitForFunction(() => document.querySelector('iframe').contentDocument.querySelector('.coach-view')?.dataset.chatsOpen === 'false');
  assert.equal(await frame.getByRole('button', {name:'Clear conversations', exact:true}).isVisible(), false, 'Empty history does not expose a destructive action');
  await page.evaluate(() => document.querySelector('iframe').contentWindow.postMessage({type:'wsp-coach-navigate', view:'coach', role:'Private Equity'}, location.origin));
  await frame.getByRole('button', {name:'Build a prep plan', exact:true}).waitFor();
  await page.waitForFunction(() => document.querySelector('iframe').contentDocument.querySelector('.coach-starters > button').value.includes('Private Equity'));
  assert.match(await frame.locator('.coach-general-intro-full').textContent(), /Private Equity/);
  await page.getByRole('button',{name:'Host sidebar',exact:true}).click();
  await page.setViewportSize({width:1600,height:900});
  await page.waitForFunction(() => document.querySelector('iframe').contentDocument.querySelector('.coach-view')?.dataset.chatsOpen === 'false');
  await frame.locator('.coach-history-drawer').waitFor({state:'detached'});
  await page.waitForFunction(() => document.activeElement?.id === 'host-toggle');
  await frame.getByRole('button',{name:'Show chats',exact:true}).click();
  await frame.getByRole('button',{name:'Hide chats',exact:true}).waitFor();
  await frame.getByRole('button',{name:'Hide chats',exact:true}).click();
  await page.setViewportSize({width:1126,height:768});
  await page.setViewportSize({width:1600,height:900});
  await page.waitForFunction(() => document.querySelector('iframe').contentDocument.querySelector('.coach-view')?.dataset.chatsOpen === 'false');


  let requests=0; page.on('request',r=>{if(r.url().includes('/coach-api/coach'))requests++;});
  await starter.click();
  await page.waitForFunction(()=>messages.some(m=>m.type==='wsp-coach-start-mock'));
  assert.equal(await frame.locator('.coach-session').getAttribute('data-empty'),'true','Mock starter does not create a second chat drill');
  assert.equal(requests,0);
  assert.deepEqual(errors,[]);
  console.log('PASS: original Paper LBO entry/back, hidden duplicate navigation, ready signal, collapsed empty history, role-aware plan and primary mock-routing starter without a Coach request. Isolated storage.');
} finally { await browser.close(); }
