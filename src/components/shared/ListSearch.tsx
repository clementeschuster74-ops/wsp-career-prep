import { Search, X } from 'lucide-react'
import { useDeferredValue, useEffect, useEffectEvent, useRef, useState } from 'react'

// A list's search box, beside its Filters menu (Question Bank, Study Sessions). Escape or the ×
// clears it. On phones it takes the full width and grows to the 44px touch height.
// A letter shows with its key, and the list hears of it right after: a key never waits for a
// list to be filtered and drawn.
export function ListSearch({
  value,
  onChange,
  label,
}: {
  value: string
  onChange: (value: string) => void
  label: string
}) {
  const input = useRef<HTMLInputElement>(null)
  // What was typed last: the box shows it, and the list is told once the letter is on screen.
  const [typed, setTyped] = useState({ text: value })
  const heard = useDeferredValue(typed)
  const tell = useEffectEvent(() => {
    if (heard.text !== value) onChange(heard.text)
  })
  useEffect(() => tell(), [heard])
  // Set by the list itself (a cleared filter, Back) and not by what it was told: the box follows.
  const [known, setKnown] = useState(value)
  if (value !== known) {
    setKnown(value)
    if (value !== heard.text) setTyped({ text: value })
  }
  const text = typed.text
  return (
    <label className="flex min-h-[38px] w-[340px] max-w-full items-center gap-1.5 rounded-lg border border-control-border bg-surface pl-2.5 max-[700px]:w-full">
      <Search aria-hidden="true" className="size-3.5 shrink-0 text-search-icon" strokeWidth={2} />
      <input
        ref={input}
        type="search"
        value={text}
        onChange={(e) => setTyped({ text: e.target.value })}
        onKeyDown={(e) => e.key === 'Escape' && setTyped({ text: '' })}
        placeholder="Search"
        aria-label={label}
        className="min-w-0 flex-1 self-stretch bg-transparent text-[13px] text-ink outline-none placeholder:text-search-placeholder [&::-webkit-search-cancel-button]:hidden"
      />
      {text && (
        <button
          type="button"
          // The button goes once it's clear, so focus moves back to the field rather than being lost
          onClick={() => {
            setTyped({ text: '' })
            input.current?.focus()
          }}
          aria-label="Clear search"
          className="enter-pop mr-0.5 flex size-8 shrink-0 items-center justify-center rounded-md text-search-icon transition-colors hover:bg-row hover:text-ink-strong"
        >
          <X className="size-3.5" strokeWidth={2} />
        </button>
      )}
    </label>
  )
}
