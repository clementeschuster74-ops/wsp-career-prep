export const CRM_KEY = 'wsp-recruiting-crm:v1';
export const CRM_LIMIT_BYTES = 5 * 1024 * 1024;
export const CONTACT_STATUSES = ['To contact', 'Contacted', 'Replied', 'Meeting scheduled', 'Keep in touch'];
export const FIRM_TYPES = ['Investment banking', 'Private equity', 'Asset management', 'Other'];
export const ACTIVITY_TYPES = ['Email', 'LinkedIn', 'Call', 'Meeting', 'Note'];
const limits = { firms: 500, contacts: 1000, activities: 10000, tasks: 5000 };
const fields = {
  firms: ['name', 'type', 'website', 'notes'],
  contacts: ['name', 'role', 'email', 'phone', 'linkedin', 'firmId', 'status', 'notes', 'jobId', 'resumeId'],
  activities: ['contactId', 'kind', 'date', 'note'],
  tasks: ['contactId', 'title', 'dueDate', 'completedAt'],
};
const meta = ['id', 'createdAt', 'updatedAt', 'archived'];
const size = value => new TextEncoder().encode(value).length;
const fail = message => { throw new Error(message); };
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const exactKeys = (value, keys) => object(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
const stamp = value => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) && Number.isFinite(Date.parse(value)) && new Date(value).toISOString() === value;
const text = (value, maximum, required = false) => typeof value === 'string' && value.length <= maximum && (!required || value.trim()) && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/u.test(value);

export function localDay(date = new Date()) {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
}

export function validDay(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const date = new Date(`${value}T12:00:00Z`);
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value && value >= '1900-01-01' && value <= '9999-12-31';
}

export function safeWebLink(value) {
  if (!value) return '';
  try {
    const url = new URL(value);
    if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password || value.length > 2000 || /\s/.test(value)) throw new Error();
    return url.href;
  } catch { return fail('Enter a complete http:// or https:// link without a username or password.'); }
}

export function emptyCrm() { return { version: 1, revision: 0, firms: [], contacts: [], activities: [], tasks: [] }; }

export function validateCrm(data) {
  if (!exactKeys(data, ['version', 'revision', ...Object.keys(fields)]) || data.version !== 1 || !Number.isSafeInteger(data.revision) || data.revision < 0) fail('This CRM backup has an unsupported or invalid format.');
  const allIds = new Set();
  for (const [kind, names] of Object.entries(fields)) {
    if (!Array.isArray(data[kind]) || data[kind].length > limits[kind]) fail(`CRM supports up to ${limits[kind]} ${kind}. Archive data in a backup before reducing its size.`);
    for (const row of data[kind]) {
      const keys = [...meta, ...names, ...(kind === 'activities' && object(row) && Object.hasOwn(row, 'gmail') ? ['gmail'] : [])];
      if (!exactKeys(row, keys) || !text(row.id, 100, true) || allIds.has(row.id) || !stamp(row.createdAt) || !stamp(row.updatedAt) || row.updatedAt < row.createdAt || typeof row.archived !== 'boolean') fail(`Invalid ${kind} record. The stored data has been kept.`);
      allIds.add(row.id);
      for (const name of names) {
        const cap = ['notes', 'note'].includes(name) ? 10000 : ['website', 'linkedin'].includes(name) ? 2000 : ['name', 'role', 'title'].includes(name) ? 200 : 320;
        if (!text(row[name], cap, ['name', 'title', 'contactId', 'note'].includes(name))) fail(`Enter a valid ${name} of up to ${cap} characters.`);
      }
      if (kind === 'firms') {
        if (!FIRM_TYPES.includes(row.type)) fail('Choose a supported firm type.');
        safeWebLink(row.website);
      }
      if (kind === 'contacts') {
        if (!CONTACT_STATUSES.includes(row.status)) fail('Choose a supported relationship status.');
        if (row.email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(row.email)) fail('Enter a complete email address.');
        safeWebLink(row.linkedin);
      }
      if (kind === 'activities' && (!ACTIVITY_TYPES.includes(row.kind) || !validDay(row.date))) fail('Choose an activity type and a valid calendar date.');
      if (kind === 'activities' && row.gmail !== undefined) {
        if (!exactKeys(row.gmail, ['account', 'messageId', 'threadId']) || !text(row.gmail.account, 320, true)
          || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(row.gmail.account)
          || ![row.gmail.messageId, row.gmail.threadId].every(id => typeof id === 'string' && /^[a-f0-9]{1,100}$/i.test(id))) fail('Invalid Gmail source in the activity history.');
      }
      if (kind === 'tasks' && (!validDay(row.dueDate) || (row.completedAt !== '' && !stamp(row.completedAt)))) fail('Choose a valid follow-up date.');
    }
  }
  const firms = new Set(data.firms.map(row => row.id)), contacts = new Set(data.contacts.map(row => row.id));
  const emails = new Set();
  for (const row of data.contacts) {
    if (row.firmId && !firms.has(row.firmId)) fail('The linked firm is missing. Select an existing firm.');
    const email = row.email.toLowerCase();
    if (email && emails.has(email)) fail('A contact already uses this email address, including archived contacts. Open that contact instead.');
    if (email) emails.add(email);
  }
  for (const kind of ['activities', 'tasks']) for (const row of data[kind]) if (!contacts.has(row.contactId)) fail('The linked contact is missing. Select an existing contact.');
  const gmailIds = data.activities.filter(row => row.gmail).map(row => `${row.contactId}:${row.gmail.account.toLowerCase()}:${row.gmail.messageId}`);
  if (new Set(gmailIds).size !== gmailIds.length) fail('The backup contains duplicate Gmail history for a contact.');
  if (size(JSON.stringify(data)) > CRM_LIMIT_BYTES) fail('CRM data exceeds the 5 MB limit. Export a backup before reducing its size.');
  return data;
}

