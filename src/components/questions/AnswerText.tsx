import { cn } from '@/lib/utils'

// An ideal answer, one paragraph per line in the data, with space between paragraphs.
export function AnswerText({ text, className }: { text: string; className?: string }) {
  return (
    <div className={cn('space-y-3', className)}>
      {text
        .split(/\n+/)
        .filter((p) => p.trim())
        .map((p, i) => (
          <p key={i}>{p}</p>
        ))}
    </div>
  )
}
