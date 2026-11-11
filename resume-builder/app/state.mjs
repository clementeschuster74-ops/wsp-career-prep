import { mergeSnapshots, same } from "./sync.mjs";
import { validFormatting, validDesignValue } from "./presentation.mjs";
import { normalizeBulletFormatting } from "./inline-format.mjs";
// The shareable demo must never load the earlier personal library.
export const STORAGE_KEY = "ai-resume-builder:team-demo:v1";
const UNDO_LIMIT = 60;
let limits;
export function configureStateLimits(value) {
  const keys = ["maxResumes", "maxBackupBytes", "maxFieldChars", "maxJobTextChars", "maxResumeNodes", "maxTargetCharacters", "maxImportSourceBytes", "maxRevisions", "maxNotesPerResume", "maxNoteChars"];
  if (!isObject(value) || !keys.every(key => Number.isSafeInteger(value[key]) && value[key] > 0)) throw new Error("State limits are missing from bootstrap.");
  limits = Object.freeze(Object.fromEntries(keys.map(key => [key, value[key]])));
}
const codepoints = value => [...value].length;
const bytes = value => new TextEncoder().encode(value).byteLength;
function stateError(code, message) { return Object.assign(new Error(message), {code}); }
// Example resumes ("demo-" ids, the same marker app.js uses) do not count against the resume limit.
export const ownResumeCount = resumes => resumes.filter(resume => !String(resume?.id).startsWith("demo-")).length;
export const validDocumentRef = ref => isObject(ref) && ref.schemaVersion === 1
  && typeof ref.documentId === "string" && ref.documentId.length > 0 && ref.documentId.length <= 512
  && Number.isSafeInteger(ref.revision) && ref.revision > 0
  && Object.keys(ref).every(key => ["schemaVersion", "documentId", "revision"].includes(key));
const PRESENTATION_VALUES = {
  preset: new Set(["classic", "wsp", "compact", "modern", "workday"]),
  accent: new Set(["ink", "primary-blue", "program-blue", "corporate-slate", "orange"]),
};

export const PRESENTATION_DEFAULTS = Object.freeze({ preset: "classic", accent: "ink" });
// The Resume score judges against good resumes in one of these fields (target.field; Finance when unset).
export const RESUME_FIELDS = new Map([["finance", "Finance"], ["marketing", "Marketing"], ["design", "Design"], ["software", "Software engineering"]]);

export function deepClone(value) {
  return typeof structuredClone === "function"
    ? structuredClone(value)
    : JSON.parse(JSON.stringify(value));
}

export function uid(prefix) {
  const token = globalThis.crypto?.randomUUID?.() || `${Date.now()}-${Math.random().toString(16).slice(2)}`;
  return `${prefix}-${token}`;
}

function now() {
  return new Date().toISOString();
}

export function normalizePresentation(resume) {
  const presentation = resume?.presentation || {};
  const legacyPreset = presentation.template;
  resume.presentation = {
    ...presentation,
    preset: PRESENTATION_VALUES.preset.has(presentation.preset)
      ? presentation.preset
      : PRESENTATION_VALUES.preset.has(legacyPreset) ? legacyPreset : PRESENTATION_DEFAULTS.preset,
    accent: PRESENTATION_VALUES.accent.has(presentation.accent)
      ? presentation.accent
      : PRESENTATION_DEFAULTS.accent,
  };
  if (validFormatting(presentation.format) && Object.keys(presentation.format).length) resume.presentation.format = { ...presentation.format };
  return resume;
}

export function findNode(resume, nodeId) {
  const walk = (nodes, parent = null) => {
    for (const node of nodes || []) {
      if (node.id === nodeId) return { node, parent };
      for (const key of ["entries", "details", "bullets"]) {
        const found = walk(node[key], node);
        if (found) return found;
      }
    }
    return null;
  };
  return walk(resume.sections);
}

// Parts the importer couldn't read (source.unread): "contact" or a section id, each with a reason. Editing a
// part or saying it's fixed clears it; an entry for a deleted section is dropped (the server prunes alike).
export function unreadParts(resume) {
  const parts = new Set(["contact", ...resume.sections.map(section => section.id)]);
  return (resume.source.unread || []).filter(item => parts.has(item.part));
}

function clearUnread(resume, part) {
  if (!resume.source.unread) return;
  const unread = unreadParts(resume).filter(item => item.part !== part);
  if (unread.length) resume.source.unread = unread;
  else delete resume.source.unread;
}

const unreadPartOf = (resume, nodeId) => {
  const section = resume.sections.find(item => item.id !== nodeId && findNode({ sections: [item] }, nodeId)); // Renaming isn't fixing.
  return section?.type === "personal" ? "contact" : section?.id;
};

export function editorItemHidden(node) {
  return node.hidden || (node.type === "personal" && Array.isArray(node.entries) && node.entries.length > 0 && node.entries.every(entry => entry.hidden));
}

export function childCollection(resume, nodeId) {
  const sectionIndex = resume.sections.findIndex((section) => section.id === nodeId);
  if (sectionIndex >= 0) return { list: resume.sections, index: sectionIndex, parent: null };
  const walk = (nodes) => {
    for (const parent of nodes || []) {
      for (const key of ["entries", "details", "bullets"]) {
        const list = parent[key];
        if (!Array.isArray(list)) continue;
        const index = list.findIndex((node) => node.id === nodeId);
        if (index >= 0) return { list, index, parent };
        const found = walk(list);
        if (found) return found;
      }
    }
    return null;
  };
  return walk(resume.sections);
}

function repairLegacyTransactionOwner(resume) {
  if (resume.documentRef) return; // The saved DOCX owns native document structure.
  const source = childCollection(resume, "tx-kirtland");
  const owner = findNode(resume, "exp-kirtland")?.node;
  const group = source?.list[source.index];
  if (group?.type !== "transaction" || owner?.type !== "experience" || !Array.isArray(owner.bullets) || source.parent === owner) return;
  // Stable IDs retain ownership even after the old standalone row was reordered.
  for (let ancestor = source.parent; ancestor; ancestor = findNode(resume, ancestor.id)?.parent) {
    if (ancestor.hidden) group.hidden = true; // Moving out of a hidden section must not reveal its content.
  }
  source.list.splice(source.index, 1);
  owner.bullets.push(group);
}

// All move surfaces use the same destinations; structured activities stay intact.
export function moveDestination(resume, nodeId, parentId, { toJob = false } = {}) {
  const source = childCollection(resume, nodeId);
  const parent = findNode(resume, parentId)?.node;
  if (!source?.parent || !parent || nodeId === parentId) return null;
  const node = source.list[source.index];
  // A bullet's claims belong to its item; only the explicit "Move to another job" action moves one to another job.
  if (node.type === "bullet" && source.parent.id !== parentId && !(toJob && parent.type === "experience")) return null;
  if (node.type === "transaction" && Array.isArray(source.parent.bullets) && source.parent.id !== parentId) return null;
  if (Array.isArray(parent.entries)) {
    if (parent.type === "experience" && ["experience", "transaction"].includes(node.type)) return { list: parent.entries, type: node.type };
    if (parent.type === "education" && node.type === "education") return { list: parent.entries, type: node.type };
    if (parent.type === "skills" && ["labeled", "detail", "bullet"].includes(node.type)) return { list: parent.entries, type: "labeled" };
  }
  if (node.type === "transaction" && parent.type === "experience" && Array.isArray(parent.bullets)) {
    return { list: parent.bullets, type: "transaction" };
  }
  if (["bullet", "labeled", "detail"].includes(node.type)) {
    if (Array.isArray(parent.bullets)) return { list: parent.bullets, type: "bullet" };
    if (Array.isArray(parent.details)) return { list: parent.details, type: "detail" };
  }
  return null;
}

