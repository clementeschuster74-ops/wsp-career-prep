import type { Chapter } from '@/data/curriculum'
import { setName } from '@/data/drillOrder'
import type { Item, StageId } from '@/data/path'

// An item's name where it stands alone: a category's Core or Depth set by its set name ("Core
// Valuation"), anything else as it is.
export const itemName = (stage: StageId, x: Item) =>
  (stage === 'core' || stage === 'depth') && x.id !== 'depth:average'
    ? setName(x.title as Chapter, stage === 'core' ? 'always' : 'usually')
    : x.title
