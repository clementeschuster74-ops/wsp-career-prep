import { deepClone, findNode } from './state.mjs';

const fail = (code, message) => Object.assign(new Error(message), { code });
const FIELDS = new Set(['title', 'text', 'name', 'address', 'phone', 'email', 'website', 'workPreferences', 'organization', 'location', 'date', 'degree', 'gpa', 'role', 'label', 'value']);
const key = field => `${field.nodeId}:${field.field}`;
const canonical = value => Array.isArray(value) ? `[${value.map(canonical).join(',')}]` : value && typeof value === 'object' ? `{${Object.keys(value).sort().map(name => `${JSON.stringify(name)}:${canonical(value[name])}`).join(',')}}` : JSON.stringify(value);

function fieldsOf(resume) {
  const fields = [];
  const visit = (nodes, hidden = false) => {
    for (const node of nodes || []) {
      const excluded = hidden || node.hidden === true;
      for (const field of FIELDS) if (typeof node[field] === 'string') fields.push({ nodeId: node.id, field, expectedText: node[field], hidden: excluded });
      for (const collection of ['entries', 'details', 'bullets']) visit(node[collection], excluded);
    }
  };
  visit(resume.sections);
  return fields;
}

function blocksOf(inspection) {
  if (!inspection || typeof inspection.revision !== 'string' || !inspection.revision || !Array.isArray(inspection.blocks)) throw fail('invalid-document-mapping', 'Document inspection is unavailable.');
  const blocks = new Map();
  for (const block of inspection.blocks) {
    if (!block || typeof block.id !== 'string' || !block.id || typeof block.text !== 'string') throw fail('invalid-document-mapping', 'Invalid document text block.');
    const matches = blocks.get(block.id) || [];
    matches.push(block);
    blocks.set(block.id, matches);
  }
  return blocks;
}

const sameBlocks = (previous, inspection) => {
  const before = [...(previous.blockIds || [])].sort();
  const after = inspection.blocks.map(block => block.id).sort();
  return before.length === after.length && before.every((id, index) => id === after[index]);
};
const isFull = (field, text) => field.from === 0 && field.to === text.length;
const sameRange = (field, block) => Number.isSafeInteger(field.from) && Number.isSafeInteger(field.to) && field.from >= 0 && field.to >= field.from && field.to <= block.text.length && block.text.slice(field.from, field.to) === field.expectedText;

// Exact unique text is used only at first migration. Existing anchors never jump
// to another paragraph when a word happens to occur elsewhere.
export function seedMappings(resume, inspection) {
  const blocks = blocksOf(inspection);
  const fields = fieldsOf(resume).map(field => {
    if (field.hidden || !field.expectedText.trim()) return { ...field, status: 'unmapped', reason: field.hidden ? 'hidden' : 'empty' };
    const matches = [];
    for (const [blockId, candidates] of blocks) {
      if (candidates.length !== 1) continue;
      const block = candidates[0];
      let from = block.text.indexOf(field.expectedText);
      while (from !== -1) {
        matches.push({ blockId, from, to: from + field.expectedText.length, fullBlock: block.text === field.expectedText,
          prefix: block.text.slice(0, from), suffix: block.text.slice(from + field.expectedText.length) });
        from = block.text.indexOf(field.expectedText, from + 1);
      }
    }
    return matches.length === 1 ? { ...field, ...matches[0], status: 'mapped' } : { ...field, status: 'unmapped', reason: matches.length ? 'ambiguous-text' : 'not-found' };
  });
  for (const field of fields) {
    if (!field.blockId) continue;
    if (fields.some(other => other !== field && other.blockId === field.blockId && other.from < field.to && field.from < other.to)) { field.status = 'unmapped'; field.reason = 'overlapping-fields'; }
  }
  return { schemaVersion: 1, revision: inspection.revision, blockIds: inspection.blocks.map(block => block.id), fields };
}

