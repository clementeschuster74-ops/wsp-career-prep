import { deepClone, uid, validDocumentRef } from './state.mjs';
export { validDocumentRef } from './state.mjs';

export const DOCUMENT_BACKUP_KIND = 'resume-document-backup';
// Keep the team demo separate from earlier personal documents and recovery drafts.
export const DOCUMENT_DATABASE = 'resume-builder-documents:team-demo:v1';
const fail = (code, message) => Object.assign(new Error(message), { code });
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const text = value => typeof value === 'string' && value.length > 0 && value.length <= 512;
const reference = (documentId, revision) => ({ schemaVersion: 1, documentId, revision });
const request = operation => new Promise((resolve, reject) => {
  operation.onsuccess = () => resolve(operation.result);
  operation.onerror = () => reject(operation.error);
});
const completed = transaction => new Promise((resolve, reject) => {
  transaction.oncomplete = () => resolve();
  transaction.onabort = () => reject(transaction.error || fail('storage-aborted', 'Document save was interrupted. Your draft is preserved.'));
  transaction.onerror = () => {}; // Abort is the single rejection boundary.
});

function jsonBytes(value) {
  const seen = new WeakSet();
  const check = item => {
    if (item === null || typeof item === 'string' || typeof item === 'boolean' || (typeof item === 'number' && Number.isFinite(item))) return;
    if (!object(item) && !Array.isArray(item)) throw fail('invalid-document', 'Document metadata must contain JSON values.');
    if (seen.has(item) || (object(item) && ![Object.prototype, null].includes(Object.getPrototypeOf(item)))) throw fail('invalid-document', 'Invalid document metadata.');
    seen.add(item);
    for (const [key, child] of Object.entries(item)) {
      if (['__proto__', 'prototype', 'constructor'].includes(key)) throw fail('invalid-document', 'Unsafe document metadata key.');
      check(child);
    }
    seen.delete(item);
  };
  check(value);
  return new TextEncoder().encode(JSON.stringify(value)).byteLength;
}

function validateSnapshot(snapshot, maximum) {
  if (!object(snapshot) || !(snapshot.docx instanceof Blob) || snapshot.docx.size < 1) throw fail('invalid-document', 'A complete DOCX snapshot is required.');
  const { docx, assets = [], ...metadata } = snapshot;
  if (!Array.isArray(assets) || assets.length > 1000) throw fail('invalid-document', 'Invalid document assets.');
  let size = docx.size + jsonBytes(metadata);
  const ids = new Set();
  for (const asset of assets) {
    if (!object(asset) || !text(asset.id) || ids.has(asset.id) || !(asset.data instanceof Blob)) throw fail('invalid-document', 'Invalid or duplicate document asset.');
    ids.add(asset.id);
    const { data, ...details } = asset;
    size += data.size + jsonBytes(details);
  }
  if (size > maximum) throw fail('document-too-large', 'This complete document exceeds the local snapshot limit. Download your draft.');
  return snapshot;
}

function libraryReferences(library) {
  const refs = [];
  const walk = value => {
    if (!value || typeof value !== 'object') return;
    if (Object.hasOwn(value, 'documentRef')) {
      if (!validDocumentRef(value.documentRef)) throw fail('invalid-document-reference', 'The library contains an invalid document reference.');
      refs.push(value.documentRef);
    }
    for (const child of Object.values(value)) walk(child);
  };
  walk(library);
  return refs;
}

async function encodeBlob(blob) {
  const bytes = new Uint8Array(await blob.arrayBuffer());
  let binary = '';
  for (let offset = 0; offset < bytes.length; offset += 32768) binary += String.fromCharCode(...bytes.subarray(offset, offset + 32768));
  return { type: blob.type, base64: btoa(binary) };
}
function decodeBlob(value, maximum) {
  if (!object(value) || typeof value.type !== 'string' || value.type.length > 256 || typeof value.base64 !== 'string' || value.base64.length > Math.ceil(maximum / 3) * 4 || !/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(value.base64)) throw fail('invalid-document-backup', 'Invalid document bytes in backup.');
  const bytes = Uint8Array.from(atob(value.base64), character => character.charCodeAt(0));
  return new Blob([bytes], { type: value.type });
}
async function encodeSnapshot(snapshot) {
  return { ...snapshot, docx: await encodeBlob(snapshot.docx), assets: await Promise.all((snapshot.assets || []).map(async asset => ({ ...asset, data: await encodeBlob(asset.data) }))) };
}
function decodeSnapshot(snapshot, maximum) {
  if (!object(snapshot) || (snapshot.assets !== undefined && !Array.isArray(snapshot.assets))) throw fail('invalid-document-backup', 'Invalid document snapshot in backup.');
  return validateSnapshot({ ...snapshot, docx: decodeBlob(snapshot.docx, maximum), assets: (snapshot.assets || []).map(asset => ({ ...asset, data: decodeBlob(asset.data, maximum) })) }, maximum);
}

