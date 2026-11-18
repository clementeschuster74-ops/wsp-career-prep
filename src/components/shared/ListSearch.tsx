import { Search, X } from 'lucide-react'
import { useRef } from 'react'

// A list's search box, beside its Filters menu (Question Bank, Study Sessions). Escape or the ×
// clears it. On phones it takes the full width and grows to the 44px touch height.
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
  return (
    <label className="flex min-h-[38px] w-[340px] max-w-full items-center gap-1.5 rounded-lg border border-control-border bg-surface pl-2.5 max-[700px]:w-full">
      <Search aria-hidden="true" className="size-3.5 shrink-0 text-search-icon" strokeWidth={2} />
      <input
        ref={input}
        type="search"
        value={value}
        onChange={(e) => onChange(e.target.value)}
        onKeyDown={(e) => e.key === 'Escape' && onChange('')}
        placeholder="Search"
        aria-label={label}
        className="min-w-0 flex-1 self-stretch bg-transparent text-[13px] text-ink outline-none placeholder:text-search-placeholder [&::-webkit-search-cancel-button]:hidden"
      />
      {value && (
        <button
          type="button"
          // The button goes once it's clear, so focus moves back to the field rather than being lost
          onClick={() => {
            onChange('')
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
