// The Coach's voice and orb are the AI Coach's: GPT-Live through the workspace gateway
// (src/lib/liveVoice.ts) and its orb (Orb.css). As in a study session or mock interview, each spoken
// or typed turn runs as a Coach message (app.js's onToolCall, so it lands in the saved chat and can
// propose edits) and voice says the Coach's reply as written. Upstream's VoiceSession interface
// stays, so app.js still drives the orb, mute, End and the chat; dictation stays upstream's.
// scripts/build-resume.mjs bundles this, without React, into app/wsp-voice.mjs.
import { VoiceSession as Upstream, voiceSupported } from './app/voice.mjs'
import { LiveVoice } from '../src/lib/liveVoice.ts'
import { paceOrb } from '../src/lib/orb.ts'
import orbStyles from '../src/components/questions/Orb.css?inline'

export { voiceSupported }

// app.js's phase for each GPT-Live status; closing keeps the last one.
const PHASES = {
  connecting: 'connecting',
  listening: 'listening',
  speaking: 'speaking',
  thinking: 'thinking',
  ended: 'idle',
  error: 'idle',
}

export class VoiceSession extends Upstream {
  start(mode, context) {
    if (mode !== 'live') return super.start(mode, context)
    if (this.voice || this.controller.signal.aborted) return
    this.mode = mode
    const voice = (this.voice = new LiveVoice({ mode: 'resume' }))
    const { signal } = this.controller
    voice.setDelegate((said) => {
      this.onTranscript('user', said)
      return this.onToolCall('edit_resume', { signal, userText: said })
        .then(
          ({ reply }) => reply || '',
          (error) => error.message,
        )
        .then((reply) => reply.replace(/[*_#`>|]+/g, '')) // Said as written, without its markdown.
    })
    voice.subscribe(() => {
      const { status, error } = voice.getSnapshot(),
        phase = PHASES[status]
      if (!phase || phase === this.phase) return
      if (phase === 'idle') {
        clearInterval(this.meter)
        this.controller.abort()
      }
      this.state(phase)
      if (error) this.onError(error.message)
    })
    // The orb swells to the student's voice only, as in the AI Coach.
    this.meter = setInterval(
      () => this.onLevel(this.phase === 'listening' ? voice.level() : 0, 0),
      100,
    )
    voice.start()
  }

  mute() {
    if (!this.voice) return super.mute()
    this.voice.setMuted((this.muted = !this.muted))
    return this.muted
  }

  sendText(text) {
    if (!this.voice) return super.sendText(text)
    if (!text || ['idle', 'connecting'].includes(this.phase)) return false
    this.voice.sendText(text)
    return true
  }

  end() {
    if (this.voice) this.voice.end()
    else super.end()
  }

  cancel() {
    if (this.voice) this.voice.end('user', true)
    else super.cancel()
  }
}

// The AI Coach's orb in place of upstream's: app.js mounts it in .voice-orb and sets its state; it
// swells by the --voice-level app.js sets on the voice panel (embedded.css).
export function mountVoiceOrb(element) {
  document.head.append(Object.assign(document.createElement('style'), { textContent: orbStyles }))
  const orb = document.createElement('div')
  orb.innerHTML =
    '<span class="orb-cloud orb-cloud-a"></span><span class="orb-cloud orb-cloud-b"></span><span class="orb-cloud orb-cloud-c"></span>'
  element.replaceChildren(orb)
  let shown
  return {
    // Muted still listens, as in the AI Coach; connecting and idle think.
    update(state) {
      const next =
        state === 'speaking'
          ? 'speaking'
          : ['listening', 'disabled'].includes(state)
            ? 'listening'
            : 'thinking'
      if (next === shown) return
      orb.className = `orb orb-${(shown = next)}`
      paceOrb(orb, next)
    },
    destroy() {
      orb.remove()
    },
  }
}
