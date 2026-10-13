import { CRM_KEY, CRM_LIMIT_BYTES, CrmStore, CONTACT_STATUSES, FIRM_TYPES, ACTIVITY_TYPES, CSV_FIELDS, DRAFT_LIMITS, localDay, parseBackup, parseCsv, previewContacts, contactsCsv, readDrafts, safeWebLink, writeDraft } from './crm-state.mjs';
import { jobStage, readJobStages, readSavedJobs } from './saved-jobs.mjs';

const icons = {
  person: '<circle cx="12" cy="7" r="4"/><path d="M5 21v-2a7 7 0 0 1 14 0v2"/>',
  firm: '<path d="M5 21V3h14v18M2 21h20M9 7h1m4 0h1M9 11h1m4 0h1M10 21v-5h4v5"/>',
  check: '<path d="m5 12 4 4L19 6"/>',
  calendar: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4m10-4v4M3 11h18m-13 4h3m3 0h2"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  back: '<path d="M20 12H4m6-6-6 6 6 6"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>',
  search: '<circle cx="10" cy="10" r="6"/><path d="m15 15 5 5"/>',
  data: '<path d="M12 3v12m-4-4 4 4 4-4M4 16v5h16v-5"/>',
  mail: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 6 9 7 9-7"/>',
};
const icon = name => `<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">${icons[name]}</svg>`;
const dayLabel = value => new Date(`${value}T12:00:00`).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: value.slice(0, 4) !== String(new Date().getFullYear()) ? 'numeric' : undefined });
// Shared by record editing, CSV mapping, and Gmail review. Native form ownership stays intact.
const formMarkup = (id, content, actions) => `<form id="${id}"><div class="crm-form-content">${content}</div><footer>${actions}</footer></form>`;
const button = (action, label, attrs = '', style = 'secondary') => `<button type="button" class="${style}" data-crm-action="${action}" ${attrs}>${label}</button>`;

