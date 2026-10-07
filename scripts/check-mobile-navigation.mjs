import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';
const origin = process.env.WSP_WORKSPACE_ORIGIN || 'http://127.0.0.1:18898';
assert.ok(['localhost','127.0.0.1'].includes(new URL(origin).hostname));
const { chromium } = await import(pathToFileURL(resolve(process.env.WSP_RESUME_SOURCE || resolve(homedir(),'Desktop/render-deploy-wsp'),'node_modules/playwright/index.mjs')));
const browser = await chromium.launch({headless:true});
const widthFailures = [];
await mkdir('output/mobile',{recursive:true});
async function checkHeader(page,width,open=false) {
  const trigger=page.getByRole('button',{name:open?'Close navigation':'Menu',exact:true});
  assert.equal((await trigger.innerText()).trim(),open?'Close':'Menu','Navigation control has a visible action label');
  const triggerBox=await trigger.boundingBox();
  const logoBox=await page.locator('.sidebar-logo').boundingBox();
  assert.ok(triggerBox.x===12 && triggerBox.width>=44 && triggerBox.height>=44,'Menu control is a comfortable target anchored to the header edge');
  assert.ok(triggerBox.x+triggerBox.width+4<=logoBox.x,`Navigation control never overlaps the brand: ${JSON.stringify({triggerBox,logoBox})}`);
  if(width<=360) assert.ok(logoBox.x+logoBox.width<=width-12 && logoBox.x+logoBox.width>=width-20,'Brand is right-aligned on the narrowest phones');
  else assert.ok(Math.abs(logoBox.x+logoBox.width/2-width/2)<1,'Brand remains centered');
  const icon=trigger.locator(open?'.lucide-x':'.lucide-menu');
  assert.equal(await icon.count(),1,'Mobile uses recognizable Menu/Close symbols, not the desktop sidebar glyph');
  const iconBox=await icon.boundingBox();
  assert.equal(iconBox.width,20,'Navigation icon has a restrained 20px size');
  assert.equal(iconBox.height,20);
}
try {
  for(const theme of ['light','dark']) for(const reducedMotion of ['no-preference','reduce']) for(const width of [320,390,430,768,896]) {
    const page=await browser.newPage({viewport:{width,height:844},reducedMotion});
    await page.addInitScript(theme=>localStorage.setItem('theme',theme),theme);
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/report-card`);
    await page.getByRole('heading',{name:'Report Card',exact:true}).waitFor();
    await page.screenshot({path:`output/mobile/menu-trigger-${width}-${theme}.png`});
    await checkHeader(page,width);
    const mainBefore=await page.locator('main').boundingBox();
    await page.getByRole('button',{name:'Menu',exact:true}).click();
    const menu=page.getByRole('dialog',{name:'Navigation',exact:true});
    const duration=await menu.evaluate(e=>getComputedStyle(e).transitionDuration);
    assert.equal(duration,reducedMotion==='reduce'?'0s':'0.18s');
    await menu.evaluate(e=>Promise.all(e.getAnimations().map(a=>a.finished.catch(()=>{}))));
    assert.deepEqual(await menu.boundingBox(),{x:0,y:0,width,height:844});
    await checkHeader(page,width,true);
    const column=await page.locator('.sidebar-expanded-content').boundingBox();
    assert.ok(Math.abs(column.x+column.width/2-width/2)<1,'Menu column is centered');
    if (Math.abs(column.x-16)>1 || Math.abs(column.width-(width-32))>1) {
      const failure=`${width}/${theme}/${reducedMotion}: navigation must use ${width-32}px with 16px gutters; got ${column.width}px at x=${column.x}`;
      widthFailures.push(failure);
      console.error(failure);
    }
    const hierarchy=await page.locator('.sidebar-frame').evaluate(e=>{
      const nav=getComputedStyle(e.querySelector('.sidebar-link'));
      const search=getComputedStyle(e.querySelector('.sidebar-history > button'));
      return {navSize:parseFloat(nav.fontSize),searchSize:parseFloat(search.fontSize),weight:Number(nav.fontWeight),height:parseFloat(nav.height)};
    });
    assert.ok(hierarchy.navSize>hierarchy.searchSize && hierarchy.weight>=600 && hierarchy.height>=56,'Main navigation carries more weight than secondary search');
    assert.deepEqual(await page.locator('main').boundingBox(),mainBefore,'Navigation never squeezes or moves the page');
    await page.screenshot({path:`output/mobile/navigation-centered-${width}-${reducedMotion}.png`});
    await page.getByRole('button',{name:'Close navigation',exact:true}).click();
    // Interrupt the closing reveal and then dismiss using the keyboard.
    await page.getByRole('button',{name:'Menu',exact:true}).click();
    await page.keyboard.press('Escape');
    const closed=page.locator('.sidebar-frame');
    await closed.evaluate(e=>Promise.all(e.getAnimations().map(a=>a.finished.catch(()=>{}))));
    assert.equal(await page.locator('main').evaluate(e=>e.inert),false);
    assert.equal(await page.evaluate(()=>document.body.style.overflow),'');
    assert.equal(await page.getByRole('button',{name:'Menu',exact:true}).evaluate(e=>e===document.activeElement),true);
    const hit=await page.evaluate(()=>Boolean(document.elementFromPoint(innerWidth/2,160)?.closest('main')));
    assert.ok(hit,'Closed menu cannot intercept page controls');
    await page.close();
  }
  assert.deepEqual(widthFailures, [], 'Expanded mobile navigation fills the available width');
  for(const theme of ['light','dark']) {
    const page=await browser.newPage({viewport:{width:896,height:849},reducedMotion:'reduce'});
    await page.addInitScript(theme=>localStorage.setItem('theme',theme),theme);
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/coach`);
    await page.getByRole('heading',{name:'AI Coach',exact:true}).waitFor();
    await page.locator('.module-workspace:not([data-loading]) iframe').waitFor();
    await checkHeader(page,896);
    await page.screenshot({path:`output/mobile/menu-coach-896-${theme}.png`});
    await page.getByRole('button',{name:'Menu',exact:true}).click();
    await checkHeader(page,896,true);
    await page.screenshot({path:`output/mobile/menu-coach-open-896-${theme}.png`});
    await page.close();
  }
  for(const theme of ['light','dark']) {
    const page=await browser.newPage({viewport:{width:1440,height:900},reducedMotion:'reduce'});
    await page.addInitScript(theme=>localStorage.setItem('theme',theme),theme);
    await page.goto(`${origin}/WSP%20Interview%20Prep.html#/sessions?topic=accounting`);
    const collapse=page.getByRole('button',{name:'Collapse sidebar',exact:true});
    await collapse.waitFor();
    assert.equal(await page.getByRole('button',{name:'Menu',exact:true}).count(),0);
    assert.equal((await page.locator('.sidebar-frame').boundingBox()).width,240);
    await collapse.click();
    await page.getByRole('button',{name:'Expand sidebar',exact:true}).click();
    assert.equal((await page.locator('.sidebar-frame').boundingBox()).width,240);
    await page.screenshot({path:`output/mobile/menu-trigger-desktop-${theme}.png`});
    await page.close();
  }
  console.log('PASS: visible Menu/Close labels, 20px icons, 44px targets, non-overlapping brand, full-width navigation with 16px gutters, motion, interruption, focus/scroll restoration at320/390/430/768/896 in both themes; exact Coach route captured at896x849; desktop sidebar unchanged.');
} finally {await browser.close();}
