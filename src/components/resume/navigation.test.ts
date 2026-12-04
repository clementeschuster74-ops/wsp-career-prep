import { readFileSync } from 'node:fs'
import { expect, it, vi } from 'vitest'

// The step that switches the Resume Builder's frame between its two views. It is written in
// resume-builder/navigation.mjs and packaged by a copy (scripts/build-resume.mjs).
const SOURCE = 'resume-builder/navigation.mjs'

it('is packaged as it is written', () => {
  expect(readFileSync('resume-builder/app/wsp-navigation.mjs', 'utf8')).toBe(
    readFileSync(SOURCE, 'utf8'),
  )
})

it('back from Networking, the editor measures again only when the frame changed size meanwhile', async () => {
  const { installWorkspaceNavigation } = await import(
    /* @vite-ignore */ `${process.cwd()}/${SOURCE}`
  )
  document.body.innerHTML = '<dialog id="resume-library-dialog"></dialog>'
  installWorkspaceNavigation({
    docsWorkspace: { navigate: (run: () => unknown) => run() },
    crmWorkspace: {
      show: () => (document.body.dataset.appSection = 'crm'),
      hide: () => delete document.body.dataset.appSection,
    },
    store: { saveNow: async () => {} },
    flushFields: async () => true,
    openResumeLibrary: () => {},
    cancelVoice: () => {},
    reportError: (error: Error) => {
      throw error
    },
  })
  const measured = vi.fn()
  window.addEventListener('resize', measured)
  let request = 0
  const open = (view: string) =>
    new Promise((answered) => {
      window.addEventListener('wsp-resume-view', answered, { once: true })
      window.dispatchEvent(
        new CustomEvent('wsp-resume-navigate', { detail: { view, requestId: ++request } }),
      )
    })
  await open('networking')
  await open('resume')
  expect(measured).not.toHaveBeenCalled()

  await open('networking')
  window.dispatchEvent(new Event('resize')) // the window is resized, or the phone turned
  measured.mockClear()
  await open('resume')
  expect(measured).toHaveBeenCalledTimes(1)

  await open('networking')
  await open('resume')
  expect(measured).toHaveBeenCalledTimes(1)
})