export function refreshMappings(mapping, inspection) {
  const blocks = blocksOf(inspection);
  if (!mapping || mapping.schemaVersion !== 1 || !Array.isArray(mapping.fields)) throw fail('invalid-document-mapping', 'Document mappings are unavailable.');
  const topologyUnchanged = sameBlocks(mapping, inspection);
  const fields = mapping.fields.map(original => {
    const field = deepClone(original);
    if (!field.blockId || field.hidden || field.reason === 'overlapping-fields') return field;
    const candidates = blocks.get(field.blockId) || [];
    const block = candidates[0];
    if (candidates.length !== 1) return { ...field, status: 'unmapped', reason: candidates.length ? 'duplicate-block' : 'missing-block' };
    const markerContext = typeof field.prefix === 'string' && typeof field.suffix === 'string' && !/[\p{L}\p{N}]/u.test(field.prefix + field.suffix);
    const exactBounds = field.fullBlock ? isFull(field, block.text) : !markerContext || (field.from === field.prefix.length && field.to === block.text.length - field.suffix.length);
    if (sameRange(field, block) && exactBounds) {
      delete field.reason;
      return { ...field, status: 'mapped' };
    }
    // A whole unchanged paragraph identity can derive ordinary typing. Changes to
    // the block set plus its text may be split/merge/paste, so keep the old anchor.
    if (field.status === 'mapped' && field.fullBlock && topologyUnchanged) {
      delete field.reason;
      return { ...field, expectedText: block.text, from: 0, to: block.text.length, status: 'mapped' };
    }
    // A marker-only prefix/suffix owns the paragraph's semantic content. Shared
    // lines still fail closed; text around another field is not a stable anchor.
    if (field.status === 'mapped' && topologyUnchanged && markerContext
        && block.text.startsWith(field.prefix) && block.text.endsWith(field.suffix)
        && block.text.length >= field.prefix.length + field.suffix.length) {
      delete field.reason;
      const from = field.prefix.length, to = block.text.length - field.suffix.length;
      return { ...field, expectedText: block.text.slice(from, to), from, to, status: 'mapped' };
    }
    return { ...field, status: 'unmapped', reason: topologyUnchanged ? 'changed-range' : 'split-or-merge' };
  });
  return { ...deepClone(mapping), revision: inspection.revision, blockIds: inspection.blocks.map(block => block.id), fields };
}

export function deriveResume(resume, mapping, inspection) {
  const nextMapping = refreshMappings(mapping, inspection);
  const derived = deepClone(resume);
  const issues = [];
  for (const field of nextMapping.fields) {
    const node = findNode(derived, field.nodeId)?.node;
    if (field.status === 'mapped' && node && typeof node[field.field] === 'string') {
      if (node[field.field] !== field.expectedText && field.field === 'text') delete node.formatting;
      node[field.field] = field.expectedText;
    } else if (!field.hidden && field.expectedText.trim()) issues.push({ nodeId: field.nodeId, field: field.field, reason: field.reason || 'missing-field' });
  }
  for (const block of inspection.blocks) {
    if (!block.text.trim()) continue;
    const ranges = nextMapping.fields.filter(field => field.status === 'mapped' && field.blockId === block.id).sort((a, b) => a.from - b.from);
    let rest = '', offset = 0;
    for (const range of ranges) { rest += block.text.slice(offset, range.from); offset = Math.max(offset, range.to); }
    rest += block.text.slice(offset);
    // Separators and bullets are layout; any remaining words are unrepresented content.
    if (/[\p{L}\p{N}]/u.test(rest)) issues.push({ blockId: block.id, reason: 'unmapped-content' });
  }
  return { resume: derived, mapping: nextMapping, complete: issues.length === 0, issues };
}

