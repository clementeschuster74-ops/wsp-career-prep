import type { LucideIcon } from 'lucide-react'

// Stand-in for sections that aren't designed yet.
export function PlaceholderPage({
  title,
  icon: Icon,
  message = 'Coming soon',
}: {
  title: string
  icon: LucideIcon
  message?: string
}) {
  return (
    <div className="mx-auto max-w-[1024px] pt-[47px] pb-16">
      <h1 className="flex items-center gap-3 text-[26px] leading-8 font-semibold text-ink-strong">
        <Icon className="size-[26px] shrink-0" strokeWidth={1.75} />
        {title}
      </h1>
      <div className="mt-8 flex flex-col items-center rounded-card border border-dashed border-card-border-hover px-6 py-16 text-center">
        <Icon className="size-7 text-icon-muted" strokeWidth={1.75} />
        <p className="mt-3 text-[14px] font-medium text-ink-strong">{message}</p>
      </div>
    </div>
  )
}
