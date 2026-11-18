import { FileText, X } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { isExample, loadResumes, resumeSummary, type Resume } from '@/lib/resumes'
import { normalize } from '@/lib/utils'
import { ComposerPanel } from '../session/QuestionPicker'
import { ListSearch } from '../shared/ListSearch'

// Attach your resume: Resume Builder's library in the composer's picker panel, each resume shown
// by its title, school and latest firm (examples badged as the Builder badges them), with a search
// once there are many. `onClose` gets the resume picked, after the panel's exit.
export function ResumePopover({ onClose }: { onClose: (picked?: Resume) => void }) {
  const picked = useRef<Resume>(undefined)
  const [resumes, setResumes] = useState<Resume[] | null | undefined>(undefined)
  const [query, setQuery] = useState('')
  useEffect(() => {
    // A failure reads as Resume Builder not connected, never as loading forever.
    loadResumes().then(setResumes, () => setResumes(null))
  }, [])
  const q = normalize(query.trim())
  const found = (resumes ?? []).filter(
    (r) => !q || normalize(`${r.title} ${resumeSummary(r)}`).includes(q),
  )
  return (
    <ComposerPanel title="Attach your resume" onClose={() => onClose(picked.current)}>
      <div className="flex items-start gap-4 px-6 pt-5 pb-3 max-[700px]:px-4">
        <h2 className="min-w-0 flex-1 text-[18px] leading-6 font-semibold tracking-[-0.015em] text-ink-strong">
          Attach your resume
        </h2>
        <button
          type="button"
          aria-label="Close"
          data-close
          className="-mt-2 -mr-2 flex size-11 shrink-0 items-center justify-center rounded-lg text-icon-muted transition-colors hover:bg-row hover:text-ink-strong"
        >
          <X className="size-4" strokeWidth={2} aria-hidden="true" />
        </button>
      </div>
      {resumes && resumes.length > 6 && (
        <div className="flex px-6 pb-3 max-[700px]:px-4 [&>label]:w-full">
          <ListSearch value={query} onChange={setQuery} label="Search resumes" />
        </div>
      )}
      <p
        className="border-b border-card-border px-6 pb-2 text-[13px] text-card-body max-[700px]:px-4"
        role="status"
      >
        {resumes === undefined
          ? 'Loading your resumes…'
          : resumes === null
            ? "Resume Builder isn't connected. Try again in a moment."
            : resumes.length === 0
              ? 'No resumes yet. Make one in Resume Builder first.'
              : q
                ? `${found.length} ${found.length === 1 ? 'match' : 'matches'}`
                : `${resumes.length} ${resumes.length === 1 ? 'resume' : 'resumes'} in Resume Builder`}
      </p>
      {/* Rows fade out at the bottom edge rather than being cut off there */}
      <ul className="min-h-0 flex-1 overflow-y-auto mask-b-from-[calc(100%-24px)] px-3 pt-2 pb-6 max-[700px]:px-1">
        {found.map((resume) => {
          const summary = resumeSummary(resume)
          return (
            <li key={resume.id}>
              <button
                type="button"
                data-close
                onClick={() => (picked.current = resume)}
                className="flex min-h-11 w-full items-start gap-3 rounded-lg px-3 py-2.5 text-left hover:bg-row"
              >
                <FileText
                  aria-hidden="true"
                  className="mt-0.5 size-5 shrink-0 text-brand"
                  strokeWidth={1.75}
                />
                <span className="flex min-w-0 flex-1 flex-col gap-0.5">
                  <span className="text-[14px] leading-[1.45] font-medium text-ink-strong">
                    {resume.title || 'Resume'}
                  </span>
                  {summary && <span className="text-[13px] text-muted">{summary}</span>}
                </span>
                {isExample(resume) && (
                  <span className="shrink-0 rounded-full border border-card-border px-2 py-0.5 text-[12px] text-muted">
                    Example
                  </span>
                )}
              </button>
            </li>
          )
        })}
        {q && found.length === 0 && (
          <li className="px-3 py-6 text-center text-[13px] text-card-body">
            No resumes match “{query.trim()}”.
          </li>
        )}
      </ul>
    </ComposerPanel>
  )
}
