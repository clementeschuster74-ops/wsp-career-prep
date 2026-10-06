import { useEffect, useState } from 'react'
import type { useProgress } from '@/data/progress'

// Which study sessions teach the student's current weak spots (concepts missed across drills and
// mock interviews), by lesson id, with the concepts' titles. Worked out from the question data,
// which loads on demand so the Study Sessions page stays light; empty until it has.
export function useWeakLessons(progress: ReturnType<typeof useProgress>) {
  const [weak, setWeak] = useState<Record<string, string[]>>({})
  const { drills, sessions } = progress
  useEffect(() => {
    let live = true
    void import('@/data/focus').then(({ focusAreas }) => {
      const byLesson: Record<string, string[]> = {}
      for (const c of focusAreas(drills, {}, sessions).concepts) {
        const lesson = c.concept.lessons[0]
        if (lesson) (byLesson[lesson] ??= []).push(c.concept.title)
      }
      if (live) setWeak(byLesson)
    })
    return () => {
      live = false
    }
  }, [drills, sessions])
  return weak
}
