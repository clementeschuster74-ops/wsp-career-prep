import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { test } from 'vitest'
// @ts-expect-error plain module of the Resume Builder
import * as crm from '../../../resume-builder/app/crm-state.mjs'

// Real outputs of resume-builder/app/crm-state.mjs for the native parity test
// (Apple/Tests/NetworkingTests.swift): day and link checks, CSV parsing, the import preview, the CSV
// export and the backup checks' messages. Never edit the JSON by hand:
//   npx vitest run --config Apple/scripts/goldens/crm.vitest.config.ts
const here = (name: string) => fileURLToPath(new URL(name, import.meta.url))
const attempt = <T>(run: () => T) => {
  try {
    return { ok: run() }
  } catch (error) {
    return { error: (error as Error).message }
  }
}

const stamp = '2026-01-02T03:04:05.000Z'
const row = (id: string, extra: object) => ({ id, createdAt: stamp, updatedAt: stamp, archived: false, ...extra })
const firm = (id: string, name: string, extra = {}) => row(id, { name, type: 'Private equity', website: '', notes: '', ...extra })
const contact = (id: string, name: string, extra = {}) =>
  row(id, { name, role: '', email: '', phone: '', linkedin: '', firmId: '', status: 'To contact', notes: '', jobId: '', resumeId: '', ...extra })
const base = {
  version: 1,
  revision: 3,
  firms: [firm('f1', 'Acme Capital')],
  contacts: [contact('c1', 'Ada Lovelace', { email: 'ada@acme.com', firmId: 'f1', role: 'VP' }), contact('c2', '=Eve', { notes: 'say "hi", ok' })],
  activities: [row('a1', { contactId: 'c1', kind: 'Call', date: '2026-02-03', note: 'Intro' })],
  tasks: [row('t1', { contactId: 'c1', title: 'Follow up', dueDate: '2026-03-04', completedAt: '' })],
}
const withChange = (change: (data: typeof base) => void) => {
  const data = structuredClone(base)
  change(data)
  return JSON.stringify(data)
}

test('crm goldens', () => {
  const csvCases = [
    'name,firm\r\nAda,Acme\r\nBob,"Big, Co"\r\n',
    '﻿name,email\n"A ""q"" B",a@b.co\n',
    'name,name\nA,B',
    'name\n"open',
    'name\nab"c',
    'name,firm\nA',
    'name\n',
    '',
  ]
  const previewCsv = 'Name,Company,Email,Status\nAda Lovelace,Acme Capital,ada@acme.com,\nNew Person,Newco,new@new.co,Replied\nNew Person,Newco,new@new.co,\nNo Email,Acme Capital,,Contacted\n'
  const parsed = crm.parseCsv(previewCsv)
  const mapping = { name: 0, firm: 1, role: -1, email: 2, phone: -1, linkedin: -1, status: 3, notes: -1 }
  const plan = crm.previewContacts(parsed, mapping, base)
  const names = (data: typeof base) => data.contacts.map((c) => [c.name, c.email, c.status, data.firms.find((f) => f.id === c.firmId)?.name ?? ''])
  writeFileSync(
    here('crm.json'),
    JSON.stringify(
      {
        days: ['2026-02-29', '2024-02-29', '1899-12-31', '2026-13-01', '2026-1-1', '9999-12-31'].map((day) => [day, crm.validDay(day)]),
        links: ['', 'https://a.com/x?y=1', 'http://a.com', 'ftp://a.com', 'https://u:p@a.com', 'a.com', 'https://a b.com', 'javascript:alert(1)'].map((link) => [link, attempt(() => crm.safeWebLink(link))]),
        csv: csvCases.map((raw) => [raw, attempt(() => crm.parseCsv(raw))]),
        base,
        preview: { csv: previewCsv, mapping, rows: plan.preview, added: plan.added, contacts: names(plan.candidate), firms: plan.candidate.firms.map((f: { name: string; type: string }) => [f.name, f.type]) },
        previewErrors: [
          [{ ...mapping, name: -1 }, attempt(() => crm.previewContacts(parsed, { ...mapping, name: -1 }, base))],
          [{ ...mapping, role: 0 }, attempt(() => crm.previewContacts(parsed, { ...mapping, role: 0 }, base))],
          [{ ...mapping, status: 1 }, attempt(() => crm.previewContacts(parsed, { ...mapping, status: 1 }, base))],
        ].map(([m, r]) => [m, (r as { error?: string }).error]),
        export: crm.contactsCsv(base),
        backups: [
          ['valid', JSON.stringify(base)],
          ['notJson', 'nope'],
          ['extraKey', withChange((d) => Object.assign(d, { extra: 1 }))],
          ['badStatus', withChange((d) => { d.contacts[0].status = 'Nope' })],
          ['badEmail', withChange((d) => { d.contacts[0].email = 'x' })],
          ['dupEmail', withChange((d) => { d.contacts[1].email = 'ADA@acme.com' })],
          ['missingFirm', withChange((d) => { d.contacts[0].firmId = 'zz' })],
          ['missingContact', withChange((d) => { d.tasks[0].contactId = 'zz' })],
          ['badDay', withChange((d) => { d.tasks[0].dueDate = '2026-02-30' })],
          ['badLink', withChange((d) => { d.firms[0].website = 'nope' })],
          ['dupId', withChange((d) => { d.contacts[1].id = 'c1' })],
          ['blankName', withChange((d) => { d.contacts[0].name = '  ' })],
          ['control', withChange((d) => { d.contacts[0].notes = 'a\u0001b' })],
          ['badStamp', withChange((d) => { d.contacts[0].createdAt = '2026-01-02' })],
          ['order', withChange((d) => { d.contacts[0].updatedAt = '2025-01-01T00:00:00.000Z' })],
          ['badActivity', withChange((d) => { d.activities[0].kind = 'Fax' })],
          ['version', withChange((d) => { d.version = 2 })],
        ].map(([name, raw]) => [name, (attempt(() => crm.parseBackup(raw)) as { error?: string }).error ?? null]),
      },
      null,
      1,
    ),
  )
})
