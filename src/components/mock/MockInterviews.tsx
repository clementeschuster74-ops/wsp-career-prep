import { useState } from 'react'
import { SOURCES, type Source } from '@/data/mock'
import { navigate, useLocation } from '@/lib/router'
import { PAGE_PATH, subpath } from '@/lib/routes'
import { InterviewRunner } from './InterviewRunner'
import { MockCoordinator } from './MockCoordinator'
import { MockHome } from './MockHome'

// Mock Interviews: a button to start one and suggested interviews for the role. Either opens the
// interview coordinator (/mock-interviews/new, with ?start=<suggestion> for a suggestion), a
// full-screen chat that sets the interview up and then runs it (/mock-interviews/<id>).

const NEW = 'new'
const coordinate = (start?: string) =>
  navigate(`${PAGE_PATH['mock-interviews']}/${NEW}${start ? `?start=${start}` : ''}`)

export function MockInterviews({ active = true }: { active?: boolean }) {
  const location = useLocation()
  // Chat uses another URL, but the retained mock must keep its own route and state.
  const [retained, setRetained] = useState(location)
  if (
    active &&
    (location.path !== retained.path || location.params.toString() !== retained.params.toString())
  )
    setRetained(location)
  const { path, params } = active ? location : retained
  const openId = subpath(path, 'mock-interviews')
  const back = () => navigate(PAGE_PATH['mock-interviews'])
  if (openId === NEW) {
    const start = params.get('start')
    return <MockCoordinator key={start ?? ''} start={start} active={active} />
  }
  if (openId)
    return <InterviewRunner active={active} id={openId} onExit={back} onNew={() => coordinate()} />
  // Old links (?source=needs-work) open the coordinator on that list.
  const source = params.get('source') as Source | null
  if (source && SOURCES[source])
    return <MockCoordinator key={source} start={source} active={active} />
  return <MockHome />
}
