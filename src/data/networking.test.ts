import { contactsByFirm, talkedTo } from './networking'

const at = '2026-10-01T00:00:00.000Z'
const row = { createdAt: at, updatedAt: at, archived: false }

test("each firm's Networking contacts, matched by name, most recent first", () => {
  const byFirm = contactsByFirm({
    version: 1,
    revision: 3,
    firms: [
      { ...row, id: 'f1', name: 'JP Morgan', type: 'Investment banking', website: '', notes: '' },
      {
        ...row,
        id: 'f2',
        name: 'Lazard',
        type: 'Investment banking',
        website: '',
        notes: '',
        archived: true,
      },
    ],
    contacts: [
      { ...row, id: 'c1', name: 'Alex Kim', role: 'Analyst', firmId: 'f1', status: 'Replied' },
      { ...row, id: 'c2', name: 'Sam Lee', role: '', firmId: 'f1', status: 'To contact' },
      { ...row, id: 'c3', name: 'Old Contact', firmId: 'f1', status: 'Contacted', archived: true },
      { ...row, id: 'c4', name: 'At an archived firm', firmId: 'f2', status: 'Contacted' },
      { ...row, id: 'c5', name: '', firmId: 'f1', status: 'Contacted' },
      null,
    ],
    activities: [
      { ...row, id: 'a1', contactId: 'c2', kind: 'Email', date: '2026-10-20', note: 'x' },
      { ...row, id: 'a2', contactId: 'c1', kind: 'Call', date: '2026-10-02', note: 'x' },
      { ...row, id: 'a3', contactId: 'c1', kind: 'Note', date: 'soon', note: 'x' },
    ],
  })
  // "JP Morgan" in Networking is the tracker's "J.P. Morgan"
  expect([...byFirm.keys()]).toEqual(['jpmorgan'])
  const people = byFirm.get('jpmorgan')!
  expect(people).toEqual([
    { name: 'Sam Lee', role: '', status: 'To contact', last: '2026-10-20' },
    { name: 'Alex Kim', role: 'Analyst', status: 'Replied', last: '2026-10-02' },
  ])
  expect(people.filter(talkedTo).map((p) => p.name)).toEqual(['Alex Kim'])
  expect(contactsByFirm('not an object').size).toBe(0)
})
