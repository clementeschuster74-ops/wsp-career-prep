import { backupText } from '@/data/progress'
import { dayKey } from '@/data/dayKey'
import { download } from './download'

// What else is saved in this browser besides progress, by its localStorage key: the Applications
// tracker, goals (interview date, weekly goal), role, and the student's name.
const STORES = ['applications', 'goals', 'role', 'learner']
const storesNow = () =>
  Object.fromEntries(
    STORES.flatMap((key) => {
      try {
        const saved = localStorage.getItem(key)
        return saved === null ? [] : [[key, saved]]
      } catch {
        return []
      }
    }),
  )

// Puts a backup's other stores back; one the backup lacks was empty when it was made, so it's
// cleared. False when the browser refuses to save them. They are read again on a reload.
export function restoreStores(saved: Record<string, string>) {
  try {
    for (const key of STORES) {
      if (key in saved) localStorage.setItem(key, saved[key])
      else localStorage.removeItem(key)
    }
    return true
  } catch {
    return false
  }
}

// Downloads the student's progress as a JSON file (Progress's menu, and the notice shown when it
// can't be saved in this browser).
export const downloadBackup = () =>
  download(
    `wall-street-prep-interview-progress-${dayKey(Date.now())}.json`,
    backupText(storesNow()),
    'application/json',
  )