export class DocumentStore {
  constructor({ indexedDB = globalThis.indexedDB, name = DOCUMENT_DATABASE, clientId = uid('tab'), maxSnapshotBytes = 50 * 1024 * 1024, maxBackupBytes = 150 * 1024 * 1024 } = {}) {
    this.indexedDB = indexedDB;
    this.name = name;
    this.clientId = clientId;
    this.maxSnapshotBytes = maxSnapshotBytes;
    this.maxBackupBytes = maxBackupBytes;
    this.drafts = new Map();
    this.database = null;
  }

  async open() {
    if (!this.indexedDB) throw fail('storage-unavailable', 'Document storage is unavailable. Keep this tab open and download your draft.');
    if (!this.database) this.database = new Promise((resolve, reject) => {
      const opening = this.indexedDB.open(this.name, 1);
      opening.onupgradeneeded = () => {
        const db = opening.result;
        db.createObjectStore('heads', { keyPath: 'documentId' });
        db.createObjectStore('documents', { keyPath: ['documentId', 'revision'] });
        db.createObjectStore('drafts', { keyPath: 'id' });
        db.createObjectStore('versions', { keyPath: 'id' });
        db.createObjectStore('originals', { keyPath: 'documentId' });
      };
      opening.onsuccess = () => {
        const db = opening.result;
        db.onversionchange = () => { db.close(); this.database = null; };
        resolve(db);
      };
      opening.onerror = () => { this.database = null; reject(opening.error); };
      opening.onblocked = () => { this.database = null; reject(fail('storage-blocked', 'Close older app tabs to open document storage.')); };
    });
    return this.database;
  }

  async read(store, key) {
    const db = await this.open();
    return request(db.transaction(store).objectStore(store).get(key));
  }

  async all(store) {
    const db = await this.open();
    return request(db.transaction(store).objectStore(store).getAll());
  }

  async load(ref) {
    if (!validDocumentRef(ref)) throw fail('invalid-document-reference', 'Invalid document reference.');
    const record = await this.read('documents', [ref.documentId, ref.revision]);
    if (!record) throw fail('document-missing', 'The saved complete document is missing. Restore a document backup; the legacy record is preserved.');
    validateSnapshot(record.snapshot, this.maxSnapshotBytes);
    return record.snapshot;
  }

  async save({ documentId = uid('document'), expectedRevision = 0, snapshot, legacyResume } = {}) {
    if (!text(documentId) || !Number.isSafeInteger(expectedRevision) || expectedRevision < 0) throw fail('invalid-document-reference', 'Invalid expected document revision.');
    const draft = { id: `${documentId}:${this.clientId}`, documentId, clientId: this.clientId, expectedRevision, createdAt: new Date().toISOString(), snapshot: deepClone(snapshot) };
    this.drafts.set(documentId, draft);
    validateSnapshot(snapshot, this.maxSnapshotBytes);
    if (legacyResume !== undefined) jsonBytes(legacyResume);
    const db = await this.open();
    // Save recovery separately so a rejected compare-and-swap does not discard it.
    try {
      const tx = db.transaction('drafts', 'readwrite');
      const done = completed(tx);
      tx.objectStore('drafts').put(draft);
      await done;
    } catch (error) { draft.recoveryError = error.message; }
    const tx = db.transaction(['heads', 'documents', 'originals'], 'readwrite');
    const done = completed(tx);
    let failure;
    const revision = expectedRevision + 1;
    const lookup = tx.objectStore('heads').get(documentId);
    lookup.onsuccess = () => {
      if ((lookup.result?.revision || 0) !== expectedRevision) {
        failure = fail('document-conflict', 'This document changed in another tab. Your draft is preserved; load the saved document or save a copy.');
        tx.abort(); return;
      }
      tx.objectStore('documents').add({ documentId, revision, createdAt: new Date().toISOString(), snapshot: draft.snapshot });
      tx.objectStore('heads').put({ documentId, revision });
      if (legacyResume !== undefined && expectedRevision === 0) tx.objectStore('originals').add({ documentId, resume: deepClone(legacyResume) });
    };
    try { await done; } catch (error) { throw failure || error; }
    draft.savedRef = reference(documentId, revision);
    return draft.savedRef;
  }

