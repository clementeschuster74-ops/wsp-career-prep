import { currentGoals } from './goals'
import { currentRole } from './role'
import { currentProgress } from '@/data/progress'

// An AI request's body with the student model added (data/learner.ts), built from what's saved
// when the request leaves, so every reply can be tailored to the student. Loaded on demand: the
// model pulls in the readiness, path and concept data, which the first screen doesn't need. If it
// can't load or build, or takes longer than LEARNER_WAIT_MS (a stalled download), the request goes
// without it: the request's own deadline hasn't started yet, so this wait is the only bound.
export const LEARNER_WAIT_MS = 3000

export async function withLearner<T extends object>(body: T): Promise<T & { learner?: object }> {
  let timer: number | undefined
  try {
    const built = import('@/data/learner').then(({ learnerModel }) =>
      learnerModel(currentRole(), currentProgress(), currentGoals()),
    )
    const learner = await Promise.race([
      built,
      new Promise<undefined>((resolve) => {
        timer = window.setTimeout(resolve, LEARNER_WAIT_MS)
      }),
    ])
    return learner ? { ...body, learner } : body
  } catch {
    return body
  } finally {
    clearTimeout(timer)
  }
}