// Codex exports headers only; this validates the handoff before any review or write.
export function parseGmailExport(raw, contactEmail) {
  const fail = message => { throw new Error(message); };
  if (typeof raw !== 'string' || new TextEncoder().encode(raw).length > 131072) fail('Choose a Gmail export smaller than 128 KB.');
  let data; try { data = JSON.parse(raw); } catch { fail('This file is not valid JSON. Choose the Gmail export from Codex.'); }
  const keys = (value, names) => value && typeof value === 'object' && !Array.isArray(value) && Object.keys(value).length === names.length && names.every(name => Object.hasOwn(value, name));
  const email = value => typeof value === 'string' && value.length <= 320 && /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/.test(value);
  if (!keys(data, ['version', 'account', 'contactEmail', 'messages']) || data.version !== 1 || !email(data.account) || !email(data.contactEmail) || !Array.isArray(data.messages) || data.messages.length > 25) fail('Choose a version 1 Gmail export with up to 25 messages and headers only.');
  if (!email(contactEmail) || data.contactEmail.toLowerCase() !== contactEmail.toLowerCase()) fail('This export belongs to a different contact. Choose the matching contact or export again.');
  const contains = (header, address) => (header.match(/[^\s<>(),;:\"]+@[^\s<>(),;:\"]+/g) || []).some(value => value.toLowerCase() === address.toLowerCase());
  const ids = new Set();
  for (const row of data.messages) {
    if (!keys(row, ['id', 'threadId', 'date', 'subject', 'from', 'to']) || ![row.id, row.threadId].every(value => typeof value === 'string' && /^[a-f0-9]{1,100}$/i.test(value)) || ![row.subject, row.from, row.to].every(value => typeof value === 'string' && value.length <= 2000 && !/[\u0000-\u001f\u007f]/.test(value))) fail('The export contains invalid message headers. Export again from Codex.');
    if (ids.has(row.id.toLowerCase())) fail('The export repeats a message. Ask Codex for unique messages.');
    ids.add(row.id.toLowerCase());
    if (typeof row.date !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(row.date) || !Number.isFinite(Date.parse(row.date)) || Number(row.date.slice(0, 4)) < 1900 || new Date(row.date).toISOString().replace('.000Z', 'Z') !== row.date.replace('.000Z', 'Z')) fail('A message date is invalid. Use an ISO timestamp in UTC.');
    if (!(contains(row.from, data.account) && contains(row.to, contactEmail)) && !(contains(row.from, contactEmail) && contains(row.to, data.account))) fail('A message is not between this contact and the exported Gmail account.');
    row.id = row.id.toLowerCase(); row.threadId = row.threadId.toLowerCase();
  }
  return { account: data.account.toLowerCase(), messages: data.messages, nextPageToken: '' };
}

export function mountCrm({ storage, escapeHtml: esc, getResumes, openResume, openTailor, showResumes }) {
  const root = document.querySelector('#crm-workspace');
  const appHeading = document.querySelector('.brand h1');
  const sectionNav = document.querySelector('.crm-library-nav');
  const sectionIndicator = sectionNav.querySelector('.crm-section-indicator');
  const libraryShell = sectionNav.parentElement;
  const resumeHeading = appHeading.textContent, resumeTitle = document.title;
  const store = new CrmStore(storage);
  let view = 'contacts', selected = '', query = '', filter = 'active', sort = 'default', page = 0, busy = false;
  let dialogState = null, dialogSnapshot = '', returnFocus = null, csv = null, importPlan = null, restoreRaw = '';
  let gmailTimer = null, fileRead = 0, historyLimit = 50, taskLimit = 30;
  let firmDirectory = [], directoryState = 'loading';
  const $ = selector => root.querySelector(selector);
  const contentHeading = () => ($('#crm-detail').hidden ? null : $('#crm-detail-title')) || $('#crm-heading');
  const attrs = (key, value) => `data-${key}="${esc(value)}"`;
  const record = (kind, id) => store.data[kind].find(row => row.id === id);
  const contactName = id => record('contacts', id)?.name || 'Unavailable contact';
  const firmName = id => record('firms', id)?.name || 'Independent';
  const dateState = task => task.completedAt ? 'Completed' : task.dueDate < localDay() ? 'Overdue' : task.dueDate === localDay() ? 'Today' : dayLabel(task.dueDate);
  const taskActive = task => !task.archived && !record('contacts', task.contactId)?.archived;
  const tasksFor = id => store.data.tasks.filter(row => row.contactId === id && !row.archived).sort((a, b) => Boolean(a.completedAt) - Boolean(b.completedAt) || a.dueDate.localeCompare(b.dueDate));
  const options = (values, selectedValue = '') => values.map(value => {
    const [id, label] = Array.isArray(value) ? value : [value, value];
    return `<option value="${esc(id)}"${id === selectedValue ? ' selected' : ''}>${esc(label)}</option>`;
  }).join('');
  const firmOptions = (current = '') => {
    const saved = store.data.firms.filter(row => !row.archived || row.id === current);
    const names = new Set(saved.map(row => row.name.toLocaleLowerCase()));
    const groups = ['Investment banking', 'Private equity', 'Asset management'];
    return options([['', 'No firm linked']], current)
      + (saved.length ? `<optgroup label="Your firms">${options(saved.map(row => [row.id, row.name]), current)}</optgroup>` : '')
      + (current && !saved.some(row => row.id === current) ? options([[current, 'Unavailable link — select a replacement']], current) : '')
      + groups.map(group => {
        const matches = firmDirectory.map((firm, index) => ({ ...firm, index })).filter(firm => firm.type === group && !names.has(firm.name.toLocaleLowerCase()));
        return matches.length ? `<optgroup label="Add from directory · ${group}">${options(matches.map(firm => [`directory:${firm.index}`, firm.name]), current)}</optgroup>` : '';
      }).join('');
  };
  const firmField = current => `<label for="crm-field-firmId"><span>Firm</span><select name="firmId" id="crm-field-firmId" aria-describedby="crm-firm-hint">${firmOptions(current)}</select><span id="crm-firm-hint" class="crm-field-hint">${directoryState === 'error' ? 'Firm directory unavailable. Your saved firms still work.' : directoryState === 'loading' ? 'Loading common finance firms…' : 'Choosing a directory firm adds it when you save the contact.'}</span></label>`;

  root.innerHTML = `
    <a class="skip-link" href="#crm-results">Skip to CRM records</a>
    <header class="crm-topbar">
      <nav aria-label="CRM views" class="crm-nav">
        <button type="button" data-crm-view="contacts" aria-current="page">${icon('person')}<span>Contacts</span></button>
        <button type="button" data-crm-view="firms">${icon('firm')}<span>Firms</span></button>
        <button type="button" data-crm-view="tasks">${icon('calendar')}<span>Follow-ups</span><span id="crm-due-count" class="crm-count"></span></button>
      </nav>
      <div class="crm-utilities" role="group" aria-label="Networking utilities">${button('gmail', `${icon('mail')}<span>Import Gmail</span>`, '', 'quiet')}${button('data', `${icon('data')}<span>Manage data</span>`, '', 'quiet')}</div>
    </header>
    <div class="crm-scroll"><div class="crm-collection">
      <header class="crm-heading-row"><div class="crm-heading-title"><span id="crm-heading-icon" aria-hidden="true">${icon('person')}</span><h2 id="crm-heading" tabindex="-1">Contacts</h2><p id="crm-result-count" role="status" aria-live="polite"></p></div><button type="button" id="crm-add" class="primary">${icon('plus')}<span>Add contact</span></button></header>
      <div class="crm-notice" role="status" aria-live="polite"><span id="crm-status"></span>${button('reload', 'Reload records', 'id="crm-reload" hidden', 'quiet')}</div>
      <div class="crm-filters"><label class="crm-search"><span class="visually-hidden" id="crm-search-label">Search contacts</span>${icon('search')}<input type="search" id="crm-search" aria-labelledby="crm-search-label" placeholder="Search name, firm or email" autocomplete="off"></label><label class="crm-filter"><span class="visually-hidden">Filter records</span><select id="crm-filter" aria-label="Filter records"></select></label><label class="crm-sort"><span class="visually-hidden">Sort records</span><select id="crm-sort" aria-label="Sort records"></select></label></div>
      <div class="crm-columns"><section id="crm-results" class="crm-results" aria-label="CRM records" tabindex="-1"></section><aside id="crm-detail" class="crm-detail" aria-label="Record details" hidden></aside></div>
    </div></div>
    <dialog id="crm-dialog" class="crm-dialog" aria-labelledby="crm-dialog-title"><div class="crm-dialog-shell"><header><h2 id="crm-dialog-title"></h2>${button('close-dialog', icon('close'), 'aria-label="Close form"', 'quiet icon-button')}</header><div id="crm-dialog-body"></div><p id="crm-dialog-error" role="alert"></p></div></dialog>`;

  function announce(message = '', error = false) {
    $('#crm-status').textContent = message;
    $('.crm-notice').classList.toggle('is-error', error);
    $('#crm-reload').hidden = !error;
  }
  function jobs() { try { return readSavedJobs(storage); } catch { return []; } }
  function stages() { try { return readJobStages(storage); } catch { return null; } }
  function drafts() { try { return readDrafts(storage); } catch { return new Map(); } }
  const taskDue = task => !task.completedAt && task.dueDate <= localDay();
  const draftButton = (contact, { disabled = false, context = '' } = {}) => {
    const label = drafts().has(contact.id) ? 'Edit draft' : 'Draft email';
    return button('draft-email', label, `${attrs('contact', contact.id)}${disabled ? ' disabled aria-describedby="crm-draft-hint"' : ''}${context ? ` aria-label="${label} ${esc(context)}"` : ''}`, 'quiet');
  };
  // A plain template from stored facts only; anything unknown stays a bracketed blank for the user.
  function draftTemplate(contact) {
    const resume = getResumes().find(item => item.id === contact.resumeId), job = jobs().find(item => item.id === contact.jobId);
    const entries = type => (resume?.sections || []).filter(section => section.type === type && !section.hidden).flatMap(section => section.entries || []).filter(entry => !entry.hidden);
    const me = entries('personal')[0]?.name?.trim() || '[Your name]', school = entries('education')[0]?.organization?.trim() || '[Your school]';
    const firm = contact.firmId ? firmName(contact.firmId) : '';
    const last = store.data.activities.filter(item => item.contactId === contact.id && !item.archived && item.kind !== 'Note').sort((a, b) => b.date.localeCompare(a.date) || b.createdAt.localeCompare(a.createdAt))[0];
    const kind = { Email: 'email', LinkedIn: 'LinkedIn conversation', Call: 'call', Meeting: 'meeting' }[last?.kind];
    const sentences = [
      last ? `I’m following up on our ${kind} from ${dayLabel(last.date)}.` : '',
      `This is ${me} from ${school}.`,
      `I’m interested in ${job ? `the ${job.role} role at ${job.company}` : firm ? `opportunities at ${firm}` : 'your work'} and would value your perspective${contact.role ? ` as ${contact.role}` : ''}.`,
      'Would you have 15 minutes for a short call in the coming weeks?',
    ].filter(Boolean);
    return {
      subject: (job ? `Following up: ${job.role} at ${job.company}` : 'Following up').slice(0, DRAFT_LIMITS.subject),
      body: `Hi ${contact.name.trim().split(/\s+/)[0]},\n\n${sentences.join(' ')}\n\nThank you,\n${me}`.slice(0, DRAFT_LIMITS.body),
    };
  }
  function setView(next) {
    view = next; selected = ''; query = ''; sort = 'default'; page = 0; filter = next === 'tasks' ? 'open' : 'active';
    $('#crm-search').value = '';
    render(); $('#crm-heading').focus({ preventScroll: true });
  }
  function syncSectionNavigation(inCrm) {
    sectionIndicator.getAnimations().forEach(animation => animation.cancel());
    if (inCrm) root.insertBefore(sectionNav, $('.crm-topbar'));
    else libraryShell.prepend(sectionNav);
    for (const node of sectionNav.querySelectorAll('button')) {
      if (node.hasAttribute('data-open-crm') === inCrm) node.setAttribute('aria-current', 'page');
      else node.removeAttribute('aria-current');
    }
  }
  function show(next) {
    document.querySelector('#resume-library-dialog').close();
    document.body.dataset.appSection = 'crm';
    appHeading.textContent = 'Networking';
    document.title = 'Networking | Wall Street Prep';
    root.hidden = false;
    syncSectionNavigation(true);
    store.reload();
    if (["contacts", "firms", "tasks"].includes(next)) setView(next);
    else render();
    announce(store.error, Boolean(store.error));
    requestAnimationFrame(() => contentHeading().focus({ preventScroll: true }));
  }
  function hide() {
    root.hidden = true; delete document.body.dataset.appSection;
    appHeading.textContent = resumeHeading;
    document.title = resumeTitle;
    syncSectionNavigation(false);
  }
  function empty(title, description, action = '', label = '', firstContact = false) {
    return `<div class="crm-empty">${!query && ['active', 'open'].includes(filter) ? `<span class="crm-empty-icon">${icon({ contacts: 'person', firms: 'firm', tasks: 'calendar' }[view])}</span>` : ''}<h3>${esc(title)}</h3><p>${esc(description)}</p><div class="crm-empty-actions">${action ? button(action, esc(label), store.error && action !== 'clear' ? 'disabled' : '', action === 'clear' ? 'secondary' : 'primary') : ''}${firstContact ? button('import-contacts', 'Import contacts', store.error ? 'disabled' : '', 'secondary') : ''}</div></div>`;
  }
  function render() {
    const due = store.data.tasks.filter(row => taskActive(row) && !row.completedAt && row.dueDate <= localDay()).length;
    $('#crm-due-count').textContent = due ? String(due) : '';
    for (const node of root.querySelectorAll('[data-crm-view]')) node.toggleAttribute('aria-current', node.dataset.crmView === view);
    for (const node of root.querySelectorAll('[aria-current]')) if (node.hasAttribute('data-crm-view')) node.setAttribute('aria-current', 'page');
    $('#crm-heading').textContent = { contacts: 'Contacts', firms: 'Firms', tasks: 'Follow-ups' }[view];
    $('#crm-heading-icon').innerHTML = icon({ contacts: 'person', firms: 'firm', tasks: 'calendar' }[view]);
    $('#crm-sort').innerHTML = options([['default', view === 'tasks' ? 'Due date: earliest' : 'Name: A–Z'], ['newest', 'Recently added']], sort);
    $('#crm-add span').textContent = { contacts: 'Add contact', firms: 'Add firm', tasks: 'Add follow-up' }[view];
    $('#crm-add').disabled = Boolean(store.error);
    $('#crm-search-label').textContent = `Search ${view === 'tasks' ? 'follow-ups' : view}`;
    $('#crm-search').placeholder = view === 'contacts' ? 'Search name, firm or email' : view === 'firms' ? 'Search firms or notes' : 'Search follow-ups or contacts';
    const filters = view === 'contacts' ? [['active', 'All contacts'], ...CONTACT_STATUSES.map(item => [item, item]), ['archived', 'Archived']] : view === 'firms' ? [['active', 'All firms'], ...FIRM_TYPES.map(item => [item, item]), ['archived', 'Archived']] : [['open', 'Open follow-ups'], ['due', 'Today & overdue'], ['upcoming', 'Upcoming'], ['completed', 'Completed'], ['archived', 'Archived']];
    $('#crm-filter').innerHTML = options(filters, filter);
    renderList(); renderDetail();
  }
  function renderList() {
    const q = query.toLocaleLowerCase();
    let rows = store.data[view].filter(row => {
      if (view === 'tasks') {
        if (filter === 'archived' ? !row.archived : !taskActive(row)) return false;
        if (['open', 'due', 'upcoming'].includes(filter) && row.completedAt) return false;
        if (filter === 'completed' && !row.completedAt) return false;
        if (filter === 'due' && row.dueDate > localDay()) return false;
        if (filter === 'upcoming' && row.dueDate <= localDay()) return false;
      } else {
        if (row.archived !== (filter === 'archived')) return false;
        if (!['active', 'archived'].includes(filter) && (view === 'contacts' ? row.status : row.type) !== filter) return false;
      }
      const search = view === 'tasks' ? `${row.title} ${contactName(row.contactId)} ${firmName(record('contacts', row.contactId)?.firmId)}` : view === 'contacts' ? `${row.name} ${row.role} ${row.email} ${row.notes} ${firmName(row.firmId)}` : `${row.name} ${row.type} ${row.notes}`;
      return search.toLocaleLowerCase().includes(q);
    }).sort((a, b) => (sort === 'newest' ? b.createdAt.localeCompare(a.createdAt) : 0) || (view === 'tasks' ? a.dueDate.localeCompare(b.dueDate) || a.title.localeCompare(b.title) : a.name.localeCompare(b.name)));
    const count = rows.length; page = Math.min(page, Math.max(0, Math.ceil(count / 40) - 1));
    const emptyCollection = store.data[view].length === 0 && !query && ['active', 'open'].includes(filter);
    $('.crm-filters').hidden = emptyCollection;
    $('#crm-add').hidden = emptyCollection;
    $('#crm-result-count').hidden = emptyCollection;
    $('#crm-results').classList.toggle('is-empty', count === 0);
    $('#crm-result-count').textContent = `${count} ${view === 'tasks' ? 'follow-up' : view.slice(0, -1)}${count === 1 ? '' : 's'}`;
    if (!count) {
      if (query || !['active', 'open'].includes(filter)) {
        $('#crm-results').innerHTML = empty('No matches here', 'Try another filter or clear your search.', 'clear', 'Clear filters');
      } else if (!emptyCollection) {
        $('#crm-results').innerHTML = empty(view === 'tasks' ? 'No open follow-ups' : `No active ${view}`, view === 'tasks' ? 'Use the filters to see completed or archived follow-ups.' : 'Use the Archived filter to find and restore your records.');
      } else {
        const needsContact = view === 'tasks' && !store.data.contacts.some(row => !row.archived);
        $('#crm-results').innerHTML = empty(view === 'contacts' ? 'Start with one connection' : view === 'firms' ? 'Keep your target firms together' : 'Give a conversation its next step', view === 'contacts' ? 'Add a contact to keep their firm, conversations, and follow-ups in one place.' : view === 'firms' ? 'Add a firm, then connect the people you meet there.' : 'Schedule a follow-up with a contact. You’ll see what’s due here when you return.', needsContact ? 'new-contact' : 'add', needsContact ? 'Add a contact first' : $('#crm-add span').textContent, view === 'contacts');
      }
      return;
    }
    const heading = view === 'contacts' ? ['Contact', 'Relationship', 'Next step'] : view === 'firms' ? ['Firm', 'Focus', 'Connections'] : ['Follow-up', 'Contact', 'Due'];
    $('#crm-results').innerHTML = `<div class="crm-list-head" aria-hidden="true">${heading.map(value => `<span>${value}</span>`).join('')}</div><ul class="crm-record-list">${rows.slice(page * 40, page * 40 + 40).map(row => {
      const next = view === 'contacts' ? tasksFor(row.id).find(task => !task.completedAt) : null;
      const title = view === 'tasks' ? row.title : row.name;
      const sub = view === 'contacts' ? [row.role, row.firmId && firmName(row.firmId)].filter(Boolean).join(' · ') : view === 'tasks' ? firmName(record('contacts', row.contactId)?.firmId) : row.website ? new URL(row.website).hostname : 'No website added';
      const middle = view === 'contacts' ? row.status : view === 'firms' ? row.type : contactName(row.contactId);
      const last = view === 'contacts' ? next ? dateState(next) : 'No follow-up' : view === 'firms' ? `${store.data.contacts.filter(contact => contact.firmId === row.id && !contact.archived).length} contacts` : dateState(row);
      return `<li><button type="button" class="crm-record${selected === row.id ? ' is-selected' : ''}" data-crm-action="select" ${attrs('id', row.id)} aria-label="Open ${esc(title)}"${selected === row.id ? ' aria-current="true"' : ''}><span class="crm-record-identity"><span class="crm-avatar" aria-hidden="true">${esc(title.trim().split(/\s+/).slice(0, 2).map(word => [...word][0]).join('').toLocaleUpperCase())}</span><span><strong>${esc(title)}</strong><small>${esc(sub)}</small>${view === 'contacts' && row.email ? `<small class="crm-record-email">${esc(row.email)}</small>` : ''}</span></span><span class="crm-record-meta">${view === 'contacts' ? `<span class="crm-relationship">${esc(middle)}</span>` : esc(middle)}</span><span class="crm-record-due${last === 'Overdue' ? ' is-overdue' : ''}">${esc(last)}</span></button></li>`;
    }).join('')}</ul>${count > 40 ? `<div class="crm-pagination">${button('previous', 'Previous', page === 0 ? 'disabled' : '')}<span>Page ${page + 1} of ${Math.ceil(count / 40)}</span>${button('next', 'Next', (page + 1) * 40 >= count ? 'disabled' : '')}</div>` : ''}`;
  }
  function renderDetail() {
    const row = record(view, selected), pane = $('#crm-detail');
    $('.skip-link').setAttribute('href', row ? '#crm-detail-title' : '#crm-heading');
    $('.skip-link').textContent = row ? 'Skip to current record' : 'Skip to CRM records';
    pane.hidden = !row; $('.crm-columns').classList.toggle('has-detail', Boolean(row));
    if (!row) return;
    const editAttrs = `${attrs('kind', view)} ${attrs('id', row.id)}`;
    pane.innerHTML = `<header class="crm-detail-header">${button('close-detail', `${icon('back')}<span>Back to list</span>`, '', 'quiet')}<div>${button('edit', 'Edit', editAttrs, 'quiet')}${button('archive', row.archived ? 'Restore' : 'Archive', editAttrs, 'quiet')}</div></header><div class="crm-detail-body"><h3 id="crm-detail-title" tabindex="-1">${esc(view === 'tasks' ? row.title : row.name)}</h3><p class="crm-detail-subtitle">${esc(view === 'contacts' ? [row.role, row.firmId && firmName(row.firmId)].filter(Boolean).join(' · ') || 'Contact' : view === 'firms' ? row.type : contactName(row.contactId))}</p><div id="crm-detail-content"></div></div>`;
    const link = (url, label) => `<a href="${esc(safeWebLink(url))}" target="_blank" rel="noopener noreferrer">${esc(label)}<span class="visually-hidden"> (opens in a new tab)</span></a>`;
    if (view === 'contacts') {
      const resume = getResumes().find(item => item.id === row.resumeId), job = jobs().find(item => item.id === row.jobId), stageMap = job && stages();
      const activities = store.data.activities.filter(item => item.contactId === row.id && !item.archived).sort((a, b) => b.date.localeCompare(a.date) || b.createdAt.localeCompare(a.createdAt));
      $('#crm-detail-content').innerHTML = `<span class="crm-relationship">${esc(row.status)}${row.archived ? ' · Archived' : ''}</span><dl class="crm-contact-info">${row.email ? `<dt>Email</dt><dd><a href="mailto:${esc(encodeURIComponent(row.email))}">${esc(row.email)}</a></dd>` : ''}${row.phone ? `<dt>Phone</dt><dd>${esc(row.phone)}</dd>` : ''}${row.linkedin ? `<dt>Profile</dt><dd>${link(row.linkedin, 'Open profile')}</dd>` : ''}</dl>${row.notes ? `<section class="crm-detail-section"><h4>Notes</h4><p class="crm-note">${esc(row.notes)}</p></section>` : ''}<section class="crm-detail-section"><header><h4>Follow-ups</h4>${!row.archived ? button('new-task', 'Add', attrs('contact', row.id), 'quiet') : ''}</header>${tasksFor(row.id).length ? tasksFor(row.id).slice(0, taskLimit).map(taskMarkup).join('') + (tasksFor(row.id).length > taskLimit ? button('more-tasks', 'Show more follow-ups', '', 'quiet') : '') : '<p class="crm-secondary">No next step scheduled.</p>'}</section><section class="crm-detail-section"><header><h4>Conversation history</h4>${!row.archived ? `<div>${draftButton(row, { disabled: !row.email })}${button('new-activity', 'Log activity', attrs('contact', row.id), 'quiet')}</div>` : ''}</header>${!row.archived && !row.email ? '<p id="crm-draft-hint" class="crm-secondary">Add an email address to draft an email.</p>' : ''}${!row.archived && row.email ? button('gmail-preview', 'Import Gmail history', attrs('contact', row.id), 'quiet crm-text-action') : ''}${activities.length ? `<ol class="crm-timeline">${activities.slice(0, historyLimit).map(item => `<li><div><strong>${esc(item.kind)}</strong><time datetime="${esc(item.date)}">${esc(dayLabel(item.date))}</time>${button('edit', 'Edit', `${attrs('kind', 'activities')} ${attrs('id', item.id)} aria-label="Edit ${esc(item.kind)} from ${esc(dayLabel(item.date))}"`, 'quiet')}</div><p>${esc(item.note)}</p>${item.gmail ? link(`https://mail.google.com/mail/?authuser=${encodeURIComponent(item.gmail.account)}#all/${item.gmail.threadId}`, "Open in Gmail") : ""}</li>`).join('')}</ol>` : '<p class="crm-secondary">Log a message, meeting, or note to keep the context.</p>'}${activities.length > historyLimit ? button('more-history', 'Show older activity', '', 'quiet') : ''}</section><section class="crm-detail-section"><header><h4>Recruiting links</h4>${button('edit', 'Edit links', editAttrs, 'quiet')}</header><p>${resume ? button('resume', esc(resume.title), attrs('id', resume.id), 'quiet crm-text-action') : row.resumeId ? 'Linked resume is no longer available.' : 'No resume linked.'}</p><p>${job ? `<strong>${esc(job.role)}</strong>${stageMap ? ` <span class="crm-relationship">${esc(jobStage(stageMap, job.id))}</span>` : ''}<br>${esc(job.company)} ${button('tailor', 'Tailor a resume', `${attrs('job', job.id)} ${attrs('resume', resume?.id || '')}`, 'quiet crm-text-action')}` : row.jobId ? 'Linked job is no longer available.' : 'No saved job linked.'}</p></section>`;
    } else if (view === 'firms') {
      const contacts = store.data.contacts.filter(item => item.firmId === row.id && !item.archived);
      $('#crm-detail-content').innerHTML = `${row.website ? `<p>${link(row.website, 'Visit website')}</p>` : ''}${row.notes ? `<p class="crm-note">${esc(row.notes)}</p>` : ''}<section class="crm-detail-section"><header><h4>People at this firm</h4>${!row.archived ? button('new-contact', 'Add contact', attrs('firm', row.id), 'quiet') : ''}</header>${contacts.length ? contacts.map(item => `<div class="crm-firm-contact">${button('contact', esc(item.name), attrs('id', item.id), 'quiet crm-text-action')}<span>${esc(item.role || item.status)}</span></div>`).join('') : '<p class="crm-secondary">Add your first connection at this firm.</p>'}</section>`;
    } else {
      $('#crm-detail-content').innerHTML = `<p class="crm-task-date${dateState(row) === 'Overdue' ? ' is-overdue' : ''}">${esc(dateState(row))} · ${esc(dayLabel(row.dueDate))}</p><p>${button('contact', `Open ${esc(contactName(row.contactId))}`, attrs('id', row.contactId), 'quiet crm-text-action')}</p>${taskActive(row) && taskDue(row) && record('contacts', row.contactId)?.email ? `<p>${draftButton(record('contacts', row.contactId))}</p>` : ''}${!row.archived ? button('complete', row.completedAt ? 'Reopen follow-up' : `${icon('check')}Mark complete`, attrs('id', row.id), 'primary') : '<p>Archived follow-up</p>'}<p class="crm-secondary">Completing this reminder does not send a message. Log outreach in the contact’s conversation history.</p>`;
    }
  }
  function taskMarkup(row) {
    return `<div class="crm-task"><div><strong>${esc(row.title)}</strong><small class="${dateState(row) === 'Overdue' ? 'is-overdue' : ''}">${esc(dateState(row))}</small></div><div>${taskActive(row) && taskDue(row) && record('contacts', row.contactId)?.email ? draftButton(record('contacts', row.contactId), { context: `for follow-up: ${row.title}` }) : ''}${button('edit', 'Edit', `${attrs('kind', 'tasks')} ${attrs('id', row.id)} aria-label="Edit follow-up: ${esc(row.title)}"`, 'quiet')}${button('complete', row.completedAt ? 'Reopen' : icon('check'), `${attrs('id', row.id)} aria-label="${row.completedAt ? 'Reopen' : 'Complete'} follow-up: ${esc(row.title)}"`, 'quiet')}</div></div>`;
  }
  function field(name, label, value = '', { type = 'text', required = false, max = 200, values = null, wide = false } = {}) {
    const id = `crm-field-${name}`, properties = `name="${name}" id="${id}"${required ? ' required' : ''}`;
    const control = values ? `<select ${properties}>${options(values, value)}</select>` : type === 'textarea' ? `<textarea ${properties} rows="4" maxlength="${max}">${esc(value)}</textarea>` : `<input ${properties} type="${type}" value="${esc(value)}" maxlength="${max}"${type === 'date' ? ' min="1900-01-01" max="9999-12-31"' : ''}>`;
    return `<label class="${wide ? 'crm-wide' : ''}" for="${id}"><span>${esc(label)}${required ? ' <span aria-hidden="true">*</span>' : ''}</span>${control}</label>`;
  }
  function snapshotForm() {
    const form = $('#crm-dialog-body form');
    return form ? JSON.stringify([...new FormData(form)]) : '';
  }
  function openDialog(title, body, state) {
    clearTimeout(gmailTimer);
    returnFocus = document.activeElement;
    $('#crm-dialog-body').dataset.gmailState = '';
    dialogState = { ...state, expected: store.raw };
    $('#crm-dialog-title').textContent = title;
    $('#crm-dialog-body').innerHTML = body;
    $('#crm-dialog-error').textContent = '';
    $('#crm-dialog').showModal();
    $('#crm-dialog-body').scrollTop = 0;
    dialogSnapshot = snapshotForm();
    $('#crm-dialog-body input, #crm-dialog-body select, #crm-dialog-body button')?.focus();
  }
  function closeDialog(force = false) {
    if (busy) return;
    if (!force && snapshotForm() !== dialogSnapshot && !confirm('Discard the changes in this form? Your saved records will stay unchanged.')) return;
    clearTimeout(gmailTimer); fileRead++;
    $('#crm-dialog').close(); dialogState = null; csv = null; importPlan = null; restoreRaw = '';
    (returnFocus?.isConnected && returnFocus.getClientRects().length ? returnFocus : contentHeading()).focus({ preventScroll: true });
  }
  function edit(kind, id = '', initial = {}) {
    if (store.error) { announce(store.error, true); return; }
    const row = id ? record(kind, id) : initial;
    if (!row) { announce('That record is no longer available. Reload records.', true); return; }
    const pick = name => row[name] || '';
    let controls = '';
    if (kind === 'contacts') {
      const available = (list, current, label) => [['', label], ...list.map(item => [item.id, item.name || item.title || `${item.role} · ${item.company}`]), ...(current && !list.some(item => item.id === current) ? [[current, 'Unavailable link — select a replacement']] : [])];
      controls = field('name', 'Full name', pick('name'), { required: true }) + field('role', 'Role / title', pick('role'))
        + firmField(pick('firmId'))
        + field('status', 'Relationship', pick('status') || CONTACT_STATUSES[0], { values: CONTACT_STATUSES })
        + field('email', 'Email', pick('email'), { type: 'email', max: 320 }) + field('phone', 'Phone', pick('phone'), { type: 'tel', max: 320 })
        + field('linkedin', 'LinkedIn / profile URL', pick('linkedin'), { type: 'url', max: 2000, wide: true })
        + field('notes', 'Notes', pick('notes'), { type: 'textarea', max: 10000, wide: true })
        + field('resumeId', 'Linked resume', pick('resumeId'), { values: available(getResumes(), row.resumeId, 'No resume linked') })
        + field('jobId', 'Saved job', pick('jobId'), { values: available(jobs(), row.jobId, 'No saved job linked') });
    } else if (kind === 'firms') {
      controls = field('name', 'Firm name', pick('name'), { required: true }) + field('type', 'Firm type', pick('type') || FIRM_TYPES[0], { values: FIRM_TYPES })
        + field('website', 'Website URL', pick('website'), { type: 'url', max: 2000, wide: true }) + field('notes', 'Notes', pick('notes'), { type: 'textarea', max: 10000, wide: true });
    } else {
      const contacts = store.data.contacts.filter(item => !item.archived || item.id === row.contactId);
      if (!contacts.length) { announce('Add a contact before scheduling a follow-up or logging activity.'); setView('contacts'); edit('contacts'); return; }
      controls = field('contactId', 'Contact', pick('contactId'), { required: true, wide: true, values: [['', 'Choose a contact'], ...contacts.map(item => [item.id, `${item.name}${item.firmId ? ` · ${firmName(item.firmId)}` : ''}`])] });
      if (kind === 'activities') controls += field('kind', 'Activity type', pick('kind') || 'Email', { values: ACTIVITY_TYPES }) + field('date', 'Date', pick('date') || localDay(), { type: 'date', required: true }) + field('note', 'What happened?', pick('note'), { required: true, type: 'textarea', max: 10000, wide: true });
      else controls += field('title', 'Next step', pick('title'), { required: true }) + field('dueDate', 'Due date', pick('dueDate') || localDay(), { type: 'date', required: true });
    }
    const label = { contacts: 'contact', firms: 'firm', activities: 'activity', tasks: 'follow-up' }[kind];
    openDialog(`${id ? 'Edit' : kind === 'activities' ? 'Log' : 'Add'} ${label}`, formMarkup('crm-record-form', `<p class="crm-form-hint">${kind === 'activities' ? 'Record outreach you completed. Nothing is sent from this form.' : 'Required fields are marked *.'}</p><div class="crm-form-grid">${controls}</div>`, `${button('close-dialog', 'Cancel')}<button type="submit" class="primary">Save ${label}</button>`), { type: 'record', kind, id, completedAt: row.completedAt || '' });
  }
  function draftDialog(contactId) {
    if (store.error) { announce(store.error, true); return; }
    const contact = record('contacts', contactId);
    if (!contact?.email) { announce('Add an email address to this contact before drafting an email.', true); return; }
    let draft;
    try { draft = readDrafts(storage).get(contactId) || draftTemplate(contact); } catch (error) { announce(error.message, true); return; }
    openDialog(`Email ${contact.name}`, formMarkup('crm-draft-form', `<p class="crm-form-hint">Nothing is sent from here. Copy the message or open it in your mail app, then log it as sent.</p><div class="crm-form-grid"><label class="crm-wide" for="crm-draft-to"><span>To</span><input id="crm-draft-to" type="email" value="${esc(contact.email)}" readonly></label>${field('subject', 'Subject', draft.subject, { required: true, max: DRAFT_LIMITS.subject, wide: true })}${field('body', 'Message', draft.body, { type: 'textarea', required: true, max: DRAFT_LIMITS.body, wide: true })}</div><p id="crm-draft-status" class="crm-secondary" role="status"></p>`, `${button('draft-discard', 'Discard')}${button('draft-copy', 'Copy')}${button('draft-mail', 'Open in mail app')}${button('draft-sent', 'Log as sent')}<button type="submit" class="primary">Save draft</button>`), { type: 'draft', contactId });
    $('#crm-field-body').rows = 10;
    $('#crm-field-subject').focus();
  }
  // Copying or opening keeps the draft; only Log as sent records outreach.
  async function draftAction(name, node) {
    const form = $('#crm-draft-form'), { contactId, expected } = dialogState, contact = record('contacts', contactId);
    const value = { subject: form.elements.subject.value, body: form.elements.body.value };
    const contactIds = new Set(store.data.contacts.map(row => row.id));
    // A failed save (storage full) must not block copying or opening; closing still warns about unsaved changes.
    const keep = () => writeDraft(storage, contactId, value, { contactIds }).then(() => { dialogSnapshot = snapshotForm(); }, () => {});
    if (name === 'draft-discard') {
      if (!confirm('Discard this email draft? Your contact and conversation history stay unchanged.')) return;
      await writeDraft(storage, contactId, null, { contactIds });
      closeDialog(true); renderDetail(); announce('Draft discarded.');
    } else if (name === 'draft-copy') {
      await keep();
      try { await navigator.clipboard.writeText(value.body); $('#crm-draft-status').textContent = 'Message copied. Paste it into your email.'; }
      catch { form.elements.body.focus(); form.elements.body.select(); $('#crm-draft-status').textContent = 'Select and copy the message below.'; }
    } else if (name === 'draft-mail') {
      await keep();
      const link = document.createElement('a');
      link.href = `mailto:${encodeURIComponent(contact.email)}?subject=${encodeURIComponent(value.subject)}&body=${encodeURIComponent(value.body)}`;
      link.click();
      $('#crm-draft-status').textContent = 'Opening your mail app. After you send the email, choose Log as sent.';
    } else if (name === 'draft-sent') {
      if (!form.elements.subject.reportValidity()) return;
      busy = true; node.disabled = true;
      await store.save('activities', { contactId, kind: 'Email', date: localDay(), note: `Sent: ${value.subject.trim()}` }, '', expected);
      busy = false; closeDialog(true);
      let cleared = true;
      try { await writeDraft(storage, contactId, null, { contactIds }); } catch { cleared = false; }
      view = 'contacts'; selected = contactId; render();
      announce(cleared ? 'Email logged in conversation history. The draft was cleared.' : 'Email logged in conversation history. The draft could not be cleared; discard it from the contact.', !cleared);
      $('#crm-detail-title')?.focus({ preventScroll: true });
    }
  }
  function download(content, filename, type) {
    const url = URL.createObjectURL(new Blob([content], { type }));
    const a = document.createElement('a'); a.href = url; a.download = filename; a.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }
  function dataDialog() {
    openDialog('Manage data', `<p class="crm-form-hint">Networking records are saved in this browser.</p><section class="crm-data-section"><h3>Export</h3><p>Back up all Networking records, including archived items. Resumes, jobs and Coach chats are separate.</p><div class="crm-data-actions">${button('backup', `${icon('data')}Download backup`)}${button('csv-export', 'Export contacts CSV')}</div></section><section class="crm-data-section"><h3>Import contacts</h3><p>Review a CSV before adding contacts. Existing contacts stay.</p><label class="crm-file-label" for="crm-import-file">Choose CSV file<input type="file" id="crm-import-file" accept=".csv,text/csv"></label></section><section class="crm-data-section"><h3>Restore backup</h3><p>Replaces all Networking records. Download a backup first.</p><label class="crm-file-label" for="crm-restore-file">Choose backup file<input type="file" id="crm-restore-file" accept=".json,application/json"></label></section>`, { type: 'data' });
  }
  async function gmailRequest(action, data = {}) {
    const response = await fetch(`/api/crm/gmail/${action}`, { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-CRM-Request': '1' }, body: JSON.stringify(data), signal: AbortSignal.timeout(action === 'preview' ? 600000 : 30000) });
    const result = await response.json();
    if (!response.ok) throw new Error(result.error?.message || 'Gmail could not complete this request. Try again.');
    return result;
  }
  function gmailDialog(contactId = selected) {
    const contacts = store.data.contacts.filter(row => !row.archived && row.email);
    const contact = contacts.find(row => row.id === contactId) || contacts[0];
    const request = contact ? `Use the Gmail connector to find up to 25 recent messages between my Gmail account and ${contact.email}. Export only verified message headers to a downloadable JSON file: {"version":1,"account":"my actual Gmail address","contactEmail":${JSON.stringify(contact.email)},"messages":[{"id":"actual Gmail message ID","threadId":"actual Gmail thread ID","date":"UTC ISO timestamp","subject":"subject header","from":"From header","to":"To header"}]}. Use the actual hexadecimal Gmail IDs, unique messages, UTC dates, and single-line headers. Include only messages whose From and To headers contain both addresses. Do not include bodies, snippets, attachments, or extra fields, and do not invent missing information. Do not send or modify email. If the connector cannot provide these fields, explain the limitation instead of creating a file.` : '';
    openDialog('Import Gmail export', `<p class="crm-form-hint">Requires a connected Gmail app in Codex and a contact email.</p>${contact ? `<label for="crm-gmail-contact">Contact<select id="crm-gmail-contact">${options(contacts.map(row => [row.id, `${row.name} · ${row.email}`]), contact.id)}</select></label><section class="crm-data-section"><h3>Get an export</h3><p>Copy this request into your Codex conversation.</p>${button('gmail-copy', 'Copy request')}<details><summary>View request</summary><textarea id="crm-gmail-request" aria-label="Request for Codex" rows="5" readonly>${esc(request)}</textarea></details><p id="crm-gmail-copy-status" role="status"></p></section><section class="crm-data-section"><h3>Import the file</h3><label class="crm-file-label" for="crm-gmail-export">Choose the JSON file from Codex<input id="crm-gmail-export" type="file" accept=".json,application/json"></label><p>Headers only. Nothing is added until you choose messages.</p></section>` : `<p>Add a contact with an email address first.</p>${button('new-contact', 'Add contact', '', 'primary')}`}<footer>${button('gmail-direct', 'Connect with your Google OAuth client', attrs('contact', contact?.id || ''), 'quiet')}</footer>`, { type: 'gmail-assisted', contactId: contact?.id || '' });
  }
  async function gmailDirect(contactId = '') {
    openDialog('Connect your Gmail OAuth client', '<p class="crm-form-hint" role="status">Checking the local Gmail connection…</p>', { type: 'gmail', contactId });
    await gmailStatus();
  }
  async function gmailStatus() {
    const state = dialogState;
    try {
      const result = await gmailRequest('status');
      if (dialogState !== state || state?.type !== 'gmail') return;
      gmailSettings(result);
      if (result.pending) gmailTimer = setTimeout(gmailStatus, 2000);
    } catch (error) { if (dialogState === state) $('#crm-dialog-error').textContent = error.message; }
  }
  function gmailSettings(result) {
    const body = $('#crm-dialog-body');
    // Keep the focused controls intact while waiting for Google's callback.
    const stateKey = `${result.connected}:${result.pending}:${result.error}`;
    if (body.dataset.gmailState === stateKey) return;
    body.dataset.gmailState = stateKey;
    if (result.connected) {
      body.innerHTML = `<p class="crm-form-hint" role="status">Connected as <strong>${esc(result.email)}</strong>.</p><p class="crm-secondary">Review selected email headers before adding them to a contact. Bodies and attachments stay in Gmail.</p><p class="crm-secondary">Access is kept in this local server’s memory until ${esc(new Date(result.expiresAt).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }))}, or until the server stops. Imported history stays in this browser.</p><footer>${dialogState.contactId ? button('gmail-direct-preview', 'Review Gmail history', attrs('contact', dialogState.contactId), 'primary') : ''}${button('gmail-disconnect', 'Disconnect locally')}${button('close-dialog', 'Done', '', 'primary')}</footer>`;
    } else if (result.pending) {
      body.innerHTML = `<p class="crm-form-hint" role="status">Finish signing in with Google in your default browser. Then return here.</p><p class="crm-secondary">The request expires after five minutes. Only approve an account you want to connect to this CRM.</p>${dialogState.authorizationUrl ? `<p><a href="${esc(dialogState.authorizationUrl)}" target="_blank" rel="noopener noreferrer">Open Google sign-in</a></p><p class="crm-secondary">If an embedded browser is blocked by Google, copy that link into your normal browser.</p>` : ''}<footer>${button('gmail-disconnect', 'Cancel sign-in')}</footer>`;
    } else {
      body.innerHTML = `<p class="crm-form-hint">Bring email history into your contact records. You choose the messages to import.</p><p class="crm-secondary">Google requires your own Desktop OAuth client file. It is generated in your Google Cloud project; there is no shared public file.</p><ol class="crm-setup-steps"><li>In <a href="https://console.cloud.google.com/apis/library/gmail.googleapis.com" target="_blank" rel="noopener noreferrer">Google Cloud</a>, enable Gmail API.</li><li>Configure the OAuth consent screen and add your Gmail address as a test user.</li><li>Create an OAuth client of type <strong>Desktop app</strong> and download its JSON.</li></ol><label class="crm-file-label" for="crm-gmail-client">Choose Desktop OAuth client JSON<input type="file" id="crm-gmail-client" accept=".json,application/json"></label><p class="crm-secondary">The file stays in local server memory. Google asks for read-only mailbox access so the app can search by contact. The app fetches headers and dates; it cannot send, delete, or label mail.</p><p class="crm-secondary">Codex’s Gmail connector is separate from this app connection.</p>`;
    }
    $('#crm-dialog-error').textContent = result.error || '';
    dialogSnapshot = '';
  }
  async function gmailPreview(contactId, pageToken = '') {
    const contact = record('contacts', contactId);
    if (!contact?.email) throw new Error('Add an email address to this contact first.');
    if (!pageToken) openDialog(`Gmail history · ${contact.name}`, '<p class="crm-form-hint" role="status">Loading email headers from Gmail…</p>', { type: 'gmail-preview', contactId });
    else $('#crm-dialog-body').innerHTML = '<p class="crm-form-hint" role="status">Loading the next page…</p>';
    const state = dialogState;
    try {
      const preview = await gmailRequest('preview', { email: contact.email, pageToken });
      if (dialogState !== state) return;
      state.preview = preview; state.expected = store.raw;
      renderGmailReview(contactId, preview);
    } catch (error) {
      if (dialogState === state) { $('#crm-dialog-body').innerHTML = `${button('gmail', 'Manage Gmail connection')}`; $('#crm-dialog-error').textContent = error.message; }
    }
  }
  function renderGmailReview(contactId, preview) {
    const contact = record('contacts', contactId);
    const imported = id => store.data.activities.some(row => row.contactId === contactId && row.gmail?.account.toLowerCase() === preview.account.toLowerCase() && row.gmail?.messageId === id);
    const fresh = preview.messages.filter(row => !imported(row.id));
    $('#crm-dialog-body').innerHTML = `<p class="crm-form-hint">Mail between <strong>${esc(preview.account)}</strong> and <strong>${esc(contact.email)}</strong>. Choose messages to add. Bodies and attachments are not imported.</p>${preview.messages.length ? formMarkup('crm-gmail-import', `<div class="crm-gmail-messages">${preview.messages.map(row => `<label class="crm-gmail-message"><input type="checkbox" name="message" value="${esc(row.id)}"${imported(row.id) ? ' disabled' : ''}><span><strong>${esc(row.subject || '(No subject)')}</strong><small>${esc(new Date(row.date).toLocaleString())}</small><small>From: ${esc(row.from)}</small><small>To: ${esc(row.to)}</small>${imported(row.id) ? '<small>Already imported</small>' : ''}</span></label>`).join('')}</div>`, `${button('close-dialog', 'Close')}${dialogState.type === 'gmail-preview' ? button('gmail-next', 'Next page', preview.nextPageToken ? '' : 'disabled') : ''}<button type="submit" class="primary"${fresh.length ? '' : ' disabled'}>Import selected</button>`) : '<p>No messages found for this contact.</p>'}<p class="crm-secondary">Nothing changes in Gmail. Imported entries become part of your local CRM and its backups.</p>`;
    dialogSnapshot = snapshotForm(); $('#crm-dialog-body input:not(:disabled), #crm-dialog-body button')?.focus();
  }
  function mappingForm() {
    $('#crm-dialog-title').textContent = 'Map contact columns';
    $('#crm-dialog-body').innerHTML = formMarkup('crm-map-form', `<p class="crm-form-hint">${csv.rows.length} row${csv.rows.length === 1 ? '' : 's'} found. Map Name and any other fields you want to import.</p><div class="crm-form-grid">${CSV_FIELDS.map(name => field(name, name === 'name' ? 'Name' : name === 'linkedin' ? 'Profile URL' : name[0].toUpperCase() + name.slice(1), String(csv.headers.findIndex(header => header.toLowerCase() === name)), { values: [[-1, 'Skip this field'], ...csv.headers.map((header, index) => [String(index), header])] })).join('')}</div>`, `${button('close-dialog', 'Cancel')}<button type="submit" class="primary">Preview import</button>`);
    dialogSnapshot = snapshotForm(); $('#crm-field-name').focus();
  }
  function importPreview() {
    $('#crm-dialog-title').textContent = 'Review contact import';
    $('#crm-dialog-body').innerHTML = `<p class="crm-form-hint"><strong>${importPlan.added} contact${importPlan.added === 1 ? '' : 's'} to add.</strong> ${importPlan.preview.length - importPlan.added} duplicate${importPlan.preview.length - importPlan.added === 1 ? '' : 's'} skipped. Duplicate email addresses, or matching names and firms without email, keep the existing contact. No existing records will be replaced.</p><div class="crm-import-preview" tabindex="0" role="region" aria-label="Import preview"><table><caption class="visually-hidden">First 50 import rows</caption><thead><tr><th scope="col">Row</th><th scope="col">Name</th><th scope="col">Result</th></tr></thead><tbody>${importPlan.preview.slice(0, 50).map(row => `<tr><td>${row.row}</td><td>${esc(row.name)}</td><td>${esc(row.result)}</td></tr>`).join('')}</tbody></table></div>${importPlan.preview.length > 50 ? '<p class="crm-form-hint">Preview shows the first 50 rows. Every row was validated.</p>' : ''}<footer>${button('map-again', 'Back to mapping')}${button('commit-import', `Add ${importPlan.added} contact${importPlan.added === 1 ? '' : 's'}`, !importPlan.added ? 'disabled' : '', 'primary')}</footer>`;
    dialogSnapshot = ''; $('[data-crm-action="commit-import"]')?.focus();
  }
  async function submit(event) {
    event.preventDefault();
    if (busy) return;
    $('#crm-dialog-error').textContent = '';
    if (event.target.id === 'crm-map-form') {
      try {
        const mapping = Object.fromEntries([...new FormData(event.target)].map(([name, value]) => [name, Number(value)]));
        importPlan = previewContacts(csv, mapping, store.data); importPreview();
      } catch (error) { $('#crm-dialog-error').textContent = error.message; }
      return;
    }
    if (event.target.id === 'crm-gmail-import') {
      const ids = new FormData(event.target).getAll('message');
      if (!ids.length) { $('#crm-dialog-error').textContent = 'Select at least one message to import.'; return; }
      busy = true; const save = event.target.querySelector('[type=submit]'); save.disabled = true;
      try {
        const count = await store.importGmail(dialogState.contactId, dialogState.preview, ids, dialogState.expected);
        busy = false; closeDialog(true); renderDetail(); announce(`${count} email${count === 1 ? '' : 's'} added to conversation history.`);
      } catch (error) { $('#crm-dialog-error').textContent = error.message; }
      finally { busy = false; save.disabled = false; }
      return;
    }
    if (event.target.id === 'crm-draft-form') {
      const contactId = dialogState.contactId;
      try {
        await writeDraft(storage, contactId, { subject: event.target.elements.subject.value, body: event.target.elements.body.value }, { contactIds: new Set(store.data.contacts.map(row => row.id)) });
        closeDialog(true); renderDetail(); announce('Draft saved. Open it again from the contact.');
      } catch (error) { $('#crm-dialog-error').textContent = error.message; }
      return;
    }
    if (event.target.id !== 'crm-record-form') return;
    const { kind, id, expected, completedAt } = dialogState;
    const value = Object.fromEntries(new FormData(event.target));
    if (kind === 'tasks') value.completedAt = completedAt;
    busy = true; const save = event.target.querySelector('[type=submit]'); save.disabled = true;
    try {
      const directoryIndex = kind === 'contacts' && /^directory:\d+$/.test(value.firmId) ? Number(value.firmId.slice(10)) : -1;
      const row = directoryIndex >= 0
        ? await store.saveContactWithFirm(value, firmDirectory[directoryIndex], id, expected)
        : await store.save(kind, value, id, expected);
      busy = false; closeDialog(true);
      if (kind === 'activities') { view = 'contacts'; selected = row.contactId; }
      else if (kind === 'tasks' && view === 'contacts') selected = row.contactId;
      else { view = kind; selected = row.id; }
      render(); announce('Record saved.'); $('#crm-detail-title')?.focus({ preventScroll: true });
    } catch (error) { $('#crm-dialog-error').textContent = error.message; }
    finally { busy = false; save.disabled = false; }
  }
  async function action(event) {
    const nav = event.target.closest('[data-crm-view]');
    if (nav) { setView(nav.dataset.crmView); return; }
    const node = event.target.closest('[data-crm-action]');
    if (!node || busy) return;
    const { crmAction: name, id, kind, contact, firm } = node.dataset;
    try {
      if (name === 'more-history') { historyLimit += 50; renderDetail(); return; }
      if (name === 'more-tasks') { taskLimit += 30; renderDetail(); return; }
      if (name === 'select') { historyLimit = 50; taskLimit = 30; selected = id; renderList(); renderDetail(); $('#crm-detail-title').focus({ preventScroll: true }); return; }
      if (name === 'close-detail') { const old = selected; selected = ''; render(); root.querySelector(`[data-id="${CSS.escape(old)}"]`)?.focus({ preventScroll: true }); return; }
      if (name === 'resume') { hide(); openResume(id); return; }
      if (name === 'tailor') { hide(); openTailor(node.dataset.resume, node.dataset.job); return; }
      if (name === 'contact') { view = 'contacts'; selected = id; filter = 'active'; query = ''; $('#crm-search').value = ''; render(); $('#crm-detail-title')?.focus(); return; }
      if (name === 'add') { edit(view); return; }
      if (name === 'new-contact') { edit('contacts', '', { firmId: firm || '' }); return; }
      if (name === 'new-activity') { edit('activities', '', { contactId: contact }); return; }
      if (name === 'new-task') { edit('tasks', '', { contactId: contact }); return; }
      if (name === 'edit') { edit(kind, id); return; }
      if (name === 'clear') { setView(view); return; }
      if (name === 'next' || name === 'previous') { page += name === 'next' ? 1 : -1; renderList(); $('#crm-results').focus(); return; }
      if (name === 'data' || name === 'import-contacts') {
        dataDialog();
        if (name === 'import-contacts') $('#crm-import-file').focus();
        return;
      }
      if (name === 'gmail') { await gmailDialog(); return; }
      if (name === 'gmail-preview') { gmailDialog(contact); return; }
      if (name === 'gmail-direct') { await gmailDirect(contact); return; }
      if (name === 'gmail-direct-preview') { await gmailPreview(contact); return; }
      if (name === 'gmail-copy') {
        const state = dialogState, text = $('#crm-gmail-request').value;
        try { await navigator.clipboard.writeText(text); if (dialogState !== state) return; $('#crm-gmail-copy-status').textContent = 'Request copied. Paste it into Codex.'; }
        catch { if (dialogState !== state) return; $('#crm-gmail-request').closest('details').open = true; $('#crm-gmail-request').focus(); $('#crm-gmail-request').select(); $('#crm-gmail-copy-status').textContent = 'Select and copy the request below.'; }
        return;
      }
      if (name === 'gmail-next') {
        if (snapshotForm() !== dialogSnapshot && !confirm('Go to the next page without importing these selections?')) return;
        await gmailPreview(dialogState.contactId, dialogState.preview.nextPageToken); return;
      }
      if (name === 'gmail-disconnect') {
        clearTimeout(gmailTimer); const contactId = dialogState.contactId; await gmailRequest('disconnect'); await gmailDirect(contactId); return;
      }
      if (name === 'close-dialog') { closeDialog(); return; }
      if (name === 'draft-email') { draftDialog(contact); return; }
      if (name.startsWith('draft-')) { await draftAction(name, node); return; }
      if (name === 'map-again') { mappingForm(); return; }
      if (name === 'reload') { store.reload(); render(); announce(store.error || 'Records reloaded.', Boolean(store.error)); return; }
      if (name === 'backup') {
        const raw = storage.getItem(CRM_KEY) ?? JSON.stringify(store.data, null, 2);
        download(raw, `recruiting-crm-${localDay()}.json`, 'application/json'); return;
      }
      if (name === 'csv-export') { download(contactsCsv(store.data), `crm-contacts-${localDay()}.csv`, 'text/csv;charset=utf-8'); return; }
      busy = true; node.disabled = true;
      if (name === 'archive') {
        const row = record(kind, id); await store.archive(kind, id, !row.archived);
        announce(row.archived ? 'Record restored.' : 'Record archived. Use the Archived filter to restore it.');
      } else if (name === 'complete') {
        const row = record('tasks', id); await store.complete(id, !row.completedAt);
        announce(row.completedAt ? 'Follow-up reopened.' : 'Follow-up completed.');
      } else if (name === 'commit-import') {
        await store.write(() => importPlan.candidate, dialogState.expected);
        const count = importPlan.added; busy = false; closeDialog(true); view = 'contacts'; filter = 'active'; selected = ''; query = ''; $('#crm-search').value = ''; announce(`${count} contact${count === 1 ? '' : 's'} added. Existing contacts kept.`);
      } else if (name === 'commit-restore') {
        if (!$('#crm-confirm-restore').checked) throw new Error('Confirm that this backup will replace CRM records only.');
        await store.restore(restoreRaw, dialogState.expected); busy = false; closeDialog(true); selected = ''; announce('CRM backup restored. Resume data was not changed.');
      }
      render();
      if (!$('#crm-dialog').open) contentHeading().focus({ preventScroll: true });
    } catch (error) {
      if ($('#crm-dialog').open) $('#crm-dialog-error').textContent = error.message;
      else announce(error.message, true);
    } finally { busy = false; node.disabled = false; }
  }

  fetch('/api/firm-directory').then(response => {
    if (!response.ok) throw new Error('Firm directory unavailable');
    return response.json();
  }).then(data => {
    if (!Array.isArray(data.firms) || data.firms.length > 200 || data.firms.some(firm => !firm || typeof firm.name !== 'string' || !firm.name.trim() || firm.name.length > 200 || !FIRM_TYPES.includes(firm.type) || typeof firm.website !== 'string')) throw new Error('Invalid firm directory');
    firmDirectory = data.firms;
    directoryState = 'ready';
  }).catch(() => { directoryState = 'error'; }).finally(() => {
    const select = $('#crm-field-firmId');
    if (!select) return;
    const value = select.value;
    select.innerHTML = firmOptions(value);
    $('#crm-firm-hint').textContent = directoryState === 'error' ? 'Firm directory unavailable. Your saved firms still work.' : 'Choosing a directory firm adds it when you save the contact.';
  });
  root.addEventListener('click', action);
  root.addEventListener('submit', submit);
  root.addEventListener('keydown', event => event.stopPropagation());
  $('#crm-add').addEventListener('click', () => edit(view));
  $('#crm-search').addEventListener('input', event => { query = event.target.value.trim(); page = 0; renderList(); });
  $('#crm-sort').addEventListener('change', event => { sort = event.target.value; page = 0; renderList(); });
  $('#crm-filter').addEventListener('change', event => { filter = event.target.value; page = 0; selected = ''; renderList(); renderDetail(); });
  $('#crm-dialog').addEventListener('cancel', event => { event.preventDefault(); closeDialog(); });
  root.addEventListener('change', async event => {
    if (event.target.id === 'crm-gmail-contact') { gmailDialog(event.target.value); return; }
    if (!['crm-import-file', 'crm-restore-file', 'crm-gmail-client', 'crm-gmail-export'].includes(event.target.id)) return;
    const file = event.target.files[0], state = dialogState;
    if (!file) return;
    const read = ++fileRead;
    try {
      if (event.target.id === 'crm-gmail-export' && file.size > 131072) throw new Error('Choose a Gmail export smaller than 128 KB.');
      if (file.size > (event.target.id === 'crm-gmail-client' ? 16384 : CRM_LIMIT_BYTES)) throw new Error(event.target.id === 'crm-gmail-client' ? 'Choose the small Desktop OAuth JSON downloaded from Google Cloud.' : 'Choose a file smaller than 5 MB.');
      const raw = await file.text();
      if (dialogState !== state || read !== fileRead || !$('#crm-dialog').open) return;
      $('#crm-dialog-error').textContent = '';
      if (event.target.id === 'crm-gmail-export') {
        const contact = record('contacts', state.contactId);
        const preview = parseGmailExport(raw, contact?.email);
        state.preview = preview;
        $('#crm-dialog-title').textContent = `Review Gmail history · ${contact.name}`;
        renderGmailReview(state.contactId, preview);
      }
      else if (event.target.id === 'crm-gmail-client') {
        event.target.disabled = true;
        let client; try { client = JSON.parse(raw); } catch { throw new Error('This file is not valid JSON. Choose the Desktop OAuth client file from Google Cloud.'); }
        const result = await gmailRequest('connect', { client });
        if (dialogState !== state) return;
        state.authorizationUrl = result.authorizationUrl; $('#crm-dialog-body').dataset.gmailState = ''; gmailSettings(result);
        gmailTimer = setTimeout(gmailStatus, 2000);
      }
      else if (event.target.id === 'crm-import-file') { csv = parseCsv(raw); mappingForm(); }
      else {
        const data = parseBackup(raw); restoreRaw = raw; dialogState.expected = storage.getItem(CRM_KEY);
        $('#crm-dialog-title').textContent = 'Review CRM restore';
        $('#crm-dialog-body').innerHTML = `<p class="crm-form-hint">This backup contains <strong>${data.contacts.length} contacts, ${data.firms.length} firms, ${data.activities.length} activities and ${data.tasks.length} follow-ups</strong>.</p><p>Restoring replaces all current CRM records. Resumes, saved jobs and Coach chats remain unchanged.</p>${button('backup', 'Download current CRM first')}<label class="crm-restore-confirm"><input type="checkbox" id="crm-confirm-restore">Replace my CRM records with this backup.</label><footer>${button('close-dialog', 'Cancel')}${button('commit-restore', 'Restore CRM backup', '', 'primary')}</footer>`;
        dialogSnapshot = ''; $('#crm-confirm-restore').focus();
      }
    } catch (error) { if (dialogState === state && read === fileRead) { $('#crm-dialog-error').textContent = error.message; event.target.disabled = false; event.target.value = ''; } }
  });
  window.addEventListener('storage', event => {
    if (event.key !== CRM_KEY && event.key !== null) return;
    if ($('#crm-dialog').open) $('#crm-dialog-error').textContent = 'Another tab changed the CRM. Your draft is kept here. Copy it before closing, then reload records and reopen the item.';
    else { store.reload(); render(); announce(store.error || 'CRM updated from another tab.', Boolean(store.error)); }
  });
  window.addEventListener('beforeunload', event => {
    if ($('#crm-dialog').open && snapshotForm() !== dialogSnapshot) { event.preventDefault(); event.returnValue = ''; }
  });
  document.addEventListener('visibilitychange', () => { if (!document.hidden && !root.hidden) { renderList(); renderDetail(); } });
  sectionNav.addEventListener('click', event => {
    const node = event.target.closest('button');
    if (!node) return;
    event.stopPropagation();
    if (node.getAttribute('aria-current') === 'page') return;
    const from = getComputedStyle(sectionIndicator).transform;
    if (node.hasAttribute('data-open-crm')) show();
    else { hide(); showResumes(); }
    // Reparenting across the dialog interrupts CSS transitions; animate from the visible position.
    if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
      sectionIndicator.animate([{ transform: from }, { transform: getComputedStyle(sectionIndicator).transform }], {
        duration: 240, easing: 'cubic-bezier(0.16, 1, 0.3, 1)',
      });
    }
  });
  return { show, hide };
}
