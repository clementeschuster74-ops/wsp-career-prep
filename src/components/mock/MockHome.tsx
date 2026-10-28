import { ArrowRight, Clock, Search, Trophy } from 'lucide-react'
import { useState } from 'react'
import { Breadcrumb } from '@/components/shared/Breadcrumb'
import { ScoreDot } from '@/components/questions/MetaIcons'
import { RolePicker } from '@/components/shared/RolePicker'
import { mockKindOfSetup, mockProgress } from '@/data/behavioral'
import { average, FORMATS, sourceQuestions } from '@/data/mock'
import { mocksByDate, useProgress, type Progress } from '@/data/progress'
import { bandLabel, bandOf } from '@/data/questionMeta'
import { openMockSetup } from '@/lib/coachMode'
import type { Role } from '@/data/curriculum'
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
      <Breadcrumb mode="mock">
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
          <SuggestionRow key={item.id} item={item} result={resultOf(item, role, progress)} />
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

// How a card last went (the band of its latest finished interview's average, none until tried),
// and, for the three kinds that count toward Ready, where that kind's pass stands.
function resultOf(item: Suggestion, role: Role, progress: Progress) {
  const last = mocksByDate(progress)
    .filter((m) => m.done && m.setup.from === item.id)
    .map((m) => average(m.rounds.flatMap((r) => r.answers.map((a) => a.score))))
    .find((avg) => avg !== null)
  const kind = mockKindOfSetup(item.setup)
  return { last, pass: kind ? mockProgress(role, progress, kind) : null }
}

// A card is its title and its length with a clock, then icons for how it last went (a band dot,
// once tried) and whether its pass is earned (a trophy, green when passed); the words are for
// screen readers.
function SuggestionRow({
  item,
  result,
}: {
  item: Suggestion
  result: ReturnType<typeof resultOf>
}) {
  const { format } = item.setup
  const { last, pass } = result
  return (
    <button type="button" className="interview-suggestion" onClick={() => openMockSetup(item.id)}>
      <span className="interview-suggestion-copy">
        <span className="interview-suggestion-title">{item.title}</span>
        <span className="interview-suggestion-meta">
          <span className="flex items-center gap-1.5">
            <Clock size={14} strokeWidth={2} aria-hidden="true" />
            {item.time}
            {format &&
              ` · ${FORMATS[format].script.length} ${FORMATS[format].script.length === 1 ? 'question' : 'questions'}`}
          </span>
          {last !== undefined && (
            <span className="flex">
              <ScoreDot band={bandOf(last)} />
              <span className="sr-only">, last: {bandLabel(last)}</span>
            </span>
          )}
          {pass && (
            <span className="flex">
              <Trophy
                size={14}
                strokeWidth={2}
                aria-hidden="true"
                className={pass.passed ? 'text-progress' : 'text-icon-muted'}
              />
              <span className="sr-only">{pass.passed ? ', passed' : `, pass: ${pass.detail}`}</span>
            </span>
          )}
        </span>
      </span>
      <ArrowRight size={17} aria-hidden="true" />
    </button>
  )
}
