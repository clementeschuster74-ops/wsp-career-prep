import { Search, X } from 'lucide-react'

// A list's search box, beside its Filters menu (Question Bank, Study Sessions). Escape or the ×
// clears it.
export function ListSearch({
  value,
  onChange,
  label,
}: {
  value: string
  onChange: (value: string) => void
  label: string
}) {
  return (
    <label className="flex h-[30px] w-[280px] max-w-full items-center gap-1.5 rounded-md border border-card-border-hover bg-surface pl-2.5 focus-within:border-search-border-focus">
      <Search aria-hidden="true" className="size-3.5 shrink-0 text-search-icon" strokeWidth={2} />
      <input
        type="search"
        value={value}
        onChange={(e) => onChange(e.target.value)}
        onKeyDown={(e) => e.key === 'Escape' && onChange('')}
        placeholder={label}
        aria-label={label}
        className="h-full min-w-0 flex-1 bg-transparent text-[12.5px] text-ink outline-none placeholder:text-search-placeholder [&::-webkit-search-cancel-button]:hidden"
      />
      {value && (
        <button
          type="button"
          onClick={() => onChange('')}
          aria-label="Clear search"
          className="mr-1 flex size-5 shrink-0 items-center justify-center rounded text-search-icon hover:bg-row hover:text-ink-strong"
        >
          <X className="size-3.5" strokeWidth={2} />
        </button>
      )}
    </label>
  )
}
