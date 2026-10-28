import { MessageCircle, Mic } from 'lucide-react'
import { useEffect, useRef } from 'react'
import { brandButton, secondaryButton } from '@/components/shared/buttons'
import { DialogCard } from '@/components/shared/Modal'
import { cn } from '@/lib/utils'
import type { DrillMode } from '@/lib/drillMode'

// Asked once, before the first drill: type in the chat, or speak out loud as in a real interview.
// Closing it (Close, Escape, the backdrop) is the chat, the default. The pick is remembered and
// either way can be switched inside the drill.
export function DrillModeAsk({ onPick }: { onPick: (mode: DrillMode) => void }) {
  const chat = useRef<HTMLButtonElement>(null)
  // The default takes focus (after the dialog opens, which focuses its first control)
  useEffect(() => chat.current?.focus(), [])
  return (
    <DialogCard title="How do you want to answer?" width={440} onClose={() => onPick('chat')}>
      <p className="mt-1 text-[14px] leading-normal text-card-body">
        Type your answers in the chat, or speak out loud as you would in a real interview. Every
        drill starts this way, and you can switch anytime.
      </p>
      <div className="mt-5 flex flex-wrap justify-end gap-2">
        <button
          type="button"
          onClick={() => onPick('voice')}
          className={cn(secondaryButton, 'min-h-11 px-4 text-[13.5px]')}
        >
          <Mic className="size-4" strokeWidth={2} aria-hidden="true" />
          Speak out loud
        </button>
        <button
          ref={chat}
          type="button"
          onClick={() => onPick('chat')}
          className={cn(brandButton, 'min-h-11 px-4 text-[13.5px]')}
        >
          <MessageCircle className="size-4" strokeWidth={2} aria-hidden="true" />
          Type in chat
        </button>
      </div>
    </DialogCard>
  )
}