export function parseBackup(raw) {
  if (typeof raw !== 'string' || size(raw) > CRM_LIMIT_BYTES) fail('Choose a CRM JSON backup smaller than 5 MB.');
  let data;
  try { data = JSON.parse(raw); } catch { fail('This file is not valid JSON. Your current CRM has been kept.'); }
  return validateCrm(data);
}

function makeRow(kind, value, existing) {
  const time = new Date().toISOString();
  const defaults = kind === 'contacts' ? { status: CONTACT_STATUSES[0] } : kind === 'firms' ? { type: FIRM_TYPES[0] } : {};
  return {
    id: existing?.id || crypto.randomUUID(), createdAt: existing?.createdAt || time, updatedAt: time,
    archived: existing?.archived || false,
    ...Object.fromEntries(fields[kind].map(name => [name, typeof value[name] === 'string' ? value[name].trim() : defaults[name] || ''])),
    ...(existing?.gmail ? { gmail: existing.gmail } : {}),
  };
}

export class CrmStore {
  constructor(storage, locks = globalThis.navigator?.locks) {
    this.storage = storage; this.locks = locks; this.data = emptyCrm(); this.raw = null; this.error = '';
    this.reload();
  }
  reload() {
    try {
      const raw = this.storage.getItem(CRM_KEY);
      const data = raw === null ? emptyCrm() : parseBackup(raw);
      this.data = data; this.raw = raw; this.error = '';
    } catch (error) { this.error = `${error.message} No CRM records have been overwritten.`; }
    return !this.error;
  }
  async write(change, expected = this.raw, { restore = false } = {}) {
    if (this.error && !restore) fail(this.error);
    if (!this.locks?.request) fail('Safe browser storage is unavailable. Use a browser with Web Locks on localhost.');
    return this.locks.request(`${CRM_KEY}:write`, { mode: 'exclusive' }, () => {
      let actual;
      try { actual = this.storage.getItem(CRM_KEY); } catch { fail('Browser storage cannot be read. Keep this draft open and try again.'); }
      if (actual !== expected) fail('Another tab changed the CRM. Your draft is still here. Copy it before closing, then reload records and reopen the item.');
      const next = structuredClone(this.data);
      const candidate = change(next) || next;
      candidate.revision = Math.max(this.data.revision, candidate.revision) + 1;
      validateCrm(candidate);
      const raw = JSON.stringify(candidate);
      try { this.storage.setItem(CRM_KEY, raw); }
      catch { fail('This browser could not save the CRM. Your draft is still here. Free browser storage and try again.'); }
      this.data = candidate; this.raw = raw; this.error = '';
      return candidate;
    });
  }
  async save(kind, value, id = '', expected = this.raw) {
    if (!Object.hasOwn(fields, kind)) fail('Unknown CRM record type.');
    let saved;
    await this.write(data => {
      const existing = id ? data[kind].find(row => row.id === id) : null;
      if (id && !existing) fail('This record is no longer available. Your draft has been kept.');
      saved = makeRow(kind, value, existing);
      data[kind] = existing ? data[kind].map(row => row.id === id ? saved : row) : [...data[kind], saved];
    }, expected);
    return saved;
  }
  async saveContactWithFirm(value, suggestedFirm, id = '', expected = this.raw) {
    let saved;
    await this.write(data => {
      const existing = id ? data.contacts.find(row => row.id === id) : null;
      if (id && !existing) fail('This contact is no longer available. Your draft has been kept.');
      if (!suggestedFirm || !text(suggestedFirm.name, 200, true) || !FIRM_TYPES.includes(suggestedFirm.type)) fail('Choose a firm from the list again.');
      let firm = data.firms.find(row => !row.archived && row.name.toLocaleLowerCase() === suggestedFirm.name.toLocaleLowerCase());
      if (!firm) {
        firm = makeRow('firms', suggestedFirm);
        data.firms.push(firm);
      }
      saved = makeRow('contacts', { ...value, firmId: firm.id }, existing);
      data.contacts = existing ? data.contacts.map(row => row.id === id ? saved : row) : [...data.contacts, saved];
    }, expected);
    return saved;
  }
  async archive(kind, id, archived, expected = this.raw) {
    if (!Object.hasOwn(fields, kind)) fail('Unknown CRM record type.');
    return this.write(data => {
      const row = data[kind].find(item => item.id === id);
      if (!row) fail('This record is no longer available.');
      row.archived = Boolean(archived); row.updatedAt = new Date().toISOString();
    }, expected);
  }
  async complete(id, completed, expected = this.raw) {
    return this.write(data => {
      const row = data.tasks.find(item => item.id === id);
      if (!row) fail('This follow-up is no longer available.');
      row.completedAt = completed ? new Date().toISOString() : ''; row.updatedAt = new Date().toISOString();
    }, expected);
  }
  restore(raw, expected) { const data = parseBackup(raw); return this.write(() => data, expected, { restore: true }); }
  async importGmail(contactId, preview, ids, expected = this.raw) {
    if (!object(preview) || !text(preview.account, 320, true) || !Array.isArray(preview.messages) || preview.messages.length > 25 || !Array.isArray(ids)) fail('Open the Gmail preview again.');
    let added = 0;
    await this.write(data => {
      const contact = data.contacts.find(row => row.id === contactId && !row.archived);
      if (!contact) fail('Open an active contact before importing Gmail history.');
      for (const item of preview.messages.filter(row => ids.includes(row.id))) {
        if (data.activities.some(row => row.contactId === contactId && row.gmail?.account.toLowerCase() === preview.account.toLowerCase() && row.gmail?.messageId === item.id)) continue;
        if (![item.subject, item.from, item.to].every(value => text(value, 2000))) fail('Google returned invalid message headers. Open the preview again.');
        const row = makeRow('activities', { contactId, kind: 'Email', date: localDay(new Date(item.date)),
          note: `${item.subject || '(No subject)'}\nFrom: ${item.from}\nTo: ${item.to}` });
        row.gmail = { account: preview.account, messageId: item.id, threadId: item.threadId };
        data.activities.push(row); added++;
      }
    }, expected);
    return added;
  }
}

