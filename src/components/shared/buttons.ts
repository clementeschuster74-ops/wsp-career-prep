// The app's text buttons: one pill shape, matching the AI composer. Sized to their label at 36px
// (44px on touch, from index.css); a call site that needs another size passes it after these with
// cn(). The focus ring follows the pill. Icon-only buttons, tabs, chips and rows are not these.
const pill =
  'flex min-h-9 items-center justify-center gap-1.5 rounded-full px-3.5 text-[12.5px] whitespace-nowrap transition-colors disabled:cursor-not-allowed disabled:opacity-50'

// Ink Strong fill: the main action.
export const primaryButton = `${pill} bg-ink-strong font-medium text-on-ink hover:bg-ink`
// Prep Cyan (brand) fill: the key action in a flow (start, send, reveal).
export const brandButton = `${pill} bg-brand font-medium text-page hover:brightness-95`
// Hairline outline: the quiet actions beside them.
export const secondaryButton = `${pill} border border-card-border-hover bg-surface text-ink hover:bg-row`
// No fill or outline at rest (Edit goals, Cancel, Stop for now): the same pill on hover.
export const quietButton =
  'flex min-h-8 items-center gap-1 rounded-full px-2.5 text-[12.5px] text-card-body transition-colors hover:bg-row hover:text-ink-strong'