export function planFieldChanges(before, after, mapping, inspection, { expectedRevision = mapping?.revision } = {}) {
  const blocks = blocksOf(inspection);
  if (!mapping || mapping.revision !== inspection.revision || expectedRevision !== inspection.revision) throw fail('stale-document', 'The document changed. Review a fresh proposal before applying it.');
  const oldFields = new Map(fieldsOf(before).map(field => [key(field), field]));
  const newFields = new Map(fieldsOf(after).map(field => [key(field), field]));
  const restored = deepClone(after);
  const edits = [];
  for (const [id, current] of oldFields) {
    const next = newFields.get(id);
    if (!next || next.expectedText === current.expectedText) continue;
    const anchors = mapping.fields.filter(field => key(field) === id);
    const anchor = anchors[0];
    const candidates = blocks.get(anchor?.blockId) || [];
    if (anchors.length !== 1 || anchor.status !== 'mapped' || anchor.hidden || candidates.length !== 1 || anchor.expectedText !== current.expectedText || !sameRange(anchor, candidates[0])) throw fail('ambiguous-document-field', 'This field no longer maps safely to the document. Edit it in Docs; the complete document is preserved.');
    if (typeof next.expectedText !== 'string' || /[\r\n\u0000]/.test(next.expectedText)) throw fail('unsupported-document-edit', 'Use Docs to insert or split paragraphs.');
    edits.push({ nodeId: current.nodeId, field: current.field, blockId: anchor.blockId, from: anchor.from, to: anchor.to, expectedText: current.expectedText, text: next.expectedText });
    const restoredNode = findNode(restored, current.nodeId)?.node;
    restoredNode[current.field] = current.expectedText;
    // Legacy setField clears its limited run metadata; native DOCX marks remain authoritative.
    if (current.field === 'text') {
      const old = findNode(before, current.nodeId)?.node;
      if (Object.hasOwn(old, 'formatting')) restoredNode.formatting = deepClone(old.formatting);
      else delete restoredNode.formatting;
    }
  }
  if (canonical(before.sections) !== canonical(restored.sections) || canonical(before.presentation) !== canonical(after.presentation)) throw fail('unsupported-document-edit', 'Use Docs for structure, visibility, or formatting changes. These cannot safely regenerate the complete document.');
  for (const edit of edits) if (edits.some(other => other !== edit && other.blockId === edit.blockId && other.from < edit.to && edit.from < other.to)) throw fail('ambiguous-document-field', 'Overlapping document edits cannot be applied safely.');
  return { revision: inspection.revision, edits };
}

// Call only after the engine's single atomic edit batch succeeds. Known edit
// offsets update anchors; no text search or whole-document regeneration occurs.
export function acceptFieldChanges(mapping, plan, inspection) {
  const blocks = blocksOf(inspection);
  if (mapping.revision !== plan.revision) throw fail('stale-document', 'The document mapping changed before commit.');
  const next = deepClone(mapping);
  for (const field of next.fields) {
    if (!field.blockId) continue;
    const edits = plan.edits.filter(edit => edit.blockId === field.blockId);
    const own = edits.find(edit => edit.nodeId === field.nodeId && edit.field === field.field);
    const shift = edits.filter(edit => edit.to <= field.from && edit !== own).reduce((sum, edit) => sum + edit.text.length - (edit.to - edit.from), 0);
    if (own) { field.expectedText = own.text; field.to = field.from + own.text.length; }
    field.from += shift; field.to += shift;
    const block = inspection.blocks.find(block => block.id === field.blockId);
    if (block && field.status === 'mapped') { field.prefix = block.text.slice(0, field.from); field.suffix = block.text.slice(field.to); }
    const candidates = blocks.get(field.blockId) || [];
    if (own && (candidates.length !== 1 || !sameRange(field, candidates[0]))) {
      field.status = 'unmapped'; field.reason = 'unexpected-edit-result';
    }
  }
  next.revision = inspection.revision;
  next.blockIds = inspection.blocks.map(block => block.id);
  return refreshMappings(next, inspection);
}
