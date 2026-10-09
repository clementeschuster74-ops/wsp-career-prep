import { useState } from 'react'
import { SOURCES, type Source } from '@/data/mock'
import { openMockSetup } from '@/lib/coachMode'
import { historyState, useLocation } from '@/lib/router'
import { subpath } from '@/lib/routes'
import { InterviewRunner } from './InterviewRunner'
import { MockCoordinator } from './MockCoordinator'

// A mock interview's pages, started from the AI Coach start screen in Mock interview: the
// interview coordinator (/mock-interviews/new, with ?start=<suggestion> for a suggestion, or the
// student's first message and a request for voice on the history entry), a full-screen chat that
// sets the interview up and then runs it (/mock-interviews/<id>). A bare /mock-interviews opens
// that start screen (App).

const NEW = 'new'
const handOff = () => ({
  message: historyState()?.message as string | undefined,
  voice: historyState()?.voice === true,
})

export function MockInterviews({ active = true }: { active?: boolean }) {
  const location = useLocation()
  // Chat uses another URL, but the retained mock must keep its own route, state and message.
  const [retained, setRetained] = useState(() => ({ location, ...handOff() }))
  const now = handOff()
  if (
    active &&
    (location.path !== retained.location.path ||
      location.params.toString() !== retained.location.params.toString() ||
      now.message !== retained.message ||
      now.voice !== retained.voice)
  )
    setRetained({ location, ...now })
  const { path, params } = retained.location
  const openId = subpath(path, 'mock-interviews')
  if (openId === NEW) {
    const start = params.get('start')
    return (
      <MockCoordinator
        key={`${start}:${retained.message}`}
        start={start}
        message={retained.message}
        voice={retained.voice}
        active={active}
      />
    )
  }
  if (openId) return <InterviewRunner active={active} id={openId} onNew={() => openMockSetup()} />
  // Old links (?source=needs-work) open the coordinator on that list.
  const source = params.get('source') as Source | null
  if (source && SOURCES[source])
    return <MockCoordinator key={source} start={source} active={active} />
  return null
}
