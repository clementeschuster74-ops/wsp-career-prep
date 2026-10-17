import { currentGoals } from './goals'
import { currentRole } from './role'
import { currentProgress } from '@/data/progress'

// An AI request's body with the student model added (data/learner.ts), built from what's saved
// when the request leaves, so every reply can be tailored to the student. Loaded on demand: the
// model pulls in the readiness, path and concept data, which the first screen doesn't need. If it
// can't load or build, the request goes without it.
export async function withLearner<T extends object>(body: T): Promise<T & { learner?: object }> {
  try {
    const { learnerModel } = await import('@/data/learner')
    return { ...body, learner: learnerModel(currentRole(), currentProgress(), currentGoals()) }
  } catch {
    return body
  }
}
