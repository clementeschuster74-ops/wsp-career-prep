import { afterEach, expect, test } from 'vitest'
import { loadResumes, resumeSummary, resumeText, type Resume } from './resumes'

const KEY = 'ai-resume-builder:team-demo:v1'
afterEach(() => localStorage.removeItem(KEY))

test('a wrong-shape library reads as no resumes, and bad parts are skipped', async () => {
  localStorage.setItem(KEY, JSON.stringify({ resumes: 'nope' }))
  expect(await loadResumes()).toEqual([])
  const odd = { id: 'a', title: 'Mine', sections: [null, { type: 'education', entries: 'x' }] }
  localStorage.setItem(KEY, JSON.stringify({ resumes: [odd, { id: 1 }, null] }))
  const [resume, ...rest] = (await loadResumes())!
  expect(rest).toEqual([])
  expect(resumeSummary(resume)).toBe('')
  expect(resumeText(resume)).toBe('')
})

test("the resume's text leaves out the contact entry", () => {
  const resume: Resume = {
    id: 'r',
    title: 'R',
    sections: [
      {
        type: 'personal',
        entries: [{ type: 'personal', name: 'Ada Lovelace', email: 'ada@example.com' }],
      },
      { type: 'education', title: 'Education', entries: [{ organization: 'Some University' }] },
    ],
  }
  expect(resumeText(resume)).toBe('Education\nSome University')
})
