import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test, vi } from 'vitest'
import { resumeText, type Resume } from '@/lib/resumes'
import { ResumePopover } from './ResumePicker'

const resume = (id: string, title: string, firm: string): Resume => ({
  id,
  title,
  sections: [
    {
      type: 'personal',
      title: 'Personal',
      entries: [{ type: 'personal', name: 'Avery Lin', email: 'avery@example.com' }],
    },
    {
      type: 'education',
      title: 'Education',
      entries: [{ type: 'education', organization: 'Halbrook University', degree: 'BS Finance' }],
    },
    {
      type: 'experience',
      title: 'Experience',
      entries: [
        {
          type: 'experience',
          organization: firm,
          role: 'Summer Analyst',
          bullets: [
            { type: 'bullet', text: 'Built a DCF' },
            { type: 'bullet', text: 'Hidden line', hidden: true },
          ],
        },
      ],
    },
  ],
})

test('Attach your resume lists the library, own resumes first, and hands back the pick', async () => {
  localStorage.setItem(
    'ai-resume-builder:team-demo:v1',
    JSON.stringify({
      resumes: [
        resume('demo-01', 'Mei Tanaka — Example', 'Kessler & Wray'),
        resume('r1', 'Banking', 'Harrowgate Partners'),
      ],
    }),
  )
  const onClose = vi.fn()
  const user = userEvent.setup()
  render(
    <div>
      <ResumePopover onClose={onClose} />
    </div>,
  )
  expect(await screen.findByRole('status')).toHaveTextContent('2 resumes in Resume Builder')
  const rows = screen.getAllByRole('button', { name: /—|Banking/ })
  expect(rows.map((row) => row.textContent)).toEqual([
    'BankingHalbrook University · Harrowgate Partners',
    'Mei Tanaka — ExampleHalbrook University · Kessler & WrayExample',
  ])
  await user.click(rows[0])
  await vi.waitFor(() =>
    expect(onClose).toHaveBeenCalledWith(expect.objectContaining({ id: 'r1' })),
  )
  localStorage.clear()
})

test('Attach your resume says so when Resume Builder is not reachable', async () => {
  vi.stubGlobal('fetch', async () => {
    throw new TypeError('Failed to fetch')
  })
  render(
    <div>
      <ResumePopover onClose={() => {}} />
    </div>,
  )
  expect(await screen.findByRole('status')).toHaveTextContent("Resume Builder isn't connected")
  vi.unstubAllGlobals()
})

test('A resume goes to the Coach as its text, hidden parts left out', () => {
  const text = resumeText(resume('r1', 'Banking', 'Harrowgate Partners'))
  expect(text).toBe(
    'Avery Lin\navery@example.com\n\nEducation\nHalbrook University\nBS Finance\n\nExperience\nHarrowgate Partners\nSummer Analyst\n- Built a DCF',
  )
  // A label with no value yet is kept as is, never left as "Skills:"
  const skills: Resume = {
    id: 's',
    title: 'Skills',
    sections: [
      {
        type: 'skills',
        title: 'Skills',
        entries: [
          { type: 'labeled', label: 'Languages' },
          { type: 'labeled', label: 'Software', value: 'Excel' },
        ],
      },
    ],
  }
  expect(resumeText(skills)).toBe('Skills\nLanguages\nSoftware: Excel')
})
