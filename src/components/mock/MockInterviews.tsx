import { useState } from 'react'
import { SOURCES, type Source } from '@/data/mock'
import { LIMITS, type MockList } from '@/data/progress'
import { questionByNumber } from '@/data/questionIndex'
import { openMockSetup } from '@/lib/coachMode'
import { historyState, useLocation } from '@/lib/router'
import { subpath } from '@/lib/routes'
import { InterviewRunner } from './InterviewRunner'
import { MockCoordinator } from './MockCoordinator'

// A mock interview's pages, started from the AI Coach start screen in Mock interview: the
// interview coordinator (/mock-interviews/new, with ?start=<suggestion> for a suggestion, ?q=<question
// numbers>&name=<what to call them> for a fixed list (see mockListUrl), or the student's first
// message and a request for voice on the history entry), a full-screen chat that sets the interview
// up and then runs it (/mock-interviews/<id>). A bare /mock-interviews opens that start screen (App).

const NEW = 'new'
// The fixed list a link names: the questions it knows, once each. None of them is no list.
function listOf(params: URLSearchParams): MockList | undefined {
  const numbers = [...new Set((params.get('q') ?? '').split(','))].filter((n) =>
    questionByNumber(n),
  )
  const name = (params.get('name') ?? '').trim().slice(0, LIMITS.name)
  return numbers.length ? { name: name || 'Your questions', numbers } : undefined
}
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
        key={`${start}:${params.get('q')}:${params.get('name')}:${retained.message}`}
        start={start}
        list={listOf(params)}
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
