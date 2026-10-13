import { rms } from './liveVoice'

// The recorder's waveform, as in ChatGPT: the mic's loudness over the last seconds, sliding in from
// the right, a rounded bar for each moment and a dot where it was quiet, drawn on a canvas every
// frame. Without the mic's level (no access, or audio held back) it follows the recognizer instead:
// bars while words are coming in (`heardAt`: when the last words came). Under reduced motion it
// steps instead of gliding. Bars take the canvas's `color`, dots its `--color-muted`. It runs in
// the canvas's own window, so the Coach frame's recorder draws with it too (coachBridge).
// Returns the function that stops it.
const SLOT = 5
const MOMENT = 70
export function startWaveform(el: HTMLCanvasElement, heardAt: () => number) {
  const view = el.ownerDocument.defaultView
  const g = el.getContext('2d')
  if (!view || !g) return () => {}
  const glide = !view.matchMedia('(prefers-reduced-motion: reduce)').matches
  let stopped = false
  let frame = 0
  let stream: MediaStream | undefined
  let context: AudioContext | undefined
  let analyser: AnalyserNode | null = null
  let buffer = new Float32Array(0)
  view.navigator.mediaDevices?.getUserMedia?.({ audio: true }).then(
    (s) => {
      stream = s
      if (stopped) return s.getTracks().forEach((t) => t.stop())
      context = new view.AudioContext()
      void context.resume().catch(() => {})
      analyser = context.createAnalyser()
      analyser.fftSize = 1024
      context.createMediaStreamSource(s).connect(analyser)
      buffer = new Float32Array(analyser.fftSize)
    },
    () => {},
  )
  const levels: number[] = []
  let peak = 0
  let last = view.performance.now()
  let colors = { bar: '', dot: '', at: -Infinity }
  const draw = (now: number) => {
    frame = view.requestAnimationFrame(draw)
    const heardMic = analyser && context?.state === 'running'
    const level = heardMic
      ? Math.sqrt(rms(analyser, buffer))
      : now - heardAt() < 350
        ? 0.3 + 0.5 * Math.random()
        : 0
    peak = Math.max(peak, level)
    // A late frame fills the moments it missed with what it hears now, not silence.
    while (now - last >= MOMENT) {
      levels.push(peak)
      peak = level
      last += MOMENT
    }
    const ratio = view.devicePixelRatio || 1
    const w = el.clientWidth
    const h = el.clientHeight
    if (el.width !== Math.round(w * ratio) || el.height !== Math.round(h * ratio)) {
      el.width = Math.round(w * ratio)
      el.height = Math.round(h * ratio)
    }
    // The theme's colors, read now and then (a theme switch shows within half a second).
    if (now - colors.at > 500) {
      const style = view.getComputedStyle(el)
      colors = { bar: style.color, dot: style.getPropertyValue('--color-muted'), at: now }
    }
    g.setTransform(ratio, 0, 0, ratio, 0, 0)
    g.clearRect(0, 0, w, h)
    const shift = glide ? ((now - last) / MOMENT) * SLOT : 0
    const count = Math.ceil(w / SLOT) + 1
    if (levels.length > count) levels.splice(0, levels.length - count)
    g.lineCap = 'round'
    g.lineWidth = 2.25
    // The moment still being heard slides in at the right edge, then the earlier ones.
    for (let i = -1; i < count; i++) {
      const x = w - SLOT / 2 - i * SLOT - shift
      if (x < SLOT / 2) break
      if (x > w - 1.5) continue
      const v = i < 0 ? peak : (levels[levels.length - 1 - i] ?? 0)
      if (v < 0.12) {
        g.fillStyle = colors.dot
        g.beginPath()
        g.arc(x, h / 2, 1, 0, Math.PI * 2)
        g.fill()
      } else {
        const half = Math.max(2, (v * h * 0.72) / 2)
        g.strokeStyle = colors.bar
        g.beginPath()
        g.moveTo(x, h / 2 - half)
        g.lineTo(x, h / 2 + half)
        g.stroke()
      }
    }
  }
  frame = view.requestAnimationFrame(draw)
  return () => {
    stopped = true
    view.cancelAnimationFrame(frame)
    stream?.getTracks().forEach((t) => t.stop())
    void context?.close().catch(() => undefined)
  }
}
