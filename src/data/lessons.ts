// A lesson's icon by name: the icons are a file of their own (./lessonIcons), which only the pages
// that draw them load.
export type LessonIcon = keyof typeof import('./lessonIcons')

export type LessonStatus = 'not-started' | 'in-progress' | 'complete'

export type Lesson = {
  id: string
  title: string
  intro: string
  icon: LessonIcon
  status: LessonStatus
}

export type Section = {
  id: string
  title: string
  color: string
  lessons: Lesson[]
}

// Each item: [title, intro, icon, status]. Ids are `${prefix}-${n}`, so prefixes must be unique.
export const lessons = (
  prefix: string,
  items: [string, string, LessonIcon, LessonStatus?][],
): Lesson[] =>
  items.map(([title, intro, icon, status = 'not-started'], i) => ({
    id: `${prefix}-${i + 1}`,
    title,
    intro,
    icon,
    status,
  }))
