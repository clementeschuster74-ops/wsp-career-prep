import { RefreshCw } from 'lucide-react'
import { cn } from '@/lib/utils'
import { primaryButton } from './buttons'

// How long Reconnect shows it is working. A retry that fails answers within a few frames, and a
// screen that changed and changed back that fast would only flash.
export const RETRY_SHOWN_MS = 600

// Reconnect on a module's "not connected" screen. While it retries, the screen stays as it is and
// only this button changes, at a width that fits both labels so nothing around it moves.
export function ReconnectButton({ busy, onClick }: { busy: boolean; onClick: () => void }) {
  return (
    <button
      className={cn(primaryButton, 'min-h-11 w-42 gap-2 px-4 text-sm')}
      aria-disabled={busy}
      onClick={busy ? undefined : onClick}
    >
      <RefreshCw
        size={16}
        aria-hidden="true"
        className={cn(busy && 'animate-spin motion-reduce:animate-none')}
      />
      {busy ? 'Reconnecting…' : 'Reconnect'}
    </button>
  )
}
