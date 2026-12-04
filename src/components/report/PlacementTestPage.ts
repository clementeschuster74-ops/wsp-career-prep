import { lazyPage } from '@/lib/lazyPage'

// The placement test scores answers, so it brings every question's key points with it (data/rubrics).
// It is a page of its own, so Home doesn't wait for them.
export const PlacementTest = lazyPage(() => import('./PlacementTest').then((m) => m.PlacementTest))
