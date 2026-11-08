// The student's resumes from Resume Builder, for attaching to a Coach message. The Builder runs on
// this origin and keeps its library in localStorage (resume-builder/app/state.mjs, STORAGE_KEY);
// until it's first opened there is none, so the library it would start with comes from its
// bootstrap, as the Builder itself loads it.
const STORAGE_KEY = 'ai-resume-builder:team-demo:v1'

type Part = Partial<
  Record<
    | 'type'
    | 'title'
    | 'text'
    | 'name'
    | 'address'
    | 'phone'
    | 'email'
    | 'website'
    | 'organization'
    | 'location'
    | 'date'
    | 'degree'
    | 'gpa'
    | 'role'
    | 'label'
    | 'value',
    string
  >
> & { hidden?: boolean; level?: number; entries?: Part[]; details?: Part[]; bullets?: Part[] }
export type Resume = { id: string; title: string; sections: Part[] }

// Every resume in the Builder's library, the student's own before its examples; null when Resume
// Builder can't be reached.
export async function loadResumes(): Promise<Resume[] | null> {
  let library: { resumes?: Resume[] } | undefined
  try {
    const saved = localStorage.getItem(STORAGE_KEY)
    if (saved) library = JSON.parse(saved)
  } catch {
    // Unreadable here: the Builder's own starting library still is.
  }
  if (!library) {
    try {
      const response = await fetch('/api/bootstrap', {
        headers: { accept: 'application/json' },
        signal: AbortSignal.timeout(15_000),
      })
      if (!response.ok) return null
      library = (await response.json()).initialLibrary
    } catch {
      return null
    }
  }
  const all = library?.resumes ?? []
  return [...all.filter((r) => !isExample(r)), ...all.filter(isExample)]
}

// The Builder's starting resumes, which it badges "Example".
export const isExample = (resume: Resume) => resume.id.startsWith('demo-')

// What tells one resume from another in a list: the school and the latest firm.
export function resumeSummary(resume: Resume) {
  const first = (type: string) =>
    resume.sections
      .find((section) => section.type === type && !section.hidden)
      ?.entries?.find((entry) => !entry.hidden)?.organization
  return [first('education'), first('experience')].filter(Boolean).join(' · ')
}

// The resume as the page shows it, in plain text: contact lines, then each section's entries,
// details and bullets (hidden parts left out).
export function resumeText(resume: Resume) {
  const shown = (parts: Part[] = []) => parts.filter((part) => !part.hidden)
  const join = (...values: (string | undefined)[]) => values.filter(Boolean).join(' | ')
  const labeled = (part: Part) =>
    part.label && part.value ? `${part.label}: ${part.value}` : part.value || part.label
  const bullets = (parts?: Part[]): (string | undefined)[] =>
    shown(parts).flatMap((part) =>
      part.type === 'transaction'
        ? [part.title, ...bullets(part.bullets)]
        : [part.text && `${part.level ? '    ' : ''}- ${part.text}`],
    )
  return shown(resume.sections)
    .map((section) =>
      [
        section.type !== 'personal' && section.title,
        ...shown(section.entries).flatMap((entry) =>
          entry.type === 'personal'
            ? [entry.name, join(entry.address, entry.phone, entry.email, entry.website)]
            : entry.type === 'labeled'
              ? [labeled(entry)]
              : entry.type === 'transaction'
                ? [entry.title, ...bullets(entry.bullets)]
                : [
                    join(entry.organization, entry.location, entry.date),
                    join(entry.degree ?? entry.role, entry.gpa && `GPA ${entry.gpa}`),
                    ...shown(entry.details).map(labeled),
                    ...bullets(entry.bullets),
                  ],
        ),
      ]
        .filter((line) => typeof line === 'string' && line.trim())
        .join('\n'),
    )
    .filter(Boolean)
    .join('\n\n')
}
