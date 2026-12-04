// Installed inside the copied application's init, using its existing state owners.
export function installWorkspaceNavigation({
  docsWorkspace,
  crmWorkspace,
  store,
  flushFields,
  openResumeLibrary,
  cancelVoice,
  reportError,
}) {
  let revision = 0
  let pending = Promise.resolve()
  let returnToLibrary = true
  const currentView = () => (document.body.dataset.appSection === 'crm' ? 'networking' : 'resume')
  // The editor measures itself when the frame changes size, and what it measures while Networking
  // covers it is wrong. So it measures again on the way back, but only then: measuring (the
  // paper's fit, every full line) was a fifth of the switch on a mid-range phone.
  let resized = false
  window.addEventListener('resize', () => {
    if (currentView() === 'networking') resized = true
  })
  window.addEventListener('wsp-resume-navigate', (event) => {
    const { view, requestId } = event.detail || {}
    if (!['resume', 'networking'].includes(view) || !Number.isSafeInteger(requestId)) return
    const requestRevision = ++revision
    const run = async () => {
      if (requestRevision !== revision) return
      try {
        if (view !== currentView()) {
          const library = document.getElementById('resume-library-dialog')
          if ([...document.querySelectorAll('dialog[open]')].some((dialog) => dialog !== library)) {
            throw new Error(
              'Finish or close the open form before switching workspaces. Your draft is unchanged.',
            )
          }
          if (view === 'networking') {
            cancelVoice()
            await docsWorkspace.navigate(async () => {
              if ((await flushFields()) === false)
                throw new Error('Finish the current edit before opening Networking.')
              await store.saveNow()
              if (requestRevision !== revision) return
              returnToLibrary = library.open
              crmWorkspace.show()
            })
          } else {
            crmWorkspace.hide()
            if (returnToLibrary) openResumeLibrary()
            if (resized) window.dispatchEvent(new Event('resize'))
            resized = false
          }
        }
      } catch (error) {
        if (requestRevision === revision) reportError(error)
      }
      if (requestRevision === revision)
        window.dispatchEvent(
          new CustomEvent('wsp-resume-view', { detail: { view: currentView(), requestId } }),
        )
    }
    pending = pending.then(run, run)
  })
}
