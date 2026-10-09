import { clsx, type ClassValue } from 'clsx'
import type { KeyboardEvent } from 'react'
import { twMerge } from 'tailwind-merge'

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs))
}

// Lowercase and drop a trailing "s" from each word, on both the query and the text, so singular
// and plural match either way ("ETFs" finds "ETF", "swap" finds "Swaps").
export function normalize(text: string) {
  return text.toLowerCase().replace(/\b([a-z0-9]{2,}?)s\b/g, '$1')
}

// A title lowercased to sit mid-sentence, keeping acronyms as written: any word with two or more
// capitals stays ("DCF strengths" -> "DCF strengths", "Free cash flow" -> "free cash flow").
export const midSentence = (text: string) =>
  text.replace(/\S+/g, (w) => (/[A-Z].*[A-Z]/.test(w) ? w : w.toLowerCase()))

// A tablist's keys: arrows (and Home, End) move focus between its tabs; Enter or Space picks one.
// Only the selected tab is in the Tab order.
export function tabKeys(event: KeyboardEvent<HTMLElement>) {
  const tabs = [...event.currentTarget.querySelectorAll<HTMLElement>('[role="tab"]')]
  const i = tabs.indexOf(event.target as HTMLElement)
  const to: Record<string, number> = {
    ArrowRight: i + 1,
    ArrowDown: i + 1,
    ArrowLeft: i - 1,
    ArrowUp: i - 1,
    Home: 0,
    End: tabs.length - 1,
  }
  if (i < 0 || !(event.key in to)) return
  event.preventDefault()
  tabs[(to[event.key] + tabs.length) % tabs.length].focus()
}

// A page's view tabs ("Your list" / "All questions"): text on a hairline baseline, the selected one
// underlined in the brand green.
export const viewTab = (on: boolean) =>
  cn(
    '-mb-px h-[43px] border-b-2 pb-3 text-[14px] whitespace-nowrap transition-colors',
    on
      ? 'border-brand font-medium text-ink-strong'
      : 'border-transparent text-muted hover:text-ink-strong',
  )

// When something happened, in days: Today, Yesterday, 3 days ago, then the date.
export function relativeDay(t: number, now = Date.now()) {
  const midnight = (x: number) => new Date(x).setHours(0, 0, 0, 0)
  const days = Math.round((midnight(now) - midnight(t)) / 86_400_000)
  if (days <= 0) return 'Today'
  if (days === 1) return 'Yesterday'
  if (days < 7) return `${days} days ago`
  return new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
}
