// Re-takes the shots that need waiting or a click: the loaded list, search, the menu, profile.
import { chromium } from 'playwright-core'
const ORIGIN = 'http://127.0.0.1:5391',
  OUT = process.argv[2]
const SIZES = {
  mobile: {
    viewport: { width: 375, height: 812 },
    deviceScaleFactor: 2,
    isMobile: true,
    hasTouch: true,
  },
  'laptop-l': { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
}
const browser = await chromium.launch({
  executablePath: '/opt/pw-browsers/chromium-1194/chrome-linux/chrome',
})
const notes = []
for (const [size, opts] of Object.entries(SIZES))
  for (const theme of ['light', 'dark']) {
    const dir = `${OUT}/${size}/${theme}`
    const ctx = await browser.newContext({ ...opts, colorScheme: theme, reducedMotion: 'reduce' })
    await ctx.addInitScript((t) => {
      localStorage.setItem('theme', t)
      localStorage.setItem('role', 'Investment Banking')
      sessionStorage.setItem('welcomed', '1')
    }, theme)
    const page = await ctx.newPage()
    const shot = async (name) => {
      await page.waitForTimeout(700)
      await page.screenshot({ path: `${dir}/${name}.png` })
      if (
        size === 'mobile' &&
        (await page.evaluate(() => document.documentElement.scrollHeight > innerHeight + 4))
      )
        await page.screenshot({ path: `${dir}/${name}.full.png`, fullPage: true })
    }
    const loaded = async () =>
      page
        .getByText('ACC-1', { exact: true })
        .first()
        .waitFor({ timeout: 30000 })
        .catch(() => notes.push(`${size}/${theme}: list never loaded`))
    for (const [name, path] of [
      ['20-questions', '/questions'],
      ['23-question-ACC-1', '/questions/ACC-1'],
    ]) {
      await page.goto(`${ORIGIN}${path}`, { waitUntil: 'networkidle' })
      await loaded()
      await shot(name)
    }
    await page.goto(`${ORIGIN}/questions`, { waitUntil: 'networkidle' })
    await loaded()
    await page.locator('body').click({ position: { x: 5, y: 300 } })
    await page.keyboard.press('Control+k')
    const dialog = page.getByRole('dialog').first()
    if (!(await dialog.isVisible().catch(() => false)))
      notes.push(`${size}/${theme}: search dialog not open`)
    await shot('25-search')
    await page.keyboard.press('Escape')
    if (size === 'mobile') {
      await page.getByRole('button', { name: 'Menu', exact: true }).click()
      await shot('26-menu')
    }
    const profile = page.getByRole('button', { name: /profile and settings$/ }).first()
    if (await profile.isVisible().catch(() => false)) {
      await profile.click()
      await shot('43-profile')
    } else notes.push(`${size}/${theme}: profile button not visible`)
    await ctx.close()
  }
await browser.close()
console.log(notes.join('\n') || 'ok')