export const CSV_FIELDS = ['name', 'firm', 'role', 'email', 'phone', 'linkedin', 'status', 'notes'];

export function parseCsv(raw) {
  if (typeof raw !== 'string' || size(raw) > CRM_LIMIT_BYTES) fail('Choose a CSV smaller than 5 MB.');
  raw = raw.replace(/^\uFEFF/, '');
  const rows = []; let row = [], cell = '', quoted = false, closed = false;
  const finish = () => { row.push(cell); cell = ''; closed = false; };
  for (let i = 0; i < raw.length; i++) {
    const char = raw[i];
    if (quoted) {
      if (char === '"') { if (raw[i + 1] === '"') { cell += '"'; i++; } else { quoted = false; closed = true; } }
      else cell += char;
    } else if (char === '"' && !cell && !closed) quoted = true;
    else if (char === ',') finish();
    else if (char === '\n' || char === '\r') {
      if (char === '\r' && raw[i + 1] === '\n') i++;
      finish(); if (row.some(value => value.trim())) rows.push(row); row = [];
    } else {
      if (closed || char === '"') fail('The CSV has a misplaced quote. Use quoted fields and double embedded quotes.');
      cell += char;
    }
    if (rows.length > 1001 || row.length > 50) fail('Import up to 1,000 contacts and 50 columns at a time.');
  }
  if (quoted) fail('The CSV has an unclosed quoted field.');
  finish(); if (row.some(value => value.trim())) rows.push(row);
  const headers = rows.shift()?.map(value => value.trim());
  if (!headers?.length || !rows.length || headers.length > 50 || rows.length > 1000 || headers.some(value => !value || value.length > 200) || new Set(headers).size !== headers.length) fail('Use unique column headers followed by 1–1,000 contact rows.');
  if (rows.some(value => value.length !== headers.length)) fail('Every CSV row must have the same number of columns as the header.');
  return { headers, rows };
}

