import { clsx, type ClassValue } from 'clsx'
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
