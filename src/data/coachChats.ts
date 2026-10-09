import { useSyncExternalStore } from 'react'

// The embedded Coach's chats (Ask), for the sidebar's history and its search. The Coach is served
// from this origin and keeps its threads in its own IndexedDB database; this only reads them, and
// re-reads when the Coach announces a change on its sync channel. Newest first.
export type Chat = { id: string; title: string; at: number; pinned: boolean }

const DATABASE = 'wspCoach.v1'
const SYNC_CHANNEL = 'wspCoach.v1:sync'
// Set while the Coach is erasing its data: its threads are on their way out.
const ERASING = 'wspCoachErasure.pending.v1'
// A chat opened but never used keeps this title and its creation time.
const UNTITLED = 'New Coach conversation'

// The listable chats in the Coach's thread records: titled, not archived, newest first, each
// marked pinned when the Coach pinned it.
export function chatsFrom(records: unknown[]): Chat[] {
  return records
    .flatMap((r) => {
      const t = r as Record<string, unknown> | null
      const at = Date.parse(String(t?.updatedAt))
      if (typeof t?.id !== 'string' || typeof t.title !== 'string' || !t.title.trim()) return []
      if (t.archived === true || Number.isNaN(at)) return []
      if (t.title === UNTITLED && t.createdAt === t.updatedAt) return []
      return [{ id: t.id, title: t.title.trim(), at, pinned: t.pinned === true }]
    })
    .sort((a, b) => b.at - a.at)
}

function readChats(): Promise<Chat[]> {
  return new Promise((resolve) => {
    try {
      if (localStorage.getItem(ERASING) !== null) return resolve([])
      const request = indexedDB.open(DATABASE)
      // Never create the Coach's database: an empty one would break the Coach's own setup.
      request.onupgradeneeded = () => request.transaction?.abort()
      request.onerror = () => resolve([])
      request.onsuccess = () => {
        const db = request.result
        try {
          const all = db.transaction('threads').objectStore('threads').getAll()
          all.onsuccess = () => resolve(chatsFrom(all.result))
          all.onerror = () => resolve([])
        } catch {
          resolve([])
        } finally {
          // Closed once the read is queued, so the Coach can always upgrade its database.
          db.close()
        }
      }
    } catch {
      // No IndexedDB (or storage blocked): no chats to list.
      resolve([])
    }
  })
}

let chats: Chat[] = []
const listeners = new Set<() => void>()
let channel: BroadcastChannel | null = null

const refresh = () =>
  readChats().then((next) => {
    if (JSON.stringify(next) === JSON.stringify(chats)) return
    chats = next
    listeners.forEach((l) => l())
  })

function subscribe(listener: () => void) {
  listeners.add(listener)
  if (listeners.size === 1) {
    void refresh()
    try {
      channel = new BroadcastChannel(SYNC_CHANNEL)
      channel.onmessage = (e: MessageEvent<{ stores?: unknown }>) => {
        if (Array.isArray(e.data?.stores) && e.data.stores.includes('threads')) void refresh()
      }
    } catch {
      // No BroadcastChannel: the list refreshes when the tab is shown again.
    }
    document.addEventListener('visibilitychange', refresh)
  }
  return () => {
    listeners.delete(listener)
    if (listeners.size) return
    channel?.close()
    channel = null
    document.removeEventListener('visibilitychange', refresh)
  }
}

export const useCoachChats = () => useSyncExternalStore(subscribe, () => chats)