export function previewContacts(csv, mapping, data) {
  if (!Number.isInteger(mapping.name) || mapping.name < 0 || mapping.name >= csv.headers.length) fail('Map the Name column before previewing.');
  const mapped = Object.values(mapping).filter(value => value >= 0);
  if (new Set(mapped).size !== mapped.length || mapped.some(value => !Number.isInteger(value) || value >= csv.headers.length)) fail('Map each CSV column to only one contact field.');
  const candidate = structuredClone(data), preview = [];
  for (const [index, columns] of csv.rows.entries()) {
    const value = Object.fromEntries(CSV_FIELDS.map(key => [key, mapping[key] >= 0 ? columns[mapping[key]].trim() : '']));
    const email = value.email.toLowerCase();
    const firmName = value.firm.toLocaleLowerCase();
    const duplicate = candidate.contacts.find(row => email ? row.email.toLowerCase() === email : row.name.toLocaleLowerCase() === value.name.toLocaleLowerCase() && (candidate.firms.find(firm => firm.id === row.firmId)?.name.toLocaleLowerCase() || '') === firmName);
    if (duplicate) { preview.push({ row: index + 2, name: value.name, result: 'Duplicate — skipped' }); continue; }
    let firm = candidate.firms.find(row => row.name.toLocaleLowerCase() === firmName);
    if (!firm && value.firm) { firm = makeRow('firms', { name: value.firm, type: 'Other' }); candidate.firms.push(firm); }
    const contact = makeRow('contacts', { ...value, firmId: firm?.id || '', status: value.status || CONTACT_STATUSES[0] });
    candidate.contacts.push(contact);
    preview.push({ row: index + 2, name: value.name, result: 'Add contact' });
  }
  validateCrm(candidate);
  return { candidate, preview, added: candidate.contacts.length - data.contacts.length };
}

export function contactsCsv(data) {
  const quote = value => `"${(/^[\s]*[=+\-@\t\r]/.test(value) ? "'" + value : value).replaceAll('"', '""')}"`;
  return [CSV_FIELDS, ...data.contacts.filter(row => !row.archived).map(row => CSV_FIELDS.map(key => key === 'firm' ? data.firms.find(firm => firm.id === row.firmId)?.name || '' : row[key]))].map(row => row.map(quote).join(',')).join('\r\n');
}

// Outreach drafts live in their own key: the CRM's exact-key validation and backups stay unchanged.
export const DRAFTS_KEY = 'wsp-recruiting-crm-drafts:v1';
export const DRAFTS_LIMIT_BYTES = 1024 * 1024;
export const DRAFT_LIMITS = { subject: 300, body: 10000 };

export function readDrafts(storage) {
  const raw = storage.getItem(DRAFTS_KEY);
  if (raw === null) return new Map();
  try {
    const data = JSON.parse(raw);
    if (size(raw) > DRAFTS_LIMIT_BYTES || !exactKeys(data, ['version', 'drafts']) || data.version !== 1 || !object(data.drafts) || Object.keys(data.drafts).length > limits.contacts) fail();
    return new Map(Object.entries(data.drafts).map(([id, draft]) => {
      if (!text(id, 100, true) || !exactKeys(draft, ['subject', 'body', 'updatedAt']) || !text(draft.subject, DRAFT_LIMITS.subject) || !text(draft.body, DRAFT_LIMITS.body) || !stamp(draft.updatedAt)) fail();
      return [id, { subject: draft.subject, body: draft.body, updatedAt: draft.updatedAt }];
    }));
  } catch { return fail('Saved email drafts could not be opened. Your stored drafts have been kept. Reload the page to try again.'); }
}

// Saves (or, with draft = null, removes) one contact's draft. Drafts of contacts no longer in the CRM are dropped.
export async function writeDraft(storage, contactId, draft, { contactIds, locks = globalThis.navigator?.locks } = {}) {
  if (!contactIds?.has(contactId)) fail('This contact is no longer available. Your draft is still here.');
  if (draft && (!text(draft.subject, DRAFT_LIMITS.subject) || !text(draft.body, DRAFT_LIMITS.body))) fail(`Keep the subject under ${DRAFT_LIMITS.subject} and the message under ${DRAFT_LIMITS.body.toLocaleString()} characters.`);
  if (!locks?.request) fail('Safe browser storage is unavailable. Use a browser with Web Locks on localhost.');
  return locks.request(`${DRAFTS_KEY}:write`, { mode: 'exclusive' }, () => {
    const drafts = [...readDrafts(storage)].filter(([id]) => contactIds.has(id) && id !== contactId);
    const saved = draft && { subject: draft.subject, body: draft.body, updatedAt: new Date().toISOString() };
    const raw = JSON.stringify({ version: 1, drafts: Object.fromEntries(saved ? [...drafts, [contactId, saved]] : drafts) });
    if (size(raw) > DRAFTS_LIMIT_BYTES) fail('Saved drafts exceed 1 MB. Discard drafts you no longer need, then save again.');
    try { storage.setItem(DRAFTS_KEY, raw); }
    catch { fail('This browser could not save the draft. Your draft is still here. Free browser storage and try again.'); }
    return saved;
  });
}
