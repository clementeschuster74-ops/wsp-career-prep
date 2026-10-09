import { ArrowRight, Search } from 'lucide-react'
import { useState } from 'react'
import { StartRow, StartSection } from '@/components/coach/CoachStart'
import { average, DIFFICULTIES, outOf, sourceQuestions } from '@/data/mock'
import { mocksByDate, mockTitle, useProgress } from '@/data/progress'
import { openMockSetup } from '@/lib/coachMode'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { relativeDay } from '@/lib/utils'
import { suggestionsFor, type Suggestion } from './suggestions'

// Mock interview's start content, below the AI Coach composer: the interview in progress, the
// last one finished, and suggested interviews for the role (a good place to start, or all of them).
export function MockHome() {
  const progress = useProgress()
  const role = useRole()
  const lists = { drills: progress.drills, starred: progress.starred }
  const all = suggestionsFor(role, (s) => sourceQuestions(s, role, lists).length, progress.drills)
  const mocks = mocksByDate(progress).filter((m) => m.role === role)
  const ongoing = mocks.find((m) => !m.done)
  const last = mocks.find((m) => m.done)
  const lastAvg = last ? average(last.rounds.flatMap((r) => r.answers.map((a) => a.score))) : null
  const open = (id: string) => navigate(`${PAGE_PATH['mock-interviews']}/${id}`)
  const [browse, setBrowse] = useState(false)
  const [query, setQuery] = useState('')
  const shown = browse
    ? all.filter((item) =>
        `${item.title} ${item.detail}`.toLowerCase().includes(query.trim().toLowerCase()),
      )
    : all.slice(0, 2)

  return (
    <>
      {ongoing && (
        <StartSection title="Continue">
          <StartRow
            title={mockTitle(ongoing)}
            detail={`In progress · ${relativeDay(ongoing.updatedAt)} · your answers are saved`}
            onClick={() => open(ongoing.id)}
          />
        </StartSection>
      )}
      {last && (
        <StartSection title="Last interview">
          <StartRow
            title={mockTitle(last)}
            detail={`${lastAvg === null ? 'No scored answers' : `${outOf(lastAvg)} average`} · ${relativeDay(last.updatedAt)} · see feedback`}
            onClick={() => open(last.id)}
          />
        </StartSection>
      )}
      <StartSection
        title={browse ? 'All interviews' : 'A good place to start'}
        action={
          <button
            type="button"
            className="coach-start-link"
            aria-expanded={browse}
            aria-controls="interview-suggestions"
            onClick={() => {
              setBrowse(!browse)
              setQuery('')
            }}
          >
            {browse ? 'Show recommendations' : 'Browse all interviews'}
          </button>
        }
      >
        {browse && (
          <label className="interview-catalog-search">
            <Search size={16} strokeWidth={1.75} aria-hidden="true" />
            <input
              type="search"
              aria-label="Find an interview"
              placeholder="Find an interview"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
          </label>
        )}
        <div
          id="interview-suggestions"
          className="interview-suggestions"
          data-browsing={browse || undefined}
        >
          {shown.map((item) => (
            <SuggestionRow key={item.id} item={item} />
          ))}
          {!shown.length && (
            <p className="interview-no-results" role="status">
              No interviews match “{query}”. Try a topic or interview type.
            </p>
          )}
        </div>
      </StartSection>
    </>
  )
}

function SuggestionRow({ item }: { item: Suggestion }) {
  return (
    <button type="button" className="interview-suggestion" onClick={() => openMockSetup(item.id)}>
      <span className="interview-suggestion-copy">
        <span className="interview-suggestion-title">{item.title}</span>
        <span className="interview-suggestion-detail">{item.detail}</span>
        <span className="interview-suggestion-meta">
          {item.time} · {DIFFICULTIES[item.setup.difficulty].label}
        </span>
      </span>
      <ArrowRight size={17} aria-hidden="true" />
    </button>
  )
}
