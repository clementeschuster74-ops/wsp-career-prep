import { syllabusFor } from './syllabus'

test('every syllabus concept has its title, including ones borrowed from another topic', () => {
  expect(syllabusFor('ind-dj-1').map((i) => i.title)).toContain('Valuing synergies')
  const lessons = ['ind-5', 'ev-b-3', 'lbo-pe-3', 'cm-d-1', 'val-dcf-5', 'fm-3s-1']
  for (const lesson of lessons)
    for (const item of syllabusFor(lesson)) expect(item.title, item.id).toBeTruthy()
})
