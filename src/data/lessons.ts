import type { Icon } from '@phosphor-icons/react'

export type LessonStatus = 'not-started' | 'in-progress' | 'complete'

export type Lesson = {
  id: string
  title: string
  intro: string
  icon: Icon
  status: LessonStatus
}

export type Section = {
  id: string
  title: string
  color: string
  lessons: Lesson[]
}

// Each item: [title, intro, icon, status]. Ids are `${prefix}-${n}`, so prefixes must be unique.
export const lessons = (prefix: string, items: [string, string, Icon, LessonStatus?][]): Lesson[] =>
  items.map(([title, intro, icon, status = 'not-started'], i) => ({
    id: `${prefix}-${i + 1}`,
    title,
    intro,
    icon,
    status,
  }))