// The contact header stays first on the page.
export const contactPinned = (resume, list, from, to) => list === resume.sections && list[0]?.type === "personal" && from !== to && (from === 0 || to === 0);

function snapshot(resume) {
  return deepClone(resume);
}

function canonicalJson(value) {
  if (Array.isArray(value)) return `[${value.map(canonicalJson).join(",")}]`;
  if (value && typeof value === "object") {
    return `{${Object.keys(value).sort().map((key) => `${JSON.stringify(key)}:${canonicalJson(value[key])}`).join(",")}}`;
  }
  return JSON.stringify(value);
}

function comparable(resume) {
  const value = deepClone(resume);
  delete value.updatedAt;
  delete value.revision;
  return canonicalJson(value);
}

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isText(value, required = false, maximum = limits.maxFieldChars) {
  return typeof value === "string"
    && codepoints(value) <= maximum
    && (!required || value.trim().length > 0)
    && !/[\u0000-\u0008\u000e-\u001f\ud800-\udfff]/u.test(value);
}

function validCandidateShape(resume, { allowImportSourceProvenance = false, allowMetadata = false, metadataSource } = {}) {
  const peers = new WeakMap();
  const pair = (value, source) => {
    if (!value || typeof value !== "object") return;
    peers.set(value, source);
    for (const [key, child] of Object.entries(value)) {
      if (Array.isArray(child)) child.forEach((item, index) => pair(item, item?.id ? source?.[key]?.find?.(other => other?.id === item.id) : source?.[key]?.[index]));
      else pair(child, source?.[key]);
    }
  };
  pair(resume, metadataSource);
  const hasKeys = (value, required, optional = []) => {
    if (!isObject(value) || !required.every(key => Object.hasOwn(value, key))) return false;
    const allowed = new Set([...required, ...optional]);
    return Object.keys(value).every(key => allowed.has(key) || (safeJson(value[key]) && (allowMetadata || (Object.hasOwn(peers.get(value) || {}, key) && canonicalJson(value[key]) === canonicalJson(peers.get(value)[key])))));
  };
  const topKeys = ["schemaVersion", "id", "title", "kind", "baseResumeId", "createdAt", "updatedAt", "revision", "source", "target", "reviewFlags", "sections", "presentation"];
  if (!hasKeys(resume, topKeys)
    || (Object.hasOwn(resume, "documentRef") && !validDocumentRef(resume.documentRef))
    || resume.schemaVersion !== 1
    || !isText(resume.id, true)
    || !isText(resume.title, true)
    || !isText(resume.kind, true)
    || !(resume.baseResumeId === null || isText(resume.baseResumeId, true))
    || !isText(resume.createdAt, true)
    || !isText(resume.updatedAt, true)
    || !Number.isInteger(resume.revision) || resume.revision < 0
    || !hasKeys(resume.source, ["kind", "label", "needsReview"], ["sha256", "sizeBytes", "unread"])
    || (Object.hasOwn(resume.source, "unread") && !(Array.isArray(resume.source.unread) && resume.source.unread.length <= 20
      && resume.source.unread.every(item => hasKeys(item, ["part", "reason"]) && isText(item.part, true) && isText(item.reason, true, 200))))
    || !isText(resume.source.kind, true) || !isText(resume.source.label)
    || typeof resume.source.needsReview !== "boolean"
    || ((allowImportSourceProvenance || Object.hasOwn(resume.source, "sha256") || Object.hasOwn(resume.source, "sizeBytes")) && (!hex64(resume.source.sha256)
      || !Number.isInteger(resume.source.sizeBytes)
      || resume.source.sizeBytes < 1
      || resume.source.sizeBytes > limits.maxImportSourceBytes))
    || !hasKeys(resume.target, ["role", "company", "jobText"], ["field"])
    || (![resume.target.role, resume.target.company].every((value) => isText(value)) || !isText(resume.target.jobText, false, limits.maxJobTextChars))
    || (Object.hasOwn(resume.target, "field") && !RESUME_FIELDS.has(resume.target.field))
    || !hasKeys(resume.presentation, ["preset", "accent"], ["format"])
    || (Object.hasOwn(resume.presentation, "format") && !validFormatting(resume.presentation.format))
    || !PRESENTATION_VALUES.preset.has(resume.presentation.preset)
    || !PRESENTATION_VALUES.accent.has(resume.presentation.accent)
    || !Array.isArray(resume.reviewFlags)
    || !resume.reviewFlags.every((flag) => hasKeys(flag, ["id", "severity", "message"])
      && isText(flag.id, true) && isText(flag.severity, true) && isText(flag.message, true))
    || !Array.isArray(resume.sections)) return false;

  const seen = new Set();
  let count = 0;
  const register = (node) => {
    count += 1;
    if (count > limits.maxResumeNodes || !isText(node.id, true) || seen.has(node.id)) return false;
    seen.add(node.id);
    return typeof node.hidden === "boolean";
  };
  const textFields = (node, fields) => fields.every((field) => isText(node[field]));
  const validBullet = (node) => hasKeys(node, ["id", "type", "text", "level", "hidden"], ["fitMode", "targetLines", "targetCharacters", "formatting"])
    && node.type === "bullet" && register(node) && isText(node.text)
    && (!Object.hasOwn(node, "formatting") || Boolean(normalizeBulletFormatting(node.formatting?.text, node.formatting)))
    && (node.level === 0 || node.level === 1)
    && (!Object.hasOwn(node, "fitMode") || node.fitMode === "lines" || node.fitMode === "characters")
    && (!Object.hasOwn(node, "targetLines") || (Number.isInteger(node.targetLines) && node.targetLines >= 1 && node.targetLines <= 6))
    && (!Object.hasOwn(node, "targetCharacters") || (Number.isInteger(node.targetCharacters) && node.targetCharacters >= 1 && node.targetCharacters <= limits.maxTargetCharacters));
  const validTransaction = (node) => hasKeys(node, ["id", "type", "title", "hidden", "bullets"])
    && node.type === "transaction" && register(node) && isText(node.title)
    && Array.isArray(node.bullets) && node.bullets.every(validBullet);
  const validEntry = (node, sectionType) => {
    if (!isObject(node)) return false;
    if (sectionType === "personal") {
      return hasKeys(node, ["id", "type", "name", "address", "phone", "email", "hidden"], ["website", "workPreferences"])
        && node.type === "personal" && register(node) && textFields(node, ["name", "address", "phone", "email"])
        && ["website", "workPreferences"].every(field => !Object.hasOwn(node, field) || isText(node[field]));
    }
    if (sectionType === "education") {
      return hasKeys(node, ["id", "type", "organization", "location", "date", "degree", "gpa", "hidden", "details"])
        && node.type === "education" && register(node) && textFields(node, ["organization", "location", "date", "degree", "gpa"])
        && Array.isArray(node.details) && node.details.every((detail) => hasKeys(detail, ["id", "type", "label", "value", "hidden"])
          && detail.type === "detail" && register(detail) && textFields(detail, ["label", "value"]));
    }
    if (sectionType === "skills") {
      return hasKeys(node, ["id", "type", "label", "value", "hidden"])
        && node.type === "labeled" && register(node) && textFields(node, ["label", "value"]);
    }
    if (node.type === "transaction") {
      return validTransaction(node);
    }
    return hasKeys(node, ["id", "type", "organization", "location", "date", "role", "hidden", "bullets"])
      && node.type === "experience" && register(node) && textFields(node, ["organization", "location", "date", "role"])
      && Array.isArray(node.bullets) && node.bullets.every(child => child?.type === "transaction" ? validTransaction(child) : validBullet(child));
  };
  return resume.sections.every((section) => hasKeys(section, ["id", "type", "title", "hidden", "entries"])
    && ["personal", "education", "experience", "skills"].includes(section.type)
    && register(section) && isText(section.title)
    && Array.isArray(section.entries) && section.entries.every((entry) => validEntry(entry, section.type)));
}

