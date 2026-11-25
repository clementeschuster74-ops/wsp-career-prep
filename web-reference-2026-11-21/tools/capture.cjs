// Web reference screenshots, 2026-11-21: the React app as served on port 5241 (read only).
// Mobile 375x812 at 2x and Laptop L 1440x900, light and dark, a fresh student, reduced motion.
// Usage: node capture.cjs <out-dir> [origin]
const { chromium } = require(process.env.PLAYWRIGHT || 'playwright')
const { mkdirSync, writeFileSync } = require('node:fs')

const OUT = process.argv[2]
const ORIGIN = process.argv[3] || 'http://localhost:5241'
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
  ['10-home', '/home'],
  ['11-path', '/path'],
  ['20-questions', '/questions'],
  ['21-questions-sets', '/questions?list=sets'],
  ['22-questions-mine', '/questions?list=mine'],
  ['23-question-ACC-1', '/questions/ACC-1'],
  ['24-paper-lbo', '/paper-lbo'],
  ['25-practice-tools', '/practice-tools'],
  ['30-coach', '/coach'],
  ['32-sessions', '/sessions'],
  ['33-session-acc-fs-1', '/sessions/acc-fs-1'],
  ['34-mock-home', '/mock-interviews'],
  ['35-mock-new', '/mock-interviews/new'],
  ['40-resume-builder', '/resume-builder'],
  ['41-networking', '/networking'],
  ['42-books', '/books'],
  ['44-applications', '/applications'],
]

;(async () => {
  const browser = await chromium.launch()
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
        const tall = await page.evaluate(
          () => document.documentElement.scrollHeight > innerHeight + 4,
        )
        if (tall) await page.screenshot({ path: `${dir}/${name}.full.png`, fullPage: true })
      }
      const step = async (name, role, label) => {
        try {
          await page.getByRole(role, { name: label }).first().click({ timeout: 5000 })
        } catch (e) {
          notes.push(`${size}/${theme}/${name}: no ${role} ${label}`)
        }
        await shot(name)
      }
      // Onboarding, as a new student meets it. The log-in is the app's own demo form.
      await page.goto(`${ORIGIN}/home`, { waitUntil: 'networkidle' })
      await shot('00-login')
      await page.locator('input').first().fill('student@example.test')
      await page.locator('input[type=password]').fill('demo-only')
      await step('01-setup-name', 'button', /Log in/)
      await step('02-setup-role', 'button', 'Skip')
      await step('03-setup-date', 'button', 'Continue')
      await step('04-setup-done', 'button', 'Not sure yet')
      await page.getByRole('button', { name: /Go to Home/ }).click()
      await page.waitForTimeout(600)
      for (const [name, path] of ROUTES) {
        try {
          await page.goto(`${ORIGIN}${path}`, { waitUntil: 'networkidle', timeout: 20000 })
        } catch (e) {
          notes.push(`${size}/${theme}/${name}: ${e.message.split('\n')[0]}`)
        }
        // A reload that lands on the log-in again is logged in the same way.
        if (await page.locator('input[type=password]').count()) {
          await page.locator('input').first().fill('student@example.test')
          await page.locator('input[type=password]').fill('demo-only')
          await page.getByRole('button', { name: /Log in/ }).click()
          notes.push(`${size}/${theme}/${name}: asked to log in again`)
        }
        await shot(name)
        const at = new URL(page.url())
        if (at.pathname + at.search !== path)
          notes.push(`${size}/${theme}/${name}: ${path} landed on ${at.pathname}${at.search}`)
      }
      await context.close()
    }
  }
  await browser.close()
  writeFileSync(`${OUT}/capture-notes.txt`, notes.join('\n') + '\n')
  console.log(notes.join('\n'))
})()
