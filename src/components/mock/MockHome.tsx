import { ArrowRight, Search } from 'lucide-react'
import { useState } from 'react'
import { Breadcrumb } from '@/components/shared/Breadcrumb'
import { RolePicker } from '@/components/shared/RolePicker'
import { DIFFICULTIES, sourceQuestions } from '@/data/mock'
import { useProgress } from '@/data/progress'
import { openMockSetup } from '@/lib/coachMode'
import { useRole } from '@/lib/role'
import { suggestionsFor, type Suggestion } from './suggestions'

// Every interview for the role (/mock-interviews), reached from Sessions' "Browse all interviews":
// suggested ones from the student's record first, then the role's catalog, with a search.
export function MockHome() {
  const progress = useProgress()
  const role = useRole()
  const lists = { drills: progress.drills, starred: progress.starred }
  const all = suggestionsFor(role, (s) => sourceQuestions(s, role, lists).length, progress.drills)
  const [query, setQuery] = useState('')
  const shown = all.filter((item) =>
    `${item.title} ${item.detail}`.toLowerCase().includes(query.trim().toLowerCase()),
  )

  return (
    <div className="mx-auto max-w-[1024px] pt-3 pb-16">
      <Breadcrumb mode="mock" current="All interviews">
        <span className="ml-auto max-[600px]:hidden">
          <RolePicker />
        </span>
      </Breadcrumb>
      <div className="mt-4 flex flex-wrap items-center justify-between gap-3">
        <h1>All interviews</h1>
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
      </div>
      <div
        id="interview-suggestions"
        className="interview-suggestions enter-rise mt-6"
        data-browsing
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
    </div>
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