  // With the saved library, also drops this document's older revisions that nothing references any more.
  async acknowledge(ref, library) {
    if (!validDocumentRef(ref)) throw fail('invalid-document-reference', 'Invalid document reference.');
    const draft = this.drafts.get(ref.documentId);
    if (draft?.savedRef?.revision !== ref.revision) return false;
    const db = await this.open();
    const tx = db.transaction('drafts', 'readwrite');
    const done = completed(tx);
    const lookup = tx.objectStore('drafts').get(draft.id);
    lookup.onsuccess = () => { if (lookup.result?.createdAt === draft.createdAt) tx.objectStore('drafts').delete(draft.id); };
    await done;
    if (this.drafts.get(ref.documentId) === draft) this.drafts.delete(ref.documentId);
    if (library) await this.prune(ref.documentId, library).catch(() => {}); // Cleanup never fails a save.
    return true;
  }

  // Keeps the head, every revision the library (including its saved versions) points at, and named document versions.
  async prune(documentId, library) {
    const keep = new Set([...libraryReferences(library), ...await this.versions(documentId)].filter(item => item.documentId === documentId).map(item => item.revision));
    const db = await this.open();
    const tx = db.transaction(['heads', 'documents'], 'readwrite');
    const done = completed(tx);
    const lookup = tx.objectStore('heads').get(documentId);
    lookup.onsuccess = () => {
      for (let revision = 1; revision < (lookup.result?.revision || 0); revision++) if (!keep.has(revision)) tx.objectStore('documents').delete([documentId, revision]);
    };
    await done;
  }

  // For a deleted resume: removes the whole document unless the saved library still references it.
  async remove(documentId, library) {
    if (libraryReferences(library).some(item => item.documentId === documentId)) return false;
    const db = await this.open();
    const names = ['heads', 'documents', 'versions', 'originals'];
    const tx = db.transaction(names, 'readwrite');
    const done = completed(tx);
    tx.objectStore('heads').delete(documentId);
    tx.objectStore('originals').delete(documentId);
    tx.objectStore('documents').delete(IDBKeyRange.bound([documentId, 0], [documentId, Number.MAX_SAFE_INTEGER]));
    const versions = tx.objectStore('versions').getAll();
    versions.onsuccess = () => { for (const version of versions.result) if (version.documentId === documentId) tx.objectStore('versions').delete(version.id); };
    await done;
    this.drafts.delete(documentId);
    return true;
  }

  async loadDrafts(documentId) {
    const memory = [...this.drafts.values()].filter(draft => !documentId || draft.documentId === documentId);
    let persisted;
    try { persisted = (await this.all('drafts')).filter(draft => !documentId || draft.documentId === documentId); }
    catch (error) { if (!memory.length) throw error; persisted = []; }
    return [...new Map([...persisted, ...memory].map(draft => [draft.id, draft])).values()].map(deepClone);
  }

  async duplicate(ref) {
    return this.save({ snapshot: await this.load(ref), legacyResume: (await this.read('originals', ref.documentId))?.resume });
  }

  async saveVersion(ref, label = 'Manual version') {
    await this.load(ref);
    if (!text(label)) throw fail('invalid-document-version', 'Name this document version.');
    const version = { id: uid('document-version'), documentId: ref.documentId, revision: ref.revision, label, createdAt: new Date().toISOString() };
    const db = await this.open();
    const tx = db.transaction('versions', 'readwrite');
    const done = completed(tx);
    tx.objectStore('versions').add(version);
    await done;
    return version;
  }

  async versions(documentId) {
    return (await this.all('versions')).filter(version => version.documentId === documentId).sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  }

  async restoreVersion(ref, expectedRevision) {
    return this.save({ documentId: ref.documentId, expectedRevision, snapshot: await this.load(ref) });
  }