async function canonicalSha256(value) {
  const digest = await globalThis.crypto.subtle.digest("SHA-256", new TextEncoder().encode(canonicalJson(value)));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function hex64(value) {
  return typeof value === "string" && /^[0-9a-f]{64}$/i.test(value);
}

export function validLibraryNotes(data) {
  if (data.defaultResumeId !== undefined && !data.resumes.some(resume => resume.id === data.defaultResumeId)) return false;
  if (data.notes === undefined) return true;
  if (!isObject(data.notes) || Object.keys(data.notes).filter(id => !id.startsWith("demo-")).length > limits.maxResumes) return false;
  return Object.entries(data.notes).every(([resumeId, notes]) => data.resumes.some(resume => resume.id === resumeId)
    && Array.isArray(notes) && notes.length <= limits.maxNotesPerResume && new Set(notes.map(note => note?.id)).size === notes.length
    && notes.every(note => isObject(note) && ["id", "text", "nodeId", "field", "createdAt", "resolved"].every(key => Object.hasOwn(note, key))
      && isText(note.id, true) && isText(note.text, true) && codepoints(note.text) <= limits.maxNoteChars
      && isText(note.nodeId) && isText(note.field) && isText(note.createdAt, true) && typeof note.resolved === "boolean"));
}

function safeJson(value, seen = new Set()) {
  if (typeof value === "string") return !/[\ud800-\udfff]/u.test(value);
  if (value === null || typeof value === "boolean") return true;
  if (typeof value === "number") return Number.isFinite(value);
  if (typeof value !== "object" || seen.has(value)) return false;
  seen.add(value);
  const valid = (Array.isArray(value) || Object.getPrototypeOf(value) === Object.prototype)
    && Object.entries(value).every(([key, child]) => !["__proto__", "prototype", "constructor"].includes(key) && safeJson(key) && safeJson(child, seen));
  seen.delete(value);
  return valid;
}

export function migrateLibrary(value, raw) {
  if (raw !== undefined && bytes(raw) > limits.maxBackupBytes) throw stateError("limit-exceeded", "Backup exceeds the size limit.");
  if (!safeJson(value)) throw stateError("invalid-library", "Library metadata is not safe JSON.");
  const data = deepClone(value);
  if (!isObject(data) || data.schemaVersion !== 1 || !Array.isArray(data.resumes) || !data.resumes.length || ownResumeCount(data.resumes) > limits.maxResumes) throw stateError("invalid-library", "Backup library is invalid.");
  if (data.libraryRevision === undefined) data.libraryRevision = 0;
  if (data.revisions === undefined) data.revisions = {};
  if (!Number.isSafeInteger(data.libraryRevision) || data.libraryRevision < 0 || !isObject(data.revisions)) throw stateError("invalid-library", "Library revision is invalid.");
  const ids = new Set();
  const normalize = resume => {
    if (!isObject(resume)) throw stateError("invalid-library", "Resume record is invalid.");
    if (resume.presentation === undefined) normalizePresentation(resume);
    else if (isObject(resume.presentation)) {
      const presentation = resume.presentation;
      if (presentation.preset === undefined) presentation.preset = PRESENTATION_VALUES.preset.has(presentation.template) ? presentation.template : PRESENTATION_DEFAULTS.preset;
      if (presentation.accent === undefined) presentation.accent = PRESENTATION_DEFAULTS.accent;
    }
    if (!validCandidateShape(resume, {allowMetadata: true})) throw stateError("invalid-library", "Resume content or presentation is invalid.");
    repairLegacyTransactionOwner(resume);
  };
  for (const resume of data.resumes) {
    normalize(resume);
    if (ids.has(resume.id)) throw stateError("invalid-library", "Resume IDs must be unique.");
    ids.add(resume.id);
    if (data.revisions[resume.id] === undefined) data.revisions[resume.id] = [];
  }
  if (!ids.has(data.activeResumeId) || !validLibraryNotes(data)) throw stateError("invalid-library", "Library selection or notes are invalid.");
  for (const [id, versions] of Object.entries(data.revisions)) {
    if (!ids.has(id) || !Array.isArray(versions) || versions.length > limits.maxRevisions) throw stateError("invalid-library", "Revision history is invalid.");
    const seen = new Set();
    for (const version of versions) {
      if (!isObject(version) || !isText(version.id, true) || seen.has(version.id) || !isText(version.label, true) || !isText(version.createdAt, true) || version.resume?.id !== id) throw stateError("invalid-library", "Revision record is invalid.");
      seen.add(version.id); normalize(version.resume);
    }
  }
  if (bytes(JSON.stringify(data)) > limits.maxBackupBytes) throw stateError("limit-exceeded", "Library exceeds the backup size limit.");
  return data;
}

// Newest first. Over the cap, the oldest automatic version goes first; named ones go only when every version is named.
function addVersion(list, version) {
  list.unshift(version);
  while (list.length > limits.maxRevisions) {
    const index = list.findLastIndex(item => item.auto);
    list.splice(index < 0 ? list.length - 1 : index, 1);
  }
}

export class ResumeStore {
  constructor(canonicalTemplate, blankTemplate, storage = globalThis.localStorage, options = {}) {
    if (options.limits) configureStateLimits(options.limits);
    if (!limits) throw new Error("State limits are missing from bootstrap.");
    this.limits = limits;
    this.locks = options.locks === undefined ? globalThis.navigator?.locks : options.locks;
    this.storage = storage;
    this.seedLibrary = options.seedLibrary ? migrateLibrary(deepClone(options.seedLibrary)) : null;
    this.canonicalTemplate = normalizePresentation(deepClone(canonicalTemplate));
    repairLegacyTransactionOwner(this.canonicalTemplate);
    this.blankTemplate = normalizePresentation(deepClone(blankTemplate));
    this.undoStack = []; this.redoStack = []; this.textCheckpoint = null;
    this.generation = 0; this.dirty = false; this.loadError = "";
    this.recovery = null; this.conflict = false; this.loadedText = null;
    this.data = this.initialLibrary();
    try {
      this.loadedText = storage?.getItem(STORAGE_KEY) ?? null;
      if (this.loadedText !== null) {
        const saved = JSON.parse(this.loadedText);
        this.data = migrateLibrary(saved, this.loadedText);
        this.dirty = !same(saved, this.data); // Save repaired ownership through the ordinary locked writer.
      }
    } catch (error) {
      this.recovery = { originalText: this.loadedText, error: error.message };
      this.loadError = "Saved data needs recovery. The original is preserved; download it or retry before resetting.";
    }
  }

  initialLibrary() {
    if (this.seedLibrary) return deepClone(this.seedLibrary);
    const resume = deepClone(this.canonicalTemplate);
    return { schemaVersion: 1, libraryRevision: 0, activeResumeId: resume.id, resumes: [resume], revisions: { [resume.id]: [] } };
  }

  current() {
    return this.data.resumes.find((resume) => resume.id === this.data.activeResumeId);
  }

  stateToken() {
    return `${this.data.activeResumeId || ""}:${this.generation}`;
  }

  touch(resume = this.current()) {
    clearUnread(resume, null);
    resume.revision = Number(resume.revision || 0) + 1;
    resume.updatedAt = now();
    this.generation += 1;
    this.dirty = true;
  }

  requireStructuredDocument() {
    if (this.current()?.documentRef) throw stateError("document-editor-required", "Use Docs or the mapped AI editor for this complete document. Legacy editing cannot preserve its contents.");
  }

  acceptDocumentProjection(derivedResume, documentRef) {
    const current = this.current();
    if (!derivedResume || derivedResume.id !== current.id || !Array.isArray(derivedResume.sections)) throw stateError("invalid-document-projection", "This document projection belongs to a different resume.");
    if (documentRef !== undefined && !validDocumentRef(documentRef)) throw stateError("invalid-document-reference", "Invalid saved document reference.");
    current.sections = deepClone(derivedResume.sections);
    if (documentRef !== undefined) current.documentRef = deepClone(documentRef);
    this.undoStack = []; this.redoStack = []; this.textCheckpoint = null;
    this.touch(current); // Native formatting changes also revoke stale AI proposals.
    return current;
  }

  commitDocumentRef(ref) {
    if (!validDocumentRef(ref)) throw stateError("invalid-document-reference", "Invalid saved document reference.");
    if (same(this.current().documentRef, ref)) return false;
    this.current().documentRef = deepClone(ref);
    this.dirty = true;
    return true;
  }

  async finishDocumentEdit(candidate, original, ref) {
    const current = this.current();
    if (!same(current.documentRef, ref) || candidate?.id !== current.id || original?.id !== current.id
      || candidate.documentRef || original.documentRef || !validCandidateShape(candidate, { allowMetadata: true })) {
      throw stateError('invalid-document-return', 'This document cannot replace the current resume. Your draft is preserved.');
    }
    const next = deepClone(this.data), index = next.resumes.findIndex(resume => resume.id === current.id);
    // The full edited DOCX stays in version history and library backups.
    addVersion(next.revisions[current.id], { id: uid('version'), label: 'Document edits', createdAt: now(), resume: deepClone(current) });
    next.resumes[index] = { ...deepClone(candidate), revision: current.revision + 1, updatedAt: now() };
    await this.persist(next, { replace: true });
    this.pushUndo(deepClone(original));
    return this.current();
  }

  pushUndo(value = snapshot(this.current())) {
    this.undoStack.push(value);
    if (this.undoStack.length > UNDO_LIMIT) this.undoStack.shift();
    this.redoStack = [];
  }

  mutate(callback, { versionLabel = "" } = {}) {
    this.requireStructuredDocument();
    this.endTextEdit();
    this.pushUndo();
    callback(this.current());
    this.touch();
    if (versionLabel) this.saveVersion(versionLabel, { auto: true });
    return this.current();
  }

  async applyValidatedCandidate(validation, { authorize, asNewResume = false, title = "", formatting = {} } = {}) {
    const isImportStandardization = validation?.kind === "import-standardization";
    if (!(asNewResume && isImportStandardization)) this.requireStructuredDocument();
    const current = this.current();
    let candidate;
    try {
      candidate = deepClone(validation?.candidate);
    } catch {
      throw new Error("Invalid validated candidate.");
    }
    const selected = validation?.selectedChangeIds;
    if (!validFormatting(formatting) || (isImportStandardization && Object.keys(formatting).length)) throw new Error("Invalid validated candidate.");
    const fixedCandidate = isObject(candidate) ? { ...candidate } : null;
    if (fixedCandidate) delete fixedCandidate.sections;
    const fixedCurrent = isObject(current) ? { ...current } : null;
    if (fixedCurrent) delete fixedCurrent.sections;
    if (fixedCurrent && Object.keys(formatting).length) {
      fixedCurrent.presentation = { ...current.presentation, format: { ...current.presentation?.format, ...formatting } };
    }
    const candidateForComparison = isObject(candidate) ? deepClone(candidate) : null;
    if (candidateForComparison && current && isImportStandardization) {
      // Compare a draft as the active resume without mutating the approved payload.
      candidateForComparison.id = current.id;
      candidateForComparison.revision = current.revision;
    }
    const valid = Boolean(current)
      && (!asNewResume || isImportStandardization)
      && (!asNewResume || !Object.hasOwn(candidate || {}, "documentRef"))
      && validation?.valid === true
      && validation.status === "validated"
      && typeof validation.resumeId === "string"
      && validation.resumeId === current.id
      && Number.isInteger(validation.baseRevision)
      && validation.baseRevision === current.revision
      && Array.isArray(selected)
      && selected.length > 0
      && selected.every((id) => typeof id === "string" && id.trim().length > 0)
      && new Set(selected).size === selected.length
      && hex64(validation.sourceHash)
      && hex64(validation.proposalHash)
      && hex64(validation.candidateHash)
      && validCandidateShape(candidate, { allowImportSourceProvenance: isImportStandardization, metadataSource: current })
      && (isImportStandardization
        ? (() => {
          const importedFixed = deepClone(fixedCandidate);
          const currentFixed = deepClone(fixedCurrent);
          importedFixed.id = current.id;
          importedFixed.revision = current.revision;
          delete importedFixed.source;
          delete currentFixed.source;
          delete importedFixed.reviewFlags;
          delete currentFixed.reviewFlags;
          if (asNewResume) {
            delete importedFixed.presentation;
            delete currentFixed.presentation;
            delete currentFixed.documentRef;
          }
          return canonicalJson(importedFixed) === canonicalJson(currentFixed);
        })()
        : (candidate.id === current.id
          && candidate.revision === current.revision
          && canonicalJson(fixedCandidate) === canonicalJson(fixedCurrent)))
      && comparable(candidateForComparison || candidate) !== comparable(current);
    if (!valid) throw new Error("Invalid validated candidate.");
    if (!isImportStandardization) {
      for (const section of current.sections) for (const entry of section.entries) {
        for (const group of entry.bullets || []) {
          const next = group.type === "transaction" && findNode(candidate, group.id);
          if (next && next.parent?.id !== entry.id) throw new Error("Transaction groups stay with their item. Move the whole item instead.");
        }
      }
    }
    const currentJson = canonicalJson(current);
    const currentToken = this.stateToken();
    const digest = await canonicalSha256(candidate);
    if (digest !== validation.candidateHash.toLowerCase()
      || this.stateToken() !== currentToken
      || !this.current()
      || canonicalJson(this.current()) !== currentJson) {
      throw new Error("Invalid validated candidate.");
    }
    if (authorize !== undefined) {
      let authorized = false;
      try {
        authorized = typeof authorize === "function" && authorize() === true;
      } catch {
        // Treat an unavailable UI snapshot as revoked authorization.
      }
      if (!authorized) {
        const error = new Error("Validated candidate authorization was revoked.");
        error.name = "ValidationError";
        error.code = "candidate-authorization-revoked";
        throw error;
      }
    }

    const next = deepClone(candidate);
    if (asNewResume) {
      next.id = uid("resume");
      next.kind = "base";
      // Like a paste: the person's name when one was read (all-caps headers in title case), else the file name.
      const name = String(next.sections?.find(section => section.type === "personal")?.entries?.[0]?.name || "").trim();
      const personName = name === name.toUpperCase() ? name.toLowerCase().replace(/(^|[\s'-])\p{L}/gu, letter => letter.toUpperCase()) : name;
      next.title = title.trim() || personName || (next.source.label || "Imported resume").replace(/\.(pdf|docx)$/i, "") || "Imported resume";
      next.target = { role: "", company: "", jobText: "" };
      next.baseResumeId = null;
      next.createdAt = now();
      next.updatedAt = next.createdAt;
      next.revision = 0;
      return this.addResume(next);
    }
    const index = this.data.resumes.findIndex((resume) => resume.id === current.id);
    if (isImportStandardization) {
      // An imported draft gets its active library identity only in the final mutation.
      next.id = current.id;
      next.revision = current.revision;
    }
    const staged = deepClone(this.data);
    staged.resumes[index] = {...next, revision: next.revision + 1, updatedAt: now()};
    migrateLibrary(staged);
    this.endTextEdit();
    this.pushUndo();
    this.data.resumes[index] = next;
    this.touch(next);
    return next;
  }

  beginTextEdit() {
    if (!this.textCheckpoint) this.textCheckpoint = snapshot(this.current());
  }

  endTextEdit() {
    if (!this.textCheckpoint) return false;
    const before = this.textCheckpoint;
    this.textCheckpoint = null;
    if (comparable(before) === comparable(this.current())) return false;
    this.undoStack.push(before);
    if (this.undoStack.length > UNDO_LIMIT) this.undoStack.shift();
    this.redoStack = [];
    return true;
  }

  setField(nodeId, field, value) {
    this.requireStructuredDocument();
    const found = findNode(this.current(), nodeId);
    if (!found || (typeof found.node[field] !== "string" && !(found.node.type === "personal" && ["website", "workPreferences"].includes(field) && found.node[field] === undefined))) throw new Error(`Unknown editable field ${nodeId}.${field}`);
    if (!isText(value)) throw stateError("limit-exceeded", "Field is invalid or too long; your draft was not saved.");
    if (found.node[field] === value) return;
    found.node[field] = value;
    if (found.node.type === "bullet" && field === "text") delete found.node.formatting;
    clearUnread(this.current(), unreadPartOf(this.current(), nodeId));
    this.touch();
  }

  setBulletContent(nodeId, { text, formatting = null }, { textEdit = false } = {}) {
    this.requireStructuredDocument();
    const node = findNode(this.current(), nodeId)?.node;
    if (node?.type !== "bullet") throw new Error("Bullet not found.");
    if (!isText(text)) throw new Error("Bullet text is invalid or too long.");
    const normalized = formatting === null ? null : normalizeBulletFormatting(text, formatting);
    if (formatting !== null && !normalized) throw new Error("Bullet formatting is invalid. Please select the text again.");
    const current = normalizeBulletFormatting(node.text, node.formatting);
    if (node.text === text && canonicalJson(current) === canonicalJson(normalized)) return;
    const apply = () => {
      node.text = text;
      if (normalized) node.formatting = normalized;
      else delete node.formatting;
      clearUnread(this.current(), unreadPartOf(this.current(), nodeId));
    };
    if (textEdit) {
      this.beginTextEdit();
      apply();
      this.touch();
    } else this.mutate(apply, { versionLabel: "Edited bullet" });
  }

  setResumeField(field, value) {
    if (!['title'].includes(field)) throw new Error("Unknown resume field.");
    if (!isText(value, true)) throw stateError("limit-exceeded", "Title is invalid or too long.");
    this.beginTextEdit();
    if (this.current()[field] !== value) {
      this.current()[field] = value;
      this.touch();
    }
  }

  setTarget(field, value) {
    if (field === "field") { // The kind of role the Resume score judges against; Finance when unset.
      if (!RESUME_FIELDS.has(value)) throw new Error("Unknown resume field.");
      if ((this.current().target.field || "finance") !== value) this.mutate(resume => { resume.target.field = value; }, { versionLabel: "Changed resume field" });
      return;
    }
    if (!["role", "company", "jobText"].includes(field)) throw new Error("Unknown target field.");
    if (!isText(value, false, field === "jobText" ? limits.maxJobTextChars : limits.maxFieldChars)) throw stateError("limit-exceeded", "Target text is invalid or too long.");
    this.beginTextEdit();
    if (this.current().target[field] !== value) {
      this.current().target[field] = value;
      this.touch();
    }
  }

  setPresentation(field, value) {
    if (!PRESENTATION_VALUES[field]?.has(value)) throw new Error("Unknown presentation setting.");
    if (this.current().presentation[field] === value) return;
    this.mutate((resume) => { resume.presentation[field] = value; if (field === "accent" && resume.presentation.format) delete resume.presentation.format.accentColor; }, { versionLabel: "Changed resume design" });
  }

  setFormatting(field, value) {
    if (!validDesignValue(field, value)) throw new Error("Invalid design setting.");
    if (this.current().presentation.format?.[field] === value) return;
    this.mutate(resume => { resume.presentation.format = { ...resume.presentation.format, [field]: value }; if (field === "roleStyle") for (const key of ["roleBold", "roleItalic", "roleUnderline", "roleStrike"]) delete resume.presentation.format[key]; }, { versionLabel: "Changed resume formatting" });
  }

  applyTemplate(preset) {
    if (!PRESENTATION_VALUES.preset.has(preset)) throw new Error("Unknown resume template.");
    if (this.current().presentation.preset === preset && !this.current().presentation.format) return;
    this.mutate(resume => {
      resume.presentation.preset = preset;
      delete resume.presentation.format;
    }, { versionLabel: "Changed resume template" });
  }

  resetFormatting() {
    this.mutate(resume => {
      delete resume.presentation.format;
      resume.presentation.accent = PRESENTATION_DEFAULTS.accent;
      const nodes = [...resume.sections];
      while (nodes.length) {
        const node = nodes.pop();
        if (node.formatting) {
          const runs = node.formatting.runs.filter(run => run.href).map(({ start, end, href }) => ({ start, end, href }));
          if (runs.length) node.formatting = { text: node.text, runs, align: "left" };
          else delete node.formatting;
        }
        for (const key of ["entries", "details", "bullets"]) nodes.push(...(node[key] || []));
      }
    }, { versionLabel: "Reset resume formatting" });
  }

  undo() {
    this.requireStructuredDocument();
    this.endTextEdit();
    const previous = this.undoStack.pop();
    if (!previous) return false;
    this.redoStack.push(snapshot(this.current()));
    const index = this.data.resumes.findIndex((resume) => resume.id === this.data.activeResumeId);
    this.data.resumes[index] = previous;
    this.generation += 1;
    this.dirty = true;
    return true;
  }

  redo() {
    this.requireStructuredDocument();
    this.endTextEdit();
    const next = this.redoStack.pop();
    if (!next) return false;
    this.undoStack.push(snapshot(this.current()));
    const index = this.data.resumes.findIndex((resume) => resume.id === this.data.activeResumeId);
    this.data.resumes[index] = next;
    this.generation += 1;
    this.dirty = true;
    return true;
  }

  activate(resumeId) {
    if (!this.data.resumes.some((resume) => resume.id === resumeId)) throw new Error("Resume not found.");
    this.endTextEdit();
    this.data.activeResumeId = resumeId;
    this.undoStack = [];
    this.redoStack = [];
    this.generation += 1;
    this.dirty = true;
  }

  addResume(resume, { activate = true } = {}) {
    if (ownResumeCount(this.data.resumes) >= limits.maxResumes) throw stateError("limit-exceeded", "The resume library is full.");
    if (!resume?.id || !Array.isArray(resume.sections)) throw new Error("Imported resume is invalid.");
    const value = deepClone(resume);
    if (value.presentation === undefined) normalizePresentation(value);
    if (this.data.resumes.some((item) => item.id === value.id)) value.id = uid("resume");
    value.createdAt ||= now();
    value.updatedAt = now();
    if (!validCandidateShape(value, {allowMetadata: true})) throw stateError("invalid-library", "Imported resume is invalid.");
    repairLegacyTransactionOwner(value);
    this.data.resumes.push(value);
    this.data.revisions[value.id] = [];
    if (activate) {
      this.data.activeResumeId = value.id;
      this.undoStack = [];
      this.redoStack = [];
    }
    this.generation += 1;
    this.dirty = true;
    return value;
  }

  createFromTemplate(kind, { title = "" } = {}) {
    const template = kind === "blank" ? this.blankTemplate : this.canonicalTemplate;
    const value = deepClone(template);
    value.id = uid("resume");
    value.title = title.trim() || (kind === "blank" ? "Untitled Resume" : `${template.title} — Copy`);
    value.createdAt = now();
    value.updatedAt = now();
    value.revision = 0;
    return this.addResume(value);
  }

  cloneCurrent({ role, company, sourceResumeId = this.data.activeResumeId, activate = true, candidate = null, jobText } = {}) {
    const base = this.data.resumes.find(resume => resume.id === sourceResumeId);
    if (!base) throw new Error("Resume not found.");
    if (base.documentRef) throw stateError("document-editor-required", "Duplicate this complete document through the Docs editor to preserve its contents.");
    const clone = deepClone(base);
    const duplicate = role === undefined && company === undefined && jobText === undefined && !candidate;
    if (candidate) {
      if (candidate.id !== base.id || candidate.revision !== base.revision) throw new Error("The source resume changed. Try tailoring it again.");
      clone.sections = deepClone(candidate.sections);
    }
    clone.id = uid("resume");
    clone.kind = duplicate ? (base.kind === "tailored" ? "tailored" : "copy") : role || company ? "tailored" : "copy";
    clone.baseResumeId = base.id;
    clone.title = company || role ? `${base.title.replace(/ — .*$/, "")} — ${company || role}` : `${base.title} — Copy`;
    if (!duplicate) clone.target = { ...clone.target, role: role || "", company: company || "" };
    if (jobText !== undefined) clone.target.jobText = jobText;
    clone.source = { kind: "clone", label: `Cloned from ${base.title}`, needsReview: false };
    clone.createdAt = now();
    clone.updatedAt = now();
    clone.revision = 0;
    // Node IDs deliberately stay stable across a base/tailored pair; resumeId scopes them.
    return this.addResume(clone, { activate });
  }

  deleteCurrent() {
    if (this.data.resumes.length === 1) throw new Error("Keep at least one resume in the library.");
    const id = this.current().id;
    const index = this.data.resumes.findIndex((resume) => resume.id === id);
    this.data.resumes.splice(index, 1);
    delete this.data.revisions[id];
    if (this.data.notes) delete this.data.notes[id];
    if (this.data.defaultResumeId === id) delete this.data.defaultResumeId;
    this.data.activeResumeId = this.data.resumes[Math.max(0, index - 1)].id;
    this.undoStack = [];
    this.redoStack = [];
    this.generation += 1;
    this.dirty = true;
  }

  addSection(type, title, { paragraph = false } = {}) {
    const sectionType = ["experience", "education", "skills"].includes(type) ? type : "experience";
    this.mutate((resume) => {
      resume.sections.push({ id: uid("sec"), type: sectionType, title: title.trim() || "New Section", hidden: false, entries: paragraph && sectionType === "skills" ? [{ id: uid("paragraph"), type: "labeled", label: "", value: "", hidden: false }] : [] });
    }, { versionLabel: "Added section" });
  }

  addEntry(sectionId, entryType = "") {
    const section = findNode(this.current(), sectionId)?.node;
    if (!section || !Array.isArray(section.entries)) throw new Error("Section not found.");
    const type = entryType || (section.type === "education" ? "education" : section.type === "skills" ? "labeled" : "experience");
    if (type === "experience") {
      const empty = section.entries.find(entry => entry.type === "experience" && !entry.hidden
        && [entry.organization, entry.location, entry.date, entry.role].every(value => !String(value ?? "").trim())
        && (entry.bullets || []).every(bullet => bullet.type === "bullet" && !String(bullet.text ?? "").trim()));
      if (empty) return empty;
    }
    this.mutate(() => {
      if (type === "education") {
        section.entries.push({ id: uid("edu"), type, organization: "", location: "", date: "", degree: "", gpa: "", hidden: false, details: [] });
      } else if (type === "labeled") {
        section.entries.push({ id: uid("skill"), type, label: "", value: "", hidden: false });
      } else if (type === "transaction") {
        section.entries.push({ id: uid("tx"), type, title: "Selected Transaction Experience", hidden: false, bullets: [] });
      } else {
        section.entries.push({ id: uid("exp"), type: "experience", organization: "", location: "", date: "", role: "", hidden: false, bullets: [] });
      }
    }, { versionLabel: "Added entry" });
    return section.entries.at(-1);
  }

  addDetail(educationId) {
    this.mutate((resume) => {
      const entry = findNode(resume, educationId)?.node;
      if (!entry || !Array.isArray(entry.details)) throw new Error("Education entry not found.");
      entry.details.push({ id: uid("detail"), type: "detail", label: "New detail", value: "", hidden: false });
    }, { versionLabel: "Added education detail" });
  }

  addBullet(entryId) {
    this.mutate((resume) => {
      const entry = findNode(resume, entryId)?.node;
      if (!entry || !Array.isArray(entry.bullets)) throw new Error("Bullet parent not found.");
      entry.bullets.push({ id: uid("bullet"), type: "bullet", text: "", level: entry.type === "transaction" && entry.bullets.length ? 1 : 0, hidden: false });
    }, { versionLabel: "Added bullet" });
  }

  replaceBullets(ids, contents) {
    const draft = deepClone(this.current());
    const source = childCollection(draft, ids[0]);
    const originals = source?.list.slice(source.index, source.index + ids.length);
    if (!ids.length || !originals || originals.length !== ids.length
      || originals.some((node, index) => node.id !== ids[index] || node.type !== "bullet" || node.hidden)) throw new Error("Select consecutive bullets in the same activity.");
    const replacements = contents.map((content, index) => {
      const node = { ...deepClone(originals[0]), id: index ? uid("bullet") : ids[0], text: content.text };
      delete node.formatting;
      if (content.formatting) {
        node.formatting = normalizeBulletFormatting(node.text, content.formatting);
        if (!node.formatting) throw new Error("Bullet formatting is invalid.");
      }
      return node;
    });
    source.list.splice(source.index, ids.length, ...replacements);
    if (!validCandidateShape(draft, { allowMetadata: true })) throw new Error("This edit exceeds the resume limits. Shorten the text and try again.");
    this.mutate(resume => {
      const current = childCollection(resume, ids[0]);
      current.list.splice(current.index, ids.length, ...replacements);
    }, { versionLabel: contents.length > ids.length ? "Added bullet" : contents.length < ids.length ? "Removed bullet" : "Edited bullet" });
    return replacements;
  }

  duplicateBullet(bulletId) {
    const source = childCollection(this.current(), bulletId);
    const bullet = source?.list[source.index];
    if (bullet?.type !== "bullet") throw new Error("Choose a bullet to duplicate.");
    const copy = { ...deepClone(bullet), id: uid("bullet") };
    this.mutate(() => source.list.splice(source.index + 1, 0, copy), { versionLabel: "Duplicated bullet" });
    return copy;
  }

  addTransactionGroup(experienceId, { afterId = "" } = {}) {
    const entry = findNode(this.current(), experienceId)?.node;
    if (entry?.type !== "experience" || !Array.isArray(entry.bullets)) throw new Error("Choose an experience for this group.");
    const index = afterId ? entry.bullets.findIndex(node => node.id === afterId) : entry.bullets.length - 1;
    if (afterId && index < 0) throw new Error("The bullet no longer exists in this experience.");
    const id = uid("tx");
    this.mutate(() => {
      entry.bullets.splice(index + 1, 0, { id, type: "transaction", title: "Selected Transaction Experience", hidden: false, bullets: [] });
    }, { versionLabel: "Added transaction group" });
    return findNode(this.current(), id).node;
  }

  groupBullet(bulletId) {
    const source = childCollection(this.current(), bulletId);
    const bullet = source?.list[source.index];
    if (bullet?.type !== "bullet" || source.parent?.type !== "experience" || !Array.isArray(source.parent.bullets)) throw new Error("Choose a bullet directly inside an experience.");
    const id = uid("tx");
    this.mutate(() => {
      source.list.splice(source.index, 1, { id, type: "transaction", title: "Selected Transaction Experience", hidden: false, bullets: [bullet] });
    }, { versionLabel: "Grouped bullet" });
    return findNode(this.current(), id).node;
  }

  removeNode(nodeId) {
    this.mutate((resume) => {
      const found = childCollection(resume, nodeId);
      if (!found) throw new Error("Resume item not found.");
      found.list.splice(found.index, 1);
    }, { versionLabel: "Removed item" });
  }

  toggleHidden(nodeId) {
    this.mutate((resume) => {
      const node = findNode(resume, nodeId)?.node;
      if (!node) throw new Error("Resume item not found.");
      node.hidden = !editorItemHidden(node);
      // Recover contact details hidden by the former duplicate entry control.
      if (!node.hidden && node.type === "personal" && node.entries?.length && node.entries.every(entry => entry.hidden)) node.entries[0].hidden = false;
    }, { versionLabel: "Changed visibility" });
  }

  moveNode(nodeId, directionOrTarget, position = "") {
    const source = childCollection(this.current(), nodeId);
    if (!source) throw new Error("Resume item not found.");
    if (position && !["before", "after"].includes(position)) throw new Error("Unknown insertion position.");
    let targetIndex;
    if (directionOrTarget === -1 || directionOrTarget === 1) {
      targetIndex = source.index + directionOrTarget;
    } else {
      const target = childCollection(this.current(), directionOrTarget);
      if (!target || target.list !== source.list) throw new Error("Items can only move within their current group.");
      if (target.index === source.index) return false;
      targetIndex = position ? target.index + (position === "after" ? 1 : 0) - (source.index < target.index ? 1 : 0) : target.index;
    }
    if (targetIndex < 0 || targetIndex >= source.list.length || targetIndex === source.index) return false;
    if (contactPinned(this.current(), source.list, source.index, targetIndex)) throw new Error("Contact information stays at the top of the resume.");
    this.mutate(() => {
      const [item] = source.list.splice(source.index, 1);
      source.list.splice(targetIndex, 0, item);
    }, { versionLabel: "Reordered content" });
    return true;
  }

  transferNode(nodeId, parentId, targetId = "", position = "after", { toJob = false } = {}) {
    const resume = this.current();
    const source = childCollection(resume, nodeId);
    const destination = moveDestination(resume, nodeId, parentId, { toJob });
    if (!destination) throw new Error(["bullet", "transaction"].includes(source?.list[source.index]?.type)
      ? "Bullets and transaction groups stay with their item. Move the whole item instead."
      : "Choose a compatible section or activity for this item.");
    if (!["before", "after"].includes(position)) throw new Error("Unknown insertion position.");
    const targetIndex = targetId ? destination.list.findIndex(node => node.id === targetId) : destination.list.length;
    if (targetIndex < 0) throw new Error("The destination item no longer exists.");
    if (source.list === destination.list) return this.moveNode(nodeId, targetId || destination.list.at(-1)?.id, targetId ? position : "after");
    const node = source.list[source.index];
    let moved = deepClone(node);
    if (node.type !== destination.type) {
      const text = node.type === "bullet" ? node.text : [node.label, node.value].filter(Boolean).join(": ");
      if (destination.type === "bullet" && !isText(text)) throw new Error("This item is too long to move into one field. Shorten it first.");
      moved = destination.type === "bullet"
        ? { id: node.id, type: "bullet", text, level: 0, hidden: node.hidden }
        : { id: node.id, type: destination.type, label: node.type === "bullet" ? "" : node.label, value: node.type === "bullet" ? node.text : node.value, hidden: node.hidden };
    }
    if (moved.type === "bullet" && findNode(resume, parentId).node.type !== "transaction") moved.level = 0;
    this.mutate(() => {
      source.list.splice(source.index, 1);
      destination.list.splice(targetIndex + (targetId && position === "after" ? 1 : 0), 0, moved);
    }, { versionLabel: "Moved content" });
    return true;
  }

  dismissUnread(part) {
    this.mutate(resume => clearUnread(resume, part));
  }

  clearReviewFlag(flagId) {
    this.mutate((resume) => {
      resume.reviewFlags = (resume.reviewFlags || []).filter((flag) => flag.id !== flagId);
      if (!resume.reviewFlags.length) resume.source.needsReview = false;
    });
  }

  saveVersion(label = "Manual version", { auto = false } = {}) {
    const resume = this.current();
    const list = this.data.revisions[resume.id] ||= [];
    addVersion(list, { id: uid("version"), createdAt: now(), label, resume: snapshot(resume), ...(auto && { auto: true }) });
    this.dirty = true;
  }

  restoreVersion(versionId) {
    this.requireStructuredDocument();
    const current = this.current();
    const version = (this.data.revisions[current.id] || []).find((item) => item.id === versionId);
    if (!version) throw new Error("Version not found.");
    this.saveVersion("Before restore", { auto: true });
    this.pushUndo();
    const restored = snapshot(version.resume);
    restored.id = current.id;
    restored.updatedAt = now();
    restored.revision = Number(current.revision || 0) + 1;
    const index = this.data.resumes.findIndex((resume) => resume.id === current.id);
    this.data.resumes[index] = restored;
    this.generation += 1;
    this.dirty = true;
  }

  versions() {
    return this.data.revisions[this.current().id] || [];
  }

  setDefaultResume(id) {
    if (!this.data.resumes.some(resume => resume.id === id)) throw new Error("Resume not found.");
    this.data.defaultResumeId = id;
    this.dirty = true;
  }

  notes() { const notes = this.data.notes?.[this.current().id]; return Array.isArray(notes) ? notes : []; }

  addNote(text, nodeId = "", field = "") {
    if (!isText(text, true) || codepoints(text.trim()) > limits.maxNoteChars) throw new Error("Write a note of 1–2,000 characters.");
    if (this.notes().length >= limits.maxNotesPerResume) throw new Error("This resume already has 200 review notes.");
    if (nodeId && !findNode(this.current(), nodeId)) throw new Error("The selected block no longer exists.");
    this.data.notes = { ...this.data.notes, [this.current().id]: [...this.notes(), { id: uid("note"), text: text.trim(), nodeId, field, createdAt: now(), resolved: false }] };
    this.dirty = true;
  }

  resolveNote(id, resolved) {
    const note = this.notes().find(note => note.id === id);
    if (!note || typeof resolved !== "boolean") throw new Error("Review note not found.");
    note.resolved = resolved;
    this.dirty = true;
  }

  backup() {
    return migrateLibrary(this.data);
  }

  recoveryOriginal() { return this.recovery?.originalText ?? null; }
  recoveryDraft() { return JSON.stringify(this.data); }
  openRecoveryCopy() { return this.current(); }

  async reloadLatest() {
    const raw = this.storage?.getItem(STORAGE_KEY) ?? null;
    const next = raw === null ? this.initialLibrary() : migrateLibrary(JSON.parse(raw), raw);
    this.install(next, raw);
    return true;
  }

  async retryRecovery() { return this.reloadLatest(); }

  install(next, raw) {
    this.data = next; this.loadedText = raw;
    this.undoStack = []; this.redoStack = []; this.textCheckpoint = null;
    this.generation += 1; this.dirty = false;
    this.recovery = null; this.loadError = ""; this.conflict = false;
  }

  reconcile(raw) {
    if (raw === this.loadedText) return this.data;
    if (this.recovery || raw === null) throw stateError("storage-conflict", "Saved resumes were removed or need recovery. Your draft is preserved.");
    const remote = migrateLibrary(JSON.parse(raw), raw);
    const base = this.loadedText === null ? this.initialLibrary() : migrateLibrary(JSON.parse(this.loadedText), this.loadedText);
    const local = deepClone(this.data);
    const activeId = local.activeResumeId;
    // Selection is local to a tab. Revision clocks describe content, not edits
    // to merge; recalculate them after merging the actual resume fields.
    for (const data of [base, local, remote]) {
      delete data.activeResumeId;
      delete data.libraryRevision;
      for (const resume of data.resumes) { delete resume.revision; delete resume.updatedAt; }
    }
    let merged;
    try { merged = mergeSnapshots(base, local, remote); }
    catch (error) { throw stateError("storage-conflict", error.message); }
    const saved = JSON.parse(raw);
    for (const resume of merged.resumes) {
      const latest = saved.resumes.find(item => item.id === resume.id);
      const draft = this.data.resumes.find(item => item.id === resume.id);
      const latestContent = remote.resumes.find(item => item.id === resume.id);
      const unchanged = same(resume, latestContent);
      resume.revision = unchanged ? latest.revision : Math.max(latest?.revision || 0, draft?.revision || 0) + 1;
      resume.updatedAt = unchanged ? latest.updatedAt : (draft?.updatedAt || now());
    }
    merged.activeResumeId = merged.resumes.some(item => item.id === activeId) ? activeId : saved.activeResumeId;
    merged.libraryRevision = saved.libraryRevision;
    return migrateLibrary(merged);
  }

  acceptSync(next, raw, dirty = false) {
    const active = next.resumes.find(item => item.id === next.activeResumeId);
    if (!same(this.current(), active)) {
      // Old whole-resume undo snapshots must never erase another tab's edits.
      this.undoStack = []; this.redoStack = []; this.textCheckpoint = null;
      this.generation += 1;
    }
    this.data = next; this.loadedText = raw; this.dirty = dirty; this.conflict = false;
  }

  syncLatest() {
    const raw = this.storage?.getItem(STORAGE_KEY) ?? null;
    if (raw === this.loadedText) return false;
    try {
      const next = this.reconcile(raw);
      const saved = JSON.parse(raw);
      saved.activeResumeId = next.activeResumeId;
      this.acceptSync(next, raw, !same(next, migrateLibrary(saved)));
      return true;
    } catch (error) { this.conflict = true; throw error; }
  }

  async persist(next, { replace = false, reset = false } = {}) {
    if (this.recovery && !reset) throw stateError("recovery-required", this.loadError);
    if (!this.storage || !this.locks?.request) throw stateError("storage-unavailable", "Exclusive browser storage locking is unavailable. Download your draft.");
    const token = replace ? canonicalJson(this.data) : null;
    return this.locks.request(`${STORAGE_KEY}:write`, {mode: "exclusive"}, () => this.write(next, { replace, reset, token }));
  }

  // A hiding page cannot wait for the cross-tab lock, so it runs the same synchronous merge and write directly.
  saveNowSync() {
    if (this.recovery) throw stateError("recovery-required", this.loadError);
    if (!this.storage) throw stateError("storage-unavailable", "Browser storage is unavailable. Download your draft.");
    return this.write();
  }

  write(next, { replace = false, reset = false, token = null } = {}) {
      const saved = this.storage.getItem(STORAGE_KEY);
      const external = saved !== this.loadedText;
      if (external && replace) {
        this.conflict = true;
        throw stateError("storage-conflict", "Saved resumes changed during restore. Your draft is preserved.");
      }
      let merged;
      try { merged = external ? this.reconcile(saved) : null; }
      catch (error) { this.conflict = true; throw error; }
      if (replace && token !== canonicalJson(this.data)) throw stateError("storage-conflict", "The draft changed during restore. Retry restore.");
      const staged = migrateLibrary(next || merged || this.data);
      staged.libraryRevision = (reset ? 0 : staged.libraryRevision) + 1;
      const raw = JSON.stringify(staged);
      if (bytes(raw) > limits.maxBackupBytes) throw stateError("limit-exceeded", "The library exceeds the backup size limit.");
      try { this.storage.setItem(STORAGE_KEY, raw); }
      catch (error) {
        if (error?.name === "QuotaExceededError" || error?.code === 22 || error?.code === 1014) throw stateError("storage-full", "Your browser's storage for this site is full. Download a backup, then delete old resumes to free space.");
        throw error;
      }
      if (replace) this.install(staged, raw);
      else if (external) this.acceptSync(staged, raw);
      else { this.data.libraryRevision = staged.libraryRevision; this.loadedText = raw; this.dirty = false; this.conflict = false; }
      return true;
  }

  async restoreBackup(backup) {
    const raw = typeof backup === "string" ? backup : undefined;
    const next = migrateLibrary(raw === undefined ? backup : JSON.parse(raw), raw);
    return this.persist(next, {replace: true});
  }

  async resetRecovery() { return this.persist(this.initialLibrary(), {replace: true, reset: true}); }
  async saveNow() { return this.persist(); }
}

// One rollback boundary also covers existing operations whose callbacks capture live nodes.
// Typing only changes the active resume and the text checkpoint, so a keystroke snapshots and
// validates that resume alone; persist() still validates the whole library before every write.
const typing = (method, args) => ["setField", "setResumeField", "setTarget"].includes(method) || (method === "setBulletContent" && args[2]?.textEdit === true);
for (const method of ["mutate", "setField", "setBulletContent", "setResumeField", "setTarget", "undo", "redo", "activate", "addResume", "deleteCurrent", "saveVersion", "restoreVersion", "setDefaultResume", "addNote", "resolveNote", "acceptDocumentProjection", "commitDocumentRef"]) {
  const operation = ResumeStore.prototype[method];
  ResumeStore.prototype[method] = function (...args) {
    const state = {undoStack: this.undoStack, redoStack: this.redoStack, textCheckpoint: this.textCheckpoint, generation: this.generation, dirty: this.dirty};
    const index = typing(method, args) ? this.data.resumes.indexOf(this.current()) : -1;
    const before = index < 0 ? deepClone({data: this.data, ...state}) : {...state, undoStack: [...state.undoStack], redoStack: [...state.redoStack], resume: deepClone(this.data.resumes[index])};
    try {
      const result = operation.apply(this, args);
      if (index < 0) migrateLibrary(this.data);
      else if (!safeJson(this.data.resumes[index]) || !validCandidateShape(this.data.resumes[index], {allowMetadata: true})) throw stateError("invalid-library", "Resume content is invalid.");
      return result;
    } catch (error) {
      const {resume, ...rest} = before;
      if (resume) this.data.resumes[index] = resume;
      Object.assign(this, rest);
      throw error;
    }
  };
}
