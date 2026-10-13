import { rms } from './liveVoice'

// The recorder's waveform, as in ChatGPT, drawn on a canvas every frame. From the first frame the
// whole bar is faint dots: the moments not recorded yet. Each moment the mic hears then enters at
// the right edge and slides left at a steady pace (several seconds across a desktop-width bar), in
// strong contrast to the faint dots and staying so: a dot where it was quiet, a rounded bar as tall
// as it was loud where someone spoke. Without the mic's level (no access, or audio held back) it
// follows the recognizer instead: bars while words are coming in (`heardAt`: when the last words
// came). Under reduced motion it steps instead of gliding. The dots still to come take the canvas's
// `color` (Muted) faintly, the recorded marks its `--color-ink` (near black in the light theme, light
// gray in the dark), so both themes come from the tokens. It runs in the canvas's own window, so the
// Coach frame's recorder draws with it too (coachBridge). Returns the function that stops it.
const SLOT = 6 // px from one mark to the next
const MOMENT = 60 // ms each mark stands for: 100px a second
const LINE = 2.5 // a mark's width; a dot is a mark with no height
const QUIET = 0.12 // below this level a moment is a dot
const REST = 0.45 // the opacity of the dots still to come (Muted)
const SAID = 0.9 // and of the recorded marks (Ink)
const EDGE = 16 // px over which marks fade out at the left edge, so none is cut off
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
  let colors = { mark: '', ink: '', at: -Infinity }
  // One mark: a rounded bar `half` above and below the middle, or a dot.
  const mark = (x: number, mid: number, half: number, color: string, alpha: number) => {
    g.globalAlpha = alpha
    g.fillStyle = g.strokeStyle = color
    g.beginPath()
    if (half) {
      g.moveTo(x, mid - half)
      g.lineTo(x, mid + half)
      g.stroke()
    } else {
      g.arc(x, mid, LINE / 2, 0, Math.PI * 2)
      g.fill()
    }
  }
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
      const ink = style.getPropertyValue('--color-ink').trim() || style.color
      colors = { mark: style.color, ink, at: now }
    }
    g.setTransform(ratio, 0, 0, ratio, 0, 0)
    g.clearRect(0, 0, w, h)
    const shift = glide ? ((now - last) / MOMENT) * SLOT : 0
    const count = Math.ceil(w / SLOT) + 1
    if (levels.length > count) levels.splice(0, levels.length - count)
    g.lineCap = 'round'
    g.lineWidth = LINE
    const mid = h / 2
    // The loudest bar is about three quarters of the canvas, as in ChatGPT, its rounded ends well
    // inside it.
    const tallest = Math.min(h * 0.38, mid - LINE / 2 - 1)
    // The moment still being heard slides in at the right edge, then the earlier ones, then the
    // dots still to come.
    for (let i = -1; i < count; i++) {
      const x = w - SLOT / 2 - i * SLOT - shift
      if (x < LINE / 2) break
      if (x > w - LINE / 2) continue
      const said = i < levels.length
      const v = i < 0 ? peak : said ? levels[levels.length - 1 - i] : 0
      const half = v < QUIET ? 0 : Math.min(tallest, Math.max(2, v * tallest))
      const fade = Math.min(1, x / EDGE)
      mark(x, mid, half, said ? colors.ink : colors.mark, (said ? SAID : REST) * fade)
    }
    g.globalAlpha = 1
  }
  frame = view.requestAnimationFrame(draw)
  return () => {
    stopped = true
    view.cancelAnimationFrame(frame)
    stream?.getTracks().forEach((t) => t.stop())
    void context?.close().catch(() => undefined)
  }
}
