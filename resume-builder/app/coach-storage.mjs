import { mergeSnapshots, same } from "./sync.mjs";

function archiveContent(raw) {
  const data = JSON.parse(raw);
  delete data.activeId;
  for (const chat of data.chats || []) delete chat.scrollTop;
  return data;
}

// One queue per resume coalesces synchronous render/input saves under the same
// exclusive lock used by every current tab. Merge only non-conflicting edits.
export class CoachStorage {
  constructor({ storage, locks, resumeId, readDraft, applySync, onChange = () => {} }) {
    Object.assign(this, { storage, locks, readDraft, applySync, onChange });
    this.key = `wsp-resume-coach:v2:${resumeId}`;
    this.legacyKey = `wsp-resume-coach:v1:${resumeId}`;
    this.loaded = null;
    this.legacy = null;
    this.pending = null;
    this.requested = 0;
    this.pendingSince = 0;
    this.error = "";
    this.blocked = false;
    this.retired = false;
  }

  load() {
    try {
      this.loaded = this.storage.getItem(this.key);
      this.legacy = this.loaded === null ? this.storage.getItem(this.legacyKey) : null;
      return { current: this.loaded, legacy: this.legacy };
    } catch (error) {
      this.fail(error, true);
      return { current: null, legacy: null };
    }
  }

  fail(error, blocked = false) {
    this.blocked ||= blocked;
    this.error = `${error.name === "QuotaExceededError" ? "Browser storage is full." : error.message} Download your local chats before closing this tab.`;
    this.onChange();
    return false;
  }

  checkCurrent({ merge = true } = {}) {
    const raw = this.storage.getItem(this.key);
    if (raw === this.loaded && (this.loaded !== null || this.storage.getItem(this.legacyKey) === this.legacy)) return;
    if (merge && this.applySync && raw !== null && !this.legacy) {
      if (raw.length > 1500000) throw new Error("Saved chats exceed the conversation limit.");
      const marker = JSON.parse(raw);
      if (marker?.version === 2 && marker.deleted === true && Object.keys(marker).every(key => ["version", "deleted"].includes(key))
          && this.loaded !== null && same(archiveContent(this.readDraft()), archiveContent(this.loaded))) {
        this.loaded = raw;
        this.retired = true;
        this.error = "";
        this.blocked = false;
        return;
      }
      const parse = value => {
        if (value.length > 1500000) throw new Error("Saved chats exceed the conversation limit.");
        const data = JSON.parse(value);
        if (data?.version !== 2 || data.deleted || !Array.isArray(data.chats) || !data.chats.length
          || data.chats.some(chat => !chat || typeof chat.id !== "string" || !Array.isArray(chat.messages)
            || typeof chat.draft !== "string" || chat.messages.some(message => !message
              || !["user", "assistant"].includes(message.role) || typeof message.content !== "string"))
          || new Set(data.chats.map(chat => chat.id)).size !== data.chats.length) throw new Error("Saved chats changed or were removed. Your local chats are preserved.");
        return data;
      };
      const local = parse(this.readDraft()), remote = parse(raw);
      const base = this.loaded === null ? { version: 2, chats: [] } : parse(this.loaded);
      const activeId = local.activeId;
      const remoteTimes = new Map(remote.chats.map(chat => [chat.id, chat.updatedAt]));
      const localChats = new Map(local.chats.map(chat => [chat.id, structuredClone(chat)]));
      for (const data of [base, local, remote]) {
        delete data.activeId;
        for (const chat of data.chats) { delete chat.updatedAt; delete chat.scrollTop; }
      }
      const merged = mergeSnapshots(base, local, remote);
      for (const chat of merged.chats) {
        chat.scrollTop = localChats.get(chat.id)?.scrollTop || 0;
        chat.updatedAt = [localChats.get(chat.id)?.updatedAt, remoteTimes.get(chat.id)].filter(Boolean).sort().at(-1);
      }
      merged.activeId = merged.chats.some(chat => chat.id === activeId) ? activeId : merged.chats[0].id;
      // Check the complete merged archive before changing live sessions.
      const result = JSON.stringify(merged);
      if (result.length > 1500000) throw new Error("Combined chats exceed the conversation limit. Your local chats are preserved.");
      this.applySync(merged);
      this.loaded = raw;
      this.blocked = false;
      this.error = "";
      return;
    }
    this.blocked = true;
    throw new Error("Another tab changed these chats. Your local chats are preserved.");
  }

  save() {
    if (this.retired || this.blocked) return Promise.resolve(false);
    this.requested += 1;
    if (this.pending) return this.pending;
    if (!this.locks?.request) return Promise.resolve(this.fail(new Error("Exclusive browser storage locking is unavailable.")));
    // Read the latest draft inside the lock, so input arriving while queued is
    // included, and an older queued snapshot can never replace a newer draft.
    this.pendingSince = Date.now();
    const notice = setTimeout(() => this.onChange(), 400);
    let written = 0;
    const pending = Promise.resolve().then(() => this.locks.request(`${this.key}:write`, { mode: "exclusive" }, () => {
      if (this.retired) return false;
      try { this.checkCurrent(); }
      catch (error) { this.blocked = true; throw error; }
      if (this.retired) return false;
      const raw = this.readDraft();
      written = this.requested;
      if (raw.length > 1500000) throw new Error("Chat history reached its 1.5-million-character limit. Delete unneeded chats and retry.");
      if (this.loaded === null || !same(archiveContent(raw), archiveContent(this.loaded))) {
        this.storage.setItem(this.key, raw);
        this.loaded = raw;
      }
      this.error = "";
      return true;
    })).catch(error => this.fail(error)).finally(() => {
      clearTimeout(notice);
      if (this.pending === pending) this.pending = null;
      if (!this.retired && !this.blocked && !this.error && written < this.requested) void this.save();
      this.onChange();
    });
    this.pending = pending;
    this.onChange();
    return pending;
  }

  observe(event) {
    if (this.retired || (event.key !== null && event.key !== this.key && event.key !== this.legacyKey)) return;
    if (this.blocked) return;
    try { this.checkCurrent(); this.onChange(); }
    catch (error) { this.fail(error, true); }
  }

  async remove() {
    // Retire synchronously: outstanding title, voice and queued save callbacks
    // cannot recreate an archive after its resume was deleted in this tab.
    this.retired = true;
    if (!this.locks?.request) return this.fail(new Error("Saved chats could not be removed because browser locking is unavailable."));
    const previous = this.pending;
    this.pendingSince = Date.now();
    const notice = setTimeout(() => this.onChange(), 400);
    const pending = Promise.resolve(previous).then(() => this.locks.request(`${this.key}:write`, { mode: "exclusive" }, () => {
      this.checkCurrent({ merge: false });
      // A small tombstone also rejects a second tab that originally loaded null.
      // Old application tabs ignore this protocol: close/reload them on upgrade.
      const tombstone = JSON.stringify({ version: 2, deleted: true });
      this.storage.setItem(this.key, tombstone);
      this.loaded = tombstone;
      this.storage.removeItem(this.legacyKey);
      this.blocked = false;
      this.error = "";
      return true;
    })).catch(error => this.fail(error)).finally(() => {
      clearTimeout(notice);
      if (this.pending === pending) this.pending = null;
      this.onChange();
    });
    this.pending = pending;
    this.onChange();
    return pending;
  }

  original() {
    // Read, never replace, the currently saved copy for conflict recovery.
    return this.storage.getItem(this.key) ?? this.storage.getItem(this.legacyKey) ?? "null";
  }

  get unsaved() { return Boolean(this.pending || this.error || this.blocked); }
}
