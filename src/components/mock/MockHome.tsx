import { ArrowRight, Minus, Plus, Search } from 'lucide-react'
import { useState } from 'react'
import { DIFFICULTIES, sourceQuestions } from '@/data/mock'
import { mocksByDate, mockTitle, useProgress } from '@/data/progress'
import { useRole } from '@/lib/role'
import { navigate } from '@/lib/router'
import { PAGE_PATH } from '@/lib/routes'
import { RolePicker } from '@/components/shared/RolePicker'
import { suggestionsFor, type Suggestion } from './suggestions'

const coordinate = (start?: string) =>
  navigate(`${PAGE_PATH['mock-interviews']}/new${start ? `?start=${start}` : ''}`)

export function MockHome() {
  const progress = useProgress()
  const role = useRole()
  const lists = { drills: progress.drills, starred: progress.starred }
  const all = suggestionsFor(role, (s) => sourceQuestions(s, role, lists).length, progress.drills)
  const ongoing = mocksByDate(progress).find((m) => !m.done && m.role === role)
  const [browse, setBrowse] = useState(false)
  const [query, setQuery] = useState('')
  const shown = browse
    ? all.filter((item) =>
        `${item.title} ${item.detail}`.toLowerCase().includes(query.trim().toLowerCase()),
      )
    : all.slice(0, 2)

  return (
    <div className="interview-home">
      <div className="interview-context">
        <RolePicker />
      </div>
      <section className="interview-welcome" aria-labelledby="interview-welcome-title">
        <h2 id="interview-welcome-title">
          {ongoing ? 'Pick up where you left off.' : 'Practice for the real conversation.'}
        </h2>
        <p>
          {ongoing
            ? `${mockTitle(ongoing)}. Your answers and progress are saved.`
            : 'Work through a realistic mock. Get focused feedback when you finish.'}
        </p>
        <div className="interview-start-actions">
          <button
            type="button"
            className="interview-primary"
            onClick={() =>
              ongoing ? navigate(`${PAGE_PATH['mock-interviews']}/${ongoing.id}`) : coordinate()
            }
          >
            {ongoing ? 'Continue interview' : 'Start a Mock Interview'}
            <ArrowRight size={17} aria-hidden="true" />
          </button>
          {ongoing && (
            <button type="button" className="interview-secondary" onClick={() => coordinate()}>
              Start a new mock
            </button>
          )}
        </div>
      </section>

      <section
        aria-label={browse ? 'All interviews' : 'Recommended for You'}
        className="interview-options"
      >
        <div className="interview-options-heading">
          <h3>{browse ? 'All interviews' : 'A good place to start'}</h3>
          <button
            type="button"
            aria-expanded={browse}
            aria-controls="interview-suggestions"
            onClick={() => {
              setBrowse(!browse)
              setQuery('')
            }}
          >
            {browse ? 'Show recommendations' : 'Browse all interviews'}
            {browse ? (
              <Minus size={15} aria-hidden="true" />
            ) : (
              <Plus size={15} aria-hidden="true" />
            )}
          </button>
        </div>
        {browse && (
          <label className="interview-catalog-search">
            <Search size={16} aria-hidden="true" />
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
      </section>
    </div>
  )
}

function SuggestionRow({ item }: { item: Suggestion }) {
  return (
    <button type="button" className="interview-suggestion" onClick={() => coordinate(item.id)}>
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
