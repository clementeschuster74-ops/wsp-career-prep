import {
  BookOpenUserIcon,
  ChatsCircleIcon,
  StackIcon,
  TargetIcon,
  UserIcon,
  type Icon as PhosphorIcon,
} from '@phosphor-icons/react'
import type { Chapter } from '@/data/curriculum'
import { setName } from '@/data/drillOrder'
import type { Item, StageId } from '@/data/path'

// Each stage's icon (Phosphor duotone, as on Study's lesson cards): on Home's strip and on Path. Your
// Story is a plain person: a tick would read as "done".
export const STAGE_ICON: Record<StageId, PhosphorIcon> = {
  story: UserIcon,
  core: TargetIcon,
  depth: StackIcon,
  stories: BookOpenUserIcon,
  mocks: ChatsCircleIcon,
}

// An item's name where it stands alone: a category's Core or Depth set by its set name ("Core
// Valuation"), anything else as it is.
export const itemName = (stage: StageId, x: Item) =>
  (stage === 'core' || stage === 'depth') && x.id !== 'depth:average'
    ? setName(x.title as Chapter, stage === 'core' ? 'always' : 'usually')
    : x.title
