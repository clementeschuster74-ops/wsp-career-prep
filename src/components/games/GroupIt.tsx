import { useState } from 'react'
import { primaryButton, secondaryButton } from '@/components/shared/buttons'
import { dayNumber, groupItFor, MAX_MISTAKES, shuffle, type Group } from '@/data/games'
import { recordGame, useProgress } from '@/data/progress'
import { cn } from '@/lib/utils'
import { BackToWeek, Finished, GameHeading } from './gameParts'
import { resultLine } from './gameText'

// Group It: sixteen terms, four hidden groups of four, four mistakes. Pick four and submit; a
// guess three-quarters right says so; a repeated guess isn't a mistake. At the end every group
// shows, with why it's a group. Found groups take a tint, easiest to hardest (the same order the
// data lists them), and always carry their label, so color is never the only signal.
const GROUP_FILL = [
  'bg-level-easy/20',
  'bg-level-medium/25',
  'bg-tier-usually/20',
  'bg-level-hard/20',
]

export function GroupIt({ day, onBack }: { day: string; onBack: () => void }) {
  const { puzzle, tiles: start } = groupItFor(dayNumber(day))
  const played = useProgress().games[`group-it:${day}`]
  const [tiles, setTiles] = useState(start)
  const [picked, setPicked] = useState<string[]>([])
  const [found, setFound] = useState<Group[]>([])
  const [mistakes, setMistakes] = useState(0)
  const [guesses, setGuesses] = useState<string[]>([])
  const [note, setNote] = useState('')
  const over = !!played || found.length === 4 || mistakes >= MAX_MISTAKES

  const toggle = (word: string) => {
    setNote('')
    setPicked((p) =>
      p.includes(word) ? p.filter((x) => x !== word) : p.length < 4 ? [...p, word] : p,
    )
  }
  const submit = () => {
    const key = [...picked].sort().join('|')
    if (guesses.includes(key)) return setNote('You already tried that one.')
    setGuesses((g) => [...g, key])
    const group = puzzle.groups.find((g) => picked.every((w) => g.words.includes(w)))
    if (group) {
      const next = [...found, group]
      setFound(next)
      setTiles((t) => t.filter((w) => !group.words.includes(w)))
      setPicked([])
      setNote(`Found: ${group.label}.`)
      if (next.length === 4) recordGame('group-it', day, { solved: true, mistakes })
      return
    }
    const close = puzzle.groups.some((g) => picked.filter((w) => g.words.includes(w)).length === 3)
    const m = mistakes + 1
    setMistakes(m)
    setNote(close ? 'One away…' : 'Not a group.')
    if (m >= MAX_MISTAKES) recordGame('group-it', day, { solved: false, mistakes: m })
  }

  // Finished (now or earlier): all four groups, easiest first, each with why
  const shown = over ? puzzle.groups : found
  const line = (played ? played.solved : found.length === 4)
    ? resultLine('group-it', played ?? { solved: true, mistakes })
    : 'Out of mistakes. Here are the groups.'
  return (
    <div className="enter-fade @container max-w-[640px]">
      <BackToWeek onBack={onBack} />
      <GameHeading title="Group It" day={day} />
      <p className="mt-4 text-[14px] text-ink">Make four groups of four.</p>

      {shown.length > 0 && (
        <ul aria-label="Groups found" className="mt-4 space-y-2">
          {shown.map((g) => (
            <li
              key={g.label}
              className={cn('rounded-lg px-4 py-3', GROUP_FILL[puzzle.groups.indexOf(g)])}
            >
              <p className="text-[13px] font-semibold text-ink-strong">{g.label}</p>
              <p className="mt-0.5 text-[13px] text-ink">{g.words.join(', ')}</p>
              {over && <p className="mt-1 text-[13px] text-card-body">{g.why}</p>}
            </li>
          ))}
        </ul>
      )}

      {over ? (
        <Finished line={line} onBack={onBack} />
      ) : (
        <>
          <div
            role="group"
            aria-label="Terms"
            className="mt-2 grid grid-cols-2 gap-2 @lg:grid-cols-4"
          >
            {tiles.map((w) => {
              const on = picked.includes(w)
              return (
                <button
                  key={w}
                  type="button"
                  aria-pressed={on}
                  onClick={() => toggle(w)}
                  className={cn(
                    'flex min-h-14 items-center justify-center rounded-lg border px-2 py-2 text-center text-[13px] leading-tight font-medium [overflow-wrap:anywhere] transition-colors',
                    on
                      ? 'border-ink-strong bg-ink-strong text-on-ink'
                      : 'border-card-border-hover bg-surface text-ink-strong hover:bg-row',
                  )}
                >
                  {w}
                </button>
              )
            })}
          </div>
          <div className="mt-4 flex items-center gap-2.5 text-[13px] text-card-body">
            Mistakes left
            <span aria-hidden="true" className="flex gap-1.5">
              {Array.from({ length: MAX_MISTAKES }, (_, i) => (
                <span
                  key={i}
                  className={cn(
                    'size-2.5 rounded-full border border-ink-strong',
                    i < MAX_MISTAKES - mistakes && 'bg-ink-strong',
                  )}
                />
              ))}
            </span>
            <span className="sr-only">
              {MAX_MISTAKES - mistakes} of {MAX_MISTAKES}
            </span>
          </div>
          <p role="status" className="mt-2 min-h-5 text-[13px] font-medium text-ink-strong">
            {/* Keyed, so each new note fades in */}
            {note && (
              <span key={note} className="enter-fade block">
                {note}
              </span>
            )}
          </p>
          <div className="mt-2 flex flex-wrap gap-2">
            <button
              type="button"
              onClick={() => setTiles((t) => shuffle(t, Date.now()))}
              className={secondaryButton}
            >
              Shuffle
            </button>
            <button
              type="button"
              disabled={!picked.length}
              onClick={() => setPicked([])}
              className={secondaryButton}
            >
              Deselect All
            </button>
            <button
              type="button"
              disabled={picked.length !== 4}
              onClick={submit}
              className={primaryButton}
            >
              Submit
            </button>
          </div>
        </>
      )}
    </div>
  )
}
