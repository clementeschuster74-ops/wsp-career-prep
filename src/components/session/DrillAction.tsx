import type { Chapter } from '@/data/curriculum'
import { drillQuestions, drillUrl, tierStart } from '@/data/drillOrder'
import { useProgress } from '@/data/progress'
import { navigate } from '@/lib/router'
import { useRole } from '@/lib/role'
import { PAGE_PATH } from '@/lib/routes'
import { secondaryButton } from '../shared/buttons'

// A study session's "Drill N Questions": its topic's own questions as a sealed drill that returns
// to the session. Its own file so the question index it needs loads after the session opens.
export default function DrillAction({ chapter, lessonId }: { chapter: Chapter; lessonId: string }) {
  const role = useRole()
  const { drills } = useProgress()
  const prep = drillQuestions(role, chapter, lessonId)
  if (prep.length === 0) return null
  return (
    <button
      type="button"
      onClick={() =>
        navigate(
          drillUrl(
            chapter,
            lessonId,
            tierStart(prep, drills).number,
            `${PAGE_PATH.coaching}/${lessonId}`,
          ),
        )
      }
      className={secondaryButton}
    >
      Drill {prep.length}{' '}
      <span className="max-[430px]:sr-only">{prep.length === 1 ? 'Question' : 'Questions'}</span>
    </button>
  )
}
