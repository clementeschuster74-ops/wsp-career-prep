// Web reference screenshots for the native side-by-side: Mobile (375) and Laptop L (1440x900),
// light and dark, a fresh student (no progress), reduced motion so nothing is mid-animation.
import { chromium } from 'playwright-core'
import { mkdirSync } from 'node:fs'

const ORIGIN = 'http://127.0.0.1:5391'
const OUT = process.argv[2]
const SIZES = {
  mobile: {
    viewport: { width: 375, height: 812 },
    deviceScaleFactor: 2,
    isMobile: true,
    hasTouch: true,
  },
  'laptop-l': { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
}
const ROUTES = [
  ['10-progress', '/progress'],
  ['11-progress-plan', '/progress?plan'],
  ['12-placement-test', '/progress/test'],
  ['20-questions', '/questions'],
  ['21-questions-sets', '/questions?list=sets'],
  ['22-questions-mine', '/questions?list=mine'],
  ['23-question-ACC-1', '/questions/ACC-1'],
  ['24-paper-lbo', '/paper-lbo'],
  ['30-coach', '/coach'],
  ['31-ask', '/ask'],
  ['32-sessions', '/sessions'],
  ['33-session-acc-fs-1', '/sessions/acc-fs-1'],
  ['34-mock-home', '/mock-interviews'],
  ['35-mock-new', '/mock-interviews/new'],
  ['40-resume-builder', '/resume-builder'],
  ['41-networking', '/networking'],
  ['42-books', '/books'],
]

const browser = await chromium.launch({
  executablePath: '/opt/pw-browsers/chromium-1194/chrome-linux/chrome',
})
const notes = []
for (const [size, opts] of Object.entries(SIZES)) {
  for (const theme of ['light', 'dark']) {
    const dir = `${OUT}/${size}/${theme}`
    mkdirSync(dir, { recursive: true })
    const context = await browser.newContext({
      ...opts,
      colorScheme: theme,
      reducedMotion: 'reduce',
    })
    await context.addInitScript((t) => localStorage.setItem('theme', t), theme)
    const page = await context.newPage()
    const shot = async (name) => {
      await page.waitForTimeout(900)
      await page.screenshot({ path: `${dir}/${name}.png` })
      if (size === 'mobile') {
        const tall = await page.evaluate(
          () => document.documentElement.scrollHeight > innerHeight + 4,
        )
        if (tall) await page.screenshot({ path: `${dir}/${name}.full.png`, fullPage: true })
      }
    }
    // Onboarding, as a new student meets it.
    await page.goto(`${ORIGIN}/progress`, { waitUntil: 'networkidle' })
    await shot('00-welcome')
    await page.getByRole('button', { name: /Get started/ }).click()
    await shot('01-setup-name')
    await page.getByRole('button', { name: 'Skip', exact: true }).click()
    await shot('02-setup-role')
    await page.getByRole('button', { name: 'Continue', exact: true }).click()
    await shot('03-setup-date')
    await page.getByRole('button', { name: 'Not sure yet', exact: true }).click()
    await shot('04-setup-done')
    await page.getByRole('button', { name: /Go to Progress/ }).click()
    for (const [name, path] of ROUTES) {
      try {
        await page.goto(`${ORIGIN}${path}`, { waitUntil: 'networkidle', timeout: 20000 })
      } catch (e) {
        notes.push(`${size}/${theme}/${name}: ${e.message.split('\n')[0]}`)
      }
      await shot(name)
    }
    // History search (the web's Cmd/Ctrl+K dialog), over Questions.
    await page.goto(`${ORIGIN}/questions`, { waitUntil: 'networkidle' })
    await page.keyboard.press('Control+k')
    await shot('25-search')
    await context.close()
  }
}
await browser.close()
console.log(notes.join('\n') || 'all routes loaded')