  async backup(library) {
    jsonBytes(library);
    const refs = libraryReferences(library);
    if (!refs.length) return deepClone(library);
    const ids = new Set(refs.map(ref => ref.documentId));
    const versions = (await this.all('versions')).filter(version => ids.has(version.documentId));
    const originals = (await this.all('originals')).filter(original => ids.has(original.documentId));
    const required = new Map([...refs, ...versions].map(ref => [`${ref.documentId}:${ref.revision}`, ref]));
    const documents = [];
    for (const ref of required.values()) {
      const saved = await this.read('documents', [ref.documentId, ref.revision]);
      if (!saved) throw fail('document-missing', 'A document referenced by this library is missing. Backup was not created.');
      documents.push({ ...saved, snapshot: await encodeSnapshot(saved.snapshot) });
    }
    const backup = { kind: DOCUMENT_BACKUP_KIND, schemaVersion: 1, library: deepClone(library), documents, versions, originals };
    if (jsonBytes(backup) > this.maxBackupBytes) throw fail('document-too-large', 'The document backup exceeds the supported size limit.');
    return backup;
  }

  async restoreBackup(input) {
    const backup = typeof input === 'string' ? JSON.parse(input) : deepClone(input);
    if (jsonBytes(backup) > this.maxBackupBytes) throw fail('document-too-large', 'The document backup exceeds the supported size limit.');
    if (backup.kind !== DOCUMENT_BACKUP_KIND) {
      if (libraryReferences(backup).length) throw fail('document-missing', 'This backup references complete documents but does not include them. Use a complete document backup.');
      return backup; // Existing ResumeStore and server validate the legacy schema.
    }
    if (backup.schemaVersion !== 1 || !object(backup.library) || !Array.isArray(backup.documents) || !Array.isArray(backup.versions) || !Array.isArray(backup.originals)) throw fail('invalid-document-backup', 'Invalid complete document backup.');
    const records = new Map();
    const ids = new Map();
    for (const record of backup.documents) {
      if (!object(record) || !validDocumentRef(reference(record.documentId, record.revision)) || !text(record.createdAt)) throw fail('invalid-document-backup', 'Invalid document revision in backup.');
      const key = `${record.documentId}:${record.revision}`;
      if (records.has(key)) throw fail('invalid-document-backup', 'Duplicate document revision in backup.');
      records.set(key, { ...record, snapshot: decodeSnapshot(record.snapshot, this.maxSnapshotBytes) });
      if (!ids.has(record.documentId)) ids.set(record.documentId, uid('document'));
    }
    for (const ref of [...libraryReferences(backup.library), ...backup.versions]) {
      if (!validDocumentRef(reference(ref.documentId, ref.revision)) || !records.has(`${ref.documentId}:${ref.revision}`)) throw fail('document-missing', 'A required document revision is missing from the backup.');
    }
    if (backup.versions.some(version => !text(version.id) || !text(version.label) || !text(version.createdAt))) throw fail('invalid-document-backup', 'Invalid named document version.');
    const originalIds = new Set();
    for (const original of backup.originals) {
      if (!object(original) || !ids.has(original.documentId) || originalIds.has(original.documentId) || !object(original.resume)) throw fail('invalid-document-backup', 'Invalid original resume in backup.');
      originalIds.add(original.documentId);
    }
    const rewrite = value => {
      if (!value || typeof value !== 'object') return;
      if (Object.hasOwn(value, 'documentRef')) value.documentRef.documentId = ids.get(value.documentRef.documentId);
      for (const child of Object.values(value)) rewrite(child);
    };
    rewrite(backup.library);
    const db = await this.open();
    const tx = db.transaction(['heads', 'documents', 'versions', 'originals'], 'readwrite');
    const done = completed(tx);
    const heads = new Map();
    for (const record of records.values()) {
      const documentId = ids.get(record.documentId);
      tx.objectStore('documents').add({ ...record, documentId });
      heads.set(documentId, Math.max(heads.get(documentId) || 0, record.revision));
    }
    for (const [documentId, revision] of heads) tx.objectStore('heads').add({ documentId, revision });
    for (const version of backup.versions) tx.objectStore('versions').add({ ...version, id: uid('document-version'), documentId: ids.get(version.documentId) });
    for (const original of backup.originals) tx.objectStore('originals').add({ ...original, documentId: ids.get(original.documentId) });
    await done;
    return backup.library;
  }

  async close() { if (this.database) (await this.database).close(); this.database = null; }
}
