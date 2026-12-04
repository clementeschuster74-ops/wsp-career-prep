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
  // What the editor measured while Networking covered it is wrong (the paper's fit, every full
  // line, where its tools sit), so it measures again on the way back.
  const measure = () => {
    if (currentView() === 'resume') window.dispatchEvent(new Event('resize'))
  }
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
            if (returnToLibrary) {
              // The library covers the editor, so the library is shown first: measuring was a fifth
              // of the switch on a mid-range phone.
              openResumeLibrary()
              requestAnimationFrame(() => setTimeout(measure))
            } else measure()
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
