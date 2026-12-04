import { useSyncExternalStore } from 'react'

// The lesson icons (data/lessonIcons) are a file of their own, which only the pages that draw them
// load: the study library and the Coach's start. It is usually here already (App asks for it
// ahead, lib/landing with the app's files on the library's address). Until it is, an icon's place
// is kept empty, and every icon on screen is drawn the moment the file arrives. A failed request
// leaves the places empty; the next icon to appear asks again, as lib/wording does.
let icons: typeof import('@/data/lessonIcons') | undefined
let loading: Promise<void> | undefined
const onScreen = new Set<() => void>()
export const loadLessonIcons = () =>
  (loading ??= import('@/data/lessonIcons').then(
    (m) => {
      icons = m
      onScreen.forEach((redraw) => redraw())
    },
    () => {
      loading = undefined
    },
  ))
const subscribe = (redraw: () => void) => {
  onScreen.add(redraw)
  if (!icons) void loadLessonIcons()
  return () => void onScreen.delete(redraw)
}

// The icons by name, once their file is here.
export const useLessonIcons = () => useSyncExternalStore(subscribe, () => icons)
