import { installWorkspaceNavigation } from "./wsp-navigation.mjs";
import { fixPrompt, jobMatchCounts, jobMatchMarkup, qualityMarkup, scoreFindings, scorePartsMarkup, sectionChecks, sectionGuidanceMarkup, sectionStepMarkup, stepNavMarkup } from "./wsp-ats-score.mjs";
import { presentationConsistencyFindings } from "./presentation-consistency.mjs";
import { bindPageEditor } from "./page-editor.mjs";
import { CoachStorage } from "./coach-storage.mjs";
import { DESIGN_FIELDS, resolveDesign, validDesignValue, bulletMarker, contactDelimiter, displayEntryDate, experienceGroups } from "./presentation.mjs";
import { RESUME_FIELDS, ResumeStore, STORAGE_KEY, childCollection, contactPinned, deepClone, editorItemHidden, findNode, moveDestination, uid, unreadParts } from "./state.mjs";
import { markFullLine, marginFits, renderedTextLines } from "./bullet-layout.mjs";
import { renderBulletEditor, bindBulletEditors, readBulletEditor } from "./bullet-editor.mjs";
import { renderInlineFormat, normalizeBulletFormatting, safeInlineHref } from "./inline-format.mjs";
import { JOB_STAGES, jobFields, jobStage, readJobStages, readSavedJobs, saveJob, setJobStage } from "./saved-jobs.mjs";
import { VoiceSession, voiceSupported } from "./wsp-voice.mjs";
import { mountCrm } from "./crm.mjs";
import { createDocumentWorkspace } from "./docs-workspace.mjs";
import { loadCoachRichText } from "./coach-renderer.mjs";


const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
const els = {};
let bootstrap;
let store;
let docsWorkspace;
let crmWorkspace;
let libraryThumbnailObserver;
let nativeCopyPending = false;
let renderCoachRichText;
let coachRendererLoading;
let libraryPreviewReturnFocus = null;
let libraryPreviewExportController = null;
let pasteImportController = null;
let newResumeFile = null;
let tailorController;
let tailorReturnFocus;
let tailorViewRevision = 0;
let jobCatalog = { jobs: [], sources: [] };
let jobCatalogError = "";
let jobWatch = { enabled: false, running: false, webJobs: [], searchSources: [], newIds: [] };
let jobWatchTimer = null, jobWatchBusy = false;
let catalogController = null;
let catalogJobController = null;
let jobScope = "all";
let interviewDate = { jobId: "", value: "" }; // The open "Set interview date" field on a saved job.
let tailorPosting = null;
let analysis;
let analysisError = "";
let reviewDetail = "analysis";
let consistencyError = "";
let jobMatch;
let jobMatchError = "";
let scoreView = "resume";
// Resume checks, one section at a time: the steps from the last current analysis and the section on screen.
let checkSteps = [];
let checkStep = "";
// Rows and Passed lists the student opened stay open when the list is rebuilt, until another resume opens.
const openChecks = { resumeId: "", keys: new Set() };
// A new AI assessment brings its Whole page block into view once it renders.
let revealReviewAi = false;
let proposalBundle;
let marginRefine = false;
// The line count a margin rewrite targets; null fills the bullet's current lines.
let marginGoalLines = null;
// Fit line in the selection toolbar: { nodeId, state: "loading" | "review" | "ask" | "failed", ... }.
let fitFlow = null;
let saveTimer;
let storageError;
let analysisStateToken;
// The AI quality review beside the Resume score (/api/quality-review): once per resume version, after a pause in editing.
let qualityReview = null;
let fixAllRun = null;
let qualityStateToken;
let qualityTimer;
let qualityError = "";
let qualityErrorToken;
let qualityController = null;
let qualityRun = null;
const rejectedDrafts = new Map();
let analysisTimer;
let fitFrame;
let overflowNodes = [];
let composing = false;
let reorderDrag = null;
let suppressReorderClick = false;
let proposalController;
let proposalValidationController;
let analysisController;
let voiceSession;
let coachOrb;
const coachOrbLevel = { current: 0 };
const VOICE_PALETTE_KEY = "ai-resume-builder:voice-palette:v1";
const VOICE_ORB_VISIBILITY_KEY = "ai-resume-builder:voice-orb-visible:v1";
let pendingScoreMessage = false;
let analysisRequestId = 0;
let previewZoom = "fit";
let fullLineScale = null;
let previewEditing = false;
let previewReadZoom = "fit";
let previewReturnMode = "editor";
let pageEditor;
let activeDesign;
let lastEditorTool = "content";
let proposalReturnTab = "score";
let proposalReturnFocus = "#generate-proposals";
let fitMeasurementPending = true;
let layoutFrame;
let selectedPreviewNodeId = "resume-root";
let lineFitFixture;
let coachController;
let coachAssessmentController;
let lastCoachVoiceMode = "live";
const coachPagePreviews = new Map();
let coachResumeId = "";
let coachChatId = "";
let bulletEditors;
let coachMarkup = "";
let intakeController;
let intakeValidationController;
let backupValidationRequestId = 0;
let activeDictation;
let evidenceInputVersion = 0;
let proposalDraftVersion = 0;
let standardizationController;
let standardizationRequestId = 0;
let standardizationSession;
let standardizationFile;
let standardizationTitle = "";
let resumeLibraryTab = "base";
let resumeLibraryReturnFocus;
const coachThreads = new Map();
const coachTitleAttempts = new WeakSet();
const importLineages = new Map();
const exporting = new Set();
const WRITING_TABS = ["content", "design", "ai"];
const REWRITE_GOALS = {
  improve: "Improve clarity and phrasing while preserving every supported fact.",
  grammar: "Fix grammar, spelling and punctuation with minimal wording changes. Preserve meaning and all facts.",
  shorter: "Make this bullet more concise, preserving its key facts.",
  longer: "Add useful detail supported by the evidence, within the length limit.",
  quantitative: "Use only verified metrics in Supporting facts. Ask for missing numbers; never invent a metric.",
  casual: "Use a simpler, natural tone while remaining suitable for a resume.",
  professional: "Use a precise, professional finance resume tone.",
  fit: "Improve the wording and fit the current line count to the right margin, preserving all supported facts.",
  custom: "",
};
const INSPECTOR_TABS = ["score", "proposals"];
const RESUME_ROOT_ID = "resume-root";
const RESUME_TEMPLATES = new Set(["classic", "wsp", "compact", "modern", "workday"]);
const TEMPLATE_CHOICES = [["classic", "Finance", "Traditional serif · centered header"], ["modern", "Modern", "Clean type · open section headings"], ["compact", "Compact", "Tighter spacing · more room for experience"], ["workday", "Workday", "Simple hierarchy · understated details"]];
const RESUME_ACCENTS = new Set(["ink", "primary-blue", "program-blue", "corporate-slate", "orange"]);
const COACH_MESSAGE_LIMIT = 8;
const COACH_INPUT_LIMIT = 8000;
const PASTE_LIMIT = 30000; // ai_service.organize_pasted_resume rejects longer pasted text.
const AI_OFF = "AI is off on this workspace.";
const isExample = resume => resume.id.startsWith("demo-");
const COACH_ARCHIVE_LIMIT = 1500000; // Keep all chats; report the limit instead of dropping older messages.
const COMPACT_WORKSPACE = "(max-width: 1100px)";
const ONE_PANE_WORKSPACE = "(max-width: 700px)";
const UI_LAYOUT_KEY = "ai-resume-builder:layout:v1";
const SKIP_SECTION_DELETE_KEY = "ai-resume-builder:skip-section-delete-confirmation:v1";
const SKIP_RESUME_DUPLICATE_KEY = "ai-resume-builder:skip-resume-duplicate-confirmation:v1";
let resumeDuplicationPending = false;
let nodeDeletionPending = false;
const COACH_PERMISSION_KEY = "ai-resume-builder:coach-permission:v1";
let coachPermission = loadCoachPermission();
let coachPermissionVersion = 0;

function loadCoachPermission() {
  try {
    const value = localStorage.getItem(COACH_PERMISSION_KEY);
    return ["ask", "auto", "read-only"].includes(value) ? value : "ask";
  } catch { return "ask"; }
}

function syncCoachPermission() {
  const trigger = $("#coach-permission");
  const label = { ask: "Ask before changes", auto: "Full control", "read-only": "Read only" }[coachPermission];
  trigger.dataset.mode = coachPermission;
  trigger.title = label;
  trigger.setAttribute("aria-label", `Coach permissions: ${label}`);
  $$("[data-coach-permission]").forEach(button => {
    const selected = button.dataset.coachPermission === coachPermission;
    button.setAttribute("aria-checked", String(selected));
    button.tabIndex = selected ? 0 : -1;
  });
  trigger.querySelector("svg").innerHTML = $(`[data-coach-permission="${coachPermission}"] .permission-mode-icon`).innerHTML;
  const help = { ask: "Review and apply each proposed change. Undo is available.", auto: "Coach can open app views and apply validated resume edits. Undo is available.", "read-only": "Coach can give advice but cannot apply edits." }[coachPermission];
  $("#coach-permission-help").textContent = help;
}

function updateCoachPermission(value) {
  coachPermission = ["ask", "auto", "read-only"].includes(value) ? value : "ask";
  coachPermissionVersion++;
  coachController?.abort();
  syncCoachPermission();
  renderCoach();
  if (proposalBundle) renderProposals();
}

function coachEditsAllowed() {
  if (coachPermission !== "read-only") return true;
  toast("Coach is read only. Change permissions to apply edits.", "warn");
  return false;
}
const PREVIEW_MIN_WIDTH = 360;
const RESIZER_TRACK_WIDTH = 8;
const IMPORT_MIME_TYPES = new Set([
  "application/pdf",
  "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
]);
const LAYOUT = {
  editor: { default: 380, min: 300, max: 960, offset: 0, variable: "--editor-width" },
  inspector: { default: 360, min: 320, max: 520, offset: 0, variable: "--inspector-width" },
};
const openNodesByResume = new Map();
const layoutWidths = loadLayoutWidths();


function escapeHtml(value = "") {
  return String(value).replace(/[&<>"']/g, (character) => ({
    "&": "&amp;",
    "<": "&lt;",
    ">": "&gt;",
    '"': "&quot;",
    "'": "&#039;",
  }[character]));
}

function cleanInline(value = "") {
  return String(value).replace(/\u00a0/g, " ").replace(/[\r\n]+/g, " ").replace(/\s+/g, " ").trim();
}

function selectorValue(value) {
  return CSS.escape(String(value));
}

function clamp(value, min, max) {
  return Math.min(max, Math.max(min, value));
}

function loadLayoutWidths() {
  const defaults = Object.fromEntries(Object.entries(LAYOUT).map(([side, config]) => [side, config.default]));
  try {
    const saved = JSON.parse(localStorage.getItem(UI_LAYOUT_KEY) || "null");
    for (const [side, config] of Object.entries(LAYOUT)) {
      if (Number.isFinite(saved?.[side])) defaults[side] = clamp(Math.round(saved[side]), config.min, config.max);
    }
  } catch { /* Invalid UI preferences fall back without affecting resume data. */ }
  return defaults;
}

function saveLayoutWidths() {
  try {
    localStorage.setItem(UI_LAYOUT_KEY, JSON.stringify(layoutWidths));
  } catch { /* Layout preferences are optional. */ }
}

function applyLayoutWidths() {
  const editorCollapsed = document.body.classList.contains("editor-collapsed");
  const inspectorCollapsed = document.body.classList.contains("inspector-collapsed");
  let editor = clamp(layoutWidths.editor, LAYOUT.editor.min, LAYOUT.editor.max);
  let inspectorDrawer = clamp(layoutWidths.inspector, LAYOUT.inspector.min, LAYOUT.inspector.max);
  let editorTrack = editorCollapsed ? 0 : editor;
  let inspectorTrack = inspectorCollapsed ? 0 : inspectorDrawer + LAYOUT.inspector.offset;
  const separatorWidth = responsiveWorkspace() ? 0 : RESIZER_TRACK_WIDTH * (Number(!editorCollapsed) + Number(!inspectorCollapsed));
  const desktopBudget = Math.max(0, ($(".workspace")?.clientWidth || window.innerWidth) - separatorWidth - PREVIEW_MIN_WIDTH);
  let overflow = onePaneWorkspace() ? 0 : Math.max(0, editorTrack + inspectorTrack - desktopBudget);
  if (overflow && !inspectorCollapsed) {
    const reduction = Math.min(overflow, inspectorDrawer - LAYOUT.inspector.min);
    inspectorDrawer -= reduction;
    inspectorTrack -= reduction;
    overflow -= reduction;
  }
  if (overflow && !editorCollapsed) {
    const reduction = Math.min(overflow, editor - LAYOUT.editor.min);
    editor -= reduction;
    editorTrack -= reduction;
  }

  document.documentElement.style.setProperty(LAYOUT.editor.variable, `${Math.round(editor)}px`);
  document.documentElement.style.setProperty(LAYOUT.inspector.variable, `${Math.round(inspectorDrawer)}px`);

  const values = { editor: Math.round(editor), inspector: Math.round(inspectorDrawer) };
  for (const [side, config] of Object.entries(LAYOUT)) {
    const handle = els[`${side}Resizer`];
    if (!handle) continue;
    const otherWidth = side === "editor" ? inspectorTrack : editorTrack;
    const dynamicMax = side === "editor"
      ? desktopBudget - otherWidth
      : desktopBudget - otherWidth - config.offset;
    const max = onePaneWorkspace() ? config.max : Math.max(config.min, Math.min(config.max, Math.floor(dynamicMax)));
    handle.setAttribute("aria-valuemin", String(config.min));
    handle.setAttribute("aria-valuemax", String(max));
    handle.setAttribute("aria-valuenow", String(values[side]));
    handle.setAttribute("aria-valuetext", `${side === "editor" ? "Resume" : "Review"} workspace ${values[side]} pixels wide`);
  }

  cancelAnimationFrame(layoutFrame);
  layoutFrame = requestAnimationFrame(() => {
    updatePreviewScale();
    scheduleFitCheck();
  });
}

function setLayoutWidth(side, value, { persist = false } = {}) {
  const config = LAYOUT[side];
  const liveMax = onePaneWorkspace() ? config.max : Number(els[`${side}Resizer`]?.getAttribute("aria-valuemax")) || config.max;
  layoutWidths[side] = clamp(Math.round(value), config.min, Math.min(config.max, liveMax));
  applyLayoutWidths();
  if (persist) saveLayoutWidths();
}

function resetWorkspaceLayout() {
  for (const [side, config] of Object.entries(LAYOUT)) layoutWidths[side] = config.default;
  try { localStorage.removeItem(UI_LAYOUT_KEY); } catch { /* Layout preferences are optional. */ }
  selectTab("content");
  applyLayoutWidths();
  toast("Resume and review workspace layout reset.", "ok");
}

async function api(path, body, { signal } = {}) {
  const response = await fetch(path, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
    signal,
  });
  const payload = await response.json().catch(() => ({ error: { code: "UNREADABLE_RESPONSE", message: "The local server returned an unreadable response." } }));
  if (!response.ok) {
    const error = new Error(payload.error?.code === "AI_NOT_CONFIGURED" ? `${AI_OFF} Editing, review checks and downloads still work.` : payload.error?.message || "Request failed.");
    error.code = payload.error?.code || "REQUEST_FAILED";
    error.status = response.status;
    error.details = payload.error || {};
    if (path.startsWith("/api/coach") || path.startsWith("/api/proposals") || path.startsWith("/api/intake")) { bootstrap.ai.status = `Request failed: ${error.message}`; bootstrap.ai.code = error.code; syncCoachContext(); }
    throw error;
  }
  return payload;
}

function toast(message, state = "") {
  els.toast.textContent = message;
  els.toast.dataset.state = state;
  els.toast.hidden = false;
  clearTimeout(toast.timer);
  toast.at = performance.now();
  toast.timer = setTimeout(() => { els.toast.hidden = true; }, 5000);
}

// Leaving a tab or view drops an earlier message; one raised by the same action stays.
function dismissStaleToast() {
  if (performance.now() - (toast.at || 0) > 600) els.toast.hidden = true;
}

function setStatus(element, message, state = "") {
  const changed = element.textContent !== message;
  if (element.id === "import-state") {
    element.setAttribute("role", state === "error" ? "alert" : "status");
    element.setAttribute("aria-live", state === "error" ? "assertive" : "polite");
  }
  if (changed) element.textContent = message;
  if (element.dataset.state !== state) element.dataset.state = state;
  if (changed && state === "error" && element.id === "ai-state" && element.closest("dialog[open]")) {
    // The dialog may have closed (and its panel moved out) before the frame runs.
    requestAnimationFrame(() => { const dialog = element.closest("dialog"); if (dialog) dialog.scrollTop = 0; });
  }
}

function stateIsCurrent(token) {
  return store.stateToken() === token;
}

function importLineageKey(resume = store?.current()) {
  const source = resume?.source;
  return ["pdf-import", "docx-import", "pasted-text"].includes(source?.kind) && /^[0-9a-f]{64}$/i.test(source?.sha256 || "")
    ? `${source.kind}:${source.sha256.toLowerCase()}`
    : "";
}

function activeImportLineage() {
  const key = importLineageKey();
  if (key && !importLineages.has(key)) {
    const source = store.current().source;
    const session = { opened: true, lineageKey: key, file: null, response: {
      source: { filename: source.label || "Imported resume", sha256: source.sha256, sizeBytes: source.sizeBytes, parsedText: "Original file and parsed source text are unavailable after reload. This review checks the current resume only." },
      audit: { groups: {}, pageFit: { status: "pending", message: "Checking the current resume…" } },
    } };
    const lineage = { session, parsedText: "", audit: session.response.audit, lastAuditedStateToken: null, auditError: "" };
    session.lineage = lineage;
    importLineages.set(key, lineage);
  }
  return importLineages.get(key);
}

function auditFindings(audit) {
  return Object.values(audit?.groups || {}).flat().filter((finding) => finding && typeof finding === "object");
}

function captureFocus() {
  const active = document.activeElement;
  if (!active || active === document.body) return null;
  const focus = {
    id: active.id,
    nodeId: active.dataset.nodeId,
    field: active.dataset.field,
    surface: active.dataset.surface,
    action: active.dataset.action,
    outlineId: active.closest("#editor-sections [data-selection-node]")?.dataset.selectionNode,
    outlineParentId: active.closest("#editor-sections [data-selection-node]")?.parentElement.closest("[data-selection-node]")?.dataset.selectionNode,
  };
  if (active.matches("input, textarea")) {
    focus.start = active.selectionStart;
    focus.end = active.selectionEnd;
  } else if (active.isContentEditable) {
    const selection = window.getSelection();
    if (selection?.rangeCount && active.contains(selection.anchorNode) && active.contains(selection.focusNode)) {
      const range = selection.getRangeAt(0).cloneRange();
      range.selectNodeContents(active);
      const selected = selection.getRangeAt(0);
      range.setEnd(selected.startContainer, selected.startOffset);
      focus.offset = range.toString().length;
      focus.endOffset = focus.offset + selected.toString().length;
    }
  }
  return focus;
}

function setCaret(element, offset, endOffset = offset, apply = true) {
  const point = offset => {
    const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT);
    let remaining = Math.max(0, offset || 0), node;
    while ((node = walker.nextNode())) {
      if (remaining <= node.textContent.length) return [node, remaining];
      remaining -= node.textContent.length;
    }
    return [element, element.childNodes.length];
  };
  const range = document.createRange();
  range.setStart(...point(offset));
  range.setEnd(...point(endOffset));
  if (apply) {
    const selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
  }
  return range;
}

function restoreFocus(focus) {
  if (!focus) return false;
  let target;
  if (focus.id) target = document.getElementById(focus.id);
  if (!target && focus.nodeId && focus.field) {
    target = $(`[data-node-id="${selectorValue(focus.nodeId)}"][data-field="${selectorValue(focus.field)}"][data-surface="${selectorValue(focus.surface || "editor")}"]`);
  }
  if (!target && focus.nodeId && focus.action) {
    target = $(`[data-node-id="${selectorValue(focus.nodeId)}"][data-action="${selectorValue(focus.action)}"]`);
  }
  if (!target && focus.outlineId) target = $(`[data-selection-node="${selectorValue(focus.outlineId)}"] > details > summary`, els.editorSections);
  if (!target && focus.outlineId) target = $(`[data-selection-node="${selectorValue(focus.outlineParentId || "")}"] > details > summary`, els.editorSections) || els.editorSections;
  if (!target || target.closest("[hidden], [inert]")) return false;
  if (target.closest("#editor-sections")) revealEditorTarget(target.matches("summary") ? target.closest("[data-selection-node]") : target);
  target.focus({ preventScroll: true });
  if (target.matches("input, textarea") && Number.isInteger(focus.start)) {
    target.setSelectionRange(Math.min(focus.start, target.value.length), Math.min(focus.end, target.value.length));
  } else if (target.isContentEditable) {
    setCaret(target, focus.offset, focus.endOffset);
  }
  return true;
}

function fieldControl(node, field, label, { multiline = false, placeholder = "", inputType = "text", autocomplete = "" } = {}) {
  // Older empty rows stored their prompt as content. Replace only on actual input.
  const legacyLabel = node.type === "labeled" && field === "label" && node.label === "New label" && !node.value;
  const value = legacyLabel ? "" : node[field] || "";
  const attrs = `data-node-id="${escapeHtml(node.id)}" data-field="${escapeHtml(field)}" data-surface="editor"`;
  const control = multiline
    ? `<textarea ${attrs} rows="3" placeholder="${escapeHtml(placeholder)}">${escapeHtml(value)}</textarea>`
    : `<input ${attrs} type="${escapeHtml(inputType)}"${autocomplete ? ` autocomplete="${escapeHtml(autocomplete)}"` : ""} value="${escapeHtml(value)}" placeholder="${escapeHtml(placeholder)}" />`;
  return `<label class="field"><span>${escapeHtml(label)}</span>${control}</label>`;
}

function editorNodeLabel(node) {
  if (node.type === "bullet" && (!node.text?.trim() || isBulletGuide(node.text))) return "New bullet";
  if (node.type === "labeled" && !node.label && !node.value) return "New label";
  return cleanInline(node.organization || node.title || node.label || node.name || node.role || node.text || node.value || (node.type === "bullet" ? "Empty bullet" : node.type) || "item");
}

const visibilityIcon = hidden => hidden
  ? '<path d="m3 3 18 18M10.6 10.6a2 2 0 0 0 2.8 2.8M9.8 5.2A11 11 0 0 1 12 5c6 0 10 7 10 7a17 17 0 0 1-3.4 4M6 6a21 21 0 0 0-4 6s4 7 10 7a12 12 0 0 0 5-1"/>'
  : '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>';

function itemVisibility(node, label = editorNodeLabel(node)) {
  const hidden = editorItemHidden(node);
  const action = hidden ? "Show" : "Hide";
  const direction = hidden ? "in" : "from";
  const icon = visibilityIcon(hidden);
  return `<button type="button" class="quiet icon-button item-visibility" data-action="toggle-hidden" data-node-id="${escapeHtml(node.id)}" aria-label="${action} ${escapeHtml(label)} ${direction} resume" title="${action} ${direction} resume">${node.type === "bullet" && !hidden ? '<img class="figma-icon" src="assets/figma/bullet-hide.svg" width="20" height="20" alt="" aria-hidden="true" />' : `<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icon}</svg>`}</button>`;
}

function itemActions(node, { allowHide = true, allowDelete = true } = {}) {
  const target = editorNodeLabel(node);
  const escapedTarget = escapeHtml(target);
  const id = escapeHtml(node.id);
  const source = childCollection(store.current(), node.id);
  // A bullet's menu also carries its row actions (Edit, Rewrite with AI, Copy, Hide), which closed rows do not show.
  const bullet = node.type === "bullet", hidden = editorItemHidden(node);
  const menuItem = (action, icon, label) => `<button type="button" class="quiet compact" data-action="${action}" data-node-id="${id}" aria-label="${label}: ${escapedTarget}">${icon}${label}</button>`;
  return `<div class="item-actions">
    ${Array.isArray(node.entries) ? `<button type="button" class="quiet icon-button section-rename" data-action="rename-section" data-node-id="${id}" aria-label="Rename ${escapedTarget}" title="Rename section"><img class="figma-icon" src="assets/figma/rename.svg" width="20" height="20" alt="" aria-hidden="true" /></button>` : ""}
    ${allowHide ? itemVisibility(node) : ""}
    <button type="button" class="quiet icon-button" data-action="item-options" data-node-id="${id}" popovertarget="actions-${id}" aria-label="Actions for ${escapedTarget}" title="Actions for ${escapedTarget}"><img class="figma-icon" src="assets/figma/item-more.svg" width="18" height="18" alt="" aria-hidden="true" /></button>
    <div id="actions-${id}" class="item-action-menu" popover role="group" aria-label="Actions for ${escapedTarget}">
      ${Array.isArray(node.entries) ? `<button type="button" class="quiet compact" data-action="rename-section" data-node-id="${id}"><img class="figma-icon" src="assets/figma/rename.svg" width="20" height="20" alt="" aria-hidden="true" />Rename section</button>` : ""}
      ${allowHide ? `<button type="button" class="quiet compact" data-action="toggle-hidden" data-node-id="${id}"><svg viewBox="0 0 24 24" aria-hidden="true">${visibilityIcon(editorItemHidden(node))}</svg>${editorItemHidden(node) ? "Show in resume" : "Hide from resume"}</button>` : ""}
      ${bullet ? [
        menuItem("edit-bullet", '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m16 3 5 5-12 12H4v-5L16 3Zm-2 2 5 5"/></svg>', "Edit bullet"),
        bootstrap.ai.configured ? menuItem("ai-target", '<span class="workspace-coach-icon" aria-hidden="true"></span>', "Rewrite with AI") : "",
        menuItem("copy-bullet", '<img class="figma-icon" src="assets/figma/bullet-copy.svg" width="20" height="20" alt="" aria-hidden="true" />', "Copy bullet"),
        menuItem("duplicate-bullet", '<img class="figma-icon" src="assets/figma/menu-duplicate.svg" width="20" height="20" alt="" aria-hidden="true" />', "Duplicate bullet"),
        menuItem("toggle-hidden", hidden ? `<svg viewBox="0 0 24 24" aria-hidden="true">${visibilityIcon(true)}</svg>` : '<img class="figma-icon" src="assets/figma/bullet-hide.svg" width="20" height="20" alt="" aria-hidden="true" />', hidden ? "Show bullet" : "Hide bullet"),
      ].join("") : ""}
      ${moveTargets(node.id).length ? `<button type="button" class="quiet compact" data-action="move-to" data-node-id="${id}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12h16m-6-6 6 6-6 6"/></svg>${node.type === "bullet" ? "Move to another job…" : node.type === "transaction" ? "Move group…" : ["experience", "education"].includes(node.type) ? "Move to another section…" : "Move to…"}</button>` : ""}
      ${node.type === "bullet" && source?.parent?.type === "experience" ? `<button type="button" class="quiet compact" data-action="group-bullet" data-node-id="${id}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 5h16M4 10h16M4 15h10m3 0 3 3-3 3"/></svg>Move into transaction experience</button>` : ""}
      ${allowDelete ? `<button type="button" class="quiet compact danger" data-action="remove" data-node-id="${id}" aria-label="Delete ${escapedTarget}">${node.type === "bullet" ? '<img class="figma-icon" src="assets/figma/menu-delete.svg" width="20" height="20" alt="" aria-hidden="true" />' : '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6m4-6v6"/></svg>'}${Array.isArray(node.entries) ? "Delete section" : node.type === "bullet" ? "Delete bullet" : "Delete item"}</button>` : ""}
    </div>
  </div>`;
}

// The section's Resume checks count on its editor card, the same number the checks panel shows.
function sectionCountMarkup(sectionId) {
  const step = checkSteps.find(item => item.id === sectionId);
  if (!step) return "";
  const count = step.issues.length;
  return count ? `<span class="section-check-count">${count} to fix</span>` : '<span class="section-check-count" data-passed><span class="visually-hidden">Passed</span></span>';
}

function paintSectionCounts() {
  for (const count of $$(".section-check-count", els.editorSections)) count.remove();
  for (const step of checkSteps) $(`.section-editor-row[data-selection-node="${selectorValue(step.id)}"] > .editor-disclosure > summary > strong`)?.insertAdjacentHTML("beforeend", sectionCountMarkup(step.id));
}

function editorDisclosure(node, content, { className = "entry-editor", label = editorNodeLabel(node), quickActions = "", notice = "" } = {}) {
  const section = Array.isArray(node.entries);
  const bulletIndex = node.type === "bullet" ? childCollection(store.current(), node.id)?.list.filter(item => item.type === "bullet").findIndex(item => item.id === node.id) : -1;
  // ponytail: 24 characters is a conservative narrow-row hint; measure fit if localized titles need finer handling.
  return `<article class="${className} draggable ${editorItemHidden(node) ? "is-hidden" : ""}"${section && label.length > 24 ? ' data-long-title' : ''} data-draggable-node="${escapeHtml(node.id)}" data-selection-node="${escapeHtml(node.id)}" data-surface="editor">
    <details class="editor-disclosure ${section ? "section-editor" : "entry-disclosure"}" data-draggable-node="${escapeHtml(node.id)}"${openNodes().has(node.id) ? " open" : ""}>
      <summary class="editor-disclosure-summary ${section ? "section-disclosure-summary" : ""}" aria-description="${node.type === "bullet" ? "Drag to reorder within this job, or hold then drag on touch. Shift plus Up or Down moves this bullet. To move it to another job, use its Actions menu." : "Drag to move, or hold then drag on touch. Shift plus Up or Down moves this item. The Actions menu offers more destinations."}">
        <strong${section ? ` title="${escapeHtml(label)}"` : ""}>${node.type === "bullet" ? `<span class="bullet-heading-label">Bullet ${bulletIndex + 1}</span><span class="bullet-heading-preview">${escapeHtml(label)}</span>` : escapeHtml(label)}${section ? sectionCountMarkup(node.id) : ""}</strong>
        <span class="disclosure-chevron" aria-hidden="true"></span>
      </summary>
      <div class="editor-disclosure-content">${content}</div>
    </details>
    ${section ? `<span class="section-name-field" hidden><input class="section-title-input" type="text" aria-label="Section title" data-node-id="${escapeHtml(node.id)}" data-field="title" data-surface="editor" value="${escapeHtml(node.title)}" /></span>` : ""}
    ${itemActions(node, { allowHide: node.type !== "bullet" })}
    ${quickActions}
    ${notice}
  </article>`;
}

function bulletEditor(bullet, parentType) {
  const level = parentType === "transaction"
    ? `<label class="level-control"><span>Level</span><select data-action="bullet-level" data-node-id="${escapeHtml(bullet.id)}"><option value="0"${bullet.level === 0 ? " selected" : ""}>Main</option><option value="1"${bullet.level === 1 ? " selected" : ""}>Sub-bullet</option></select></label>`
    : "";
  const id = escapeHtml(bullet.id), target = escapeHtml(editorNodeLabel(bullet));
  const glyph = path => `<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${path}</svg>`;
  const quickActions = `<div class="bullet-quick-actions" role="group" aria-label="Bullet actions">
    ${[
      ["edit-bullet", "Edit bullet", '<path d="m16 3 5 5-12 12H4v-5L16 3Zm-2 2 5 5"/>'],
      ["copy-bullet", "Copy bullet"],
      ["toggle-hidden"],
      ...bootstrap.ai.configured ? [["ai-target", "Rewrite with AI"]] : [],
    ].map(([action, label, path]) => action === "toggle-hidden" ? itemVisibility(bullet) : `<button type="button" class="quiet icon-button${action === "ai-target" ? " bullet-quick-ai" : ""}" data-action="${action}" data-node-id="${id}" aria-label="${label}: ${target}" title="${label}">${action === "copy-bullet" ? '<img class="figma-icon" src="assets/figma/bullet-copy.svg" width="18" height="18" alt="" aria-hidden="true" />' : action === "ai-target" ? '<span class="workspace-coach-icon" aria-hidden="true"></span>' : glyph(path)}${action === "ai-target" ? '<span>Rewrite with AI</span>' : ""}</button>`).join("")}
  </div>`;
  return editorDisclosure(bullet, `
    ${renderBulletEditor(bullet, { scope: store.current().id, defaultAlign: activeDesign?.format.bulletAlign || "left", ai: !!bootstrap?.ai?.configured })}
    ${level}
  `, { className: "bullet-editor", label: editorNodeLabel(bullet), quickActions });
}

function addBulletControls(entry) {
  const id = escapeHtml(entry.id);
  return `<div class="add-bullet-controls" role="group" aria-label="Add content to ${escapeHtml(editorNodeLabel(entry))}">
    <button type="button" class="secondary compact" data-action="add-bullet" data-node-id="${id}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>Add bullet</button>
    ${bootstrap.ai.configured ? `<button type="button" class="quiet compact" data-action="write-bullets" data-node-id="${id}"><span class="workspace-coach-icon" aria-hidden="true"></span>Write with AI</button>` : ""}
    ${entry.type === "experience" ? `<button type="button" class="quiet compact" data-action="add-transaction" data-node-id="${id}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 3v14h5M4 8h5M12 8h8M12 17h8"/></svg>Add transaction experience</button>` : ""}
  </div>`;
}

function experienceEditor(entry) {
  if (entry.type === "transaction") {
    return editorDisclosure(entry, `
      ${fieldControl(entry, "title", "Transaction heading")}
      <div class="bullet-list">${entry.bullets.map((bullet) => bulletEditor(bullet, entry.type)).join("")}</div>
      ${addBulletControls(entry)}
    `, { className: "entry-editor transaction-editor" });
  }
  return editorDisclosure(entry, `
    <div class="field-grid two">${fieldControl(entry, "organization", "Organization")}${fieldControl(entry, "location", "Location")}${fieldControl(entry, "role", "Role")}${fieldControl(entry, "date", "Date")}</div>
    <div class="bullet-list">${entry.bullets.map((bullet) => bullet.type === "transaction" ? experienceEditor(bullet) : bulletEditor(bullet, entry.type)).join("")}</div>
    ${addBulletControls(entry)}
  `, { label: entry.organization || "New experience" });
}

function educationEditor(entry) {
  return editorDisclosure(entry, `
    <div class="field-grid two">${fieldControl(entry, "organization", "School")}${fieldControl(entry, "location", "Location")}${fieldControl(entry, "degree", "Degree")}${fieldControl(entry, "date", "Graduation")}${fieldControl(entry, "gpa", "GPA")}</div>
    <div class="detail-list">${entry.details.map(labeledEditor).join("")}</div>
    <button type="button" class="secondary compact" data-action="add-detail" data-node-id="${escapeHtml(entry.id)}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>Add detail</button>
  `, { label: entry.organization || "New education entry" });
}

function labeledEditor(entry) {
  return editorDisclosure(entry, `
    <div class="field-grid two">${fieldControl(entry, "label", "Label", { placeholder: entry.type === "labeled" ? "New label" : "Detail label" })}${fieldControl(entry, "value", "Description", { multiline: true })}</div>
  `, { className: "detail-editor", label: entry.label || entry.value || (entry.type === "labeled" ? "New label" : "New detail") });
}

function personalEditor(entry, index, multiple) {
  return `<article class="entry-editor personal-editor ${entry.hidden ? "is-hidden" : ""}">
    ${multiple ? `<header class="personal-entry-heading"><strong>Contact details ${index + 1}</strong>${itemVisibility(entry)}</header>` : ""}
    <div class="field-grid two">${fieldControl(entry, "name", "Full name", { autocomplete: "name" })}${fieldControl(entry, "email", "Email", { inputType: "email", autocomplete: "email" })}${fieldControl(entry, "phone", "Phone", { inputType: "tel", autocomplete: "tel" })}${fieldControl(entry, "address", "Address", { autocomplete: "street-address" })}${fieldControl(entry, "website", "LinkedIn / website", { placeholder: "Your profile URL" })}${fieldControl(entry, "workPreferences", "Preferences", { placeholder: "Optional" })}</div>
  </article>`;
}

function openNodes() {
  const resumeId = store.current().id;
  if (!openNodesByResume.has(resumeId)) {
    const firstSectionId = store.current().sections[0]?.id;
    openNodesByResume.set(resumeId, new Set(firstSectionId ? [firstSectionId] : []));
  }
  return openNodesByResume.get(resumeId);
}

function sectionEditor(section) {
  const entries = section.entries.map((entry, index) => {
    if (entry.type === "personal") return personalEditor(entry, index, section.entries.length > 1);
    if (entry.type === "education") return educationEditor(entry);
    if (entry.type === "labeled") return labeledEditor(entry);
    return experienceEditor(entry);
  }).join("");
  const addLabel = { experience: "Add experience", education: "Add school", skills: "Add labeled row" }[section.type];
  const writeControls = section.type === "experience" && bootstrap.ai.configured ? `<button type="button" class="quiet compact" data-action="write-section" data-node-id="${escapeHtml(section.id)}" aria-label="Write with AI for ${escapeHtml(section.title || "Untitled section")}"><span class="workspace-coach-icon" aria-hidden="true"></span>Write with AI</button>` : "";
  const addControls = (addLabel ? `<button type="button" class="secondary full" data-action="add-entry" data-node-id="${escapeHtml(section.id)}"><svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><path d="M12 5v14M5 12h14" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/></svg>${addLabel}</button>` : "") + writeControls;
  return editorDisclosure(section, `
      <div class="entries">${entries || `<p class="empty-state">No entries yet.</p>`}</div>
      ${addControls ? `<div class="add-row">${addControls}</div>` : ""}
  `, { className: "section-editor-row", label: section.title || "Untitled section", notice: unreadNotice(section) });
}

// The importer couldn't read this part (source.unread). Paste is the one main way out; AI import
// re-reads this file's text when AI is on and the text is still here; "I've fixed it" clears the flag.
function unreadNotice(section) {
  const part = section.type === "personal" ? "contact" : section.id;
  if (!unreadParts(store.current()).some(item => item.part === part)) return "";
  const ai = bootstrap.ai.configured && activeImportLineage()?.parsedText;
  return `<div class="unread-notice" data-unread-part="${escapeHtml(part)}">
    <p>Couldn’t read this section from your file.</p>
    <div class="unread-actions">
      <button type="button" class="secondary compact" data-unread-action="paste">Paste text instead</button>
      ${ai ? '<button type="button" class="quiet compact" data-unread-action="ai">Try AI import</button>' : ""}
      <button type="button" class="quiet compact" data-unread-action="fixed">I’ve fixed it</button>
    </div>
  </div>`;
}

// An edited part is no longer unread (state.mjs clears it); its notice goes without a re-render.
function syncUnreadNotices() {
  const parts = new Set(unreadParts(store.current()).map(item => item.part));
  $$(".unread-notice", els.editorSections).forEach(notice => { if (!parts.has(notice.dataset.unreadPart)) notice.remove(); });
}

function libraryKind(resume) {
  return resume.kind === "tailored" ? "tailored" : "base";
}

// The list's score badge: the last Resume score each resume showed, kept only while that version is unchanged.
const SCORES_KEY = "wsp-resume-scores:v1";
function readLibraryScores() {
  try {
    const scores = JSON.parse(localStorage.getItem(SCORES_KEY));
    return scores && typeof scores === "object" && !Array.isArray(scores) ? scores : {};
  } catch { return {}; }
}

function rememberLibraryScore(resume, score) {
  const scores = readLibraryScores();
  const saved = scores[resume.id];
  if (saved?.score === score && saved.revision === resume.revision && saved.updatedAt === resume.updatedAt) return;
  const ids = new Set(store.data.resumes.map(item => item.id));
  const next = Object.fromEntries(Object.entries(scores).filter(([id]) => ids.has(id)));
  next[resume.id] = { score, revision: resume.revision, updatedAt: resume.updatedAt };
  try { localStorage.setItem(SCORES_KEY, JSON.stringify(next)); } catch { /* The badge is optional; the list works without it. */ }
}

function libraryScore(resume, scores) {
  const saved = scores[resume.id];
  return Number.isInteger(saved?.score) && saved.revision === resume.revision && saved.updatedAt === resume.updatedAt ? saved.score : null;
}

function libraryDate(value) {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? "Edited recently" : `Edited ${new Intl.DateTimeFormat("en-US", { month: "short", day: "numeric", year: "numeric" }).format(date)}`;
}

function libraryPreview(resume) {
  if (resume.documentRef) return '<span class="resume-library-thumbnail-frame" aria-hidden="true"><span class="docs-library-document">Document preview</span></span>';
  const sections = (resume.sections || []).filter(section => !section.hidden);
  const personal = sections.find(section => section.type === "personal")?.entries?.find(entry => !entry.hidden);
  const text = value => escapeHtml(cleanInline(value));
  const contact = [personal?.address, personal?.phone, personal?.email, personal?.website].map(cleanInline).filter(Boolean).join(" | ");
  const bullets = items => (items || []).filter(item => !item.hidden).map(item => item.type === "transaction"
    ? `<span class="thumbnail-transaction"><strong>${text(item.title)}</strong>${bullets(item.bullets)}</span>`
    : `<span class="thumbnail-bullet${/^[_`\s]+$/.test(item.text || "") ? " thumbnail-guide" : ""}">${text(item.text)}</span>`).join("");
  const body = sections.filter(section => section.type !== "personal").map(section => `<span class="resume-library-thumbnail-section">
    <strong>${text(section.title || "Untitled section")}</strong>
    ${(section.entries || []).filter(entry => !entry.hidden).map(entry => {
      if (entry.type === "experience" || entry.type === "education") return `<span class="thumbnail-entry">
        <span class="thumbnail-row"><span><b>${text(entry.organization)}</b>${entry.location ? ` | ${text(entry.location)}` : ""}</span><span>${text(entry.date)}</span></span>
        <span class="thumbnail-row"><i>${text(entry.role || entry.degree)}</i>${entry.gpa ? `<span>GPA: ${text(entry.gpa)}</span>` : ""}</span>
        ${(entry.details || []).filter(detail => !detail.hidden).map(detail => `<span><b>${text(detail.label)}:</b> ${text(detail.value)}</span>`).join("")}
        ${bullets(entry.bullets)}</span>`;
      if (entry.type === "transaction") return `<span class="thumbnail-transaction"><b>${text(entry.title)}</b>${bullets(entry.bullets)}</span>`;
      return `<span class="thumbnail-entry">${entry.label ? `<b>${text(entry.label)}:</b> ` : ""}${text(entry.value)}</span>`;
    }).join("")}
  </span>`).join("");
  return `<span class="resume-library-thumbnail-frame" aria-hidden="true"><span class="resume-library-thumbnail"><strong class="resume-library-thumbnail-name">${text(personal?.name || resume.title || "Untitled resume")}</strong>${contact ? `<span class="resume-library-thumbnail-contact">${text(contact)}</span>` : ""}${body}</span></span>`;
}

function renderResumeLibrary() {
  if (!els.resumeLibraryGrid) return;
  const groups = { base: [], tailored: [] };
  for (const resume of store.data.resumes) groups[libraryKind(resume)].push(resume);
  els.resumeLibraryCountBase.textContent = String(groups.base.length);
  els.resumeLibraryCountTailored.textContent = String(groups.tailored.length);
  for (const button of [els.resumeLibraryTabBase, els.resumeLibraryTabTailored]) {
    const selected = button.dataset.libraryKind === resumeLibraryTab;
    button.setAttribute("aria-selected", String(selected));
    button.tabIndex = selected ? 0 : -1;
  }
  els.resumeLibraryPanel.setAttribute("aria-labelledby", `resume-library-tab-${resumeLibraryTab}`);
  const query = cleanInline(els.resumeLibrarySearch.value).toLocaleLowerCase();
  const resumes = [...groups[resumeLibraryTab]].sort((a, b) => Number(isExample(a)) - Number(isExample(b)) || Number(b.id === store.data.defaultResumeId) - Number(a.id === store.data.defaultResumeId) || String(b.updatedAt).localeCompare(String(a.updatedAt))).filter((resume) => !query || [resume.title, resume.target?.role, resume.target?.company].some((value) => cleanInline(value).toLocaleLowerCase().includes(query)));
  const label = resumeLibraryTab === "tailored" ? "tailored" : "base";
  els.resumeLibraryResults.textContent = query
    ? `${resumes.length} ${label} resume${resumes.length === 1 ? " matches" : "s match"} “${els.resumeLibrarySearch.value.trim()}”.`
    : `${resumes.length} ${label} resume${resumes.length === 1 ? "" : "s"}.`;
  const scores = readLibraryScores();
  els.resumeLibraryGrid.innerHTML = resumes.length ? resumes.map((resume) => {
    const active = resume.id === store.data.activeResumeId;
    const id = escapeHtml(resume.id);
    const title = escapeHtml(resume.title || "Untitled resume");
    const example = isExample(resume);
    const isDefault = !example && resume.id === store.data.defaultResumeId;
    const score = libraryScore(resume, scores);
    return `<article class="resume-library-card${active ? " is-current" : ""}">
      <button type="button" class="resume-library-card-open" data-library-open="${id}" title="${title}" aria-label="${escapeHtml(`${example ? "Open example resume" : active ? "Continue editing" : "Open resume"}: ${resume.title || "Untitled resume"}${score === null ? "" : `. Resume score ${score} of 100`}`)}"${active ? ' aria-current="page"' : ""}>
        ${libraryPreview(resume)}
        ${isDefault ? '<span class="library-default"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m12 3 3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1z"/></svg>Default</span>' : ""}
        ${score === null ? "" : `<span class="library-score" data-band="${score >= 80 ? "nailed" : score >= 60 ? "almost" : "shaky"}" aria-hidden="true">${score}</span>`}
        <span class="resume-library-card-copy">
          <strong>${title}</strong>
          ${resume.target?.role || resume.target?.company ? `<span class="library-target">${escapeHtml([resume.target.role, resume.target.company].filter(Boolean).join(" · "))}</span>` : ""}
          <span class="library-card-meta">${example ? '<span class="library-example">Example</span>' : `<span class="library-edited">${escapeHtml(libraryDate(resume.updatedAt))}</span>`}</span>
        </span>
      </button>
      <div class="library-card-actions" role="group" aria-label="Actions for ${title}">
        ${bootstrap.ai.configured || resume.documentRef ? `<button type="button" class="quiet library-card-tailor" data-library-action="tailor" data-resume-id="${id}" aria-label="Tailor ${title} for a job"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m4 20 11-11 4 4L8 24M15 3v4m-2-2h4M6 5v4M4 7h4m13 10v4m-2-2h4" transform="translate(0 -2)"/></svg><span>Tailor for job</span></button>` : ""}
        <button type="button" class="quiet" data-library-action="copy" data-resume-id="${id}" aria-label="Duplicate ${title}"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="8" y="8" width="12" height="13" rx="2"/><path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h3"/></svg><span>Duplicate</span></button>
        <button type="button" class="quiet library-card-preview" data-library-action="preview" data-resume-id="${id}" aria-label="Preview ${title}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/></svg><span>Preview</span></button>
        <button type="button" class="quiet icon-button library-card-more" data-action="item-options" popovertarget="library-actions-${id}" aria-label="More actions for ${title}" title="More actions"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="5" cy="12" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/></svg></button>
        <div id="library-actions-${id}" class="item-action-menu library-action-menu" popover role="group" aria-label="More actions for ${title}">
          ${example ? "" : `<button type="button" class="quiet" data-library-action="default" data-resume-id="${id}"${isDefault ? " disabled" : ""}><strong><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m12 3 3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1z"/></svg>${isDefault ? "Default resume" : "Set as default"}</strong></button>`}
          <div class="library-action-delete"><button type="button" class="quiet" data-library-action="delete" data-resume-id="${id}"${store.data.resumes.length === 1 ? " disabled" : ""}><strong><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6M14 11v6"/></svg>Delete resume</strong>${store.data.resumes.length === 1 ? '<span>Keep at least one resume in your library.</span>' : ""}</button></div>
        </div>
      </div>
    </article>`;
  }).join("") : `<div class="resume-library-empty"><strong>${query ? "No matching resumes" : `No ${label} resumes yet`}</strong><p>${query ? "Try a different title, role, or company, or clear your search." : resumeLibraryTab === "tailored" ? "Open a base resume, then choose Tailor for job from resume actions." : "Paste or upload your resume above, or start a new one."}</p><div class="resume-library-empty-actions">${query ? '<button type="button" class="secondary" data-library-clear>Clear search</button>' : resumeLibraryTab === "tailored" ? '<button type="button" class="secondary" data-library-kind="base">View base resumes</button>' : '<button type="button" class="secondary" data-library-new>New resume</button>'}</div></div>`;
  libraryThumbnailObserver?.disconnect();
  libraryThumbnailObserver = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      const card = entry.target, id = card.dataset.libraryOpen;
      libraryThumbnailObserver.unobserve(card);
      const reference = JSON.stringify(store.data.resumes.find(item => item.id === id)?.documentRef);
      void docsWorkspace.thumbnail(id).then(thumbnail => {
        if (!thumbnail || !card.isConnected || reference !== JSON.stringify(store.data.resumes.find(item => item.id === id)?.documentRef)) return;
        const image = new Image();
        image.className = "docs-library-thumbnail"; image.alt = "";
        image.width = thumbnail.width; image.height = thumbnail.height; image.src = thumbnail.src;
        card.querySelector(".resume-library-thumbnail-frame").replaceChildren(image);
      }).catch(() => {
        if (card.isConnected) card.querySelector(".docs-library-document")?.replaceChildren("Open preview");
      });
    }
  }, { root: els.resumeLibraryPanel });
  for (const card of $$("[data-library-open]", els.resumeLibraryGrid)) {
    if (card.querySelector(".docs-library-document")) libraryThumbnailObserver.observe(card);
  }
}

function openResumeLibrary() {
  if (els.resumeLibraryDialog.open) return;
  setHeaderToolsOpen(false);
  resumeLibraryTab = libraryKind(store.current());
  els.resumeLibrarySearch.value = "";
  setStatus(els.resumeLibraryState, "", "idle");
  renderResumeLibrary();
  resumeLibraryReturnFocus = els.resumePicker;
  els.resumePicker.setAttribute("aria-expanded", "true");
  els.resumeLibraryDialog.showModal();
  showCoachStorageError();
  $("#resume-library-title").focus({ preventScroll: true });
}

async function openLibraryResume(resumeId) {
  if (!store.data.resumes.some(resume => resume.id === resumeId)) { toast("That resume is no longer in the library.", "warn"); return; }
  try {
    await docsWorkspace.navigate(() => {
      // Library arrival is an overview; explicit section/edit actions expand it later.
      openNodesByResume.set(resumeId, new Set());
      if (resumeId !== store.data.activeResumeId) { store.activate(resumeId); refreshActiveResume(); }
      else renderEditor();
    });
  } catch (error) { docsWorkspace.reportError(error); return; }
  selectTab("content");
  resumeLibraryReturnFocus = els.editorSections;
  els.resumeLibraryDialog.close();
}

async function openNewResumeDialog({ importOnly = false, returnFocus = null } = {}) {
  try { await docsWorkspace?.flush(); } catch (error) { docsWorkspace.reportError(error); return; }
  if (els.newDialog.open) return;
  setHeaderToolsOpen(false);
  const activeResumeId = store.data.activeResumeId;
  const fromLibrary = els.resumeLibraryDialog.open;
  const invoker = fromLibrary && importOnly ? els.resumeLibraryDropzone : els.resumeLibraryNew;
  // Import opens the same dialog without the blank option; pasted text survives closing until a resume is created.
  els.newDialog.dataset.mode = importOnly ? "import" : "new";
  $("#new-dialog-title").textContent = importOnly ? "Paste or upload a resume" : "New resume";
  $("#new-resume-name").maxLength = bootstrap.limits.maxFieldChars;
  newResumeFile = null;
  delete $("#new-resume-composer").dataset.dragActive;
  syncNewResumeSource();
  setStatus(els.importState, "", "idle");
  els.newDialog.showModal();
  els.newDialog.addEventListener("close", () => {
    pasteImportController?.abort();
    if (els.standardizeDialog.open) {
      if (fromLibrary) els.standardizeDialog.addEventListener("close", () => {
        if (els.resumeLibraryDialog.open) invoker.focus({ preventScroll: true });
      }, { once: true });
      return;
    }
    if (store.data.activeResumeId === activeResumeId) {
      (fromLibrary ? invoker : returnFocus || els.toggleHeaderTools).focus({ preventScroll: true });
      return;
    }
    resumeLibraryReturnFocus = null;
    els.resumeLibraryDialog.close();
    selectTab("content");
    if (responsiveWorkspace()) selectWorkspaceMode("editor");
    els.editorSections.focus({ preventScroll: true });
  }, { once: true });
}

function newResumeLabel() {
  return newResumeFile || els.pasteResume.value.trim() || els.newDialog.dataset.mode === "import" ? "Create resume" : "Create blank resume";
}

function syncNewResumeSource() {
  for (const element of [els.pasteResume, $(".new-resume-paste-label"), $("#paste-resume-help")]) element.hidden = Boolean(newResumeFile);
  $("#new-resume-attachment").hidden = !newResumeFile;
  $("#new-resume-filename").textContent = newResumeFile?.name || "";
  $("span", els.importUpload).textContent = newResumeFile ? "Replace file" : "Upload PDF or DOCX";
  const length = els.pasteResume.value.length, over = length > PASTE_LIMIT;
  const count = $("#paste-resume-count");
  count.textContent = over ? `${length.toLocaleString()} / ${PASTE_LIMIT.toLocaleString()} characters. Shorten it to continue.` : `${length.toLocaleString()} / ${PASTE_LIMIT.toLocaleString()} characters`;
  count.dataset.state = over ? "error" : "idle";
  els.pasteResume.setAttribute("aria-invalid", String(over));
  if (!pasteImportController) els.newBlank.textContent = newResumeLabel();
  setStatus(els.importState, "", "idle");
}

function stageNewResumeFile(file) {
  if (!file || pasteImportController) return;
  const problem = resumeFileProblem(file);
  if (problem) { setStatus(els.importState, problem, "error"); return; }
  newResumeFile = file;
  syncNewResumeSource();
}

async function duplicateInLibrary(resumeId) {
  if (resumeDuplicationPending || $(`[data-library-action="copy"][data-resume-id="${selectorValue(resumeId)}"][data-copied]`)) return;
  resumeDuplicationPending = true;
  const invoker = document.activeElement;
  let remember = false;
  try {
    const source = store.data.resumes.find(resume => resume.id === resumeId);
    if (!source) throw new Error("That resume is no longer in the library.");
    if (store.data.resumes.length >= bootstrap.limits.maxResumes) throw new Error("The resume library is full. Remove a resume before creating another copy.");
    let skip = false;
    try { skip = localStorage.getItem(SKIP_RESUME_DUPLICATE_KEY) === "true"; } catch { /* Keep confirmation when preferences are unavailable. */ }
    if (!skip) {
      const dialog = $("#duplicate-resume-dialog");
      $("#skip-resume-duplicate").checked = false;
      dialog.returnValue = "cancel";
      const closed = new Promise(resolve => dialog.addEventListener("close", resolve, { once: true }));
      dialog.showModal();
      await closed;
      if (dialog.returnValue !== "duplicate") return;
      remember = $("#skip-resume-duplicate").checked;
    }
    if (bulletEditors && !await bulletEditors.flush({ wait: true })) throw new Error("Finish the current bullet edit before duplicating the resume.");
    await docsWorkspace?.flush();
    // Persist current drafts first; an unavailable library must not create repeated unsaved copies.
    await store.saveNow();
    if (!store.data.resumes.some(resume => resume.id === resumeId)) throw new Error("That resume is no longer in the library.");
    for (const button of $$('[data-library-action="copy"]')) button.disabled = true;
    setStatus(els.resumeLibraryState, "Duplicating resume…", "saving");
    const copy = await docsWorkspace?.duplicate(resumeId) || store.cloneCurrent({ sourceResumeId: resumeId, activate: false });
    await store.saveNow();
    storageError = null;
    setStatus(els.saveState, "Saved", "ok");
    renderStorageState();
    let preferenceSaved = true;
    if (remember) {
      try { localStorage.setItem(SKIP_RESUME_DUPLICATE_KEY, "true"); } catch { preferenceSaved = false; }
    }
    if (!els.resumeLibraryDialog.open) openResumeLibrary();
    resumeLibraryTab = libraryKind(source);
    els.resumeLibrarySearch.value = "";
    renderResumeLibrary();
    const button = $(`[data-library-action="copy"][data-resume-id="${selectorValue(resumeId)}"]`);
    if (button) {
      const markup = button.innerHTML, label = button.getAttribute("aria-label");
      button.dataset.copied = "true";
      button.innerHTML = '<img class="figma-icon" src="assets/figma/bullet-copied.svg" width="18" height="18" alt="" aria-hidden="true" /><span>Duplicate</span>';
      button.setAttribute("aria-label", "Resume duplicated");
      button.setAttribute("aria-disabled", "true");
      button.focus({ preventScroll: true });
      button.scrollIntoView({ block: "nearest" });
      setTimeout(() => {
        if (!button.isConnected) return;
        delete button.dataset.copied; button.innerHTML = markup;
        button.setAttribute("aria-label", label); button.removeAttribute("aria-disabled");
      }, 1600);
    }
    setStatus(els.resumeLibraryState, preferenceSaved ? `“${copy.title}” saved. Open it when you’re ready.` : "Copy saved. Your confirmation preference could not be saved; you’ll be asked next time.", preferenceSaved ? "ok" : "warn");
  } catch (error) {
    if (store.dirty) storageFailure(error);
    setStatus(els.resumeLibraryState, error.message, "error");
    toast(error.message, "error");
  } finally {
    resumeDuplicationPending = false;
    for (const button of $$('[data-library-action="copy"]:not([data-copied])')) button.disabled = false;
    if (!$("[data-library-action='copy'][data-copied]") && invoker?.isConnected) invoker.focus({ preventScroll: true });
  }
}

function sizeLibraryPreview() {
  const dialog = $("#library-preview-dialog");
  if (!dialog.open) return;
  const paper = $("#library-preview-paper"), stage = $("#library-preview-stage");
  const actualSize = $("#library-preview-zoom").getAttribute("aria-pressed") === "true";
  paper.style.zoom = "1";
  if (!actualSize) {
    const style = getComputedStyle(stage);
    const width = stage.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
    paper.style.zoom = String(Math.max(.1, width / paper.offsetWidth));
  }
  markFullLines(paper);
}

function openLibraryPreview(resume, invoker) {
  if (resume.documentRef) { docsWorkspace.previewResume(resume.id).catch(error => toast(error.message, "error")); return; }
  const dialog = $("#library-preview-dialog"), paper = $("#library-preview-paper");
  const presentation = resumePresentation(resume);
  const design = applyTemplateContract(presentation, paper);
  paper.className = `paper resume-quick-view-paper preset-${presentation.preset}`;
  paper.dataset.headingCase = design.format.headingCase;
  paper.dataset.headingLine = design.format.headingLine;
  paper.style.setProperty("--resume-accent", design.format.accentColor);
  paper.innerHTML = resumePreviewMarkup(resume, { ...design, readOnly: true });
  for (const block of $$(".preview-module", paper)) {
    block.classList.remove("preview-module");
    for (const attribute of [...block.attributes]) if (attribute.name.startsWith("data-") || ["tabindex", "aria-label"].includes(attribute.name)) block.removeAttribute(attribute.name);
  }
  for (const link of $$("a", paper)) { link.removeAttribute("href"); link.removeAttribute("target"); }
  $("#library-preview-document-title").textContent = resume.title || "Untitled resume";
  $("#library-preview-document-title").title = resume.title || "Untitled resume";
  setStatus($("#library-preview-state"), "");
  $("#library-preview-zoom").setAttribute("aria-pressed", "false");
  $("#library-preview-zoom span").textContent = "Actual size";
  $("#library-preview-zoom").setAttribute("aria-label", "Preview at actual size");
  $("#library-preview-zoom").title = "Preview at actual size";
  dialog.dataset.resumeId = resume.id;
  libraryPreviewReturnFocus = invoker;
  dialog.showModal();
  $("#library-preview-stage").scrollTo(0, 0);
  $("#library-preview-close").focus({ preventScroll: true });
  sizeLibraryPreview();
  document.fonts.ready.then(sizeLibraryPreview);
}

async function downloadLibraryPreview(format) {
  if (libraryPreviewExportController || !["pdf", "docx"].includes(format)) return;
  const dialog = $("#library-preview-dialog"), status = $("#library-preview-state");
  const source = store.data.resumes.find(resume => resume.id === dialog.dataset.resumeId);
  if (!dialog.open || !source) return;
  const resume = deepClone(source), snapshot = JSON.stringify(resume);
  const controller = new AbortController();
  libraryPreviewExportController = controller;
  const timeout = setTimeout(() => controller.abort(new Error("The download took too long. Please try again.")), 60000);
  const current = () => dialog.open && !controller.signal.aborted && libraryPreviewExportController === controller
    && dialog.dataset.resumeId === resume.id && JSON.stringify(store.data.resumes.find(item => item.id === resume.id)) === snapshot;
  const downloadMenu = $("#library-preview-download-menu");
  const restoreFocus = downloadMenu.contains(document.activeElement);
  downloadMenu.hidePopover();
  if (restoreFocus) $("#library-preview-zoom").focus({ preventScroll: true });
  $("#library-preview-download").disabled = true;
  $("#library-preview-download-label").textContent = "Preparing…";
  setStatus(status, "");
  try {
    if (store.recovery || store.conflict || storageError || (resume.id === store.current().id && rejectedDrafts.size)) {
      throw new Error("Resolve unsaved changes before downloading this resume.");
    }
    const lineageKey = importLineageKey(resume);
    if (lineageKey) {
      const sourceText = importLineages.get(lineageKey)?.parsedText || "";
      const { audit } = await api("/api/audit", { resume, ...(sourceText ? { sourceText } : {}) }, { signal: controller.signal });
      if (auditFindings(audit).some(item => item.ruleId === "unclassified-source-content")) throw new Error("Some imported text is missing. Open this resume to review it before downloading.");
      if (audit?.pageFit?.status !== "verified" || !/^[0-9a-f]{64}$/i.test(audit?.pageFit?.candidateHash || "")) throw new Error(audit?.pageFit?.message || "Open this resume to resolve its page layout before downloading.");
    }
    if (!current()) throw new Error("The resume changed. Close this preview and open it again before downloading.");
    const response = await fetch(`/api/${format}`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ resume }), signal: controller.signal });
    if (!response.ok) {
      const payload = await response.json().catch(() => ({}));
      throw new Error(payload.error?.message || "The download couldn't finish. Please try again.");
    }
    const blob = await response.blob();
    if (!current()) throw new Error("The resume changed. Close this preview and open it again before downloading.");
    const name = resume.title.replace(/[^A-Za-z0-9]+/g, "-").replace(/^-|-$/g, "").toLowerCase() || "resume";
    downloadBlob(blob, `${name}.${format}`);
    setStatus(status, `${format.toUpperCase()} prepared. Check your browser’s downloads for the file.`, "ok");
  } catch (error) {
    if (dialog.open && libraryPreviewExportController === controller) setStatus(status, controller.signal.reason?.message || error.message, "error");
  } finally {
    clearTimeout(timeout);
    if (libraryPreviewExportController === controller) {
      libraryPreviewExportController = null;
      $("#library-preview-download").disabled = false;
      $("#library-preview-download-label").textContent = "Download";
      if (dialog.open && restoreFocus && document.activeElement === $("#library-preview-zoom")) {
        $("#library-preview-download").focus({ preventScroll: true });
      }
    }
  }
}

function selectResumeLibraryTab(kind, { focus = false } = {}) {
  resumeLibraryTab = kind === "tailored" ? "tailored" : "base";
  renderResumeLibrary();
  if (focus) els[resumeLibraryTab === "base" ? "resumeLibraryTabBase" : "resumeLibraryTabTailored"].focus();
}

function clearResumeLibraryDrag() {
  els.resumeLibraryDialog.removeAttribute("data-drag-active");
}

function returnToResumeLibrary() {
  if (standardizationSession?.opened) {
    selectTab("content");
    els.editorSections.focus({ preventScroll: true });
  } else openResumeLibrary();
}

async function standardizeFromResumeLibrary(files, { title = "" } = {}) {
  clearResumeLibraryDrag();
  if (!files?.length) return;
  if (files.length !== 1) {
    resetStandardizationDialog();
    setStatus(els.resumeLibraryState, "Choose one PDF or DOCX at a time. No files were imported.", "error");
    els.resumeLibraryDropzone.focus({ preventScroll: true });
    return;
  }
  const file = files[0];
  resumeLibraryReturnFocus = null;
  els.resumeLibraryDialog.close();
  openStandardizationDialog();
  els.standardizeDialog.addEventListener("close", returnToResumeLibrary, { once: true });
  await standardizeResumeFile(file, { title });
}

function renderHeader() {
  const current = store.current();
  $("[data-resume-picker-title]", els.resumePicker).textContent = current.title;
  els.resumePicker.setAttribute("aria-label", `Back to resumes. Current resume: ${current.title}`);
  els.resumeTitle.value = current.title;
  els.targetRole.value = current.target.role || "";
  els.targetCompany.value = current.target.company || "";
  els.jobText.value = current.target.jobText || "";
  els.undo.disabled = !store.undoStack.length;
  els.redo.disabled = !store.redoStack.length;
  els.deleteResume.disabled = store.data.resumes.length === 1;
  retainFieldDrafts();
  if (els.resumeLibraryDialog.open) renderResumeLibrary();
}

function resumePresentation(resume = store.current()) {
  const preset = RESUME_TEMPLATES.has(resume.presentation?.preset) ? resume.presentation.preset : "classic";
  const accent = RESUME_ACCENTS.has(resume.presentation?.accent) ? resume.presentation.accent : "ink";
  return { preset, accent, format: resume.presentation?.format || {} };
}

function applyTemplateContract(presentation, root = document.documentElement) {
  const type = bootstrap.template.typography;
  const design = resolveDesign(bootstrap.template, presentation);
  const { roles, spacing, page, format } = design;
  const family = format.font === "garamond" ? type.browserFamily : `Resume ${format.font}`;
  const properties = {
    "--document-font": `"${family}", ${type.fallback}`,
    "--paper-width": `${page.widthIn}in`,
    "--paper-height": `${page.heightIn}in`,
    "--paper-pad-top": `${page.marginTopIn}in`,
    "--paper-pad-bottom": `${page.marginBottomIn}in`,
    "--paper-pad-left": `${page.marginLeftIn}in`,
    "--paper-pad-right": `${page.marginRightIn}in`,
    "--resume-header-align": format.headerAlign,
    "--resume-link-color": format.linkColor || "#303030",
    "--resume-name-case": { upper: "uppercase", lower: "lowercase", capitalize: "capitalize", original: "none" }[format.nameCase],
    "--resume-bullet-align": format.bulletAlign,
    "--resume-detail-gap": `${spacing.detailGapPt}pt`,
    "--resume-role-weight": roles.role.bold ? "700" : "400",
    "--resume-role-decoration": [roles.role.underline && "underline", roles.role.strike && "line-through"].filter(Boolean).join(" ") || "none",
    "--resume-contact-spacing": `${format.contactSpacing}pt`,
    "--resume-contact-symbol-font": format.delimiter === "floral" ? '"Zapf Dingbats"' : format.delimiter === "diamond" ? '"Apple Symbols"' : "inherit",
    "--resume-name-size": `${roles.name.sizePt}pt`,
    "--resume-name-leading": `${roles.name.lineHeightPt}pt`,
    "--resume-name-weight": roles.name.bold ? "700" : "400",
    "--resume-body-size": `${roles.detail.sizePt}pt`,
    "--resume-body-leading": `${roles.detail.lineHeightPt}pt`,
    "--resume-contact-size": `${roles.contact.sizePt}pt`,
    "--resume-contact-leading": `${roles.contact.lineHeightPt}pt`,
    "--resume-section-size": `${roles.sectionHeading.sizePt}pt`,
    "--resume-section-leading": `${roles.sectionHeading.lineHeightPt}pt`,
    "--resume-section-weight": roles.sectionHeading.bold ? "700" : "400",
    "--resume-organization-size": `${roles.organization.sizePt}pt`,
    "--resume-organization-leading": `${roles.organization.lineHeightPt}pt`,
    "--resume-role-size": `${roles.role.sizePt}pt`,
    "--resume-role-leading": `${roles.role.lineHeightPt}pt`,
    "--resume-role-style": roles.role.italic ? "italic" : "normal",
    "--resume-bullet-size": `${roles.bullet.sizePt}pt`,
    "--resume-bullet-leading": `${roles.bullet.lineHeightPt}pt`,
    "--resume-labeled-size": `${roles.labeledRow.sizePt}pt`,
    "--resume-labeled-leading": `${roles.labeledRow.lineHeightPt}pt`,
    "--resume-section-before": `${spacing.sectionBeforePt}pt`,
    "--resume-section-after": `${spacing.sectionAfterPt}pt`,
    "--resume-entry-before": `${spacing.entryBeforePt}pt`,
    "--resume-role-to-bullets": `${spacing.roleToBulletsPt}pt`,
    "--resume-bullet-to-bullet": `${spacing.bulletToBulletPt}pt`,
    "--resume-contact-before": `${spacing.contactBeforePt}pt`,
    "--resume-transaction-before": `${spacing.transactionBeforePt}pt`,
    "--resume-bullet-inset": `${spacing.bulletInsetPt}pt`,
    "--resume-sub-bullet-inset": `${spacing.subBulletInsetPt}pt`,
  };
  for (const [name, value] of Object.entries(properties)) root.style.setProperty(name, value);
  return design;
}

function designDisplayValue(key, value) {
  return DESIGN_FIELDS[key].group.includes("Spacing") || DESIGN_FIELDS[key].group === "Horizontal spacing"
    ? Number((Number(value) / 72).toFixed(4)) : value;
}

function updateDesignRange(range, value) {
  range.value = value;
  const key = range.dataset.designRange, field = DESIGN_FIELDS[key];
  range.setAttribute("aria-valuetext", `${designDisplayValue(key, value)} ${designDisplayValue(key, 72) === 1 ? "in" : field.unit}`.trim());
  range.style.setProperty("--range-progress", `${100 * (Number(range.value) - Number(range.min)) / (Number(range.max) - Number(range.min))}%`);
}

function applyResumePresentation() {
  if (!els.preview) return;
  const { preset, accent } = resumePresentation();
  activeDesign = applyTemplateContract(resumePresentation());
  for (const value of RESUME_TEMPLATES) els.preview.classList.remove(`preset-${value}`);
  for (const value of RESUME_ACCENTS) els.preview.classList.remove(`accent-${value}`);
  els.preview.classList.add(`preset-${preset}`, `accent-${accent}`);
  els.preview.dataset.preset = preset;
  els.preview.dataset.accent = accent;
  els.preview.dataset.resumeTemplate = preset;
  els.preview.dataset.resumeAccent = accent;
  els.preview.dataset.headingCase = activeDesign.format.headingCase;
  els.preview.dataset.headingLine = activeDesign.format.headingLine;
  els.preview.style.setProperty("--resume-accent", activeDesign.format.accentColor);
  for (const input of $$("[data-design-field]")) {
    const field = input.dataset.designField;
    input.setCustomValidity("");
    if (input.type === "checkbox") input.checked = activeDesign.format[field] === "on";
    else input.value = designDisplayValue(field, resumePresentation().format[field] ?? (field === "headerAlign" ? "auto" : activeDesign.format[field]));
  }
  // The score charges two-digit years; say so where the style is chosen.
  const dateHelp = $("#help-dateStyle");
  if (dateHelp) dateHelp.hidden = $("#design-dateStyle")?.value !== "shortYear";
  for (const range of $$("[data-design-range]")) updateDesignRange(range, activeDesign.format[range.dataset.designRange]);
  for (const button of $$("[data-design-value]")) button.setAttribute("aria-pressed", String(activeDesign.format[button.dataset.designKey] === button.dataset.designValue));
  for (const button of $$("[data-design-toggle]")) button.setAttribute("aria-pressed", String(Boolean(activeDesign.format[button.dataset.designToggle])));
  $("[data-role-normal]")?.setAttribute("aria-pressed", String(!["roleBold", "roleItalic", "roleUnderline", "roleStrike"].some(key => activeDesign.format[key])));
  for (const button of $$("[data-design-color]")) button.setAttribute("aria-pressed", String(activeDesign.format[button.dataset.designKey]?.toLowerCase() === button.dataset.designColor));
  for (const button of $$("[data-template-choice]")) button.setAttribute("aria-pressed", String(preset === button.dataset.templateChoice));
  $("#design-template-name").textContent = TEMPLATE_CHOICES.find(([id]) => id === preset)?.[1] || "Wall Street Prep";
  if (!$("#template-gallery").hidden) renderTemplateGallery();
}

function renderDesignControls() {
  const labels = { paper: "Paper", fontSize: "Font size", marginX: "Side margins", marginY: "Top & bottom", accentColor: "Accent color", linkColor: "Link color", nameCase: "Name case", delimiter: "Contact separator", dateStyle: "Date format", sectionGap: "Between sections", contactGap: "Name to contact details", sectionAfter: "Section title to content", entryGap: "Between entries", detailGap: "Between details", roleGap: "Role to bullet points", bulletGap: "Between bullet points", contactSpacing: "Between contact details" };
  const colors = [["#303030", "Ink"], ["#0b8ecc", "Blue"], ["#203766", "Navy"], ["#22384e", "Slate"], ["#7c3aed", "Purple"], ["#27c9bf", "Teal"], ["#22b783", "Green"], ["#f5a623", "Amber"], ["#ff501a", "Orange"], ["#ff5661", "Coral"], ["#f9394b", "Red"]];
  const groups = [
    ["Typography", ["paper", "font", "fontSize", "lineHeight", "marginX", "marginY", "accentColor", "linkColor", "nameCase", "delimiter", "bulletStyle", "dateStyle"]],
    ["Vertical spacing", ["sectionGap", "contactGap", "sectionAfter", "entryGap", "detailGap", "roleGap", "bulletGap"]],
    ["Horizontal spacing", ["contactSpacing", "bulletIndent", "subBulletIndent"]],
    ["Personal information", ["groupWorkPreferences"]],
    ["Work experience", ["experienceGrouping", "roleStyle"]],
    ["Education", ["educationCurrentDate"]],
    ["More typography", ["nameSize", "contactSize", "sectionSize", "headerAlign", "headingCase", "headingLine", "bulletAlign"]],
  ];
  const descriptions = {
    sectionGap: "Space before each section heading.", contactGap: "Space below your name.",
    sectionAfter: "Space below a section heading.", entryGap: "Space between activities or positions.",
    detailGap: "Space between education or skills details.", roleGap: "Space below a position title.",
    bulletGap: "Space between bullet points.", contactSpacing: "Extra space on each side of a header separator.",
  };
  const fieldMarkup = key => {
    const field = DESIGN_FIELDS[key];
    if (!field) return "";
    const label = labels[key] || field.label;
    const options = field.options && Object.entries(field.options).filter(([id]) => (key !== "font" || bootstrap.fonts.includes(id)) && (key !== "delimiter" || !bootstrap.contactDelimiters || bootstrap.contactDelimiters.includes(id)));
    if (["groupWorkPreferences", "educationCurrentDate"].includes(key)) return `<label class="design-toggle" for="design-${key}"><span>${label}<small class="visually-hidden">${key === "groupWorkPreferences" ? "Show work preferences on their own header line. Add them under Resume → Personal information." : "Display the current month for ongoing education. Your saved dates stay unchanged."}</small></span><input type="checkbox" role="switch" id="design-${key}" data-design-field="${key}"></label>`;
    if (key === "experienceGrouping") return `<fieldset class="design-choice-field"><legend>${label}</legend><div class="design-grouping-options">${options.map(([value, text]) => `<button type="button" data-design-key="${key}" data-design-value="${value}" aria-pressed="false"><strong>${text}</strong><span class="grouping-example" aria-hidden="true">${value === "organization" ? '<b>Organization</b><span>Position <i>Dates</i></span><span>Another position <i>Dates</i></span>' : '<b>Organization <i>Dates</i></b><span>Position</span><b>Organization <i>Dates</i></b><span>Another position</span>'}</span><small class="visually-hidden">${value === "organization" ? "Combine positions under one employer." : "Show each position with its employer."}</small></button>`).join("")}</div></fieldset>`;
    if (key === "roleStyle") return `<fieldset class="design-choice-field"><legend>Role description font style</legend><div class="design-style-options"><button type="button" data-role-normal aria-pressed="false">Normal</button>${["roleBold", "roleItalic", "roleUnderline", "roleStrike"].map(key => `<button type="button" data-design-toggle="${key}" aria-pressed="false">${DESIGN_FIELDS[key].label}</button>`).join("")}</div><p class="design-help visually-hidden">Combine styles, or choose Normal to clear them.</p></fieldset>`;
    if (["nameCase", "delimiter", "bulletStyle"].includes(key)) {
      const symbols = key === "delimiter" ? { bar: "|", dot: "•", dash: "–", diamond: "◇", floral: "❖", none: "None" }
        : key === "bulletStyle" ? { square: "▪", disc: "•", circle: "○", dash: "–", number: "1.", none: "None" }
        : { upper: "Uppercase", lower: "Lowercase" };
      return `<fieldset class="design-choice-field"><legend>${label}</legend><div class="design-segments design-segments-${key}">${options.map(([value, text]) => `<button type="button" data-design-key="${key}" data-design-value="${value}" aria-label="${escapeHtml(key === "delimiter" ? ({ bar: "Vertical bar", dot: "Dot", dash: "Dash", diamond: "Diamond", floral: "Floral diamond", none: "None" })[value] : text)}" title="${escapeHtml(text)}" aria-pressed="false">${symbols[value] || text}</button>`).join("")}</div></fieldset>`;
    }
    if (field.color) return `<fieldset class="design-choice-field"><legend>${label}</legend><div class="design-colors">${colors.map(([color, name]) => `<button type="button" class="design-swatch" data-design-key="${key}" data-design-color="${color}" style="--swatch:${color}" aria-label="${label}: ${name}" title="${name}" aria-pressed="false"><span aria-hidden="true"></span></button>`).join("")}<label class="design-custom-color" title="Custom ${label.toLowerCase()}"><span class="visually-hidden">Custom ${label.toLowerCase()}</span><input type="color" id="design-${key}" data-design-field="${key}" aria-label="Custom ${label.toLowerCase()}"></label></div></fieldset>`;
    if (options) return `<label class="design-field" for="design-${key}">${label}<select id="design-${key}" data-design-field="${key}"${key === "dateStyle" ? ' aria-describedby="help-dateStyle"' : ""}>${options.map(([value, text]) => `<option value="${value}">${escapeHtml(key === "paper" ? value === "letter" ? "Letter (8.5 × 11 in)" : "A4 (210 × 297 mm)" : text)}</option>`).join("")}</select></label>${key === "dateStyle" ? '<p class="design-help" id="help-dateStyle" hidden>Two-digit years may not read in ATS parsers.</p>' : ""}`;
    const unit = designDisplayValue(key, 72) === 1 ? "in" : field.unit;
    const unitDescription = { in: "inches", pt: "points", "×": "Line height multiplier" }[unit];
    return `<div class="design-field"><label for="design-${key}">${label}</label>${descriptions[key] ? `<p class="design-help visually-hidden" id="help-${key}">${descriptions[key]}</p>` : ""}<div class="design-slider-field"><input type="range" data-design-range="${key}" min="${field.min}" max="${field.max}" step="any" aria-label="${label} slider"><span class="design-number"><input id="design-${key}" data-design-field="${key}" type="number" min="${designDisplayValue(key, field.min)}" max="${designDisplayValue(key, field.max)}" step="any" inputmode="decimal" aria-describedby="unit-${key}${descriptions[key] ? ` help-${key}` : ""}"><span aria-hidden="true">${unit}</span><span id="unit-${key}" class="visually-hidden">${unitDescription}</span></span></div></div>`;
  };
  $("#design-controls").innerHTML = groups.map(([name, keys], index) => `<details class="design-group"${index < 6 ? " open" : ""}><summary>${name}<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg></summary><div>${keys.map(fieldMarkup).join("")}</div></details>`).join("");
  const commit = (key, value, input) => {
    if (!validDesignValue(key, value)) {
      input.setCustomValidity(`Enter a value between ${designDisplayValue(key, DESIGN_FIELDS[key].min)} and ${designDisplayValue(key, DESIGN_FIELDS[key].max)}.`);
      input.reportValidity(); return;
    }
    input.setCustomValidity?.("");
    if (input.type === "range") {
      const number = $("#design-" + key);
      number.value = designDisplayValue(key, value);
      number.setCustomValidity("");
    }
    if (activeDesign.format[key] === value) return;
    structuralChange(() => store.setFormatting(key, value), { focusSelector: input.id ? `#${input.id}` : `[data-design-range="${key}"]` });
  };
  $("#design-controls").addEventListener("change", event => {
    const input = event.target;
    const key = input.dataset.designField || input.dataset.designRange;
    if (!key) return;
    let value = input.type === "checkbox" ? input.checked ? "on" : "off" : ["number", "range"].includes(input.type) ? input.value === "" ? NaN : Number(input.value) : input.value;
    if (input.type === "number" && designDisplayValue(key, 72) === 1) {
      // Display inches without rounding stored point values on a no-op blur.
      if (value === designDisplayValue(key, activeDesign.format[key])) return;
      value = value < Number(input.min) || value > Number(input.max) ? NaN
        : Math.min(DESIGN_FIELDS[key].max, Math.max(DESIGN_FIELDS[key].min, value * 72));
    }
    commit(key, value, input);
  });
  $("#design-controls").addEventListener("input", event => {
    event.target.setCustomValidity?.("");
    const range = event.target, key = range.dataset.designRange;
    if (!key) return;
    const field = DESIGN_FIELDS[key];
    const value = Math.min(field.max, Math.max(field.min, Number((field.min + Math.round((Number(range.value) - field.min) / field.step) * field.step).toFixed(6))));
    updateDesignRange(range, value);
    const number = $("#design-" + key);
    number.value = designDisplayValue(key, value);
    number.setCustomValidity("");
    // Dragging previews only; release creates one canonical, undoable change.
    applyTemplateContract({ ...resumePresentation(), format: { ...resumePresentation().format, [key]: value } });
    updatePreviewScale();
  });
  $("#design-controls").addEventListener("keydown", event => {
    const range = event.target, key = range.dataset.designRange;
    if (!key || event.altKey || event.ctrlKey || event.metaKey) return;
    const field = DESIGN_FIELDS[key];
    const increments = { ArrowUp: 1, ArrowRight: 1, ArrowDown: -1, ArrowLeft: -1, PageUp: 10, PageDown: -10 };
    if (!(event.key in increments) && !["Home", "End"].includes(event.key)) return;
    event.preventDefault();
    // Exact typed values remain representable; keyboard steps use the field's intended increment.
    const value = event.key === "Home" ? field.min : event.key === "End" ? field.max
      : Math.min(field.max, Math.max(field.min, Number((Number(range.value) + increments[event.key] * field.step).toFixed(6))));
    updateDesignRange(range, value);
    commit(key, value, range);
  });
  $("#design-controls").addEventListener("click", event => {
    const toggle = event.target.closest("[data-design-toggle], [data-role-normal]");
    if (toggle) {
      const key = toggle.dataset.designToggle;
      structuralChange(() => key ? store.setFormatting(key, Number(!activeDesign.format[key])) : store.mutate(resume => {
        resume.presentation.format = { ...resume.presentation.format, roleStyle: "normal", roleBold: 0, roleItalic: 0, roleUnderline: 0, roleStrike: 0 };
      }, { versionLabel: "Reset role font style" }), { focusSelector: key ? `[data-design-toggle="${key}"]` : "[data-role-normal]" });
      return;
    }
    const button = event.target.closest("[data-design-value], [data-design-color]");
    if (!button) return;
    const key = button.dataset.designKey, value = button.dataset.designValue || button.dataset.designColor;
    structuralChange(() => store.setFormatting(key, value), { focusSelector: `[data-design-key="${key}"][${button.dataset.designColor ? "data-design-color" : "data-design-value"}="${value}"]` });
  });
  $("#reset-design").addEventListener("click", () => structuralChange(() => store.resetFormatting(), { focusSelector: "#reset-design" }));
  $("#design-templates").addEventListener("click", () => setTemplateGallery($("#template-gallery").hidden));
  $("#template-gallery-close").addEventListener("click", () => setTemplateGallery(false));
  $("#template-gallery").addEventListener("keydown", event => { if (event.key === "Escape") { event.preventDefault(); setTemplateGallery(false); } });
  $("#template-gallery-grid").addEventListener("click", event => {
    const button = event.target.closest("[data-template-choice]");
    if (!button || button.getAttribute("aria-pressed") === "true") return;
    structuralChange(() => store.applyTemplate(button.dataset.templateChoice), { focusSelector: `[data-template-choice="${button.dataset.templateChoice}"]` });
  });
}

function renderTemplateGallery() {
  const grid = $("#template-gallery-grid");
  const current = resumePresentation();
  grid.innerHTML = TEMPLATE_CHOICES.map(([id, name, description]) => `<button type="button" class="template-choice" data-template-choice="${id}" aria-pressed="${id === current.preset}" aria-label="${name} template"><span class="template-thumbnail" aria-hidden="true"><span class="paper resume-quick-view-paper preset-${id}" data-template-paper="${id}"></span><span class="template-selected-mark">✓</span></span><span class="template-choice-name">${name}</span><span class="template-choice-description">${description}</span></button>`).join("");
  for (const paper of $$("[data-template-paper]", grid)) {
    const id = paper.dataset.templatePaper;
    const design = applyTemplateContract({ preset: id, accent: current.accent }, paper);
    paper.dataset.headingCase = design.format.headingCase;
    paper.dataset.headingLine = design.format.headingLine;
    paper.style.setProperty("--resume-accent", design.format.accentColor);
    paper.innerHTML = resumePreviewMarkup(store.current(), { ...design, readOnly: true });
    for (const node of $$("[tabindex], a", paper)) { node.removeAttribute("tabindex"); node.removeAttribute("href"); }
  }
  sizeTemplateGallery();
}

function sizeTemplateGallery() {
  for (const paper of $$("[data-template-paper]")) {
    paper.style.zoom = "1";
    const scale = paper.parentElement.clientWidth / paper.offsetWidth;
    paper.style.zoom = String(Math.max(.05, scale));
    paper.parentElement.style.aspectRatio = `${paper.offsetWidth} / ${paper.offsetHeight}`;
    markFullLines(paper);
  }
}

// Every rendered resume bullet goes through the full-line rule (bullet-layout.mjs): measured at its natural layout,
// then marked so a near-full justified last line is drawn flush, as in the PDF. Re-run after any render, edit, zoom
// or font load; the measurement never depends on the mark.
function markFullLines(root) {
  for (const text of $$(".resume-bullet .bullet-text", root)) markFullLine(text, bootstrap.marginPolicy);
}

let workspaceTransition = null;

function transitionWorkspace(update, { direct = false } = {}) {
  workspaceTransition?.skipTransition();
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) return update();
  if (direct || !document.startViewTransition) {
    // Move the live paper without cross-fading differently sized snapshots.
    // This also covers browsers without the View Transitions API.
    const panels = [els.workspaceEditor, $("#template-gallery"), $(".workspace-navigation")];
    const nodes = [...panels, els.preview, $("#sidebar-toggle"), $("#preview-selection-frame"), $("#preview-line-selection"), $("#preview-refine-tools")];
    const before = nodes.map(node => node.getBoundingClientRect());
    const visible = nodes.map(node => !node.hidden && node.getClientRects().length > 0 && getComputedStyle(node).visibility !== "hidden");
    update();
    updatePreviewScale();
    const animations = [], restore = [];
    if (previewZoom === "fit" && !onePaneWorkspace()) {
      document.body.classList.add("workspace-panel-motion");
      restore.push(() => document.body.classList.remove("workspace-panel-motion"));
    }
    nodes.forEach((node, index) => {
      const previous = before[index], next = node.getBoundingClientRect();
      const showing = !node.hidden && node.getClientRects().length > 0 && getComputedStyle(node).visibility !== "hidden";
      if ((!visible[index] || !previous.width) && (!showing || !next.width)) return;
      let frames;
      if (panels.includes(node) && visible[index] !== showing) {
        if (!showing) {
          const style = node.getAttribute("style"), inert = node.inert;
          // Keep the outgoing panel visible, but non-interactive, for its exit.
          node.inert = true;
          Object.assign(node.style, { margin: "0", position: "fixed", left: `${previous.x}px`, top: `${previous.y}px`, width: `${previous.width}px`, height: `${previous.height}px`, visibility: "visible", zIndex: "5" });
          node.style.setProperty("display", "flex", "important");
          restore.push(() => {
            if (style === null) node.removeAttribute("style"); else node.setAttribute("style", style);
            node.inert = inert;
          });
        }
        const travel = node.matches(".workspace-navigation") ? (showing ? els.workspaceEditor.getBoundingClientRect().width : before[0].width) : (showing ? next.width : previous.width);
        const offscreen = { transform: `translateX(-${travel}px)`, opacity: 0 };
        const onscreen = { transform: "translateX(0)", opacity: 1 };
        frames = showing ? [offscreen, onscreen] : [onscreen, offscreen];
      } else if (visible[index] && showing && previous.width && next.width) {
        const zoom = node === els.preview ? Number(getComputedStyle(node).zoom) || 1 : 1;
        frames = [
          { transform: `translate(${(previous.x - next.x) / zoom}px, ${(previous.y - next.y) / zoom}px) scale(${previous.width / next.width}, ${previous.height / next.height})`, transformOrigin: "0 0" },
          { transform: "none", transformOrigin: "0 0" },
        ];
      }
      if (frames) animations.push(node.animate(frames, { duration: 280, easing: "cubic-bezier(0.16, 1, 0.3, 1)" }));
    });
    const transition = { tracksPreview: true, skipTransition() {
      animations.forEach(animation => animation.cancel());
      restore.splice(0).forEach(reset => reset());
      if (workspaceTransition === transition) workspaceTransition = null;
      positionSelectedLine({ animate: false });
      positionRefineTools();
    } };
    workspaceTransition = transition;
    Promise.allSettled(animations.map(animation => animation.finished)).then(() => transition.skipTransition());
    return;
  }
  const transition = document.startViewTransition(update);
  workspaceTransition = transition;
  // A second action may skip the animation; the underlying update still runs.
  transition.ready.catch(() => {});
  transition.finished.finally(() => {
    if (workspaceTransition === transition) workspaceTransition = null;
  }).catch(error => console.error("Workspace transition failed", error));
}

function setTemplateGallery(open, { focus = true, animate = focus } = {}) {
  if (animate) return transitionWorkspace(() => setTemplateGallery(open, { focus, animate: false }));
  $("#template-gallery").hidden = !open;
  document.body.classList.toggle("templates-open", open);
  $("#design-templates").setAttribute("aria-expanded", String(open));
  els.workspaceEditor.inert = open && matchMedia("(max-width: 960px)").matches;
  if (open) renderTemplateGallery();
  updatePreviewScale();
  if (focus) (open ? $("#template-gallery-close") : $("#design-templates")).focus({ preventScroll: true });
}

function renderReviewFlags() {
  const flags = store.current().reviewFlags || [];
  const imported = Boolean(importLineageKey());
  const hasFile = Boolean(activeImportLineage()?.session.file);
  $("#review-import-details").hidden = !flags.length && !imported;
  $("#review-import-summary").textContent = `Import details${flags.length ? ` · ${flags.length} to review` : ""}`;
  els.reviewFlags.innerHTML = `${flags.map((flag) => `<div class="review-item"><p>${escapeHtml(flag.message)}</p><button type="button" class="quiet compact" data-action="confirm-review" data-flag-id="${escapeHtml(flag.id)}">Mark reviewed</button></div>`).join("")}${imported ? `<p>${hasFile ? "Your original file is available for comparison." : "Your editable resume is saved. To compare it with the original, reopen the source file from your device."}</p><button type="button" class="secondary compact" data-action="review-standardization">Review import</button>` : ""}`;
}

function renderEditor() {
  const sections = store.current().sections;
  const expanded = openNodes();
  for (const id of expanded) if (!findNode(store.current(), id)) expanded.delete(id);
  els.editorSections.innerHTML = sections.map(sectionEditor).join("");
}

let selectedPreviewField = "";
let selectedPreviewLine = null;
let selectedPreviewWord = null;
let previewPointerPosition = null;
const selectionLastChild = new Map();
const selectionLastLine = new Map();

function selectedPreviewText() {
  const field = { bullet: "text", labeled: "value", detail: "value" }[selectionNode()?.type];
  return field ? selectedPreviewModule()?.querySelector(`[data-node-id="${selectorValue(selectedPreviewNodeId)}"][data-field="${field}"]`) : null;
}

function selectedPreviewLines() {
  const text = selectedPreviewText();
  const lines = renderedTextLines(text);
  const row = text?.closest(".resume-labeled");
  if (!row) return lines;
  const { left, width } = row.getBoundingClientRect();
  // Whole lines include their label; word geometry and value offsets stay text-relative.
  return lines.map(line => ({ ...line, left, width }));
}

function selectionLineLabel() {
  if (selectedPreviewLine === null) return "";
  const lines = selectedPreviewLines();
  return selectedPreviewWord === null ? `Line ${selectedPreviewLine + 1} of ${lines.length}`
    : `Word ${selectedPreviewWord + 1} of ${lines[selectedPreviewLine]?.words.length || 0}`;
}

function selectedTextPart() {
  const line = selectedPreviewLines()[selectedPreviewLine];
  return selectedPreviewWord === null ? line : line?.words[selectedPreviewWord];
}

function positionSelectedLine({ animate = true } = {}) {
  if (workspaceTransition?.tracksPreview) return; // The overlay shares the live paper animation.
  const overlay = $("#preview-line-selection");
  const frame = $("#preview-selection-frame");
  frame.classList.toggle("is-instant", !animate);
  const lines = selectedPreviewLine === null ? [] : selectedPreviewLines();
  if (!lines.length) { selectedPreviewLine = null; selectedPreviewWord = null; }
  else selectedPreviewLine = Math.min(selectedPreviewLine, lines.length - 1);
  const words = lines[selectedPreviewLine]?.words || [];
  if (!words.length) selectedPreviewWord = null;
  else if (selectedPreviewWord !== null) selectedPreviewWord = Math.min(selectedPreviewWord, words.length - 1);
  els.preview.dataset.selectedLine = selectedPreviewLine === null ? "" : String(selectedPreviewLine);
  els.preview.dataset.selectedWord = selectedPreviewWord === null ? "" : String(selectedPreviewWord);
  $$(".preview-module.has-selected-line", els.preview).forEach(node => node.classList.remove("has-selected-line"));
  const line = selectedPreviewWord === null ? lines[selectedPreviewLine] : words[selectedPreviewWord];
  overlay.hidden = !line || els.previewPane.inert || els.previewPane.classList.contains("is-measurement-only");
  if (line) selectedPreviewModule()?.classList.add("has-selected-line");
  const clip = $(".paper-stage").getBoundingClientRect();
  const place = (element, bounds) => {
    const left = Math.max(bounds.left, clip.left), top = Math.max(bounds.top, clip.top);
    const right = Math.min(bounds.left + bounds.width, clip.right), bottom = Math.min(bounds.top + bounds.height, clip.bottom);
    element.hidden ||= right <= left || bottom <= top;
    element.style.cssText = `left:${left}px;top:${top}px;width:${Math.max(0, right - left)}px;height:${Math.max(0, bottom - top)}px`;
  };
  if (line) place(overlay, line);
  const selected = selectedPreviewModule();
  const hovered = $(".preview-module.is-hovered", els.preview);
  const target = hovered && hovered !== selected ? hovered : line || selected;
  frame.hidden = !target || els.previewPane.inert || els.previewPane.classList.contains("is-measurement-only") || previewEditing;
  if (target) place(frame, target.getBoundingClientRect ? target.getBoundingClientRect() : target);
}

function selectionChild() {
  const children = selectionChildren();
  return children.find(node => node.id === selectionLastChild.get(selectedPreviewNodeId)) || children[0];
}

function arrangeChildren(node) {
  if (Array.isArray(node.entries)) return node.type === "personal" ? [] : node.entries.filter((item) => !item.hidden);
  if (Array.isArray(node.details)) return node.details.filter((item) => !item.hidden);
  if (Array.isArray(node.bullets)) return node.bullets.filter((item) => !item.hidden);
  return [];
}

function selectionNode(nodeId = selectedPreviewNodeId) {
  return nodeId === RESUME_ROOT_ID ? store.current() : findNode(store.current(), nodeId)?.node;
}

function selectionChildren(nodeId = selectedPreviewNodeId) {
  if (nodeId === RESUME_ROOT_ID) return store.current().sections.filter((node) => !node.hidden);
  const node = selectionNode(nodeId);
  return node ? arrangeChildren(node) : [];
}

function selectionParentId(nodeId = selectedPreviewNodeId) {
  if (nodeId === RESUME_ROOT_ID) return "";
  return findNode(store.current(), nodeId)?.parent?.id || RESUME_ROOT_ID;
}

function selectionSibling(nodeId, direction) {
  const parentId = selectionParentId(nodeId);
  if (!parentId) return null;
  const siblings = selectionChildren(parentId);
  const index = siblings.findIndex((node) => node.id === nodeId);
  return index < 0 ? null : siblings[index + direction] || null;
}

function selectionLabel(nodeId) {
  return nodeId === RESUME_ROOT_ID ? (store.current().title || "Resume") : nodeName(nodeId);
}

function selectionPathIds(nodeId = selectedPreviewNodeId) {
  const path = [];
  let current = nodeId;
  while (current) {
    path.unshift(current);
    current = selectionParentId(current);
  }
  return path[0] === RESUME_ROOT_ID ? path : [RESUME_ROOT_ID, ...path];
}

function editorDisclosureFor(nodeId = selectedPreviewNodeId) {
  return $(`details.editor-disclosure[data-draggable-node="${selectorValue(nodeId)}"]`, els.editorSections);
}

function setDisclosure(disclosure, open) {
  if (!disclosure) return;
  disclosure.open = open;
  if (open) openNodes().add(disclosure.dataset.draggableNode);
  else openNodes().delete(disclosure.dataset.draggableNode);
}

function revealEditorTarget(target) {
  const sectionName = target.closest(".section-name-field");
  if (sectionName) { sectionName.hidden = false; return; }
  const opened = [];
  for (let parent = target.parentElement; parent && parent !== els.editorSections; parent = parent.parentElement) {
    if (parent.matches("details.editor-disclosure")) {
      parent.classList.add("reveal-immediate");
      opened.push(parent);
      setDisclosure(parent, true);
    }
  }
  if (opened.length) {
    // Finish pending disclosure motion before focus enters its subtree, including rapid arrow presses.
    target.getBoundingClientRect();
    opened.forEach(disclosure => disclosure.classList.remove("reveal-immediate"));
  }
}

function syncArrangeSelection({ scroll = false } = {}) {
  const rows = $$("[data-selection-node]", els.editorSections);
  rows.forEach((row) => row.classList.toggle("is-selected", row.dataset.selectionNode === selectedPreviewNodeId));
  const row = $(`[data-selection-node="${selectorValue(selectedPreviewNodeId)}"]`, els.editorSections);
  const selected = selectedPreviewNodeId === RESUME_ROOT_ID || Boolean(row);
  const label = selected ? selectionLabel(selectedPreviewNodeId) : "resume item";
  const lineLabel = selectionLineLabel();
  els.arrangeSelection.textContent = !selectedPreviewNodeId ? "Nothing selected." : selectedPreviewNodeId === RESUME_ROOT_ID ? "Entire resume selected." : lineLabel
    ? `${lineLabel}: ${selectedTextPart()?.text || ""}`
    : `Selected: ${label}${selectedPreviewField ? ` / ${selectedPreviewField === "role" ? "Role" : "Degree"}` : ""}${!selectedPreviewModule() ? " (hidden from the resume)" : ""}`;
  if (scroll && row) {
    revealEditorTarget(row);
    row.scrollIntoView({ block: "nearest" });
  }
}


function focusSelection(surface) {
  if (surface === "editor") {
    if (selectedPreviewNodeId === RESUME_ROOT_ID) {
      els.editorSections.focus({ preventScroll: true });
      return;
    }
    syncArrangeSelection({ scroll: true });
    const row = $(`[data-selection-node="${selectorValue(selectedPreviewNodeId)}"]`, els.editorSections);
    if (!row) return;
    const target = selectedPreviewField
      ? $(`[data-node-id="${selectorValue(selectedPreviewNodeId)}"][data-field="${selectedPreviewField}"]`, row)
      : $(":scope > details > summary", row);
    if (target && selectedPreviewField) revealEditorTarget(target);
    target?.focus({ preventScroll: true });
    return;
  }
  if (selectedPreviewField) {
    $(`[data-node-id="${selectorValue(selectedPreviewNodeId)}"][data-field="${selectedPreviewField}"]`, els.preview)?.focus({ preventScroll: true });
    return;
  }
  const target = selectedPreviewNodeId === RESUME_ROOT_ID ? els.preview : selectedPreviewModule();
  target?.focus({ preventScroll: true });
  target?.scrollIntoView({ block: "nearest", inline: "nearest" });
  positionSelectedLine();
}

function navigateSelection(direction, surface) {
  document.getSelection()?.removeAllRanges();
  if (selectedPreviewWord !== null) {
    if (direction === "parent") selectedPreviewWord = null;
    else if (typeof direction === "number") {
      const next = selectedPreviewWord + direction;
      if (next < 0 || next >= selectedPreviewLines()[selectedPreviewLine].words.length) return false;
      selectedPreviewWord = next;
    } else return false;
    syncPreviewSelection();
    focusSelection(surface);
    return true;
  }
  if (selectedPreviewLine !== null) {
    if (direction === "parent") {
      selectionLastLine.set(selectedPreviewNodeId, selectedPreviewLine);
      selectPreviewNode(selectedPreviewNodeId);
    } else if (typeof direction === "number") {
      const next = selectedPreviewLine + direction;
      if (next < 0 || next >= selectedPreviewLines().length) return false;
      selectedPreviewLine = next;
      syncPreviewSelection();
    } else if (direction === "child" && selectedPreviewLines()[selectedPreviewLine]?.words.length) {
      selectedPreviewWord = 0;
      syncPreviewSelection();
    } else return false;
    focusSelection(surface);
    return true;
  }
  if (direction === "parent" && selectedPreviewField) {
    selectPreviewNode(selectedPreviewNodeId);
    focusSelection(surface);
    return true;
  }
  if (direction === "child" && selectedPreviewText()) {
    if (!selectedPreviewLines().length) return false;
    selectedPreviewLine = Math.min(selectionLastLine.get(selectedPreviewNodeId) || 0, selectedPreviewLines().length - 1);
    selectedPreviewField = "";
    syncPreviewSelection();
    focusSelection(surface);
    return true;
  }
  const nextId = direction === "parent" ? selectionParentId()
    : direction === "child" ? selectionChild()?.id : selectionSibling(selectedPreviewNodeId, direction)?.id;
  if (!nextId) return false;
  if (direction === "parent" && surface === "editor") setDisclosure(editorDisclosureFor(), false);
  selectPreviewNode(nextId);
  focusSelection(surface);
  return true;
}

function editSelection(surface) {
  const node = selectionNode();
  const root = selectedPreviewModule();
  const target = selectedPreviewText() || root?.querySelector(".preview-field");
  if (!target) return false;
  const offset = selectedTextPart()?.start || 0;
  selectedPreviewLine = null;
  selectedPreviewWord = null;
  syncPreviewSelection();
  if (surface === "preview" && target.isContentEditable) {
    target.focus({ preventScroll: true });
    setCaret(target, offset);
  } else {
    focusField(target.dataset.nodeId, target.dataset.field);
    requestAnimationFrame(() => {
      const input = document.activeElement;
      if (input?.isContentEditable && input.dataset.bulletId === node?.id) setCaret(input, offset);
      else if (input?.matches("textarea, input") && input.dataset.nodeId === target.dataset.nodeId && input.dataset.field === target.dataset.field) input.setSelectionRange(offset, offset);
    });
  }
  return true;
}

function handleSelectionKeydown(event, surface) {
  if (surface === "preview" && previewEditing) return false;
  if (event.defaultPrevented || event.isComposing || composing || event.altKey || event.ctrlKey || event.metaKey) return false;
  if (event.target.closest(".item-actions, button, a")) return false;
  const editing = event.target.isContentEditable || event.target.closest("input, textarea, select");
  if (editing) {
    if (event.target.matches(".section-title-input") && ["Enter", "Escape"].includes(event.key)) {
      event.preventDefault();
      if (event.key === "Escape") {
        event.target.value = event.target.dataset.originalTitle;
        handleFieldInput(event);
      }
      if (event.target.getAttribute("aria-invalid") === "true" && event.target.value.trim()) return true;
      event.target.blur();
      $(rowControlSelector(".section-rename", event.target.closest(".section-editor-row").dataset.selectionNode))?.focus({ preventScroll: true });
      return true;
    }
    if (event.key !== "Escape" || event.target.matches("select")) return false;
    event.preventDefault();
    event.target.blur();
    selectPreviewNode(selectedPreviewNodeId);
    focusSelection(surface);
    return true;
  }
  if (["Delete", "Backspace"].includes(event.key) && !event.shiftKey && !selectedPreviewField && selectedPreviewLine === null
      && selectedPreviewWord === null && document.getSelection()?.isCollapsed !== false
      && selectedPreviewNodeId !== RESUME_ROOT_ID && childCollection(store.current(), selectedPreviewNodeId)) {
    event.preventDefault();
    if (!event.repeat) void removeResumeNode(selectedPreviewNodeId, surface);
    return true;
  }
  const section = surface === "editor" && event.target.matches(".section-disclosure-summary") && event.target.closest("[data-selection-node]").dataset.selectionNode;
  if (section && event.key === "Enter") return false; // Like Space, Enter toggles the heading; rename stays on the pencil and F2.
  if (section && event.key === "F2") {
    event.preventDefault();
    focusField(section, "title");
    return true;
  }
  if (event.key === "Enter") {
    if (!editSelection(surface)) return false;
    event.preventDefault();
    return true;
  }
  if (!['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'].includes(event.key)) return false;
  event.preventDefault();
  if (event.shiftKey) {
    if (selectedPreviewLine === null && !selectedPreviewField && selectedPreviewNodeId !== RESUME_ROOT_ID && ["ArrowUp", "ArrowDown"].includes(event.key)) {
      if (surface === "editor") moveArrangeSelection(event.key === "ArrowUp" ? -1 : 1);
      else moveSelectedNode(selectedPreviewNodeId, event.key === "ArrowUp" ? -1 : 1, "preview");
    }
    return true;
  }
  navigateSelection(({ ArrowUp: "parent", ArrowDown: "child", ArrowLeft: -1, ArrowRight: 1 })[event.key], surface);
  return true;
}

function selectEditorNode(nodeId, { focus = false } = {}) {
  selectPreviewNode(nodeId);
  if (focus) focusSelection("editor");
  else syncArrangeSelection({ scroll: true });
  selectedPreviewModule()?.scrollIntoView({ block: "center", inline: "nearest" });
}

function moveArrangeSelection(direction) {
  if (!selectedPreviewNodeId || selectedPreviewField) return;
  moveSelectedNode(selectedPreviewNodeId, direction, "editor");
}

function isBulletGuide(value) {
  return /^[_`]{3,}$/.test(String(value || "").replace(/\s/g, ""));
}

function editableSpan(node, field, label, className = "", design = activeDesign) {
  const raw = node[field] || "";
  const value = field === "date" ? displayEntryDate(node, design?.format || {}) : raw;
  const guide = node.type === "bullet" && field === "text" && isBulletGuide(value);
  if (design.readOnly) return `<span class="${className}${guide ? " is-line-guide" : ""}"${node.type === "bullet" ? ` style="text-align:${normalizeBulletFormatting(node.text, node.formatting)?.align || design.format.bulletAlign}"` : ""}>${guide ? "" : node.type === "bullet" && field === "text" ? renderInlineFormat(node) : escapeHtml(value)}</span>`;
  return `<span class="preview-field ${className} ${guide ? "is-line-guide" : value ? "" : "is-empty"}" contenteditable="plaintext-only" role="textbox" aria-label="${escapeHtml(label)}"${guide ? ' aria-description="Blank line guide. Type to replace."' : ""} spellcheck="true" data-placeholder="${escapeHtml(label)}" data-node-id="${escapeHtml(node.id)}" data-field="${escapeHtml(field)}" data-surface="preview"${node.type === "bullet" && field === "text" ? ` style="text-align:${normalizeBulletFormatting(node.text, node.formatting)?.align || design?.format.bulletAlign || "left"}"` : ""}>${guide ? "" : node.type === "bullet" && field === "text" ? renderInlineFormat(node) : escapeHtml(value)}</span>`;
}

function previewModuleAttributes(node, label = editorNodeLabel(node), element = "div") {
  // Generic containers need a nameable role; retain native section/list semantics.
  const role = element === "div" || element === "header" ? ' role="group"' : "";
  return `data-block-id="${escapeHtml(node.id)}" data-draggable-node="${escapeHtml(node.id)}" data-module-label="${escapeHtml(label)}" data-surface="preview" tabindex="-1"${role} aria-label="${escapeHtml(label)}. Select to reorder."`;
}

function previewPersonal(section, design = activeDesign) {
  const entry = section.entries.find((item) => !item.hidden);
  if (!entry) return "";
  const fields = ["address", "phone", "email", "website"];
  if (entry.workPreferences && design.format.groupWorkPreferences !== "on") fields.push("workPreferences");
  const parts = fields.filter(field => entry[field]?.trim()).map(field => {
    const value = entry[field] || "";
    let href = field === "email" ? `mailto:${value}` : field === "website" ? value : "";
    if (field === "website" && /^[^\s/:?#]+\.[^\s/:?#]+(?:[/?#]|$)/.test(value)) href = `https://${value}`;
    return editableSpan(entry, field, { address: "Address", phone: "Phone", email: "Email", website: "Website or LinkedIn", workPreferences: "Work preferences" }[field], safeInlineHref(href) ? "resume-contact-link" : "", design);
  });
  return `<header class="resume-header preview-module" ${previewModuleAttributes(section, "Contact information section", "header")}>
    <h2>${editableSpan(entry, "name", "Full name", "name-field", design)}</h2>
    <div class="resume-contact">${parts.join(`<span class="contact-separator" aria-hidden="true">${contactDelimiter(design.format.delimiter)}</span>`)}</div>
    ${entry.workPreferences && design.format.groupWorkPreferences === "on" ? `<div class="resume-contact resume-work-preferences">${editableSpan(entry, "workPreferences", "Work preferences", "", design)}</div>` : ""}
  </header>`;
}

function previewOrgRow(entry, design = activeDesign) {
  return `<div class="resume-row resume-organization">
    <span><strong>${editableSpan(entry, "organization", "Organization", "", design)}</strong>${entry.location?.trim() ? `<span aria-hidden="true"> | </span>${editableSpan(entry, "location", "Location", "", design)}` : ""}</span>
    ${editableSpan(entry, "date", "Date", "date-field", design)}
  </div>`;
}

function previewBullet(bullet, index = 0, design = activeDesign) {
  return `<li class="resume-bullet preview-module ${bullet.level === 1 ? "sub-bullet" : ""}" ${previewModuleAttributes(bullet, editorNodeLabel(bullet), "li")}>
    <span class="bullet-mark" aria-hidden="true">${bulletMarker(design.format.bulletStyle, bullet.level, index)}</span>
    ${editableSpan(bullet, "text", "Resume bullet", "bullet-text", design)}
  </li>`;
}

function previewBulletList(entry, design = activeDesign) {
  let html = "", listOpen = false, ordinal = 0;
  for (const block of entry.bullets.filter(item => !item.hidden)) {
    if (block.type === "transaction") {
      if (listOpen) { html += "</ul>"; listOpen = false; }
      html += previewEntry(block, design);
    } else {
      if (!listOpen) { html += '<ul class="resume-bullet-list">'; listOpen = true; }
      html += previewBullet(block, ordinal++, design);
    }
  }
  return html + (listOpen ? "</ul>" : "");
}

function previewEntry(entry, design = activeDesign) {
  if (entry.type === "transaction") {
    return `<div class="transaction-block preview-module" ${previewModuleAttributes(entry)}>
      <div class="transaction-title">${editableSpan(entry, "title", "Transaction subsection title", "", design)}</div>
      ${previewBulletList(entry, design)}
    </div>`;
  }
  if (entry.type === "experience") {
    return `<div class="resume-entry preview-module" ${previewModuleAttributes(entry)}>
      ${previewOrgRow(entry, design)}
      <div class="resume-role">${editableSpan(entry, "role", "Role", "", design)}</div>
      ${previewBulletList(entry, design)}
    </div>`;
  }
  if (entry.type === "education") {
    return `<div class="resume-entry education-entry preview-module" ${previewModuleAttributes(entry)}>
      ${previewOrgRow(entry, design)}
      <div class="resume-row resume-detail"><em>${editableSpan(entry, "degree", "Degree", "", design)}</em>${entry.gpa?.trim() ? `<span><strong>GPA:</strong> ${editableSpan(entry, "gpa", "GPA", "", design)}</span>` : ""}</div>
      ${entry.details.filter((detail) => !detail.hidden).map((detail) => `<div class="resume-labeled preview-module" ${previewModuleAttributes(detail)}>${detail.label?.trim() ? `<strong>${editableSpan(detail, "label", "Detail label", "", design)}:</strong> ` : ""}${editableSpan(detail, "value", "Description", "", design)}</div>`).join("")}
    </div>`;
  }
  return `<div class="resume-labeled preview-module" ${previewModuleAttributes(entry)}><strong class="resume-labeled-label"${entry.label ? "" : " hidden"}>${editableSpan(entry, "label", "Label", "", design)}:</strong> ${editableSpan(entry, "value", "Description", "", design)}</div>`;
}

function previewExperienceGroup(entries, design) {
  if (entries[0].type !== "experience" || !entries[0].organization.trim()) return previewEntry(entries[0], design);
  const locations = [...new Set(entries.map(entry => entry.location.trim()).filter(Boolean))];
  return `<div class="resume-entry resume-organization-group">
    <div class="resume-organization"><strong>${escapeHtml(entries[0].organization.trim())}</strong>${locations.length ? ` | ${escapeHtml(locations.join("; "))}` : ""}</div>
    ${entries.map(entry => `<div class="resume-grouped-position preview-module" ${previewModuleAttributes(entry)}>
      <div class="resume-row"><div class="resume-role">${editableSpan(entry, "role", "Role", "", design)}</div>${editableSpan(entry, "date", "Date", "date-field", design)}</div>
      ${previewBulletList(entry, design)}
    </div>`).join("")}
  </div>`;
}

function resumePreviewMarkup(resume, design) {
  const html = [];
  for (const section of resume.sections.filter((item) => !item.hidden)) {
    if (section.type === "personal") {
      html.push(previewPersonal(section, design));
      continue;
    }
    const plain = section.title.toLowerCase() === "professional experience";
    html.push(`<section class="resume-section preview-module" ${previewModuleAttributes(section, editorNodeLabel(section), "section")}>
      <h3 class="resume-section-title ${plain ? "plain-title" : ""}">${editableSpan(section, "title", "Section title", "", design)}</h3>
      ${section.type === "experience" && design.format.experienceGrouping === "organization" ? experienceGroups(section.entries).map(group => previewExperienceGroup(group, design)).join("") : section.entries.filter((entry) => !entry.hidden).map(entry => previewEntry(entry, design)).join("")}
    </section>`);
  }
  return html.join("");
}

function renderPreview() {
  if (fitFlow?.state === "review") endFitFlow();
  const writingSelection = pageEditor?.bookmark();
  activeDesign = resolveDesign(bootstrap.template, resumePresentation());
  els.preview.dataset.resumeId = store.current().id;
  pageEditor?.reset();
  els.preview.innerHTML = resumePreviewMarkup(store.current(), activeDesign);
  applyResumePresentation();
  pageEditor?.restoreBookmark(writingSelection);
  syncArrangeMode();
  syncPreviewSelection();
  requestAnimationFrame(updatePreviewScale);
  scheduleFitCheck();
}

function labelPreviewModule(node) {
  const module = $(`.preview-module[data-draggable-node="${selectorValue(node.id)}"]:not(.resume-header)`, els.preview);
  if (!module) return;
  module.dataset.moduleLabel = editorNodeLabel(node);
  module.setAttribute("aria-label", `${module.dataset.moduleLabel}. Select to reorder.`);
}

// Typing changes one bullet: patch its line on the paper instead of rebuilding the page.
function renderPreviewBullet(node) {
  const item = $(`.resume-bullet[data-draggable-node="${selectorValue(node.id)}"]`, els.preview);
  if (!item) return;
  $(":scope > .bullet-text", item).outerHTML = editableSpan(node, "text", "Resume bullet", "bullet-text");
  labelPreviewModule(node);
  positionSelectedLine();
  scheduleFitCheck();
}

function selectedPreviewModule() {
  return selectedPreviewNodeId
    ? $(`.preview-module[data-draggable-node="${selectorValue(selectedPreviewNodeId)}"]`, els.preview)
    : null;
}

function updatePreviewRefineControls() {
  const module = selectedPreviewField ? null : selectedPreviewModule();
  const selectedBullet = module?.matches(".resume-bullet");
  $("#preview-refine").hidden = !selectedBullet || !bootstrap.ai.configured;
  $("#preview-fit-margin").hidden = !selectedBullet || !bootstrap.ai.configured;
  if (fitFlow && fitFlow.nodeId !== selectedPreviewNodeId) endFitFlow();
  syncFitControls();
  if (!$("#preview-refine-tools").hidden) positionRefineTools();
  $(".preview-header")?.classList.toggle("has-preview-selection", Boolean(module));
}

function syncPreviewSelection() {
  const modules = $$(".preview-module[data-draggable-node]", els.preview);
  modules.forEach((item) => {
    item.classList.toggle("is-selected", item.dataset.draggableNode === selectedPreviewNodeId);
    item.tabIndex = -1;
  });
  let module = selectedPreviewModule();
  if (selectedPreviewNodeId && selectedPreviewNodeId !== RESUME_ROOT_ID && !findNode(store.current(), selectedPreviewNodeId)) {
    selectedPreviewNodeId = RESUME_ROOT_ID;
    selectedPreviewField = "";
    module = null;
  }
  if (selectedPreviewNodeId === RESUME_ROOT_ID) selectedPreviewField = "";
  for (const field of $$("[data-node-id][data-field]", document)) {
    field.classList.toggle("is-selected-field", Boolean(selectedPreviewField) && field.dataset.nodeId === selectedPreviewNodeId && field.dataset.field === selectedPreviewField);
  }
  els.preview.classList.toggle("is-selected-root", selectedPreviewNodeId === RESUME_ROOT_ID);
  els.preview.dataset.selectedNodeId = selectedPreviewNodeId;
  els.preview.tabIndex = selectedPreviewNodeId === RESUME_ROOT_ID ? 0 : -1;
  const rovingModule = module || (selectedPreviewNodeId === RESUME_ROOT_ID ? null : modules[0]);
  if (rovingModule) rovingModule.tabIndex = 0;
  positionSelectedLine();
  updatePreviewRefineControls();
  syncArrangeSelection();
  syncCoachContext();
}

function selectPreviewNode(nodeId, { field = "" } = {}) {
  if (!nodeId || (nodeId !== RESUME_ROOT_ID && !findNode(store.current(), nodeId))) return;
  const found = findNode(store.current(), nodeId);
  if (found?.node.type === "personal" && found.parent) nodeId = found.parent.id;
  selectedPreviewNodeId = nodeId;
  $(".preview-module.is-hovered", els.preview)?.classList.remove("is-hovered");
  selectedPreviewLine = null;
  selectedPreviewWord = null;
  const parentId = selectionParentId(nodeId);
  if (parentId) selectionLastChild.set(parentId, nodeId);
  selectedPreviewField = ["role", "degree"].includes(field) && Object.hasOwn(found?.node || {}, field) ? field : "";
  syncPreviewSelection();
  if (found?.node.type === "bullet" && $("#bullet-copilot").open && els.aiTarget.value !== nodeId) {
    openBulletCoach(nodeId, { fillMargin: marginRefine, generate: false });
  }
}

function clearPreviewSelection() {
  document.getSelection()?.removeAllRanges();
  if (document.activeElement?.closest("#preview, #editor-sections")) document.activeElement.blur();
  selectedPreviewNodeId = "";
  selectedPreviewField = "";
  selectedPreviewLine = null;
  selectedPreviewWord = null;
  previewPointerPosition = null;
  hideRefineTools();
  pageEditor?.reset();
  syncPreviewSelection();
}

function positionRefineTools() {
  if (workspaceTransition?.tracksPreview) return;
  const tools = $("#preview-refine-tools"), module = selectedPreviewModule();
  if (tools.hidden) return;
  if (!module?.matches(".resume-bullet") || !module.getClientRects().length) { hideRefineTools(); return; }
  const rect = module.getBoundingClientRect();
  const pane = $("#preview-pane").getBoundingClientRect();
  const left = Math.max(8, pane.left + 8), right = Math.min(window.innerWidth, pane.right) - 8;
  const paper = els.preview.getBoundingClientRect();
  // A Fit card is at most 440 px, narrower still when that lets it sit beside the paper.
  const beside = Math.max(right - paper.right - 8, paper.left - 8 - left);
  tools.style.maxWidth = `${Math.max(0, fitFlow ? Math.min(440, beside >= 320 ? beside : right - left) : right - left)}px`;
  const width = tools.offsetWidth, height = tools.offsetHeight;
  // Beside the paper, level with the bullet, when there is room (right, then left); otherwise directly under the bullet.
  const paneTop = Math.max(0, pane.top), paneBottom = Math.min(window.innerHeight, pane.bottom);
  const side = paper.right + 8 + width <= right ? paper.right + 8 : paper.left - 8 - width >= left ? paper.left - 8 - width : null;
  const x = side ?? Math.max(left, Math.min(rect.left, right - width));
  let top = side === null ? rect.bottom + 8 : Math.max(paneTop + 8, Math.min(rect.top, paneBottom - 8 - height));
  if (rect.bottom < paneTop || rect.top > paneBottom || top + height > paneBottom - 8) {
    if (!fitFlow) {
      // The menu never flips above the selection; the preview-header actions remain when space runs out.
      if (tools.contains(document.activeElement)) module.focus({ preventScroll: true });
      hideRefineTools();
      return;
    }
    // The Fit card is an approval bar and never hides: scroll the paper to make room under the bullet,
    // then, as the last resort, sit above it.
    const stage = els.preview.closest(".paper-stage"), room = top + height - (paneBottom - 8);
    if (side === null && rect.top >= paneTop && room > 0 && stage && stage.scrollTop + stage.clientHeight < stage.scrollHeight - 1) {
      stage.scrollBy({ top: room, behavior: "instant" });
      return;
    }
    if (side === null) top = rect.top - 8 - height >= paneTop + 8 ? rect.top - 8 - height : Math.max(paneTop + 8, paneBottom - 8 - height);
  }
  tools.style.left = `${x}px`;
  tools.style.top = `${top}px`;
}

function showRefineTools() {
  if (previewEditing || !selectedPreviewModule()?.matches(".resume-bullet")) return;
  syncFitControls();
  $("#preview-refine-tools").hidden = false;
  positionRefineTools();
}

function hideRefineTools() {
  $("#preview-refine-tools").hidden = true;
  endFitFlow();
}

// Fit line runs in the selection toolbar. The suggestion is previewed by re-rendering only that bullet
// on the paper; the store, storage and server see nothing until Keep, which commits one undoable edit.
// The engine fits a bullet inside a transaction group on one line only.
function inTransaction(resume, nodeId) {
  for (let parent = findNode(resume, nodeId)?.parent; parent; parent = findNode(resume, parent.id)?.parent) {
    if (parent.type === "transaction") return true;
  }
  return false;
}

function bulletLines(node) {
  return fixtureBulletLayout(node.text, node.formatting?.text === node.text ? node.formatting : null, node).lines || 0;
}

function syncFitControls() {
  const tools = $("#preview-refine-tools"), state = fitFlow?.state || "";
  if (state) tools.dataset.fit = state;
  else delete tools.dataset.fit;
  $("#selection-refine").hidden = Boolean(state) || !bootstrap.ai.configured;
  $("#selection-fit").hidden = Boolean(state) || $("#preview-fit-margin").hidden;
  $("#selection-open-section").hidden = Boolean(state);
  $("#fit-review").hidden = !state;
  $("#fit-cancel").hidden = state !== "loading";
  for (const id of ["#fit-text", "#fit-keep", "#fit-discard"]) $(id).hidden = state !== "review";
  $("#fit-note").hidden = state !== "review" || !$("#fit-note").textContent;
  $("#fit-next").hidden = state !== "review" || fitFlow.options.length < 2;
  for (const id of ["#fit-detail", "#fit-detail-go"]) $(id).hidden = state !== "ask";
  // After a failed fill, one line fewer is offered as the user's own choice (the engine fits 1 or 2 lines);
  // a bullet over 2 lines has nothing to retry.
  const fillFailed = (state === "failed" || state === "ask") && !fitFlow.goal, shorter = fitFlow?.shorterLines;
  const refused = fillFailed && (fitFlow.sourceLines > 2 || (fitFlow.transaction && fitFlow.sourceLines > 1));
  $("#fit-retry").hidden = state !== "failed" || refused;
  $("#fit-shorten").hidden = !fillFailed || fitFlow.sourceLines < 2 || ![1, 2].includes(shorter);
  if (!$("#fit-shorten").hidden) $("#fit-shorten").textContent = `Fit on ${shorter} ${shorter === 1 ? "line" : "lines"} instead`;
  $("#fit-more").hidden = !["review", "ask", "failed"].includes(state) || refused;
}

function setFitState(state, status) {
  fitFlow.state = state;
  $("#fit-status").textContent = status;
  syncFitControls();
  positionRefineTools();
}

// Cancel, Discard, Escape, another selection or action: the paper shows the stored bullet again.
function endFitFlow() {
  const flow = fitFlow;
  if (!flow) return;
  fitFlow = null;
  flow.controller.abort();
  if (flow.state === "review") {
    const node = findNode(store.current(), flow.nodeId)?.node;
    if (node) renderPreviewBullet(node);
  }
  $("#fit-status").textContent = "";
  $("#fit-note").textContent = "";
  $("#fit-detail").value = "";
  syncFitControls();
  if (!$("#preview-refine-tools").hidden) requestAnimationFrame(positionRefineTools);
}

// The detail typed in the ask state is evidence for the next request only; it is never saved into the resume.
function fitDetail() {
  return (fitFlow?.state === "ask" ? $("#fit-detail").value : fitFlow?.detail || "").trim();
}

function growFitDetail() {
  const box = $("#fit-detail");
  box.style.height = "auto";
  box.style.height = `${box.scrollHeight}px`;
  positionRefineTools();
}

function fittingOptions(result, node, sourceLines) {
  const lines = result?.targetLines;
  if (result?.fitMode !== "margin" || ![1, 2].includes(lines) || lines > sourceLines) return [];
  return result.options.filter(option => option.layout?.fits === true
    && marginFits(option.layout.html, lines, bootstrap.marginPolicy) && marginFits(option.layout.pdf, lines, bootstrap.marginPolicy)
    && !(node.formatting?.runs?.length && !option.formatting)
    && marginFits(fixtureBulletLayout(option.text, option.formatting?.text === option.text ? option.formatting : null, node), lines, bootstrap.marginPolicy));
}

async function startFitLine({ shorter = false, detail = "" } = {}) {
  const nodeId = selectedPreviewNodeId, node = findNode(store.current(), nodeId)?.node;
  if (node?.type !== "bullet" || !bootstrap.ai.configured || previewEditing) return;
  endFitFlow();
  const focusCard = $("#preview-refine-tools").contains(document.activeElement) || document.activeElement === $("#preview-fit-margin");
  const evidenceTarget = `${store.current().id}/${nodeId}`;
  const lines = bulletLines(node), transaction = inTransaction(store.current(), nodeId);
  // Fit line fills the bullet's current lines (no goalLines: the server measures them); fewer lines only on request.
  const shorterLines = transaction ? 1 : lines - 1;
  const goalLines = shorter && lines >= 2 ? shorterLines : null;
  const flow = fitFlow = {
    nodeId, state: "loading", controller: new AbortController(), stateToken: store.stateToken(), sourceLines: lines, transaction, shorterLines,
    baseNote: els.aiEvidence.dataset.target === evidenceTarget ? els.aiEvidence.value.trim() : "", detail: detail.trim(),
    jobText: store.current().target.jobText || "", result: null, options: [], index: 0, goal: goalLines,
  };
  // A typed detail travels as a supporting fact, after any the user already wrote for this bullet.
  flow.evidenceNote = [flow.baseNote, flow.detail].filter(Boolean).join("\n");
  setFitState("loading", "Fitting this line…");
  if (focusCard) $("#fit-cancel").focus({ preventScroll: true });
  let failure = "No rewrite fits this line yet.", ask = false, needed = 0;
  if (!goalLines && lines > 2) failure = "Fit line works on bullets of up to 2 lines.";
  else if (!goalLines && transaction && lines > 1) failure = "Fit line keeps the line count. This bullet can only be fitted on 1 line.";
  else {
    const timeout = setTimeout(() => flow.controller.abort(new DOMException("This took too long. Try again; your bullet is unchanged.", "TimeoutError")), 45_000);
    try {
      const result = await api("/api/proposals", {
        resume: store.current(), nodeId, field: "text", rewriteInstruction: REWRITE_GOALS.fit, sourceDraft: "", feedback: "",
        evidence: flow.evidenceNote, jobText: flow.jobText, fitMode: "margin", ...(goalLines ? { goalLines } : {}),
      }, { signal: flow.controller.signal });
      await document.fonts?.ready;
      if (fitFlow !== flow) return;
      if (!stateIsCurrent(flow.stateToken)) { endFitFlow(); return; }
      const options = fittingOptions(result, node, lines || Infinity);
      if (options.length) {
        Object.assign(flow, { result, options, goal: result.targetLines });
        showFitOption(0, { start: true });
        return;
      }
    } catch (error) {
      if (fitFlow !== flow) return;
      // A fill that nothing on the resume reaches asks for a detail; a shorter fit that misses says so;
      // other errors (time, network, a rejected rewrite) say what went wrong.
      if (flow.controller.signal.aborted) failure = flow.controller.signal.reason?.message || failure;
      else if (error.code === "AI_LAYOUT_MISS") {
        // The ask only when the server says nothing reached the line (needsDetail); a deadline miss is "could not fit".
        ask = !goalLines && Boolean(error.details?.diagnostics?.needsDetail);
        // Far short with nothing new to say: the server answers before any model call, with the shortfall.
        needed = Number(error.details?.diagnostics?.neededCharacters) || 0;
      }
      else failure = error.message;
    } finally {
      clearTimeout(timeout);
    }
  }
  if (fitFlow !== flow) return;
  if (ask) {
    const limit = Number(bootstrap.template.limits.maxEvidenceChars) || 2000;
    $("#fit-detail").maxLength = Math.max(1, limit - (flow.baseNote ? flow.baseNote.length + 1 : 0));
    $("#fit-detail").value = flow.detail;
    setFitState("ask", needed > 0
      ? `Filling this line takes about ${Math.max(5, Math.round(needed / 5) * 5)} more characters. Add ${flow.evidenceNote ? "more detail" : "a detail"} to fill it.`
      : "Nothing else on your resume fills this line. Add a detail to fill it.");
    growFitDetail();
    $("#fit-detail").focus({ preventScroll: true });
    return;
  }
  setFitState("failed", failure);
  if (focusCard || document.activeElement === document.body) {
    const next = ["#fit-retry", "#fit-shorten"].find(id => !$(id).hidden);
    (next ? $(next) : $(`#preview [data-draggable-node="${selectorValue(nodeId)}"]`))?.focus({ preventScroll: true });
  }
}

function showFitOption(index, { start = false } = {}) {
  const flow = fitFlow, option = flow?.options[index];
  const node = option && findNode(store.current(), flow.nodeId)?.node;
  const item = node && $(`.resume-bullet[data-draggable-node="${selectorValue(flow.nodeId)}"]`, els.preview);
  if (!item) { endFitFlow(); return; }
  flow.index = index;
  selectedPreviewLine = null;
  selectedPreviewWord = null;
  $(":scope > .bullet-text", item).outerHTML = editableSpan({ ...node, text: option.text, formatting: option.formatting }, "text", "Resume bullet", "bullet-text");
  markFullLines(item);
  positionSelectedLine();
  const lines = flow.result.targetLines, count = flow.options.length > 1 ? `${index + 1} of ${flow.options.length}` : "";
  $("#fit-text").textContent = option.text;
  // An assumption about what the task involves is shown, so Keep approves it knowingly.
  const assumed = (option.additions || []).filter(item => item.basis === "inherent").map(item => item.phrase);
  const quoted = assumed.map(phrase => `“${phrase}”`);
  $("#fit-note").textContent = quoted.length ? `Assumes ${quoted.length > 1 ? `${quoted.slice(0, -1).join(", ")} and ${quoted.at(-1)}` : quoted[0]}.` : "";
  $("#fit-count").textContent = count;
  $("#fit-next").setAttribute("aria-label", `Next suggestion, ${count}`);
  setFitState("review", lines < flow.sourceLines ? `Now fits on ${lines} ${lines === 1 ? "line" : "lines"}.` : "Now fills the line.");
  if (start) $("#fit-keep").focus({ preventScroll: true });
}

function keepFitOption() {
  const flow = fitFlow, option = flow?.state === "review" && flow.options[flow.index];
  if (!option) return;
  if (!stateIsCurrent(flow.stateToken)) {
    endFitFlow();
    toast("The resume changed. Nothing was applied.", "warn");
    return;
  }
  fitFlow = null; // the stored edit re-renders the paper; there is no preview left to revert
  flow.controller.abort();
  $("#fit-status").textContent = "";
  syncFitControls();
  structuralChange(() => store.mutate((resume) => {
    const target = findNode(resume, flow.nodeId).node;
    target.text = option.text;
    if (option.formatting) target.formatting = deepClone(option.formatting);
    else delete target.formatting;
    target.fitMode = "lines";
    target.targetLines = flow.result.targetLines;
  }, { versionLabel: "Fit line" }), { focusSelector: `#preview [data-draggable-node="${selectorValue(flow.nodeId)}"]` });
}

function discardFit() {
  endFitFlow();
  $("#selection-fit").focus({ preventScroll: true });
}

// More options: the dialog in its fit mode, listing these suggestions (or drafting afresh after a failure).
function openFitOptions() {
  const flow = fitFlow;
  if (!flow || flow.state === "loading") return;
  const evidenceTarget = `${store.current().id}/${flow.nodeId}`;
  // A typed detail goes into the dialog's Supporting facts.
  const detail = fitDetail();
  if (detail) {
    els.aiEvidence.dataset.target = evidenceTarget;
    els.aiEvidence.value = [flow.baseNote, detail].filter(Boolean).join("\n");
    evidenceInputVersion++;
  }
  hideRefineTools();
  const evidence = els.aiEvidence.dataset.target === evidenceTarget ? els.aiEvidence.value.trim() : "";
  const reuse = flow.options.length > 0 && stateIsCurrent(flow.stateToken) && evidence === flow.evidenceNote;
  openBulletCoach(flow.nodeId, { fillMargin: true, generate: !reuse, goalLines: flow.goal });
  if (!reuse || !$("#bullet-copilot").open) return;
  proposalBundle = { ...flow.result, options: flow.options, type: "bullet", fitMode: "margin", targetLines: flow.result.targetLines, targetCharacters: undefined,
    evidenceNote: evidence, evidenceVersion: evidenceInputVersion, jobText: flow.jobText, stateToken: flow.stateToken };
  for (const option of proposalBundle.options) { option.verifiedText = option.text; measureProposalOption(option); option.prompt = REWRITE_GOALS.fit; option.promptLabel = ""; }
  proposalBundle.activeOptionId = proposalBundle.options[0].id;
  renderProposals();
  setStatus(els.aiState, "Review a rewrite, then Apply.", "ok");
}

function selectionTextElement(node) {
  return (node?.nodeType === 1 ? node : node?.parentElement)?.closest('#preview .bullet-text, #preview .resume-labeled > [data-field="value"]');
}

function syncNativePreviewSelection() {
  const selection = document.getSelection();
  if (!selection?.rangeCount || selection.isCollapsed) return;
  const text = selectionTextElement(selection.anchorNode);
  if (!text || text !== selectionTextElement(selection.focusNode)) { hideRefineTools(); return; }
  selectPreviewNode(text.dataset.nodeId);
  if (!text.isContentEditable) {
    const range = selection.getRangeAt(0), prefix = range.cloneRange();
    prefix.selectNodeContents(text);
    prefix.setEnd(range.startContainer, range.startOffset);
    const start = prefix.toString().length, end = start + range.toString().length;
    const lines = selectedPreviewLines();
    const lineIndex = lines.findIndex(line => line.start <= start && line.end >= end);
    const wordIndex = lines[lineIndex]?.words.findIndex(word => word.start === start && word.end === end) ?? -1;
    if (wordIndex >= 0) {
      selectedPreviewLine = lineIndex;
      selectedPreviewWord = wordIndex;
      syncPreviewSelection();
    }
  }
  showRefineTools();
}

function refineSelectedBullet({ fillMargin = false } = {}) {
  const selection = document.getSelection();
  if (selection && !selection.isCollapsed) {
    const anchor = selectionTextElement(selection.anchorNode);
    const focus = selectionTextElement(selection.focusNode);
    if (anchor && anchor !== focus) { toast("Select text inside one bullet to refine it.", "warn"); return; }
  }
  const nodeId = selectedPreviewNodeId;
  if (findNode(store.current(), nodeId)?.node.type !== "bullet") return;
  hideRefineTools();
  openBulletCoach(nodeId, { fillMargin });
  proposalReturnFocus = `#preview [data-draggable-node="${selectorValue(nodeId)}"]`;
}

function previewModuleAtPoint(event) {
  const candidates = $$(".preview-module[data-draggable-node]", els.preview).filter(item => {
    const rect = item.getBoundingClientRect();
    return event.clientX >= rect.left && event.clientX < rect.right && event.clientY >= rect.top && event.clientY < rect.bottom;
  });
  // Painted glyphs can receive a hit outside their own row at small preview zooms.
  return candidates.find(candidate => !candidates.some(other => other !== candidate && candidate.contains(other))) || null;
}

function handlePreviewSelection(event) {
  // Click coordinates are rounded; retain the pointer's precise position at small zooms.
  const point = event.type === "click" && event.detail > 0 ? previewPointerPosition || event : null;
  if (event.type === "click") previewPointerPosition = null;
  const module = point && !previewEditing ? previewModuleAtPoint(point) : event.target.closest?.(".preview-module[data-draggable-node]");
  if (!module || !els.preview.contains(module)) {
    if (event.type === "click") clearPreviewSelection();
    else if (event.target === els.preview) selectPreviewNode(RESUME_ROOT_ID);
    return;
  }
  // Focusing the selected block must not erase its selected line or word.
  if (event.type === "focusin" && module.dataset.draggableNode === selectedPreviewNodeId && !event.target.isContentEditable) return;
  selectPreviewNode(module.dataset.draggableNode, { field: event.target.closest("[data-field]")?.dataset.field });
  const text = selectionTextElement(event.target);
  // A click chooses the complete text item. ArrowDown and native text selection
  // still let the user deliberately narrow the selection to a line or word.
  if (event.type === "click" && text && !document.getSelection()?.isCollapsed) syncNativePreviewSelection();
  syncArrangeSelection({ scroll: true });
  if (event.type === "click") showRefineTools();
  if (event.type === "click" && !event.target.isContentEditable && !event.target.closest("button, a, input, textarea, select")
    && !(text && !document.getSelection()?.isCollapsed)) {
    module.focus({ preventScroll: true });
  }
}

function nodeName(nodeId) {
  const found = findNode(store.current(), nodeId);
  if (!found) return nodeId;
  const node = found.node;
  const directLabel = cleanInline(node.organization || node.title || node.label || node.role);
  if (directLabel) return directLabel;
  const text = cleanInline(node.text);
  if (!text) return editorNodeLabel(node);
  const parentLabel = cleanInline(found.parent?.organization || found.parent?.title || found.parent?.label || found.parent?.role);
  if (!/[\p{L}\p{N}]/u.test(text)) return `${parentLabel || "Resume"} bullet`;
  return parentLabel ? `${parentLabel}: ${text}` : text;
}

function scheduleFitCheck() {
  fitMeasurementPending = true;
  // Export handlers check this flag immediately; paint the measured result once.
  cancelAnimationFrame(fitFrame);
  fitFrame = requestAnimationFrame(measureFit);
}

// Import keeps unplaced lines in a "Text to review" section; they must be placed before export.
function textToReview(resume = store.current()) {
  return resume?.sections.find(section => !section.hidden && cleanInline(section.title).toLowerCase() === "text to review"
    && section.entries.some(entry => !entry.hidden && cleanInline(`${entry.label || ""}${entry.value || ""}`)));
}

function exportGateReason() {
  if (store.current()?.documentRef || docsWorkspace?.active()) return docsWorkspace?.error ? "Resolve the document save error before exporting." : "";
  if (store.recovery || store.conflict || storageError || rejectedDrafts.size) return "Resolve unsaved changes before exporting.";
  if (!bootstrap.fonts.includes(activeDesign?.format.font || "garamond")) return "Choose an available font in Design before exporting.";
  if (fitMeasurementPending) return "Checking resume layout before exporting.";
  if (overflowNodes.length) return `Fix page overflow first: ${overflowNodes.slice(0, 3).map(nodeName).join(", ")}.`;
  if (textToReview()) return "Move each line in Text to review to the right section, or delete it, before downloading.";
  const lineageKey = importLineageKey();
  if (!lineageKey) return "";
  const lineage = activeImportLineage();
  if (!lineage) return "Re-upload this imported resume to restore its source-bound validation before exporting.";
  if (lineage.lastAuditedStateToken !== store.stateToken()) return lineage.auditError
    ? `Imported resume audit unavailable: ${lineage.auditError}`
    : "Rechecking the imported resume before export.";
  if (auditFindings(lineage.audit).some(item => item.ruleId === "unclassified-source-content")) return "Some imported text is missing. Upload the original again before exporting.";
  if (lineage.audit?.pageFit?.status !== "verified" || !/^[0-9a-f]{64}$/i.test(lineage.audit?.pageFit?.candidateHash || "")) {
    return lineage.audit?.pageFit?.message || "The imported resume has not passed the export page-fit check.";
  }
  return "";
}

function syncExportControls() {
  if (!els.downloadPdf || !els.downloadDocx) return;
  const reason = exportGateReason();
  for (const [format, button] of [["pdf", els.downloadPdf], ["docx", els.downloadDocx]]) {
    button.disabled = Boolean(reason) || exporting.has(format);
    if (reason) button.title = reason;
    else button.removeAttribute("title");
  }
  $("#download-review").hidden = !reason || !textToReview();
  const message = !fitMeasurementPending && overflowNodes.length ? "Fix page overflow before downloading." : reason;
  setStatus(els.downloadState, message || (exporting.size ? `Preparing ${[...exporting].map(format => format.toUpperCase()).join(" and ")}…` : ""), "idle");
  if (!fitMeasurementPending && !overflowNodes.length && reason) setStatus(els.fitState, reason, "warn");
}

function measureFit() {
  if (document.fonts?.status === "loading") {
    fitMeasurementPending = true;
    syncExportControls();
    return;
  }
  const paperRect = els.preview.getBoundingClientRect();
  if (!paperRect.width || !paperRect.height) {
    fitMeasurementPending = true;
    overflowNodes = [];
    els.downloadPdf.disabled = true;
    els.downloadDocx.disabled = true;
    setStatus(els.fitState, "Open Preview to verify page fit", "warn");
    syncExportControls();
    return;
  }
  fitMeasurementPending = false;
  markFullLines(els.preview);
  const styles = getComputedStyle(els.preview);
  const scale = paperRect.height / Math.max(1, els.preview.offsetHeight);
  const boundary = paperRect.bottom - (parseFloat(styles.paddingBottom || 0) * scale);
  const overflowing = [];
  const blocks = $$('[data-block-id]', els.preview);
  blocks.forEach((block) => {
    const rect = block.getBoundingClientRect();
    const horizontal = block.scrollWidth > block.clientWidth + 1;
    if (rect.bottom > boundary + 0.5 || horizontal) {
      overflowing.push(block);
    }
  });
  const actionable = overflowing.filter((block) => !overflowing.some((other) => other !== block && block.contains(other)));
  const overflowBlocks = actionable.length ? actionable : overflowing;
  // Outlines do not affect print geometry; retain them through measurement.
  for (const block of blocks) block.classList.toggle("is-overflowing", block === overflowBlocks[0]);
  overflowNodes = [...new Set(overflowBlocks.map((block) => block.dataset.blockId))];
  if (overflowNodes.length) {
    const labels = overflowNodes.slice(0, 3).map(nodeName).join(", ");
    const detail = `Overflow: ${labels}${overflowNodes.length > 3 ? ` +${overflowNodes.length - 3} more` : ""}`;
    setStatus(els.fitState, `${overflowNodes.length} ${overflowNodes.length === 1 ? "item overflows" : "items overflow"} the page`, "error");
    els.fitState.title = detail;
  } else {
    els.fitState.removeAttribute("title");
    setStatus(els.fitState, "1 page · all content fits", "ok");
  }
  syncExportControls();
}

function patchPeers(origin, nodeId, field, value) {
  const node = findNode(store.current(), nodeId)?.node;
  $$(`[data-node-id="${selectorValue(nodeId)}"][data-field="${selectorValue(field)}"]`).forEach((peer) => {
    if (peer === origin || peer === document.activeElement) return;
    if (peer.matches("input, textarea")) peer.value = value;
    else {
      peer.textContent = field === "date" && node ? displayEntryDate(node, activeDesign.format) : value;
      peer.classList.toggle("is-empty", !value);
      if (field === "label" && peer.parentElement.matches(".resume-labeled-label")) peer.parentElement.hidden = !value;
      updateBulletGuide(peer, value);
    }
  });
  if (node?.type === "bullet" && field === "text") bulletEditors?.syncNode(node);
  if (node) labelPreviewModule(node);
  const row = $(`[data-selection-node="${selectorValue(nodeId)}"]`, els.editorSections);
  if (node && row) {
    const label = editorNodeLabel(node);
    const heading = $(":scope > details > summary strong", row);
    const headingText = node.type === "bullet" ? $(".bullet-heading-preview", heading) : heading;
    headingText.textContent = editorNodeLabel(node);
    row.toggleAttribute('data-long-title', Array.isArray(node.entries) && label.length > 24);
    if (heading.hasAttribute("title")) heading.title = label;
    $(":scope > .item-actions > .section-rename", row)?.setAttribute("aria-label", `Rename ${label}`);
    const visibility = $(":scope > .item-actions > .item-visibility, :scope > .bullet-quick-actions > .item-visibility", row);
    visibility?.setAttribute("aria-label", `${node.hidden ? "Show" : "Hide"} ${label} ${node.hidden ? "in" : "from"} resume`);
    const options = $(':scope > .item-actions > [data-action="item-options"]', row);
    options.setAttribute("aria-label", `Actions for ${label}`);
    options.title = `Actions for ${label}`;
    options.nextElementSibling.setAttribute("aria-label", `Actions for ${label}`);
    $$("[data-action]", options.nextElementSibling).forEach(button => {
      if (button.hasAttribute("aria-label")) button.setAttribute("aria-label", `${button.textContent.trim()} ${label}`);
    });
  }
}

function updateBulletGuide(element, value) {
  if (!element.matches(".bullet-text")) return;
  const guide = isBulletGuide(value);
  element.classList.toggle("is-line-guide", guide);
  if (guide) {
    element.textContent = "";
    element.setAttribute("aria-description", "Blank line guide. Type to replace.");
  } else element.removeAttribute("aria-description");
}

function measuredLineCount(element) {
  if (element?.classList.contains("is-line-guide")) return 1;
  if (!element?.textContent?.trim()) return 0;
  const styles = getComputedStyle(element);
  const lineHeight = parseFloat(styles.lineHeight) || parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--resume-body-leading"));
  return Math.max(1, Math.round((element.offsetHeight || element.getBoundingClientRect().height) / Math.max(1, lineHeight)));
}

function measureBulletLines(text, level = 0) {
  const value = cleanInline(text);
  if (!value) return 0;
  if (isBulletGuide(value)) return 1;
  if (!lineFitFixture) {
    lineFitFixture = document.createElement("div");
    lineFitFixture.className = "line-fit-fixture";
    lineFitFixture.setAttribute("aria-hidden", "true");
    lineFitFixture.inert = true;
    Object.assign(lineFitFixture.style, { position: "fixed", insetInlineStart: "-10000px", top: "0", visibility: "hidden", pointerEvents: "none" });
    lineFitFixture.innerHTML = `<article class="paper"><ul class="resume-bullet-list"><li class="resume-bullet"><span class="bullet-mark" aria-hidden="true"></span><span class="bullet-text"></span></li></ul></article>`;
    document.body.append(lineFitFixture);
  }
  const bullet = $(".resume-bullet", lineFitFixture);
  const textNode = $(".bullet-text", bullet);
  bullet.classList.toggle("sub-bullet", Number(level) === 1);
  $(".bullet-mark", bullet).textContent = Number(level) === 1 ? "o" : "▪";
  textNode.style.textAlign = "";
  textNode.textContent = value;
  return measuredLineCount(textNode);
}

function aiTargetLines(nodeId = els.aiTarget?.value) {
  const node = findNode(store.current(), nodeId)?.node;
  const saved = Number(node?.targetLines);
  if (Number.isInteger(saved) && saved >= 1 && saved <= 6) return saved;
  const measured = measureBulletLines(node?.text || "", node?.level);
  return clamp(measured || 2, 1, 6);
}

function unicodeLength(value = "") {
  return Array.from(cleanInline(value)).length;
}

function aiFitSettings(nodeId = els.aiTarget?.value) {
  const node = findNode(store.current(), nodeId)?.node;
  const fitMode = node?.fitMode === "characters" ? "characters" : "lines";
  const targetCharacters = clamp(Math.round(Number(node?.targetCharacters)) || unicodeLength(node?.text) || 120, 1, Number(bootstrap?.template?.limits?.maxProposalChars) || 500);
  return { fitMode, targetLines: aiTargetLines(nodeId), targetCharacters };
}

function syncAiFitControls() {
  const node = findNode(store.current(), els.aiTarget?.value)?.node;
  const hasText = Boolean(node?.text?.trim()) && !isBulletGuide(node.text);
  $("#ai-source-text").textContent = hasText ? node.text : "Add your notes to the conversation to write this bullet.";
  $("#ai-source-text").hidden = node?.type !== "bullet";
  $("#coach-bullet-length").hidden = node?.type !== "bullet";
  $("#coach-fit-margin").hidden = node?.type !== "bullet" || !hasText || !bootstrap.ai.configured;
  $(".coach-line-limit").hidden = node?.type === "bullet";
  const settings = aiFitSettings();
  if (els.aiFitMode) els.aiFitMode.value = settings.fitMode;
  if (els.aiLineTarget) {
    els.aiLineTarget.value = String(settings.targetLines);
    const label = els.aiLineTarget.closest("label");
    if (label) label.hidden = settings.fitMode !== "lines";
  }
  if (els.aiCharacterTarget) {
    els.aiCharacterTarget.value = String(settings.targetCharacters);
    els.aiCharacterTarget.max = String(Number(bootstrap?.template?.limits?.maxProposalChars) || 500);
    const label = els.aiCharacterTarget.closest("label");
    if (label) label.hidden = settings.fitMode !== "characters";
  }
}

function syncAiLineTarget() {
  syncAiFitControls();
}

function renderAiTargets() {
  const options = [];
  const collect = (blocks, label) => {
    let number = 0;
    for (const block of blocks || []) {
      if (block.type === "transaction") collect(block.bullets, `${label} / ${block.title || "Transaction group"}`);
      else options.push({ id: block.id, label: `${label} · Bullet ${++number}`, text: block.text?.trim() && !isBulletGuide(block.text) ? block.text : "New bullet" });
    }
  };
  for (const section of store.current().sections) {
    for (const entry of section.entries || []) {
      collect(entry.bullets, entry.organization || entry.title || section.title);
    }
  }
  const selected = selectedPreviewNodeId || RESUME_ROOT_ID;
  const otherSelection = selected !== RESUME_ROOT_ID && !options.some(item => item.id === selected) && findNode(store.current(), selected);
  els.aiTarget.innerHTML = `<button type="button"><selectedcontent></selectedcontent></button><option value="${RESUME_ROOT_ID}">Entire resume</option>${otherSelection ? `<option value="${escapeHtml(selected)}">${escapeHtml(selectionLabel(selected))}</option>` : ""}${options.map((item) => `<option value="${escapeHtml(item.id)}"><span><span class="ai-target-context">${escapeHtml(item.label)}</span> <span class="ai-target-text">${escapeHtml(item.text)}</span></span></option>`).join("")}`;
  els.aiTarget.disabled = false;
  els.aiTarget.value = selected;
  els.generateProposals.disabled = !options.length || !bootstrap.ai.configured;
  syncAiLineTarget();
  syncBuildControls();
}

function newCoachConversation() {
  const now = new Date().toISOString();
  return { id: uid("chat"), createdAt: now, updatedAt: now, messages: [], draft: "", retryContent: "", status: { text: "", state: "" }, scrollTop: 0 };
}

function coachArchive(resumeId = store.current().id) {
  const cached = coachThreads.get(resumeId);
  if (cached) {
    if (cached.persistence.retired && !cached.restoringAfterDelete && store.data.resumes.some(resume => resume.id === resumeId)) {
      // Restore can reuse an ID while its old deletion is still queued. Keep a
      // new local draft on this same object until deletion finishes; never revive
      // the deleted conversations or allow the retired writer to save silently.
      cached.restoringAfterDelete = true;
      const first = newCoachConversation();
      cached.chats = [first];
      cached.activeId = first.id;
      cached.persistence.fail(new Error("The previous Coach history is still being deleted. Your new draft stays in this tab until recovery is ready."), true);
      const finish = () => {
        if (cached.persistence.pending) { void cached.persistence.pending.then(finish); return; }
        cached.restoringAfterDelete = false;
        if (coachThreads.get(resumeId) !== cached || !store.data.resumes.some(resume => resume.id === resumeId)) return;
        cached.persistence.retired = false;
        const { current } = cached.persistence.load();
        try {
          const marker = JSON.parse(current);
          cached.deletedHistory = marker?.version === 2 && marker.deleted === true && Object.keys(marker).every(key => ["version", "deleted"].includes(key));
        } catch { cached.deletedHistory = false; }
        cached.persistence.fail(new Error(cached.deletedHistory
          ? "This resume's previous Coach history was deleted. Choose Start new history to save your new chats and draft."
          : "Coach history changed during restoration. Download your local chats, then load the saved copy."), true);
      };
      finish();
    }
    return cached;
  }
  const first = newCoachConversation();
  const archive = { activeId: first.id, chats: [first] };
  archive.persistence = new CoachStorage({ storage: localStorage, locks: navigator.locks, resumeId,
    readDraft: () => serializeCoachArchive(archive),
    applySync: saved => {
      archive.chats = saved.chats.map(chat => {
        const current = archive.chats.find(item => item.id === chat.id);
        if (!current) return { ...chat, status: { text: "", state: "" } };
        // Keep session/message identities captured by in-flight Coach callbacks.
        for (const [key, value] of Object.entries(chat)) {
          if (JSON.stringify(current[key]) !== JSON.stringify(value)) current[key] = value;
        }
        return current;
      });
      archive.activeId = saved.activeId;
      queueMicrotask(() => {
        if (store.current().id === resumeId) { renderCoach(); renderCoachHistory(); }
      });
    }, onChange: showCoachStorageError });
  coachThreads.set(resumeId, archive);
  try {
    const { current, legacy } = archive.persistence.load();
    const raw = current ?? legacy;
    if (raw !== null) {
      if (raw.length > COACH_ARCHIVE_LIMIT) throw new Error("Saved chats exceed this browser's conversation limit.");
      const saved = JSON.parse(raw);
      if (current !== null && saved?.version === 2 && saved.deleted === true
          && Object.keys(saved).every(key => ["version", "deleted"].includes(key))) {
        archive.deletedHistory = true;
        throw new Error("This resume's previous Coach history was deleted. Choose Start new history to save chats for this restored resume.");
      }
      const chats = current !== null ? saved.chats : [{ ...first, ...saved }];
      if (!Array.isArray(chats) || !chats.length || (current !== null && saved.version !== 2)
        || chats.some(chat => !chat || typeof chat.id !== "string" || !Array.isArray(chat.messages)
          || typeof chat.draft !== "string" || chat.messages.some(message => !message
            || !["user", "assistant"].includes(message.role) || typeof message.content !== "string"))
        || new Set(chats.map(chat => chat.id)).size !== chats.length) throw new Error("Saved chats could not be read.");
      archive.chats = chats.map(chat => ({ ...newCoachConversation(), ...chat, status: { text: "", state: "" } }));
      archive.activeId = chats.some(chat => chat.id === saved.activeId) ? saved.activeId : chats[0].id;
    }
  } catch (error) {
    archive.persistence.fail(new Error(`${error.message} The saved data is unchanged.`), true);
  }
  // Chat selection is local to this tab; syncing it would move other tabs.
  try {
    const selected = sessionStorage.getItem(`wsp-resume-coach-selection:${resumeId}`);
    if (archive.chats.some(chat => chat.id === selected)) archive.activeId = selected;
  } catch { /* Browser settings may block optional tab preferences. */ }
  coachThreads.set(resumeId, archive);
  return archive;
}

function coachSession(resumeId = store.current().id) {
  const archive = coachArchive(resumeId);
  return archive.chats.find(chat => chat.id === archive.activeId);
}

function serializeCoachArchive(archive) {
  return JSON.stringify({ version: 2, activeId: archive.activeId, chats: archive.chats.map(({ status, retryApplyAutomatically, retryFindings, ...chat }) => chat) });
}

function showCoachStorageError() {
  const archive = coachThreads.get(store.current().id);
  const warning = $("#coach-storage-state");
  if (warning) {
    warning.textContent = archive?.persistence.error || "";
    warning.hidden = !warning.textContent;
  }
  const host = $("#coach-save-recovery");
  if (!host) return;
  const library = $("#resume-library-dialog");
  if (library?.open) {
    if (!library.contains(host)) $(".resume-library-toolbar", library).before(host);
  } else if (host.parentElement !== $(".save-notices")) $(".save-notices").append(host);
  host.dataset.pending = String([...coachThreads.values()].some(archive => archive.persistence.pending));
  const notices = [...coachThreads].filter(([, archive]) => archive.persistence.error);
  host.hidden = !notices.length;
  // Keep recovery controls stable during typing and navigation; rebuilding them
  // on each save would steal keyboard focus while the user downloads a draft.
  const markup = notices.map(([id, item]) => `<details class="coach-recovery-item" data-coach-recovery="${escapeHtml(id)}"><summary>Chat sync needs a review <span>Review</span></summary><p role="${item.persistence.error ? "alert" : "status"}">${escapeHtml(store.data.resumes.find(resume => resume.id === id)?.title || "Deleted resume")} — ${escapeHtml(item.persistence.error || "Saving Coach chats… Keep this tab open until saving finishes.")}</p><div class="recovery-actions"><button type="button" class="secondary" data-coach-recover="draft">Download local chats</button><button type="button" class="secondary" data-coach-recover="original">Download saved chats</button><button type="button" class="secondary" data-coach-recover="restart"${!item.deletedHistory || item.persistence.retired || item.persistence.pending ? " hidden" : ""}>Start new history</button><button type="button" class="secondary" data-coach-recover="reload"${item.deletedHistory || item.persistence.retired || item.persistence.pending ? " hidden" : ""}>Load saved chats</button><button type="button" class="secondary" data-coach-recover="retry"${item.persistence.blocked || item.persistence.pending ? " hidden" : ""}>Retry saving</button></div></details>`).join("");
  if (host.dataset.markup !== markup) { host.innerHTML = markup; host.dataset.markup = markup; }
  const historyWarning = $("#coach-history-storage-state");
  if (historyWarning) { historyWarning.textContent = archive?.persistence.error || ""; historyWarning.hidden = !historyWarning.textContent; }
}

function saveCoachSession(resumeId = store.current().id) {
  // Async callbacks must never create an archive that has been removed.
  const archive = coachThreads.get(resumeId);
  if (!archive) return Promise.resolve(false);
  try { sessionStorage.setItem(`wsp-resume-coach-selection:${resumeId}`, archive.activeId); }
  catch { /* Conversation persistence still runs if tab preferences are blocked. */ }
  return archive.persistence.save();
}

function coachConversationTitle(chat) {
  if (typeof chat.title === "string" && chat.title.trim() && chat.title.length <= 60) return chat.title;
  const first = chat.messages.find(message => message.role === "user");
  const text = (first?.display || first?.content)?.trim().replace(/\s+/g, " ");
  if (!text) return "New chat";
  return text.length <= 48 ? text : `${text.slice(0, 48).replace(/\s+\S*$/, "")}…`;
}

async function nameCoachConversation(chat, resumeId) {
  const first = chat.messages.find(item => item.role === "user");
  const message = first?.display || first?.content;
  if (!bootstrap.ai.configured || chat.title || coachTitleAttempts.has(chat)
      || !message?.trim() || message.length > 6000 || !chat.messages.some(item => item.role === "assistant")) return;
  coachTitleAttempts.add(chat);
  try {
    const result = await api("/api/chat-title", { message, resume: store.current() }, { signal: AbortSignal.timeout(12000) });
    if (typeof result.title !== "string" || !result.title.trim() || result.title.length > 60
        || chat.title || !coachThreads.get(resumeId)?.chats.includes(chat) || coachThreads.get(resumeId)?.persistence.retired) return;
    chat.title = result.title.trim();
    saveCoachSession(resumeId);
    if (resumeId === store.current().id) {
      // Update text in place so a late title never steals history's keyboard focus.
      const row = $(`[data-open-chat="${selectorValue(chat.id)}"]`);
      if (row) $("strong", row).textContent = chat.title;
      $(`[data-delete-chat="${selectorValue(chat.id)}"]`)?.setAttribute("aria-label", `Delete chat: ${chat.title}`);
    }
  } catch { /* Naming is optional; retain the local title and the complete conversation. */ }
}

function stopCoachForNavigation(resumeId = store.current().id) {
  const session = coachSession(resumeId);
  if (fixAllRun) fixAllRun.stopped = true;
  if (coachController) {
    coachController.abort();
    coachController = null;
    session.retryContent = session.messages.findLast(message => message.role === "user")?.content || "";
    if (!session.draft) session.draft = session.retryContent;
    session.status = { text: "Coach stopped when you left this chat. Your message is still here.", state: "warn" };
  }
  if (activeDictation?.target === els.coachInput) {
    voiceSession?.end();
    activeDictation = null;
    setStatus(els.coachVoiceState, "");
    els.coachVoiceState.hidden = true;
  }
  session.scrollTop = els.coachMessages.scrollTop;
  saveCoachSession(resumeId);
}

function selectCoachConversation(id) {
  const archive = coachArchive();
  if (!archive.chats.some(chat => chat.id === id)) return;
  stopCoachForNavigation();
  archive.activeId = id;
  renderCoach();
  els.coachInput.focus({ preventScroll: true });
}

function startCoachConversation() {
  const archive = coachArchive();
  const current = coachSession();
  stopCoachForNavigation();
  if (current.messages.length || current.draft.trim()) {
    const chat = newCoachConversation();
    archive.chats.push(chat);
    archive.activeId = chat.id;
  }
  renderCoach();
  els.coachInput.focus({ preventScroll: true });
}

function renderCoachHistory() {
  const archive = coachArchive();
  $("#coach-history-storage-state").textContent = archive.persistence.error;
  $("#coach-history-storage-state").hidden = !archive.persistence.error;
  $("#coach-history-list").innerHTML = [...archive.chats].sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)))
    .map(chat => {
      const title = coachConversationTitle(chat);
      return `<li><button type="button" class="quiet coach-history-open" data-open-chat="${escapeHtml(chat.id)}"${chat.id === archive.activeId ? ' aria-current="true"' : ""}><strong>${escapeHtml(title)}</strong></button><button type="button" class="quiet icon-button" data-delete-chat="${escapeHtml(chat.id)}" aria-label="Delete chat: ${escapeHtml(title)}"><svg class="trash-icon" viewBox="352 411 420 517" aria-hidden="true"><g fill="currentColor"><path fill-rule="evenodd" d="M 509 412.4 H 613 A 49 49 0 0 1 662 461.4 V 520 H 460 V 461.4 A 49 49 0 0 1 509 412.4 Z M 509.5 446.15 H 613 A 15.75 15.75 0 0 1 628.75 461.9 V 520 H 493.75 V 461.9 A 15.75 15.75 0 0 1 509.5 446.15 Z"/><path fill-rule="evenodd" d="M 380.8346452527265 526 L 411.66366972488163 890.9570542777625 A 39.7998882016973 39.7998882016973 0 0 0 451.3223135324578 927.4068570758612 H 671.1743323625078 A 40.21435708649969 40.21435708649969 0 0 0 711.2380400733621 890.6701199139295 L 742.8922265520567 526 Z M 412.7317946776617 526 L 442.92791215573175 885.2914965603677 A 10.147057926947987 10.147057926947987 0 0 0 453.03932289882306 894.5887560657266 H 669.0060393041441 A 10.665593099242344 10.665593099242344 0 0 0 679.6308651897143 884.8548018771808 L 711.0970840548257 526 Z"/><rect x="353" y="489.5" width="418" height="55.5" rx="16.5"/><path d="M 487.361281630412 618.0985829357593 L 491.61217931884295 822.5718582812453" fill="none" stroke="currentColor" stroke-width="32.97565706253614" stroke-linecap="round"/><path d="M 562.1619621613684 617.4687133088793 L 562.1411352480626 823.2593392408234" fill="none" stroke="currentColor" stroke-width="32.05872884830559" stroke-linecap="round"/><path d="M 636.0689215906457 617.9957449174074 L 631.9804623957384 822.5469787739853" fill="none" stroke="currentColor" stroke-width="33.075153909813466" stroke-linecap="round"/></g></svg></button></li>`;
    }).join("");
}

function deleteCoachConversation(id) {
  const archive = coachArchive();
  const chat = archive.chats.find(item => item.id === id);
  if (!chat || !confirm(`Delete chat “${coachConversationTitle(chat)}” and its ${chat.messages.length} messages${chat.draft.trim() ? " and unsent draft" : ""}? This cannot be undone.`)) return;
  if (archive.activeId === id) stopCoachForNavigation();
  archive.chats = archive.chats.filter(item => item.id !== id);
  if (!archive.chats.length) archive.chats.push(newCoachConversation());
  if (archive.activeId === id) archive.activeId = archive.chats[0].id;
  renderCoach();
  renderCoachHistory();
  $("[data-open-chat]", $("#coach-history-list"))?.focus();
}

function coachGradeMarkup(message) {
  const grade = message.grade;
  if (!grade || !(grade.score === null || Number.isInteger(grade.score) && grade.score >= 0 && grade.score <= 100) || !Array.isArray(grade.criteria) || !Array.isArray(grade.priorities)) return "";
  const criteria = grade.criteria.slice(0, 5).filter(item => item && typeof item.label === "string" && typeof item.reason === "string" && (item.rating === null || Number.isInteger(item.rating) && item.rating >= 0 && item.rating <= 4));
  const priorities = grade.priorities.slice(0, 5).filter(item => item && typeof item.issue === "string" && typeof item.action === "string");
  const strengths = Array.isArray(grade.strengths) ? grade.strengths.filter(value => typeof value === "string").slice(0, 3) : [];
  const oldRubric = grade.rubricVersion !== bootstrap.gradeRubricVersion;
  const stale = oldRubric || grade.resumeId !== store.current().id || grade.revision !== store.current().revision || !grade.sourceHash || grade.sourceHash !== message.context?.sourceHash || Boolean(analysis?.assessmentContext && !reviewGradeIsCurrent(grade));
  return `<section class="coach-grade" aria-label="AI checklist"><header><h3>AI checklist</h3><strong>${grade.score ?? "—"}${grade.score === null ? "" : "<span> / 100</span>"}</strong></header>
    ${grade.score === null ? '<p class="coach-grade-note">Some checks need your review. A complete score is not available.</p>' : ""}
    ${stale ? `<p class="coach-grade-note" role="status">${oldRubric ? "Scoring rubric updated. This is a previous assessment." : "Resume changed since this review."} Request a new assessment.</p>` : ""}
    <ol class="coach-grade-priorities">${priorities.map(item => `<li><strong>${escapeHtml(item.issue)}</strong><p>${escapeHtml(item.action)}</p>${item.nodeId && findNode(store.current(), item.nodeId) ? `<button type="button" class="quiet compact" data-grade-node="${escapeHtml(item.nodeId)}">Show in resume</button>` : ""}</li>`).join("")}</ol>
    <details class="coach-grade-details"><summary>Assessment details</summary>${grade.explanation ? `<p>${escapeHtml(grade.explanation)}</p>` : ""}${strengths.length ? `<h4>What works</h4><ul>${strengths.map(value => `<li>${escapeHtml(value)}</li>`).join("")}</ul>` : ""}<dl>${criteria.map(item => `<div><dt>${escapeHtml(item.label)} <span>${item.rating === null ? "Unscored" : `${item.rating} / 4`}</span></dt><dd>${escapeHtml(item.reason)}</dd></div>`).join("")}</dl></details></section>`;
}

function syncCoachContext() {
  const selected = selectedPreviewNodeId || RESUME_ROOT_ID;
  const entireResume = selected === RESUME_ROOT_ID;
  const description = $("#coach-selection-description");
  const bullet = selectionNode(selected)?.type === "bullet";
  const selectedText = cleanInline(selectionNode(selected)?.text);
  const label = bullet ? selectedText : selectionLabel(selected);
  description.textContent = entireResume ? "Full resume available" : `Focus: ${[selectionLineLabel(), label].filter(Boolean).join(" · ")}`;
  description.title = entireResume ? "" : `Focus: ${selectionLabel(selected)}. Coach can use the full resume.`;
  description.hidden = entireResume;
  if (els.aiTarget.value !== selected) {
    if (![...els.aiTarget.options].some(option => option.value === selected)) renderAiTargets();
    else { els.aiTarget.value = selected; syncAiFitControls(); }
  }
}

function coachDraftStale(message) {
  return message.context?.revision !== store.current().revision || message.context?.updatedAt !== store.current().updatedAt;
}

function coachChangeDescription(change) {
  if (change.kind === "delete-section") return `Delete ${change.sectionTitle || nodeName(change.targetId)}${change.hidden ? " (hidden section)" : ""}`;
  if (change.kind === "add-section") return `Add ${change.sectionTitle}`;
  if (change.kind === "add-entry") return `Add ${change.fields?.organization || change.fields?.label || "entry"}`;
  if (change.kind === "remove-item") return `Remove ${change.itemTitle || nodeName(change.targetId)}`;
  if (change.kind === "set-visibility") return `${change.visible ? "Show" : "Hide"} ${change.itemTitle || nodeName(change.targetId)}`;
  if (change.kind === "set-formatting") return `${change.field.startsWith("role") ? "Role text · " : ""}${DESIGN_FIELDS[change.field]?.label || change.field}`;
  const name = id => id === store.current().id ? "Resume" : findNode(store.current(), id) ? nodeName(id) : "Resume item";
  if (change.kind === "reorder") return `${name(change.targetId)}: ${change.orderedIds.map(name).join(" → ")}`;
  if (change.kind === "move-activity") return `Move ${name(change.targetId)} to ${name(change.destinationId)}`;
  return `${name(change.targetId)} · ${intakeChangeSummary(change)}`;
}

function coachRequestedValue(change, proposal) {
  if (["delete-section", "rename-section"].includes(change.kind)) return true;
  if (!["replace-field", "set-formatting"].includes(change.kind) || change.kind === "replace-field" && typeof change.value !== "string") return false;
  if (change.evidenceIds?.includes("applied-history")) return true;
  const words = text => String(text ?? "").normalize("NFKC").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
  const request = words(proposal.sourceText);
  const field = change.kind === "set-formatting" ? DESIGN_FIELDS[change.field] : null;
  const value = words(field?.binary ? (change.value ? "on" : "off") : field?.options?.[change.value] || change.value);
  // Literal requested values need no rationale; inferred choices keep theirs.
  return Boolean(value && /\b(change|set|update|replace|rename|correct|make|use|switch)\b/.test(request)
    && ` ${request} `.includes(` ${value} `));
}

async function loadCoachRenderer() {
  if (renderCoachRichText || coachRendererLoading) return;
  coachRendererLoading = loadCoachRichText();
  try {
    renderCoachRichText = await coachRendererLoading;
    coachMarkup = "";
    renderCoach();
  } catch {
    // The conversation stays readable as escaped text if optional formatting fails.
  } finally { coachRendererLoading = null; }
}

// In-flight text belongs to the request, never to saved conversation history.
const coachStreams = new WeakMap();

function updateCoachStream(session, text) {
  coachStreams.set(session, text);
  const transcript = els.coachMessages;
  const article = transcript.querySelector("[data-coach-stream]");
  if (!article || !text) { renderCoach(); return; }
  const follow = transcript.scrollHeight - transcript.scrollTop - transcript.clientHeight < 48;
  article.querySelector(".coach-rich-text").innerHTML = coachReplyMarkup({ content: text });
  if (follow) transcript.scrollTop = transcript.scrollHeight;
}

async function coachRunRequest(path, payload, signal, onReply) {
  const response = await fetch(path, { method: "POST", headers: {
    "content-type": "application/json", accept: "text/event-stream",
  }, body: JSON.stringify(payload), signal });
  if (!response.ok || !response.headers.get("content-type")?.includes("text/event-stream")) {
    const result = await response.json().catch(() => null);
    if (!response.ok || !result) {
      const error = new Error(result?.error?.message || "Coach could not connect. Try again.");
      error.code = result?.error?.code || "REQUEST_FAILED";
      throw error;
    }
    return result;
  }
  if (!response.body) throw new Error("Coach could not start the response. Try again.");
  const reader = response.body.getReader(), decoder = new TextDecoder();
  let buffer = "", result;
  try {
    while (true) {
      const { value, done } = await reader.read();
      signal.throwIfAborted();
      buffer += decoder.decode(value, { stream: !done });
      let boundary;
      while ((boundary = /\r?\n\r?\n/.exec(buffer))) {
        const frame = buffer.slice(0, boundary.index);
        buffer = buffer.slice(boundary.index + boundary[0].length);
        const data = frame.split(/\r?\n/).filter(line => line.startsWith("data:")).map(line => line.slice(5).trimStart()).join("\n");
        if (!data) continue;
        let event;
        try { event = JSON.parse(data); } catch { throw new Error("Coach sent an unreadable response. Try again."); }
        if (event.type === "reply") {
          if (typeof event.text !== "string" || event.text.length > 6000) throw new Error("Coach returned an invalid response. Try again.");
          onReply(event.text);
        } else if (event.type === "result") {
          if (!event.result || typeof event.result !== "object" || Array.isArray(event.result)) throw new Error("Coach sent an unreadable response. Try again.");
          result = event.result;
        } else if (event.type === "error") {
          const error = new Error(typeof event.error === "string" ? event.error : "Coach could not finish the response. Try again.");
          error.code = event.code;
          throw error;
        }
      }
      if (result) return result;
      if (done) throw new Error("Coach’s connection ended before the response finished. Try again.");
      if (buffer.length > 10000000) throw new Error("Coach returned an invalid response. Try again.");
    }
  } finally { await reader.cancel().catch(() => {}); reader.releaseLock(); }
}

function coachReplyMarkup(message) {
  return renderCoachRichText ? renderCoachRichText(message.content) : `<p>${escapeHtml(message.content).replace(/\n/g, "<br>")}</p>`;
}

function coachJobMarkup(message, index) {
  if (!message.jobContext) return "";
  try { jobFields(message.jobContext); } catch { return ""; }
  const evidence = message.jobEvidence && message.researchRevision === store.current().revision && findNode(store.current(), message.jobEvidence);
  return `<div class="issue-actions"><button type="button" class="primary" data-coach-job-tailor="${index}" ${coachController ? "disabled" : ""}>Tailor for job</button>${evidence ? `<button type="button" class="secondary" data-coach-job-evidence="${escapeHtml(message.jobEvidence)}">Show in resume</button>` : ""}</div>`;
}

function coachAppliedChanges(message) {
  const ids = Array.isArray(message.appliedChangeIds) ? message.appliedChangeIds : message.proposal?.changes?.filter(change => !message.excludedChanges?.includes(change.id)).map(change => change.id) || [];
  return message.proposal?.changes?.filter(change => ids.includes(change.id)) || [];
}

function coachAppliedSummary(message) {
  const changes = coachAppliedChanges(message);
  if (!changes.length) return "Changes applied.";
  const describe = change => {
    const target = change.itemTitle || nodeName(change.targetId);
    if (change.kind === "replace-field") return `Updated ${change.field === "date" ? "dates" : change.field === "text" ? "wording" : change.field === "value" ? "details" : change.field} for ${target}`;
    if (change.kind === "set-formatting") return `Changed ${coachChangeDescription(change).toLowerCase()}`;
    if (change.kind === "delete-section") return `Removed ${change.sectionTitle || target} section`;
    if (change.kind === "add-section") return `Added ${change.sectionTitle} section`;
    if (change.kind === "add-entry") return `Added ${change.fields?.organization || change.fields?.label || "entry"}`;
    if (change.kind === "remove-item") return `Removed ${target}`;
    if (change.kind === "set-visibility") return `${change.visible ? "Showed" : "Hid"} ${target}`;
    if (change.kind === "add-bullet") return `Added a bullet to ${target}`;
    if (change.kind === "refine-bullet") return `Updated ${target}`;
    if (change.kind === "rename-section") return `Renamed ${target} section`;
    return coachChangeDescription(change);
  };
  const labels = changes.slice(0, 2).map(describe);
  return changes.length === 1 ? `${labels[0]}.`
    : `${changes.length} of ${message.proposal.changes.length} changes applied: ${labels.join("; ")}${changes.length > 2 ? "; and more" : ""}.`;
}

function coachCanUndoApplied(message) {
  return message.applied && message.appliedRevision === store.current().revision
    && message.appliedStateToken === store.stateToken()
    && store.undoStack.at(-1)?.revision === message.context?.revision
    && !docsWorkspace?.active();
}

function coachComparisonValue(change, value) {
  if (value === undefined) return "The original value was not saved with this draft.";
  if (change.kind !== "set-formatting") return escapeHtml(value || "No text");
  const field = DESIGN_FIELDS[change.field];
  if (!Object.hasOwn(DESIGN_FIELDS, change.field) || !validDesignValue(change.field, value)) return "Value unavailable";
  if (field.binary) return value ? "On" : "Off";
  if (field.color && /^#[0-9a-f]{6}$/i.test(value)) {
    const color = value.toUpperCase();
    return `<span class="coach-color-swatch" style="--swatch:${color}" aria-hidden="true"></span>${color === "#000000" ? "Black · " : ""}${color}`;
  }
  const label = field.options?.[value];
  if (label) return escapeHtml(label);
  const unit = designDisplayValue(change.field, 72) === 1 ? "in" : field.unit || "";
  return escapeHtml(`${designDisplayValue(change.field, value)} ${unit}`.trim());
}

function coachReviewMatches(message) {
  const proposal = message.proposal;
  return !message.reviewRejected && (!proposal?.runId || (proposal.visualReview?.status === "pass"
    && sameOrderedIds(proposal.visualReview.selectedChangeIds || [], proposal.changes.filter(change => !message.excludedChanges?.includes(change.id)).map(change => change.id))));
}

async function runCoachWorkingCopy(payload, controller, session, stateToken, permissionVersion) {
  let runId;
  const current = () => !controller.signal.aborted && coachController === controller && session === coachSession()
    && stateIsCurrent(stateToken) && permissionVersion === coachPermissionVersion;
  const cancel = () => {
    coachStreams.delete(session);
    if (runId) void fetch("/api/coach-run/cancel", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ runId }), keepalive: true }).catch(() => {});
  };
  const timer = setTimeout(() => controller.abort(), payload.proposal ? 95000 : 185000);
  const staleCheck = setInterval(() => { if (!current()) controller.abort(); }, 200);
  controller.signal.addEventListener("abort", cancel, { once: true });
  try {
    const onReply = text => {
      if (!current()) { controller.abort(); controller.signal.throwIfAborted(); }
      if (!payload.proposal) updateCoachStream(session, text);
    };
    let result = await coachRunRequest("/api/coach-run/start", payload, controller.signal, onReply);
    runId = result.runId;
    while (["editing", "checking", "reviewing"].includes(result.state)) {
      if (!current()) { cancel(); throw new Error("The resume or permissions changed. Nothing was applied."); }
      const text = result.state === "reviewing" ? "Inspecting the draft page…" : result.state === "checking" ? "Checking your selected changes…"
        : result.iteration ? "Refining the response…" : "Working on your request…";
      session.status = { text, state: "loading" };
      renderCoach();
      result = await coachRunRequest("/api/coach-run/step", { runId, sequence: result.sequence }, controller.signal, onReply);
    }
    if (!current()) { cancel(); throw new Error("The resume or permissions changed. Nothing was applied."); }
    if (!["ready", "complete"].includes(result.state)) throw new Error("Coach could not finish checking the draft. Nothing was applied.");
    if (result.preview && result.proposal) {
      const preview = result.preview;
      if ([preview.before, preview.after].every(value => typeof value === "string" && value.startsWith("data:image/png;base64,") && value.length < 4000000)) {
        if (coachPagePreviews.size >= 4) coachPagePreviews.delete(coachPagePreviews.keys().next().value);
        coachPagePreviews.set(result.proposal.proposalHash, preview);
      }
    }
    return result;
  } finally {
    if (coachController === controller) coachStreams.delete(session);
    clearTimeout(timer); clearInterval(staleCheck);
    controller.signal.removeEventListener("abort", cancel);
  }
}

async function checkCoachSelection(index) {
  if (!coachEditsAllowed() || coachController) return;
  const session = coachSession(), message = session.messages[index];
  if (!message?.proposal || message.applied || coachDraftStale(message)) return;
  const selectedChangeIds = message.proposal.changes.filter(change => !message.excludedChanges?.includes(change.id)).map(change => change.id);
  if (!selectedChangeIds.length) return;
  const stateToken = store.stateToken(), permissionVersion = coachPermissionVersion;
  const controller = new AbortController(); coachController = controller;
  message.reviewRejected = true;
  session.status = { text: "Checking your selected changes…", state: "loading" };
  renderCoach();
  try {
    const result = await runCoachWorkingCopy({resume: deepClone(store.current()), proposal: message.proposal, selectedChangeIds, permission: coachPermission}, controller, session, stateToken, permissionVersion);
    if (!result.proposal) throw new Error(result.reply || "The selected changes need revision.");
    message.proposal = result.proposal;
    message.reviewRejected = false;
    session.status = { text: "Selected changes checked. Review the preview, then apply.", state: "ok" };
  } catch (error) {
    session.status = { text: error.name === "AbortError" ? "Checking stopped. Nothing was applied." : `${error.message} Nothing was applied.`, state: "warn" };
  } finally {
    if (coachController === controller) { coachController = null; renderCoach(); }
  }
}

async function openCoachPagePreview(index) {
  const session = coachSession(), message = session.messages[index];
  if (!message?.proposal || coachDraftStale(message)) return;
  if (!coachPagePreviews.has(message.proposal.proposalHash)) await checkCoachSelection(index);
  if (session !== coachSession() || message !== session.messages[index] || coachDraftStale(message)) return;
  const preview = coachPagePreviews.get(message.proposal.proposalHash);
  if (!preview || !coachReviewMatches(message)) return;
  const dialog = $("#coach-page-preview");
  dialog.dataset.proposalHash = message.proposal.proposalHash;
  dialog.classList.remove("is-actual-size");
  $("#coach-page-zoom").textContent = "Actual size";
  $("#coach-page-image").src = preview.after;
  $("#coach-page-image").alt = "Resume with the selected proposed changes";
  $$('[data-coach-page-version]', dialog).forEach(button => button.setAttribute("aria-pressed", String(button.dataset.coachPageVersion === "after")));
  $(`[data-coach-page-preview="${index}"]`)?.focus({ preventScroll: true });
  dialog.showModal();
}

function coachDraftMarkup(message, index) {
  const proposal = message.proposal;
  if (proposal?.schemaVersion !== "coach-1" || !Array.isArray(proposal.changes) || !proposal.changes.length || proposal.changes.length > 24
    || proposal.changes.some(change => !change || typeof change.id !== "string" || typeof change.targetId !== "string"
      || (change.kind === "set-formatting" && (typeof change.field !== "string" || !Object.hasOwn(DESIGN_FIELDS, change.field) || !validDesignValue(change.field, change.value)))
      || (change.kind === "reorder" && (!Array.isArray(change.orderedIds) || change.orderedIds.some(id => typeof id !== "string")))
      || (change.bullets !== undefined && (!Array.isArray(change.bullets) || change.bullets.some(bullet => !bullet || typeof bullet.text !== "string"))))) return "";
  if (!Array.isArray(message.excludedChanges)) message.excludedChanges = [];
  const measures = Array.isArray(proposal.layout?.bullets) ? proposal.layout.bullets.filter(bullet => bullet && typeof bullet.text === "string") : [];
  const applied = message.applied === true;
  const appliedCurrent = applied && message.appliedRevision === store.current().revision;
  const stale = coachDraftStale(message);
  const disabled = applied || stale || Boolean(coachController) || coachPermission === "read-only";
  const reviewMatches = coachReviewMatches(message);
  const pendingSelection = !applied && !stale && Boolean(coachController);
  const shownChanges = applied ? coachAppliedChanges(message) : proposal.changes;
  const changeMarkup = shownChanges.map((change, changeIndex) => {
      const label = escapeHtml(change.kind === "replace-field" ? nodeName(change.targetId) : coachChangeDescription(change));
      const excluded = message.excludedChanges.includes(change.id);
      const requested = coachRequestedValue(change, proposal);
      const compactField = (change.kind === "set-formatting" || change.kind === "replace-field" && change.field !== "text") && String(change.value).length <= 120;
      const comparisonId = `coach-comparison-${index}-${changeIndex}`;
      // An old draft must never present today's resume text as its original wording.
      const original = change.originalValue ?? (!applied && !stale ? findNode(store.current(), change.targetId)?.node?.[change.field] : undefined);
      return `<div class="coach-draft-change">
        <header class="coach-change-heading${pendingSelection ? " is-pending" : ""}">${disabled ? `<h4>${label}</h4>${excluded && (applied || pendingSelection) ? `<span class="coach-change-state">${applied ? "Not applied" : "Not selected"}</span>` : ""}` : `<label><input type="checkbox" data-coach-change="${escapeHtml(change.id)}"${excluded ? "" : " checked"} /><span>${label}</span></label>`}</header>
        ${compactField ? `<dl class="coach-field-comparison" aria-label="Compare ${escapeHtml(change.kind === "set-formatting" ? "formatting" : change.field === "date" ? "dates" : "details")} for ${label}">
          <div><dt>Before</dt><dd>${coachComparisonValue(change, original)}</dd></div>
          <div><dt>After</dt><dd>${coachComparisonValue(change, change.value)}</dd></div>
        </dl>` : ["replace-field", "set-formatting"].includes(change.kind) ? `<div class="coach-comparison">
          <div class="coach-comparison-switch" role="group" aria-label="Compare ${change.kind === "set-formatting" ? "formatting" : "wording"} for ${label}">
            <button type="button" data-coach-version="before" aria-pressed="false" aria-controls="${comparisonId}-before">Before</button>
            <button type="button" data-coach-version="after" aria-pressed="true" aria-controls="${comparisonId}-after">After</button>
          </div>
          <div aria-live="polite" aria-atomic="true">
            <p id="${comparisonId}-before" class="coach-draft-text" data-coach-wording="before" hidden><span class="visually-hidden">Before: </span>${coachComparisonValue(change, original)}</p>
            <p id="${comparisonId}-after" class="coach-draft-text" data-coach-wording="after"><span class="visually-hidden">After: </span>${coachComparisonValue(change, change.value)}</p>
          </div>
        </div>` : change.text ? `<p class="coach-draft-text">${escapeHtml(change.text)}</p>` : ""}
        ${change.kind === "delete-section" ? `<p class="coach-draft-text">Removes this section and ${Number.isInteger(change.removedItemCount) ? change.removedItemCount : "all"} item${change.removedItemCount === 1 ? "" : "s"} inside it. Undo restores them.</p>` : ""}
        ${change.kind === "add-entry" ? `<dl class="coach-field-comparison">${Object.entries(change.fields || {}).filter(([, value]) => value).map(([field, value]) => `<div><dt>${escapeHtml(field === "gpa" ? "GPA" : field[0].toUpperCase() + field.slice(1))}</dt><dd>${escapeHtml(value)}</dd></div>`).join("")}</dl>` : ""}
        ${change.bullets ? `<ul>${change.bullets.map(bullet => `<li>${escapeHtml(bullet.text)}</li>`).join("")}</ul>` : ""}
        ${!requested && change.rationale ? `<details class="coach-change-reason"><summary><span>Why this change</span><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m9 5 7 7-7 7"/></svg></summary><p>${escapeHtml(change.rationale)}</p>
        ${measures.filter(bullet => bullet.nodeId === change.targetId || bullet.text === change.text || change.bullets?.some(item => item.text === bullet.text)).map(bullet => `<p class="coach-draft-fit">${bullet.lines} line${bullet.lines === 1 ? "" : "s"} · ${bullet.characters} characters · PDF checked</p>`).join("")}</details>` : ""}
      </div>`;
    }).join("");
  return `<section class="coach-draft" data-coach-draft="${index}" aria-label="${applied ? "Applied resume changes" : "Proposed resume changes"}">
    <h3>${applied ? appliedCurrent ? "Changes applied" : "Applied to an earlier version" : proposal.changes.length === 1 && proposal.changes[0].kind === "set-formatting" ? `${escapeHtml(coachChangeDescription(proposal.changes[0]))} change` : "Review changes"}</h3>
    ${applied ? `<p class="coach-applied-summary">${escapeHtml(coachAppliedSummary(message))}</p>` : ""}
    ${applied && !appliedCurrent || !applied && stale ? `<p>${applied ? "The resume has changed since this draft was applied." : "Earlier resume version. Ask Coach for an updated draft."}</p>` : ""}
    ${proposal.runId && !applied && !reviewMatches ? `<p class="coach-review-summary">Check the selected changes to prepare your preview.</p><div class="coach-review-actions"><button type="button" class="quiet" data-check-coach="${index}"${disabled || proposal.changes.every(change => message.excludedChanges?.includes(change.id)) ? " disabled" : ""}>Check selected changes</button></div>` : ""}
    ${applied ? `<div class="coach-applied-actions"><details class="coach-applied-comparison"><summary>Compare ${shownChanges.length === 1 ? "change" : `${shownChanges.length} changes`}</summary><div>${changeMarkup}</div></details>${coachCanUndoApplied(message) ? `<button type="button" class="quiet compact" data-undo-coach="${index}" aria-label="Undo these applied Coach changes">Undo</button>` : ""}</div>` : changeMarkup}
    ${proposal.layout?.remainingOverflow && !applied ? `<p class="coach-draft-fit">Existing layout issues remain elsewhere. Exports stay blocked until they are resolved.</p>` : ""}
    ${applied ? "" : `<footer class="coach-draft-actions">
      ${proposal.runId && reviewMatches ? `<button type="button" class="secondary" data-coach-page-preview="${index}"${stale || coachController || (!coachPagePreviews.has(proposal.proposalHash) && !coachEditsAllowed()) ? " disabled" : ""}>Preview changes</button>` : ""}
      <button type="button" class="primary" data-apply-coach="${index}"${disabled || !reviewMatches || proposal.changes.every(change => message.excludedChanges?.includes(change.id)) ? " disabled" : ""}>${coachPermission === "read-only" ? "Read only — edits disabled" : proposal.changes.length === 1 && proposal.changes[0].kind === "set-formatting" ? `Apply ${escapeHtml(coachChangeDescription(proposal.changes[0]).toLowerCase())} change` : "Apply selected changes"}</button>
    </footer>`}
  </section>`;
}

function coachChangeOwner(resume, nodeId) {
  let found = findNode(resume, nodeId);
  if (!found) return null;
  while (found.parent && !(["experience", "education"].includes(found.node.type) && !Object.hasOwn(found.node, "entries"))) {
    if (Object.hasOwn(found.parent, "entries")) break;
    found = findNode(resume, found.parent.id);
  }
  const { id, type, organization = "", role = "" } = found.node;
  return { id, type, organization, role };
}

function coachAppliedChangeContext(resume, messages) {
  // The latest applied edit is the only implicit reversal target, even when it
  // falls outside the conversational message window or cannot safely be reversed.
  const message = messages.findLast(item => item.role === "assistant" && item.applied === true);
  const proposal = message?.proposal;
  if (!proposal || proposal.resumeId !== resume.id || !Array.isArray(proposal.changes) || proposal.changes.length > 24
      || proposal.changes.some(change => !change || typeof change.id !== "string")) return;
  const excluded = Array.isArray(message.excludedChanges) ? message.excludedChanges : [];
  const selected = Array.isArray(message.appliedChangeIds) ? message.appliedChangeIds
    : proposal.changes.filter(change => !excluded.includes(change.id)).map(change => change.id);
  if (!selected.length || selected.length > 24 || selected.some(id => typeof id !== "string") || new Set(selected).size !== selected.length) return;
  let context = message.appliedChange;
  if (!context) {
    if (message.appliedRevision !== resume.revision) return;
    const changes = proposal.changes.filter(change => selected.includes(change.id));
    if (changes.some(change => change.kind !== "replace-field" || typeof change.originalValue !== "string")) return;
    context = { schemaVersion: "coach-history-1", resumeId: resume.id, baseRevision: proposal.revision,
      appliedRevision: message.appliedRevision,
      changes: changes.map(change => ({ targetId: change.targetId, field: change.field, before: change.originalValue, after: change.value })) };
  }
  if (context.resumeId !== resume.id || !Array.isArray(context.changes) || !context.changes.length || context.changes.length > 24
      || context.changes.length !== selected.length
      || context.changes.some(change => !change || typeof change.targetId !== "string" || typeof change.field !== "string"
        || typeof change.before !== "string" || typeof change.after !== "string"
        || Array.from(change.before).length > COACH_INPUT_LIMIT || Array.from(change.after).length > COACH_INPUT_LIMIT
        || !proposal.changes.some(item => selected.includes(item.id) && item.kind === "replace-field" && item.targetId === change.targetId && item.field === change.field)
        || findNode(resume, change.targetId)?.node?.[change.field] !== change.after
        || (change.owner && JSON.stringify(coachChangeOwner(resume, change.targetId)) !== JSON.stringify(change.owner)))) return;
  return deepClone(context);
}

async function applyCoachDraft(index, signal) {
  if (signal?.aborted || !coachEditsAllowed()) return;
  const permissionVersion = coachPermissionVersion;
  const session = coachSession();
  const message = session.messages[index];
  const proposal = message?.proposal;
  if (!proposal || message.applied || coachDraftStale(message) || coachController || !coachReviewMatches(message)) return;
  const selected = proposal.changes.filter(change => !message.excludedChanges?.includes(change.id)).map(change => change.id);
  if (!selected.length) return;
  const stateToken = store.stateToken();
  const beforeResume = deepClone(store.current());
  const controller = new AbortController();
  const cancel = () => controller.abort();
  signal?.addEventListener("abort", cancel, { once: true });
  coachController = controller;
  session.status = { text: "Checking the selected changes and page fit…", state: "loading" };
  renderCoach();
  els.coachInput.focus({ preventScroll: true });
  try {
    const result = await api("/api/validate-coach-edits", { resume: beforeResume, proposal, selectedChangeIds: selected, permission: coachPermission }, { signal: controller.signal });
    const authorized = () => coachPermission !== "read-only" && coachPermissionVersion === permissionVersion
      && coachController === controller && !controller.signal.aborted && stateIsCurrent(stateToken)
      && session === coachSession() && !message.applied
      && sameOrderedIds(selected, proposal.changes.filter(change => !message.excludedChanges?.includes(change.id)).map(change => change.id));
    if (!authorized() || !sameOrderedIds(result.selectedChangeIds, selected)) throw new Error("The resume or selection changed. Ask Coach for a fresh draft.");
    const formatting = Object.fromEntries(proposal.changes.filter(change => selected.includes(change.id) && change.kind === "set-formatting").map(change => [change.field, change.value]));
    await store.applyValidatedCandidate(result, { authorize: authorized, formatting });
    message.applied = true;
    message.appliedRevision = store.current().revision;
    message.appliedStateToken = store.stateToken();
    message.appliedChangeIds = [...selected];
    const appliedFields = proposal.changes.filter(change => selected.includes(change.id));
    if (appliedFields.every(change => change.kind === "replace-field" && typeof findNode(beforeResume, change.targetId)?.node?.[change.field] === "string")) {
      message.appliedChange = { schemaVersion: "coach-history-1", resumeId: beforeResume.id, baseRevision: beforeResume.revision,
        appliedRevision: store.current().revision,
        changes: appliedFields.map(change => ({ targetId: change.targetId, field: change.field,
          before: findNode(beforeResume, change.targetId).node[change.field], after: findNode(store.current(), change.targetId).node[change.field],
          owner: coachChangeOwner(store.current(), change.targetId) })) };
    }
    session.status = { text: `${selected.length} change${selected.length === 1 ? "" : "s"} applied. Undo restores the previous resume.`, state: "ok" };
    invalidateDerivedResults();
    renderAll({ preserveFocus: false });
    clearTimeout(saveTimer);
    store.dirty = true;
    await persistLibrary();
    session.status = { text: "Changes saved. Undo restores the previous resume.", state: "ok" };
    runAnalysis();
  } catch (error) {
    session.status = { text: message.applied ? "Changes applied but not saved. Keep this tab open and retry saving." : error.name === "AbortError" ? "Validation stopped. Nothing was applied." : `${error.message} Nothing was applied.`, state: "warn" };
  } finally {
    signal?.removeEventListener("abort", cancel);
    if (coachController === controller) {
      coachController = null;
      renderCoach();
      renderAnalysis();
      els.coachInput.focus({ preventScroll: true });
    }
  }
}

function renderCoach({ scrollToLatest = false } = {}) {
  if (!els.coachMessages) return;
  syncReviewFixControl();
  const session = coachSession();
  void nameCoachConversation(session, store.current().id);
  const changedResume = coachResumeId !== store.current().id || coachChatId !== session.id;
  const transcript = els.coachMessages;
  const nearEnd = transcript.scrollHeight - transcript.scrollTop - transcript.clientHeight < 40;
  coachResumeId = store.current().id;
  coachChatId = session.id;
  saveCoachSession();
  const { messages, status } = session;
  let markup = messages.length
    ? messages.map((message, index) => `<article class="coach-message ${escapeHtml(message.role)}" aria-label="${message.role === "user" ? "Your message" : "AI response"}">${message.role === "assistant" ? `<div class="coach-rich-text">${coachReplyMarkup(message)}</div>` : `<p>${escapeHtml(message.display || message.content)}</p>`}${coachGradeMarkup(message)}${coachDraftMarkup(message, index)}${coachJobMarkup(message, index)}</article>`).join("")
    : `<div class="coach-empty-state"><h2>Make your experience stand out.</h2><fieldset class="coach-starters" aria-label="Conversation starters"${bootstrap.ai.configured ? "" : ' disabled aria-describedby="ai-configuration"'}>
      <button type="button" class="coach-action" data-coach-prompt="Improve the selected line or bullet using only its existing facts. If nothing is selected, ask which activity to work on."><span class="coach-action-icon" data-icon="pen-line" aria-hidden="true"></span><span>Rewrite a bullet</span></button>
      <button type="button" class="coach-action" data-coach-prompt="Help me turn my notes into resume content. Ask me about my role, work, and results, then draft using only the facts I provide."><span class="coach-action-icon" data-icon="notebook-pen" aria-hidden="true"></span><span>Draft from notes</span></button>
      <button type="button" class="coach-action" data-coach-tailor><span class="coach-action-icon" data-icon="wand-sparkles" aria-hidden="true"></span><span>Tailor for a job</span></button>
      <button type="button" class="coach-action" data-coach-prompt="Help me adjust my resume’s formatting. Ask which colors, fonts, or spacing I want to change, then propose the changes for me to review."><span class="coach-action-icon" data-icon="palette" aria-hidden="true"></span><span>Adjust formatting</span></button>
    </fieldset></div>`;
  const streamingText = coachStreams.get(session);
  if (streamingText) markup += `<article class="coach-message assistant" data-coach-stream aria-label="AI response" aria-busy="true"><div class="coach-rich-text" inert>${coachReplyMarkup({ content: streamingText })}</div></article>`;
  const progress = fixAllRun && status.state === "loading" ? `Fixing ${fixAllRun.at} of ${fixAllRun.total}…` : status.text;
  if (status.state === "loading" && !streamingText) {
    markup += `<div class="coach-status coach-run-progress" data-state="loading"><span class="coach-spinner" aria-hidden="true"></span><span>${escapeHtml(progress)}</span></div>`;
  } else if (status.text && !["ok", "loading"].includes(status.state)) markup += `<p class="coach-status" role="status" data-state="${escapeHtml(status.state)}">${escapeHtml(status.text)}</p>`;
  // Announce progress and success without duplicating the change card visually.
  const responseStatus = $("#coach-response-status");
  const announcement = ["loading", "ok"].includes(status.state) ? progress : "";
  if (responseStatus.textContent !== announcement) responseStatus.textContent = announcement;
  // Keep the transcript mounted during unrelated resume renders and while reading history.
  if (coachMarkup !== markup || changedResume) {
    transcript.innerHTML = markup;
    coachMarkup = markup;
  }
  if (els.coachInput.value !== session.draft) els.coachInput.value = session.draft;
  syncCoachContext();
  syncCoachControls();
  // The welcome is a starting point, not a transcript to scroll to the latest message.
  if (!messages.length) transcript.scrollTop = 0;
  else if (changedResume || scrollToLatest || nearEnd) {
    transcript.scrollTop = changedResume ? session.scrollTop : transcript.scrollHeight;
  }
}

function syncCoachControls() {
  const loading = Boolean(coachController);
  els.aiConfiguration.hidden = bootstrap.ai.configured && bootstrap.ai.renderer?.available !== false;
  els.aiConfiguration.textContent = !bootstrap.ai.configured ? `${AI_OFF} Coach can’t reply, but editing, review checks and downloads still work.` : bootstrap.ai.renderer?.available === false ? "Restart the local server to restore resume previews." : "";
  const starters = $(".coach-empty-state", els.coachMessages);
  if (starters) {
    const wasHidden = starters.hidden;
    starters.hidden = Boolean(els.coachInput.value.trim()) || loading;
    if (wasHidden && !starters.hidden) els.coachMessages.scrollTop = 0;
  }
  for (const control of [$("#coach-line-limit"), els.aiTarget, els.aiFitMode, els.aiLineTarget, els.aiCharacterTarget, $("#coach-fit-margin")]) control.disabled = loading;
  const dictating = activeDictation?.target === els.coachInput;
  const tooLong = unicodeLength(els.coachInput.value) > COACH_INPUT_LIMIT;
  if (tooLong) {
    els.coachVoiceState.hidden = false;
    setStatus(els.coachVoiceState, "Shorten your message to 8,000 characters before sending. Your full draft is still here.", "limit");
  } else if (els.coachVoiceState.dataset.state === "limit") {
    els.coachVoiceState.hidden = true;
    setStatus(els.coachVoiceState, "");
  }
  els.coachMessages.setAttribute("aria-busy", String(loading));
  if (els.coachSend) {
    els.coachSend.disabled = !loading && (!bootstrap.ai.configured || bootstrap.ai.renderer?.available === false || dictating || tooLong || !els.coachInput?.value.trim());
    $("[data-coach-send-label]", els.coachSend).textContent = loading ? "Stop" : "Send";
    $(".coach-send-icon", els.coachSend).toggleAttribute("hidden", loading);
    $(".coach-stop-icon", els.coachSend).toggleAttribute("hidden", !loading);
    els.coachSend.setAttribute("aria-label", loading ? "Stop Coach response" : "Send message to Coach");
    els.coachSend.title = loading ? "Stop response" : !bootstrap.ai.configured ? AI_OFF : "Send message";
  }
  if (els.coachRetry) {
    els.coachRetry.hidden = loading || (!coachSession().retryContent && !coachSession().retryJob);
    els.coachRetry.disabled = dictating || !bootstrap.ai.configured || bootstrap.ai.renderer?.available === false;
  }
  if (els.coachMic) {
    const phase = dictating ? activeDictation.phase : "idle";
    els.coachMic.disabled = loading || !voiceSupported() || phase === "transcribing" || (Boolean(activeDictation) && !dictating);
    const label = dictating ? (phase === "transcribing" ? "Transcribing recording" : "Stop dictation") : "Dictate message";
    els.coachMic.dataset.state = phase;
    els.coachMic.setAttribute("aria-label", label);
    els.coachMic.setAttribute("aria-pressed", String(phase === "listening"));
    els.coachMic.title = voiceSupported() ? label : "Microphone capture is unavailable in this browser";
    $("span", els.coachMic).textContent = phase === "listening" ? "Recording" : "Dictate";
  }
  const live = voiceSession?.mode === "live" && voiceSession.phase !== "idle";
  // A starter sends as its own message and leaves a typed draft in the composer.
  $$("[data-coach-prompt], [data-coach-tailor]", $("#coach-panel-ask")).forEach((button) => { button.disabled = loading || dictating || live || bootstrap.ai.renderer?.available === false; });
  $("#coach-live").hidden = dictating || live;
  $("#coach-live").disabled = loading || !voiceSupported();
  $(".voice-live-controls").hidden = !live;
  els.coachSend.hidden = live;
  els.coachInput.placeholder = live ? "Type…" : "Ask Coach…";
  if (live) {
    const muteLabel = voiceSession.muted ? "Unmute microphone" : "Mute microphone";
    $("#coach-live-mute").setAttribute("aria-pressed", String(voiceSession.muted));
    $("#coach-live-mute").setAttribute("aria-label", muteLabel);
    $("#coach-live-mute").title = muteLabel;
  }
  $("#coach-recording").hidden = !dictating || live;
  $("#coach-mic").hidden = live;
  syncCoachOrb();
  syncCoachVoiceFeedback();
  syncReviewFixControl();
  syncReviewAssessmentControl();
  resizeCoachInput();
}

function coachOrbVisual({ phase, muted, loading, error, supported }) {
  if (phase === "listening" && muted) return { state: "disabled", label: "Microphone muted" };
  if (phase === "starting") return { state: "connecting", label: "Opening microphone…" };
  if (phase === "connecting") return { state: "connecting", label: "Connecting…" };
  if (phase === "listening") return { state: "listening", label: "Listening" };
  if (phase === "speaking") return { state: "speaking", label: "Coach is speaking" };
  if (phase === "thinking") return { state: "thinking", label: "Coach is thinking" };
  if (phase === "transcribing") return { state: "thinking", label: "Transcribing…" };
  if (loading) return { state: "thinking", label: "Coach is thinking" };
  if (error) return { state: "error", label: "Voice needs attention" };
  return supported ? { state: "idle", label: "Voice ready" } : { state: "disabled", label: "Voice unavailable" };
}

function syncCoachOrb() {
  const active = activeDictation?.target === els.coachInput;
  const { state, label } = coachOrbVisual({
    phase: active ? activeDictation.phase : "idle",
    muted: active && Boolean(voiceSession?.muted), loading: Boolean(coachController),
    error: !els.coachVoiceState.hidden && els.coachVoiceState.dataset.state === "error", supported: voiceSupported(),
  });
  if (!["listening", "speaking"].includes(state)) coachOrbLevel.current = 0;
  $("#coach-live-session").dataset.state = state;
  const caption = $("#coach-live-label");
  if (caption.textContent !== label) caption.textContent = label;
  coachOrb?.update(state, $("#coach-voice-palette").value);
}

function setCoachOrbVisible(visible) {
  $("#coach-live-session").hidden = !visible;
  const button = $("#coach-orb-toggle");
  const label = visible ? "Hide voice orb" : "Show voice orb";
  button.setAttribute("aria-expanded", String(visible));
  button.setAttribute("aria-label", label);
  button.title = label;
  resizeCoachInput();
}

function initializeCoachOrb() {
  const palette = $("#coach-voice-palette");
  let orbVisible = true;
  try {
    orbVisible = localStorage.getItem(VOICE_ORB_VISIBILITY_KEY) !== "hidden";
    const saved = localStorage.getItem(VOICE_PALETTE_KEY);
    if ([...palette.options].some(option => option.value === saved)) palette.value = saved;
  } catch { /* Cosmetic preferences are optional; keep WSP blue & mint. */ }
  setCoachOrbVisible(orbVisible);
  $("#coach-orb-toggle").addEventListener("click", () => {
    const visible = $("#coach-live-session").hidden;
    setCoachOrbVisible(visible);
    try { localStorage.setItem(VOICE_ORB_VISIBILITY_KEY, visible ? "visible" : "hidden"); } catch { /* Still hide/show for this visit. */ }
  });
  palette.addEventListener("change", () => {
    try { localStorage.setItem(VOICE_PALETTE_KEY, palette.value); } catch { /* Still apply colors for this visit. */ }
    syncCoachOrb();
  });
  // Preload is non-blocking: a GPU/bundle failure must never stop the editor.
  import("./wsp-voice.mjs").then(({ mountVoiceOrb }) => {
    coachOrb = mountVoiceOrb($(".voice-orb"), coachOrbLevel);
    syncCoachOrb();
  }).catch(() => { $(".voice-orb").dataset.renderer = "fallback"; });
  window.addEventListener("pagehide", event => { if (!event.persisted) coachOrb?.destroy(); });
}

function syncCoachVoiceFeedback() {
  const status = els.coachVoiceState;
  const visible = !status.hidden && Boolean(status.textContent);
  $("#coach-voice-feedback").hidden = !visible;
  const limit = status.dataset.state === "limit";
  $("#coach-voice-feedback-title").textContent = limit ? "Message too long"
    : /microphone|permission|site settings/i.test(status.textContent) ? "Microphone access needed"
    : /credits|billing/i.test(status.textContent) ? "Voice billing needs attention" : "Voice couldn’t connect";
  const retry = $("#coach-voice-retry");
  retry.hidden = limit;
  retry.disabled = Boolean(coachController || activeDictation) || !voiceSupported() || (lastCoachVoiceMode !== "live" && !voiceSupported());
}

function dismissCoachVoiceFeedback() {
  setStatus(els.coachVoiceState, "");
  els.coachVoiceState.hidden = true;
  syncCoachControls();
  els.coachInput.focus({ preventScroll: true });
}

function resizeCoachInput() {
  if (!els.coachInput || !els.coachInput.getClientRects().length) return;
  els.coachInput.style.height = "auto";
  const panel = $("#coach-panel-ask");
  const chrome = $(".coach-composer-dock").offsetHeight - els.coachInput.offsetHeight;
  // Leave a readable portion of the conversation above a long draft on short screens.
  const limit = clamp(panel.clientHeight - chrome - 80, 44, 160);
  const height = Math.min(els.coachInput.scrollHeight, limit);
  els.coachInput.style.height = `${height}px`;
  els.coachInput.style.overflowY = els.coachInput.scrollHeight > height ? "auto" : "hidden";
}

function syncCoachVisibility() {
  const visible = !els.coachInput.closest("[inert], [hidden]") && els.coachInput.getClientRects().length;
  if (!visible && activeDictation) voiceSession?.end();
  if (visible) {
    void loadCoachRenderer();
    resizeCoachInput();
    const session = coachSession();
    els.coachMessages.scrollTop = session.messages.length ? session.scrollTop : 0;
  }
}

function openCoachConversation() {
  $("#coach-options").open = false;
  syncCoachVisibility();
  syncCoachContext();
}

function prepareCoachRequest(prompt, nodeId = selectedPreviewNodeId || RESUME_ROOT_ID, { send = false } = {}) {
  if (coachController || activeDictation) {
    toast("Finish the current Coach response or recording first.", "warn");
    return;
  }
  selectTab("ai");
  openCoachConversation();
  if (els.coachInput.value.trim()) {
    toast("Your draft is still here. Send or clear it before starting another request.");
    els.coachInput.focus({ preventScroll: true });
    return;
  }
  selectPreviewNode(nodeId);
  if (send) { void sendCoachMessage({ prompt }); return; } // Starters send at once.
  els.coachInput.value = prompt;
  els.coachInput.dispatchEvent(new Event("input"));
  els.coachInput.focus({ preventScroll: true });
}

function syncBuildControls() {
  if (!els.buildDraft) return;
  const target = intakeTargetIds()[0];
  $("#intake-guidance").textContent = target
    ? `Writing for ${nodeName(target)}. Describe what you did and the result. Review the draft before applying it.`
    : "Include the organization, your role, and the outcome. Coach uses these facts to draft changes for your review.";
  const pending = Boolean(intakeController || intakeValidationController);
  els.buildDraft.disabled = pending || !bootstrap.ai.configured || !els.intakeNotes.value.trim();
  els.buildDraft.textContent = intakeController ? "Building draft…" : "Build draft";
  if (els.intakeMic) els.intakeMic.disabled = pending || !voiceSupported();
}

// display: what the student's bubble shows instead of a long app-written prompt (the Coach always gets the prompt).
async function sendCoachMessage({ retry = false, mode = "auto", prompt = "", display = "", voice = null, signal, applyAutomatically = false, findings = null } = {}) {
  const session = coachSession();
  if (retry) {
    mode = session.retryMode || "auto";
    applyAutomatically = session.retryApplyAutomatically === true;
    findings = session.retryFindings;
  }
  if (applyAutomatically && (coachPermission === "read-only" || store.current().documentRef)) return;
  const composerAtStart = els.coachInput?.value || "";
  const content = (retry ? session.retryContent : prompt || composerAtStart.trim()).trim();
  if (!retry && !voice && !coachController && !activeDictation && /^(?:(?:can|could|would) you (?:please )?|please )?(?:help(?: me)? )?tailor(?: (?:my|this|the))?(?: resume)?(?: (?:to|for) (?:a |the |this )?job)?[.!?]*$/i.test(content)) {
    openCloneDialog(store.current().id, { browse: true, coach: true });
    return;
  }
  if (!content || unicodeLength(content) > COACH_INPUT_LIMIT || coachController || !bootstrap.ai.configured || bootstrap.ai.renderer?.available === false
      || signal?.aborted || (voice && voice !== voiceSession) || (!voice && activeDictation?.target === els.coachInput)) return;
  els.coachVoiceState.hidden = true;
  setStatus(els.coachVoiceState, "");
  const preservedDraft = (retry || prompt) && composerAtStart.trim() !== content ? composerAtStart : "";
  const resume = deepClone(store.current());
  const stateToken = store.stateToken();
  const selectionId = selectedPreviewNodeId || RESUME_ROOT_ID;
  const permission = coachPermission, permissionVersion = coachPermissionVersion;
  const automaticApply = applyAutomatically || permission === "auto";
  let automaticApplyIndex = null;
  let appAction = null;
  let assistantMessage;
  const line = selectedTextPart();
  const selectedLine = line ? { start: line.start, end: line.end, text: line.text } : null;
  const selectedBullet = findNode(resume, selectionId)?.node;
  const maxLines = selectedBullet?.type === "bullet" ? aiTargetLines(selectionId) : Number($("#coach-line-limit").value) || 2;
  const messages = session.messages;
  const focus = selectionId !== RESUME_ROOT_ID && findNode(resume, selectionId)
    ? { resumeId: resume.id, revision: resume.revision, nodeId: selectionId, label: cleanInline(selectionLabel(selectionId)).slice(0, 120), ...(selectedLine ? { selectedLine } : {}) } : null;
  if (!retry && !voice && messages.at(-1)?.role === "user" && messages.at(-1).content === content) messages.pop();
  if (!retry && !voice) messages.push({ role: "user", content, ...(display ? { display } : {}), ...(focus ? { focus } : {}) });
  // The voice transcript is already in the conversation. Exclude any spoken
  // acknowledgement after it so the editing request still ends with the user.
  const requestMessages = voice ? messages.slice(0, messages.findLastIndex(message => message.role === "user" && message.content === content) + 1) : messages;
  if (!requestMessages.length) return;
  session.updatedAt = new Date().toISOString();
  session.draft = preservedDraft;
  session.retryContent = "";
  session.retryJob = null;
  session.retryApplyAutomatically = applyAutomatically;
  // The Coach reads what the score panel flags (ATS misses, quality findings) with every request, as data.
  findings ??= currentFindings();
  session.retryFindings = findings;
  const controller = new AbortController();
  const cancel = () => controller.abort();
  signal?.addEventListener("abort", cancel, { once: true });
  coachController = controller;
  coachAssessmentController = mode === "grade" ? controller : null;
  session.status = { text: mode === "grade" ? "Reviewing your resume…" : "Preparing your response…", state: "loading" };
  const focusComposer = [els.coachSend, els.coachRetry].includes(document.activeElement);
  renderCoach({ scrollToLatest: true });
  renderAnalysis();
  if (focusComposer) els.coachInput.focus({ preventScroll: true });
  try {
    const result = await runCoachWorkingCopy({
      resume,
      maxLines,
      mode,
      permission,
      ...(selectedLine ? { selectedLine } : {}),
      ...(selectionId !== RESUME_ROOT_ID ? { selectedNodeId: selectionId } : {}),
      ...(findings.length && mode !== "grade" ? { findings: findings.map(({ id, ...finding }) => finding) } : {}),
      messages: requestMessages.slice(-COACH_MESSAGE_LIMIT).map(message => ({
        role: message.role, content: message.content, grade: message.grade, context: message.context,
        ...(message.role === "user" && message.focus ? { focus: message.focus } : {}),
        ...(message.role === "assistant" && message.proposal ? { proposalState: message.applied === true ? "applied" : coachDraftStale(message) ? "stale" : "pending" } : {}),
      })),
      appliedChange: coachAppliedChangeContext(resume, messages),
    }, controller, session, stateToken, permissionVersion);
    if (coachController !== controller || controller.signal.aborted || session !== coachSession()) return;
    if (!stateIsCurrent(stateToken)) {
      session.retryContent = content;
      session.retryMode = mode;
      if (mode !== "grade" && !session.draft) session.draft = content;
      session.status = { text: "The resume changed. Send again for current guidance.", state: "warn" };
      return;
    }
    const reply = result.reply || result.message || result.content;
    if (typeof reply !== "string" || !reply.trim()) throw new Error("Coach returned an empty response. Try again.");
    if (reply.length > 6000) throw new Error("Coach returned a response that was too long. Try again.");
    // Automatic edits keep the structure; a Fix may also remove the item its finding says to remove, or the section
    // holding only that item (both checked server-side).
    const findingRemoval = change => findings.length === 1 && (change.kind === "remove-item" || change.kind === "delete-section"
      && resume.sections.find(section => section.id === change.targetId)?.entries?.map(entry => entry.id).join() === findings[0].nodeId);
    if (applyAutomatically && result.proposal?.changes.some(change => !["replace-field", "set-formatting", "reorder"].includes(change.kind) && !findingRemoval(change))) {
      throw new Error("This draft changes the resume’s structure. Nothing was applied. Ask Coach for a specific edit instead.");
    }
    bootstrap.ai.status = result.context?.status || "Request succeeded";
    bootstrap.ai.code = "";
    assistantMessage = { role: "assistant", content: reply, ...(result.proposal ? { proposal: result.proposal } : {}), ...(result.grade ? { grade: result.grade } : {}), ...(result.context ? { context: result.context } : {}) };
    messages.push(assistantMessage);
    if (result.appAction && permission === "auto" && !applyAutomatically) appAction = result.appAction;
    if (result.proposal && automaticApply && coachPermission !== "read-only" && coachPermissionVersion === permissionVersion) automaticApplyIndex = messages.length - 1;
    if (result.grade) [checkStep, reviewDetail, revealReviewAi] = ["page", "analysis", true];
    session.updatedAt = new Date().toISOString();
    session.status = applyAutomatically && !result.proposal
      ? { text: "No changes applied. See Coach’s response for details.", state: "" } : { text: "", state: "" };
    session.retryContent = "";
  } catch (error) {
    if (coachController !== controller) return;
    session.retryContent = content;
    session.retryMode = mode;
    if (mode !== "grade" && !session.draft) session.draft = content;
    if (!stateIsCurrent(stateToken)) session.status = { text: "The resume changed. Send again for current guidance. Your message is still here.", state: "warn" };
    else if (error.name === "AbortError") session.status = { text: "Coach stopped. Your message is still here.", state: "warn" };
    else session.status = { text: error.message, state: "error" };
  } finally {
    signal?.removeEventListener("abort", cancel);
    if (coachController === controller) {
      const restoreFocus = [els.coachSend, els.coachRetry, els.coachInput].includes(document.activeElement);
      coachController = null;
      coachAssessmentController = null;
      renderCoach();
      renderAnalysis();
      if (restoreFocus) els.coachInput.focus({ preventScroll: true });
    }
  }
  if (automaticApplyIndex !== null && automaticApply && coachPermission !== "read-only" && coachPermissionVersion === permissionVersion
      && session === coachSession() && stateIsCurrent(stateToken)) await applyCoachDraft(automaticApplyIndex, signal);
  if (appAction && !signal?.aborted && coachPermission === "auto" && coachPermissionVersion === permissionVersion
      && session === coachSession() && stateIsCurrent(stateToken)) {
    try { assistantMessage.content = await executeCoachAppAction(appAction); }
    catch (error) { assistantMessage.content = error.message || "I couldn’t open that view. Try again."; }
    renderCoach();
  }
  if (voice) return {
    status: assistantMessage?.applied ? (storageError ? "applied_not_saved" : "applied")
      : signal?.aborted || ["error", "warn"].includes(session.status.state) ? "error"
      : assistantMessage?.proposal ? "review_required" : "response",
    reply: ["error", "warn"].includes(session.status.state) ? session.status.text : assistantMessage?.content,
    changes: assistantMessage?.proposal?.changes.map(coachChangeDescription) || [],
  };
}

async function executeCoachAppAction(command) {
  if (coachPermission !== "auto") throw new Error("Choose Full control to control the app from chat.");
  if (!command || !["open", "undo", "redo"].includes(command.action)) throw new Error("That app action is unavailable.");
  if (command.action !== "open") {
    if (command.target || command.nodeId) throw new Error("That history action is unavailable.");
    if (docsWorkspace.active()) throw new Error("Use the document’s Undo or Redo control while editing the document.");
    if (els[command.action].disabled) return `There is nothing to ${command.action}.`;
    undoResumeChange(command.action === "redo");
    clearTimeout(saveTimer);
    await persistLibrary();
    return command.action === "redo" ? "Redid the last change." : "Undid the last change.";
  }
  const labels = { resume: "Resume", coach: "Coach", design: "Design", preview: "Preview", review: "Review", document: "document editor", library: "resume library", jobs: "Jobs", contacts: "Contacts", firms: "Firms", "follow-ups": "Follow-ups", settings: "Coach settings", history: "chat history", versions: "version history", download: "download formats" };
  if (!Object.hasOwn(labels, command.target)) throw new Error("That app view is unavailable.");
  if (command.nodeId && (command.target !== "resume" || !findNode(store.current(), command.nodeId))) throw new Error("That resume item is no longer available.");
  await docsWorkspace.flush();
  crmWorkspace.hide();
  for (const dialog of $$("dialog[open]")) dialog.close();
  const tab = { resume: "content", coach: "ai", design: "design", review: "score" }[command.target];
  if (tab) selectTab(tab, { focus: true });
  else if (command.target === "preview") selectWorkspaceMode("preview", { focus: true });
  else if (command.target === "document") await docsWorkspace.switchMode("docs");
  else if (command.target === "library") openResumeLibrary();
  else if (command.target === "jobs") await openCloneDialog(store.data.activeResumeId, { browse: true });
  else if (["contacts", "firms", "follow-ups"].includes(command.target)) crmWorkspace.show(command.target === "follow-ups" ? "tasks" : command.target);
  else if (command.target === "settings") { selectTab("ai"); $("#coach-options").open = true; }
  else if (command.target === "history") { renderCoachHistory(); $("#coach-history-dialog").showModal(); }
  else if (command.target === "versions") { renderVersions(); $("#version-history-dialog").showModal(); }
  else if (command.target === "download") setDownloadOpen(true);
  if (command.nodeId) {
    selectPreviewNode(command.nodeId);
    const target = editorDisclosureFor(command.nodeId);
    if (target) { revealEditorTarget(target); setDisclosure(target, true); target.scrollIntoView({ block: "nearest" }); $("summary", target)?.focus({ preventScroll: true }); }
  }
  if (command.target !== "coach") {
    let back = $("#coach-return");
    if (!back) {
      back = document.createElement("button"); back.id = "coach-return"; back.type = "button";
      back.className = "secondary coach-return"; back.textContent = "Back to Coach";
      back.addEventListener("click", async () => {
        try {
          for (const dialog of $$("dialog[open]")) dialog.close();
          crmWorkspace.hide();
          if (docsWorkspace.active()) await docsWorkspace.switchMode("ai");
          setDownloadOpen(false); selectTab("ai"); $("#coach-options").open = false;
          back.hidden = true; els.coachInput.focus();
        } catch (error) { toast(error.message, "error"); }
      });
    }
    const modal = $("dialog:modal");
    (modal || document.body).append(back); back.hidden = false;
    modal?.addEventListener("close", () => { if (modal.contains(back)) document.body.append(back); }, { once: true });
  }
  return `Opened ${command.nodeId ? nodeName(command.nodeId) : labels[command.target]}.`;
}

function renderVersions() {
  const versions = store.versions();
  els.versionList.innerHTML = versions.length ? versions.map((version) => `<article class="version-item"><div><strong>${escapeHtml(version.label)}</strong><time datetime="${escapeHtml(version.createdAt)}">${escapeHtml(new Date(version.createdAt).toLocaleString())}</time></div><button type="button" class="quiet compact" data-version-id="${escapeHtml(version.id)}">Restore</button></article>`).join("") : `<p class="empty-state">No saved versions.</p>`;
}

function renderAll({ preserveFocus = true } = {}) {
  clearDragState();
  const focus = preserveFocus ? captureFocus() : null;
  renderHeader();
  renderReviewFlags();
  renderEditor();
  renderPreview();
  renderAiTargets();
  renderCoach();
  renderVersions();
  renderConsistency();
  retainFieldDrafts();
  restoreFocus(focus);
  scheduleAnalysis();
  docsWorkspace?.open().catch(error => docsWorkspace.reportError(error));
}

async function persistLibrary() {
  setStatus(els.saveState, "Saving…", "saving");
  try {
    const token = store.stateToken();
    if (docsWorkspace?.active()) await docsWorkspace.flush();
    else await store.saveNow();
    if (token !== store.stateToken()) renderSyncedLibrary();
    storageError = null;
    setStatus(els.saveState, store.dirty ? "Unsaved changes" : "Saved", store.dirty ? "saving" : "ok");
    renderStorageState();
  } catch (error) {
    storageFailure(error);
    throw error;
  }
}

function renderSyncedLibrary() {
  // External content invalidates proposal tokens; retain focus and local field
  // drafts while updating the document and any open library.
  invalidateDerivedResults();
  renderAll();
  if (els.resumeLibraryDialog.open) renderResumeLibrary();
}

function syncLibraryFromStorage() {
  if (docsWorkspace?.active() && docsWorkspace.dirty) return;
  try {
    if (store.syncLatest()) {
      storageError = null;
      renderSyncedLibrary();
      renderStorageState();
      if (store.dirty) scheduleSave();
      else setStatus(els.saveState, "Saved", "ok");
    }
  } catch (error) { clearTimeout(saveTimer); storageFailure(error); }
}

function storageFailure(error) {
  storageError = error;
  setStatus(els.saveState, store.conflict ? "Review sync" : "Saving needs attention", "error");
  renderStorageState();
}

function renderStorageState() {
  const recovery = store.recovery;
  const conflict = store.conflict;
  const panel = $("#storage-recovery");
  panel.hidden = !recovery && !conflict && !storageError;
  syncExportControls();
  if (panel.hidden) return;
  $("#storage-recovery-title").textContent = recovery ? "Recover your resume library" : conflict ? "Two edits need a review" : "Saving needs attention";
  $("#storage-recovery-message").textContent = recovery
    ? "The original stored data is preserved. Download it before choosing a recovery action."
    : conflict ? "The same content changed in two tabs. Your edits are kept here; the other version is saved. Back up this copy before choosing which to keep."
    : `${storageError?.message || "Storage is unavailable."} Keep this tab open and retry. Your draft is preserved.`;
  $("#recovery-original").hidden = !recovery;
  $("#recovery-safe-copy").hidden = !recovery;
  $("#recovery-reset").hidden = !recovery;
  $("#recovery-reload").hidden = !conflict;
  $("#recovery-retry").textContent = recovery ? "Retry recovery" : "Retry save";
  $("#recovery-retry").hidden = Boolean(conflict);
}

function scheduleSave() {
  store.dirty = true;
  clearTimeout(saveTimer);
  if (store.recovery || store.conflict) { renderStorageState(); return; }
  setStatus(els.saveState, "Saving…", "saving");
  saveTimer = setTimeout(() => persistLibrary().catch(() => {}), 650);
}

function fieldDraftKey(target) {
  return `${store.current().id}:${target.id || `${target.dataset.nodeId}:${target.dataset.field}`}`;
}

function fieldError(target, error) {
  const key = fieldDraftKey(target);
  if (error) {
    rejectedDrafts.set(key, { value: target.matches("input, textarea") ? target.value : target.textContent, message: error.message });
    target.setAttribute("aria-invalid", "true");
    target.setAttribute("aria-errormessage", target === els.resumeTitle ? "rename-state" : "field-draft-state");
  } else {
    rejectedDrafts.delete(key);
    target.removeAttribute("aria-invalid");
    target.removeAttribute("aria-errormessage");
  }
  if (target === els.resumeTitle) {
    const status = $("#rename-state");
    status.hidden = !error;
    status.textContent = error ? `Not saved: ${error.message} Your full title is retained for correction.` : "";
    $("#rename-help").hidden = Boolean(error);
  }
  const messages = [...rejectedDrafts].filter(([id]) => id.startsWith(`${store.current().id}:`)).map(([, draft]) => draft.message);
  const status = $("#field-draft-state");
  status.hidden = !messages.length;
  status.textContent = messages.length ? `Not saved: ${[...new Set(messages)].join(" ")} Your full input is retained for correction.` : "";
  syncExportControls();
}

function retainFieldDrafts() {
  for (const target of $$("input, textarea, [data-node-id][data-field]")) {
    const draft = rejectedDrafts.get(fieldDraftKey(target));
    if (!draft) continue;
    if (target.matches("input, textarea")) target.value = draft.value;
    else target.textContent = draft.value;
    fieldError(target, { message: draft.message });
  }
}

function updateInput(target, mutation) {
  try {
    mutation();
    fieldError(target);
    invalidateDerivedResults();
    scheduleAnalysis();
    scheduleSave();
    return true;
  } catch (error) { fieldError(target, error); return false; }
}

function issueAction(issue, { askAi = true, resolve = false } = {}) {
  // resolve: the Resume checks row link, "Resolve" for every action.
  const look = resolve ? "text-button" : "secondary compact";
  const name = issue.title || issue.label;
  const named = resolve && name ? ` aria-label="Resolve: ${escapeHtml(name)}"` : "";
  if (["add-section", "add-entry"].includes(issue.action) && ["personal", "education", "experience", "skills"].includes(issue.sectionType)) {
    return `<button type="button" class="${look}" data-check-add="${issue.action}" data-node-id="${escapeHtml(issue.nodeId || "")}" data-section-type="${issue.sectionType}"${named}>${resolve ? "Resolve" : issue.action === "add-section" ? "Add section" : "Add details"}</button>`;
  }
  if (issue.rule === "missing-experience-bullets") {
    return `<button type="button" class="${look}" data-add-issue-bullet="${escapeHtml(issue.nodeId)}"${named}>${resolve ? "Resolve" : "Add bullet"}</button>`;
  }
  if (resolve) return `<button type="button" class="text-button" data-issue-node="${escapeHtml(issue.nodeId)}" data-issue-field="${escapeHtml(issue.field)}"${named}>Resolve</button>`;
  const found = findNode(store.current(), issue.nodeId);
  const ai = askAi && bootstrap.ai.configured && found?.node.type === "bullet" && issue.field === "text"
    ? `<button type="button" class="secondary compact" data-issue-ai="${escapeHtml(issue.nodeId)}">Ask AI</button>`
    : "";
  return `<button type="button" class="secondary compact" data-issue-node="${escapeHtml(issue.nodeId)}" data-issue-field="${escapeHtml(issue.field)}">${found?.node.type === "bullet" && issue.field === "text" ? "Edit bullet" : "Edit field"}</button>${ai}`;
}

function scoreRingSvg(score) {
  const tone = score === null ? "unavailable" : score >= 80 ? "good" : score >= 60 ? "okay" : "poor";
  return `<svg viewBox="0 0 40 40" data-tone="${tone}" aria-hidden="true"><circle class="score-track" cx="20" cy="20" r="17"/><circle class="score-progress" cx="20" cy="20" r="17" pathLength="100" stroke-dasharray="100" stroke-dashoffset="${score === null ? 100 : 100 - score}"/></svg>`;
}

// Contact details alone are not a resume: no number until another section has words in it.
const hasText = value => typeof value === "string" ? Boolean(value.trim()) && !isBulletGuide(value)
  : Array.isArray(value) ? value.some(hasText)
  : value && typeof value === "object" ? Object.entries(value).some(([key, item]) => !["id", "type", "label"].includes(key) && hasText(item)) : false;
const scorable = resume => resume.sections.some(section => section.type !== "personal" && !section.hidden && hasText(section.entries));

// One not-scored treatment ("—" and a plain reason): the importer couldn't read contact or an education or
// experience section (the server withholds the score by the same rule), or there is nothing to score yet.
function notScored(resume) {
  const sections = new Map(resume.sections.map(section => [section.id, section]));
  const part = unreadParts(resume).find(item => item.part === "contact" || ["education", "experience"].includes(sections.get(item.part)?.type))?.part;
  if (part) return { scope: "Not scored", caption: `Couldn’t read ${part === "contact" ? "your contact details" : `your ${sections.get(part).title || "untitled"} section`} from this file, so there’s no score yet. Paste the text instead.` };
  return scorable(resume) ? null : { scope: "Add content to score", caption: "Not scored yet. Add a summary, education, experience or skills to see a score." };
}

function jobMatchScore() {
  return Number.isFinite(jobMatch?.score) ? jobMatch.score : null;
}

// The number shown is the Resume score (content, layout and the ATS read of the PDF), with AI on or off. The AI
// quality grade is shown on the Whole page step and never changes it.
const ATS_CAPTION = "Resume score: your content, layout and how an ATS reads your PDF.";
function displayedScore() {
  return analysis?.ats?.score ?? null;
}

function scoreUpdating() {
  return analysisStateToken !== store.stateToken();
}

// What the score panel flags right now, for the Coach: ATS misses, quality findings and spelling, each only while current.
function currentFindings() {
  const stateToken = store.stateToken();
  return scoreFindings(analysisStateToken === stateToken ? analysis?.ats : null,
    bootstrap?.ai?.configured && qualityStateToken === stateToken && qualityReview?.resumeId === store.current().id ? qualityReview : null);
}

// "Fix with AI" for these findings: the chat request goes through the Coach's propose, check and apply flow, so
// the student applies the proposal (or "Fix resume with AI" applies it under their permission and Undo).
function fixWithAi(findings, { applyAutomatically = false } = {}) {
  if (coachController || activeDictation || store.current().documentRef || !coachEditsAllowed()) return;
  const only = findings.length === 1 ? findings[0].nodeId : "";
  selectPreviewNode(only && findNode(store.current(), only) ? only : RESUME_ROOT_ID);
  selectTab("ai");
  openCoachConversation();
  const display = !findings.length ? "Fix my resume" : findings.length > 1 ? "Fix the problems in my resume checks"
    : findings[0].label ? `Fix “${findings[0].label}” from my resume checks` : "Fix a problem from my resume checks";
  return sendCoachMessage({ mode: "chat", applyAutomatically, prompt: fixPrompt(findings, { noQuestions: applyAutomatically }), display, findings });
}

// "Fix resume with AI": the first eight findings one at a time through the single Fix, applying each change the
// Coach's check passes (Undo restores) and moving on after an item it can't change or that fails. The Coach makes what
// the existing facts support without asking. An item that changed nothing leaves no messages of its own; the summary
// counts the changes (their replies above show them) and lists what needs the student's facts (also a partial fix
// whose reply names a missing fact) and what failed. A finding on a field this run already changed is left
// for the next check; Stop or leaving the chat ends the run. The score and quality review refresh once, at the end.
async function fixAllWithAi() {
  const blocked = () => coachController || activeDictation || store.current().documentRef || !coachEditsAllowed();
  if (fixAllRun || blocked()) return;
  const session = coachSession(), resumeId = store.current().id;
  // Marked as started before any wait, so a second click can't start another run.
  const run = fixAllRun = { at: 0, total: 0, stopped: false };
  // The AI review's findings count only once it matches this version: wait for it (starting it now, or joining the
  // one in flight) instead of sending the whole resume while the panel still lists items to fix.
  const stateToken = store.stateToken();
  if (bootstrap.ai.configured && qualityStateToken !== stateToken && !(qualityError && qualityErrorToken === stateToken)) {
    clearTimeout(qualityTimer);
    syncReviewFixControl();
    await runQualityReview();
  }
  if (run.stopped || session !== coachSession() || store.current().id !== resumeId || blocked()) {
    fixAllRun = null;
    syncReviewFixControl();
    return;
  }
  const findings = currentFindings().slice(0, 8);
  if (!findings.length) {
    fixAllRun = null;
    return void fixWithAi([], { applyAutomatically: true });
  }
  run.total = findings.length;
  let changed = 0;
  const needsInput = [], failed = [], later = [], touched = new Set();
  try {
    for (const finding of findings) {
      if (run.stopped || session !== coachSession() || store.current().id !== resumeId) break;
      run.at += 1;
      if (touched.has(`${finding.nodeId}:${finding.field}`) || finding.nodeId && !findNode(store.current(), finding.nodeId)) { later.push(finding); continue; }
      const start = session.messages.length;
      await fixWithAi([finding], { applyAutomatically: true });
      const reply = session.messages.slice(start).findLast(message => message.role === "assistant");
      if (reply?.applied) {
        const applied = reply.proposal.changes.filter(change => reply.appliedChangeIds.includes(change.id));
        changed += applied.length;
        for (const change of applied) touched.add(`${change.targetId}:${change.field}`);
        if (/\?|\b(?:add|share|need|needs|tell me)\b/i.test(reply.content)) needsInput.push(finding);
      } else {
        if (!run.stopped) (reply && !["error", "warn"].includes(session.status.state) ? needsInput : failed).push(finding);
        // Nothing changed: drop this item's request and reply (always the newest messages; indexes are read at render).
        session.messages.splice(start);
      }
      // A skipped item puts its request back in the composer for a retry; the run moves on instead.
      if (session.draft === fixPrompt([finding], { noQuestions: true })) session.draft = "";
      session.retryContent = "";
      renderCoach();
    }
  } finally {
    fixAllRun = null;
    if (session === coachSession()) {
      const list = items => items.map(item => `\n- ${item}`).join("");
      const finding = item => `${item.label ? `${item.label}: ` : ""}${item.problem}`;
      const stopped = run.at < run.total || run.stopped ? `Stopped after ${run.at} of ${run.total}. ` : "";
      session.messages.push({ role: "assistant", content: [
        `${stopped}${changed ? `Changed ${changed} item${changed === 1 ? "" : "s"}. Undo restores each one.` : "Nothing changed."}`,
        needsInput.length ? `Needs your own facts:${list(needsInput.map(finding))}` : "",
        failed.length ? `Couldn’t fix here, so try Fix with AI on each:${list(failed.map(finding))}` : "",
        later.length ? `Already changed in this run, so check again before fixing:${list(later.map(finding))}` : "",
      ].filter(Boolean).join("\n\n") });
      session.status = { text: `${stopped}${changed} changed, ${needsInput.length + failed.length + later.length} left for you.`, state: "ok" };
      renderCoach({ scrollToLatest: true });
    }
    runAnalysis();
  }
}

function renderScoreShortcut({ failed = false } = {}) {
  const button = $("#preview-score");
  const reason = notScored(store.current());
  const score = failed || reason || store.current().documentRef ? null : displayedScore();
  const updating = score !== null && scoreUpdating();
  const match = jobMatchScore();
  const scope = updating ? "Updating…" : match === null ? reason?.scope || "" : `Job match ${match}`;
  const spoken = `Resume score ${reason ? `not scored. ${reason.caption}` : score === null ? "unavailable" : `${score} of 100`}${match === null ? "" : `, job match ${match} of 100`}${updating ? ", updating" : ""}`;
  button.lastElementChild.innerHTML = `Resume score${scope ? `<small class="score-scope">${scope}</small>` : ""}`;
  button.setAttribute("aria-label", `${spoken.replace(/\.$/, "")}. Open resume checks`);
  button.querySelector(".score-gauge").innerHTML = `${scoreRingSvg(score)}<span>${score ?? "—"}</span>`;
  // Phones hide the preview shortcut; the Review tab carries the number instead.
  const review = $("#workspace-tab-inspector");
  review.setAttribute("aria-label", `Review. ${spoken}`);
}

function reviewGradeIsCurrent(grade) {
  const expected = analysis?.assessmentContext;
  return Boolean(!store.current().documentRef && analysisStateToken === store.stateToken() && grade && expected
    && ["resumeId", "revision", "sourceHash", "rubricVersion", "asOfDate", "provider", "model", "promptVersion", "rendererVersion"]
      .every(key => expected[key] !== undefined && grade[key] === expected[key]));
}

function latestReviewGrade() {
  const messages = [...coachArchive().chats].sort((a, b) => b.updatedAt.localeCompare(a.updatedAt))
    .flatMap(chat => [...chat.messages].reverse());
  const valid = messages.filter(message => message.grade?.resumeId === store.current().id
    && message.grade.rubricVersion === bootstrap.gradeRubricVersion
    && message.grade.checklistVersion === bootstrap.checklistVersion && Array.isArray(message.grade.checks)
    && message.grade.checks.length >= 5 && message.grade.checks.every(check => check && Object.hasOwn(REVIEW_CHECK_STATUSES, check.status) && typeof check.title === "string")
    && (message.grade.score === null || Number.isInteger(message.grade.score) && message.grade.score >= 0 && message.grade.score <= 100) && Array.isArray(message.grade.criteria)
    && message.grade.criteria.length > 0 && message.grade.criteria.every(item => item?.id && typeof item.reason === "string" && Number.isFinite(item.weight) && item.weight > 0 && (item.rating === null || (Number.isInteger(item.rating) && item.rating >= 0 && item.rating <= 4)))
    && message.grade.sourceHash && message.grade.sourceHash === message.context?.sourceHash);
  return (valid.find(message => reviewGradeIsCurrent(message.grade)) || valid[0])?.grade;
}

const REVIEW_CHECK_STATUSES = { "needs-work": "Needs work", "needs-review": "Needs review", "not-checked": "Not checked", pass: "Passed", "not-applicable": "Not applicable" };

function checklistEvidenceMarkup(check) {
  return (Array.isArray(check.evidence) ? check.evidence : []).filter(item => typeof item?.quote === "string").map(item => `<blockquote class="review-evidence">${escapeHtml(item.quote || "No value entered")}</blockquote>`).join("");
}

function checklistUnitMarkup(unit) {
  return `<section class="review-check-unit"><p><strong>${escapeHtml(REVIEW_CHECK_STATUSES[unit.status] || "Not checked")}</strong>${unit.nodeId ? ` · ${escapeHtml(nodeName(unit.nodeId))}` : ""}</p>${unit.message ? `<p>${escapeHtml(unit.message)}</p>` : ""}${unit.suggestion && unit.suggestion !== unit.message ? `<p>${escapeHtml(unit.suggestion)}</p>` : ""}${checklistEvidenceMarkup(unit)}${unit.action || unit.nodeId && findNode(store.current(), unit.nodeId) ? `<div class="issue-actions">${issueAction({ ...unit, field: unit.field || "text" })}</div>` : ""}</section>`;
}

function checklistRowMarkup(check) {
  const found = check.nodeId && findNode(store.current(), check.nodeId);
  const units = Array.isArray(check.units) ? check.units : [];
  const pointEffect = Number.isFinite(check.pointEffect) ? check.pointEffect : 0;
  const pointCopy = check.scored ? `−${Math.abs(Math.min(0, pointEffect))} points in content checks` : check.evaluator === "heuristic" ? "Advice · no points deducted" : "Unscored";
  return `<details class="review-check" data-check-id="${escapeHtml(check.id)}" data-check-status="${escapeHtml(check.status)}">
    <summary><span>${escapeHtml(check.title)}</span><span class="review-check-status">${escapeHtml(REVIEW_CHECK_STATUSES[check.status])}</span></summary>
    <div class="review-check-body"><p class="review-check-points">${escapeHtml(pointCopy)}</p>
    ${check.message ? `<p>${escapeHtml(check.message)}</p>` : ""}
    ${check.suggestion && check.suggestion !== check.message ? `<p>${escapeHtml(check.suggestion)}</p>` : ""}
    ${units.length ? "" : checklistEvidenceMarkup(check)}
    ${found || check.action ? `<div class="issue-actions">${issueAction({ ...check, rule: check.ruleId })}</div>` : ""}
    ${units.length ? `<details class="review-check-units"><summary>${check.evaluator === "ai" ? check.category === "content" ? "Section checks" : "Bullet checks" : "Affected fields"} (${units.length})</summary>${units.map(checklistUnitMarkup).join("")}</details>` : ""}
    </div></details>`;
}

function checklistMarkup(checks) {
  const valid = (Array.isArray(checks) ? checks : []).filter(check => check && Object.hasOwn(REVIEW_CHECK_STATUSES, check.status) && typeof check.title === "string");
  if (!valid.length) return '<div class="review-empty"><h4>Checklist unavailable</h4><p>Check again to load the current checklist.</p></div>';
  return Object.entries(REVIEW_CHECK_STATUSES).map(([status, label]) => {
    const rows = valid.filter(check => check.status === status).sort((a, b) => (a.severity === "critical" ? -1 : b.severity === "critical" ? 1 : (a.pointEffect || 0) - (b.pointEffect || 0)));
    return rows.length ? `<details class="review-check-group" data-check-group="${status}"${["needs-work", "needs-review", "not-checked"].includes(status) ? " open" : ""}><summary>${escapeHtml(label)} <span>${rows.length}</span></summary>${rows.map(checklistRowMarkup).join("")}</details>` : "";
  }).join("");
}

function syncReviewFixControl() {
  const button = $("#review-with-ai");
  if (!button) return;
  const reason = store?.current()?.documentRef ? "Use Coach in the document editor for this resume."
    : coachPermission === "read-only" ? "Enable edits in Coach permissions to use AI fixes."
    : !bootstrap?.ai?.configured ? `${AI_OFF} Fix flagged items in the editor.`
    : bootstrap.ai.renderer?.available === false ? "Page rendering is unavailable. Restart the local server."
    : fixAllRun && !fixAllRun.total ? "Checking your resume first."
    : coachController || activeDictation || fixAllRun ? "Finish the current Coach request or recording first." : "";
  // AI off: one note (under Assess) replaces both AI actions; no disabled buttons.
  const aiOff = !bootstrap?.ai?.configured;
  button.hidden = aiOff;
  button.disabled = Boolean(reason);
  $("#review-fix-help").hidden = aiOff;
  $("#review-fix-help").textContent = reason || "Undo anytime.";
  $("#review-fix-help").classList.toggle("visually-hidden", !reason);
}

function syncReviewAssessmentControl() {
  const button = $("#review-assess");
  if (!button) return;
  const pending = Boolean(coachController) && coachController === coachAssessmentController;
  const session = coachSession();
  const retry = !coachController && session.retryMode === "grade" && Boolean(session.retryContent);
  const reason = store.current().documentRef ? "Full-document assessment is not available. Review mapped text with Coach."
    : !bootstrap.ai.configured ? `${AI_OFF} The checks below still work; fix flagged items in the editor.`
    : bootstrap.ai.renderer?.available === false ? "Page rendering is unavailable. Restart the local server."
    : coachController || activeDictation ? pending ? "Checking every visible section and bullet. You can keep reviewing the page."
      : "Finish the current Coach request or recording first." : "";
  button.hidden = !bootstrap.ai.configured;
  button.disabled = Boolean(reason);
  button.textContent = pending ? "Assessing…" : retry ? "Retry assessment" : reviewGradeIsCurrent(latestReviewGrade()) ? "Assess again" : "Assess resume with AI";
  button.setAttribute("aria-busy", String(pending));
  const help = $("#review-assess-help");
  help.textContent = reason || (retry ? session.status.text : "Reviews your writing and finished page without editing the resume.");
  help.dataset.state = pending ? "loading" : retry ? "error" : "";
  $$("[data-review-assess]", els.issueList).forEach(control => { control.disabled = Boolean(reason); });
}

function assessCurrentResume() {
  if (coachController || activeDictation || store.current().documentRef || !bootstrap.ai.configured || bootstrap.ai.renderer?.available === false) return;
  selectPreviewNode(RESUME_ROOT_ID);
  [checkStep, reviewDetail] = ["page", "analysis"];
  const retry = coachSession().retryMode === "grade" && Boolean(coachSession().retryContent);
  void sendCoachMessage({ retry, mode: "grade", prompt: "Review the current resume’s writing, evidence and finished page. Give a concise assessment and actionable priorities without changing facts." });
}

function renderScoreHeader() {
  renderScoreShortcut({ failed: Boolean(analysisError) });
  const resume = store.current();
  const documentMode = Boolean(resume.documentRef || docsWorkspace?.active());
  if (documentMode) scoreView = "resume";
  const current = analysis && analysisStateToken === store.stateToken();
  const reason = documentMode ? null : notScored(resume);
  const score = documentMode || analysisError || reason ? null : displayedScore();
  const match = jobMatchScore();
  const jobText = resume.target.jobText?.trim();
  const rings = {
    resume: [score, `Resume score ${reason ? `not scored. ${reason.caption}` : score === null ? "unavailable" : `${score} of 100`}`],
    job: [match, jobText ? `Job match ${match === null ? "unavailable" : `${match} of 100`}` : "Job match: add a job description"],
  };
  for (const [view, [value, name]] of Object.entries(rings)) {
    const button = $(`#score-view-${view}`);
    button.setAttribute("aria-pressed", String(scoreView === view));
    button.setAttribute("aria-label", name);
    button.firstElementChild.innerHTML = `${scoreRingSvg(value)}<strong>${value ?? "—"}</strong>`;
  }
  $("#score-view-job").hidden = documentMode;
  $("#panel-score").dataset.scoreView = scoreView;
  if (scoreView === "job") renderSavedJobSelect();
  if (current && score !== null) rememberLibraryScore(resume, score);
  const caption = $("#review-score-caption");
  const toFix = checkSteps.reduce((sum, step) => sum + step.issues.length, 0);
  caption.textContent = documentMode ? "Document analysis incomplete"
    : scoreView === "job" ? !jobText ? "Paste a job description to see your match."
      : jobMatchError ? "Couldn’t check the match."
      : !jobMatch ? "Checking the job description…"
      : jobMatchCounts(jobMatch) || `${jobMatch.counts.matched} matched · ${jobMatch.counts.partial} partial · ${jobMatch.counts.missing} missing`
    : reason ? reason.caption
    : analysisError ? `Couldn’t check your resume. ${analysisError}`
    : !current ? analysis ? "Updating after your edit…" : "Checking your resume…"
    : score === null ? "Score unavailable. Check again."
    : !bootstrap.ai.configured ? "AI review is off."
    : qualityError ? `Couldn’t review quality. ${qualityError}`
    : qualityController ? "Reviewing quality…"
    : toFix ? `${toFix} to fix` : "Nothing to fix";
  const scored = scoreView === "resume" && !documentMode && !reason && current && score !== null;
  const parts = $("#review-score-parts");
  parts.innerHTML = scored ? scorePartsMarkup(analysis.ats, { escapeHtml, caption: ATS_CAPTION }) : "";
  parts.hidden = !parts.innerHTML;
  // A held score says why beside the caption; the parts sit in "How it’s scored".
  const note = $("#review-score-note");
  note.textContent = scored ? analysis.ats.note || "" : "";
  note.hidden = !note.textContent;
  const fieldPicker = $("#resume-field");
  fieldPicker.closest("label").hidden = !bootstrap.ai.configured || documentMode;
  fieldPicker.value = resume.target.field || "finance";
}

// Saved jobs fill the three job match fields; the select names a job while the target still equals it.
function renderSavedJobSelect() {
  let jobs = [];
  try { jobs = readSavedJobs(localStorage); } catch { /* Unreadable saved jobs: nothing to offer here; the job list reports it. */ }
  const select = $("#job-saved");
  $("#job-saved-field").hidden = !jobs.length;
  const key = JSON.stringify(jobs.map(job => [job.id, job.role, job.company]));
  if (select.dataset.jobs !== key) {
    select.replaceChildren(new Option("Choose a saved job", ""), ...jobs.map(job => new Option(`${job.role} · ${job.company}`, job.id)));
    select.dataset.jobs = key;
  }
  const { role, company, jobText } = store.current().target;
  select.value = jobs.find(job => job.role === role && job.company === company && job.jobText === jobText)?.id || "";
}

function renderAnalysis() {
  syncReviewFixControl();
  syncReviewAssessmentControl();
  const documentMode = Boolean(store.current().documentRef || docsWorkspace?.active());
  const current = analysis && analysisStateToken === store.stateToken();
  if (current && !documentMode && !analysisError) {
    // The AI review's findings join their sections only while the review matches this version.
    const review = bootstrap.ai.configured && qualityStateToken === store.stateToken() ? qualityReview : null;
    checkSteps = sectionChecks(store.current(), { ...analysis, ats: scorable(store.current()) ? analysis.ats : null }, review);
    paintSectionCounts();
  }
  renderScoreHeader();
  for (const button of document.querySelectorAll("[data-review-detail]")) {
    const active = button.dataset.reviewDetail === reviewDetail;
    button.setAttribute("aria-selected", String(active)); button.tabIndex = active ? 0 : -1;
  }
  const found = checkSteps.findIndex(step => step.id === checkStep);
  const index = found >= 0 ? found : Math.max(0, checkSteps.findIndex(step => step.issues.length));
  const step = checkSteps[index];
  checkStep = step?.id || "";
  // The section on screen: its name, its count on the Checks tab and the previous / next footer.
  const resumeView = scoreView !== "job" && !documentMode;
  const title = $("#review-step-title");
  title.textContent = step?.title || "";
  title.hidden = !resumeView || !step;
  $("#review-analysis-tab").innerHTML = `Checks${!step ? "" : step.issues.length ? ` <span class="review-tab-count">${step.issues.length}</span>`
    : ' <span class="review-tab-count" data-passed><span class="visually-hidden">All passed</span></span>'}`;
  const nav = $("#review-step-nav");
  nav.hidden = !resumeView || checkSteps.length < 2;
  nav.innerHTML = nav.hidden ? "" : stepNavMarkup(checkSteps, index, { escapeHtml });
  // Whole page also holds the checks of the whole resume: consistency and the AI assessment.
  const wholePage = resumeView && current && !analysisError && reviewDetail === "analysis" && checkStep === "page";
  $("#panel-consistency").hidden = !wholePage;
  $("#review-ai").hidden = !wholePage || !bootstrap.ai.configured;
  if (documentMode) {
    els.issueList.innerHTML = '<div class="review-empty"><h4>Full-document checks are unavailable</h4><p>Coach can review mapped text, but some document content cannot be checked reliably. Review the full document in the editor before exporting.</p></div>';
    els.fixAllConsistency.hidden = true;
    els.fixAllConsistency.disabled = true;
    return;
  }
  if (analysisError) {
    els.issueList.innerHTML = "";
    return;
  }
  if (wholePage) {
    renderConsistency();
    const grade = latestReviewGrade();
    const gradeCurrent = reviewGradeIsCurrent(grade);
    const aiScore = gradeCurrent && analysis.coverage?.objectiveComplete && grade.coverage?.complete ? grade.score : null;
    $("#review-ai-status").textContent = !gradeCurrent ? "No current AI assessment" : aiScore === null ? "AI review needs your input · no complete AI score" : `AI assessment ${aiScore} of 100`;
    $("#review-ai-list").innerHTML = gradeCurrent ? checklistMarkup(grade.checks) : "";
  }
  els.issueList.setAttribute("aria-labelledby", `review-${reviewDetail}-tab`);
  const checking = '<div class="review-empty" role="status"><h4>Checking your resume…</h4><p>The updated checklist will appear here.</p></div>';
  if (reviewDetail === "guidance") {
    els.issueList.innerHTML = checkSteps.length ? sectionGuidanceMarkup(checkSteps, index, { escapeHtml }) : checking;
    return;
  }
  const fixable = new Set(bootstrap.ai.configured ? currentFindings().map(finding => finding.id) : []);
  const fixAction = id => fixable.has(id) ? `<button type="button" class="text-button" data-finding-fix="${id}">Fix with AI</button>` : "";
  // Whole page carries the AI quality grade and ratings (or its Run button until it has run); their findings sit in the sections they name.
  const quality = checkStep !== "page" || !bootstrap.ai.configured || !scorable(store.current()) ? ""
    : qualityStateToken === store.stateToken() ? qualityMarkup(qualityReview, { escapeHtml, fieldName: RESUME_FIELDS.get(qualityReview.field) })
    : `<section class="ats-section" aria-labelledby="quality-title"><h4 id="quality-title">AI quality review</h4><p class="ats-note">Rates the writing, evidence and layout against good resumes at your stage. It uses AI and runs a few seconds after you stop editing.</p><button type="button" class="secondary compact" data-quality-run${qualityController ? " disabled" : ""}>${qualityController ? "Reviewing quality…" : "Run AI quality review"}</button></section>`;
  els.issueList.innerHTML = current ? sectionStepMarkup(checkSteps, index, { escapeHtml, resolveAction: issue => issueAction(issue, { askAi: false, resolve: true }), fixAction, extra: quality }) : checking;
  if (openChecks.resumeId !== store.current().id) [openChecks.resumeId, openChecks.keys] = [store.current().id, new Set()];
  for (const details of $$(".check-detail, .check-passed-all", els.issueList)) details.open = openChecks.keys.has(checkKey(details));
  if (revealReviewAi && !$("#review-ai").hidden) {
    revealReviewAi = false;
    $("#review-ai").scrollIntoView({ block: "nearest" });
  }
}

// An issue row or Passed list on the step on screen, by its title.
function checkKey(details) {
  return `${checkStep}\n${details.matches(".check-passed-all") ? "Passed" : $(".check-title strong", details)?.textContent}`;
}

function currentConsistencyFindings() {
  return [...(analysis?.consistency?.findings || []), ...presentationConsistencyFindings(els.preview)];
}

function consistencyFindingMarkup(finding) {
  const safe = finding.safeToAutoFix && finding.fix;
  const titles = {
    "location-format": "State-name styles differ",
    "date-range-separator": "Date separators differ",
    "horizontal-whitespace": "Extra spacing",
    "mixed-month-style": "Month styles differ",
    "mixed-bullet-terminal-punctuation": "Bullet punctuation differs",
    presentation: "Presentation differs",
  };
  return `<article class="consistency-finding" data-consistency-id="${escapeHtml(finding.id)}">
    <h4>${escapeHtml(titles[finding.rule] || finding.message)}</h4>
    <p class="consistency-context">${escapeHtml(nodeName(finding.nodeId))}</p>
    ${safe ? `<dl class="consistency-comparison"><div><dt>Current</dt><dd>${escapeHtml(finding.fix.expectedValue)}</dd></div><div><dt>Suggested</dt><dd>${escapeHtml(finding.fix.value)}</dd></div></dl>` : ""}
    ${finding.differences ? `<ul>${finding.differences.map(value => `<li>${escapeHtml(value)}</li>`).join("")}</ul>` : ""}
    <p>${escapeHtml(finding.message)}</p>
    <div class="issue-actions">
      ${safe ? `<button type="button" class="secondary compact" data-consistency-fix="${escapeHtml(finding.id)}">Apply change</button>` : ""}
      <button type="button" class="quiet compact" data-consistency-go="${escapeHtml(finding.id)}">${safe ? "Go to field" : "Review field"}</button>
    </div>
  </article>`;
}

function renderConsistency() {
  $("#consistency-title").textContent = "Across your resume";
  if (consistencyError) {
    els.consistencySummary.textContent = `Couldn’t check consistency. ${consistencyError}`;
    els.consistencyList.innerHTML = '<button type="button" class="secondary" data-consistency-retry>Try again</button>';
    els.fixAllConsistency.hidden = true;
    els.fixAllConsistency.disabled = true;
    return;
  }
  if (!analysis?.consistency) {
    els.consistencySummary.textContent = "Checking consistency…";
    els.consistencyList.innerHTML = "";
    els.fixAllConsistency.disabled = true;
    return;
  }
  const findings = currentConsistencyFindings();
  const safe = findings.filter((finding) => finding.safeToAutoFix && finding.fix);
  if (findings.length) $("#consistency-title").insertAdjacentHTML("beforeend", ` <span class="check-count">${findings.length}</span>`);
  els.consistencySummary.textContent = findings.length
    ? `${findings.length} difference${findings.length === 1 ? "" : "s"} to review${safe.length ? ` · ${safe.length} ready to apply` : ""}`
    : "No differences found in the checks below.";
  if (analysis.audit?.sourceComparison === "unavailable") els.consistencySummary.textContent += " Original file comparison unavailable in this session.";
  els.fixAllConsistency.disabled = !safe.length;
  els.fixAllConsistency.textContent = safe.length ? `Apply all (${safe.length})` : "Apply all";
  els.fixAllConsistency.hidden = !safe.length;
  els.consistencyList.innerHTML = findings.map(consistencyFindingMarkup).join("");
}

function applyConsistencyFindings(findings) {
  const safe = findings.filter((finding) => finding.safeToAutoFix && finding.fix);
  if (!safe.length) return;
  const preflight = safe.map((finding) => ({ finding, node: findNode(store.current(), finding.nodeId)?.node }));
  if (preflight.some(({ finding, node }) => !node || node[finding.field] !== finding.fix.expectedValue)) {
    toast("A field changed after this check. Recalculate consistency before applying fixes.", "warn");
    els.reanalyze.focus({ preventScroll: true });
    return;
  }
  structuralChange(() => store.mutate((resume) => {
    for (const { finding } of preflight) {
      const node = findNode(resume, finding.nodeId)?.node;
      node[finding.field] = finding.fix.value;
    }
  }, { versionLabel: safe.length === 1 ? "Fixed consistency" : "Fixed safe consistency findings" }), {
    focusSelector: "#panel-consistency",
  });
}

async function refreshImportedAudit(resume, stateToken, signal, embeddedAudit) {
  const lineage = activeImportLineage();
  if (!lineage || lineage.lastAuditedStateToken === stateToken) return;
  lineage.auditError = "";
  try {
    const audit = embeddedAudit || (await api("/api/audit", {
      resume,
      ...(lineage.parsedText ? { sourceText: lineage.parsedText } : {}),
    }, { signal })).audit;
    if (!stateIsCurrent(stateToken) || activeImportLineage() !== lineage) return;
    lineage.audit = audit;
    lineage.auditError = "";
    lineage.lastAuditedStateToken = stateToken;
    lineage.session.response.audit = audit;
    if (els.standardizeDialog.open && standardizationSession === lineage.session) renderStandardizationResult(lineage.session);
    syncExportControls();
  } catch (error) {
    if (error.name !== "AbortError" && stateIsCurrent(stateToken) && activeImportLineage() === lineage) {
      lineage.auditError = error.message;
      syncExportControls();
    }
  }
}

async function runJobMatch(resume, stateToken, signal) {
  const jobText = resume.target.jobText.trim();
  jobMatchError = "";
  if (!jobText) jobMatch = null;
  else {
    try {
      const result = await api("/api/job-match", { resume, jobText, baseResume: store.data.resumes.find(item => item.id === resume.baseResumeId) }, { signal });
      if (!stateIsCurrent(stateToken)) return;
      jobMatch = result;
    } catch (error) {
      if (error.name === "AbortError" || !stateIsCurrent(stateToken)) return;
      jobMatch = null;
      jobMatchError = error.message;
    }
  }
  renderJobMatch();
  renderScoreHeader();
}

async function runAnalysis({ announce = false } = {}) {
  if (store.current()?.documentRef || docsWorkspace?.active() || fixAllRun) return;
  clearTimeout(analysisTimer);
  // Startup shows the library first: check the resume that is opened, not the one behind it.
  if (els.resumeLibraryDialog.open) {
    els.resumeLibraryDialog.addEventListener("close", scheduleAnalysis, { once: true });
    return;
  }
  analysisController?.abort();
  const controller = new AbortController();
  analysisController = controller;
  const requestId = ++analysisRequestId;
  const resume = store.current();
  const stateToken = store.stateToken();
  const before = analysis;
  analysisError = "";
  els.reanalyze.disabled = true;
  els.reanalyze.textContent = "Checking resume…";
  els.scoreSummary.setAttribute("aria-busy", "true");
  try {
    void runJobMatch(resume, stateToken, controller.signal);
    const result = await api("/api/analyze", { resume, sourceText: activeImportLineage()?.parsedText || "" }, { signal: controller.signal });
    if (requestId !== analysisRequestId || !stateIsCurrent(stateToken)) return;
    analysis = result;
    consistencyError = "";
    analysisStateToken = stateToken;
    renderAnalysis();
    renderConsistency();
    scheduleQualityReview(stateToken);
    if (pendingScoreMessage && before) {
      const removed = before.issues.filter((item) => !analysis.issues.some((next) => next.id === item.id));
      const reason = removed.length ? ` Resolved: ${removed.slice(0, 2).map((item) => item.title).join(", ")}.` : "";
      toast(`Format and structure checks updated.${reason} Run a new AI assessment after editing.`, "ok");
      pendingScoreMessage = false;
    } else if (announce) {
      toast("Format and structure checks updated.", "ok");
    }
    await refreshImportedAudit(resume, stateToken, controller.signal, result.standardization || result.audit);
  } catch (error) {
    if (error.name !== "AbortError" && requestId === analysisRequestId && stateIsCurrent(stateToken)) {
      analysisStateToken = null;
      analysisError = error.message;
      renderAnalysis();
      consistencyError = error.message;
      renderConsistency();
    }
  } finally {
    if (analysisController === controller) {
      analysisController = null;
      els.reanalyze.disabled = false;
      els.reanalyze.textContent = "Check again";
      els.scoreSummary.setAttribute("aria-busy", "false");
    }
  }
}

// The AI holistic grade runs by itself once per resume version, after the student stops editing for a few seconds;
// the server reuses its result for the same text, so checking again spends nothing.
function scheduleQualityReview(stateToken) {
  clearTimeout(qualityTimer);
  if (qualityStateToken === stateToken) return;
  qualityTimer = setTimeout(() => stateIsCurrent(stateToken) && runQualityReview(), 6000);
}

// One quality review at a time: a second caller (the timer, Run, Fix resume with AI) waits on the request in flight.
function runQualityReview() {
  qualityRun ??= requestQualityReview().finally(() => { qualityRun = null; });
  return qualityRun;
}

async function requestQualityReview() {
  if (qualityController || !bootstrap?.ai?.configured || store.current().documentRef) return;
  const controller = qualityController = new AbortController();
  const resume = store.current(), stateToken = store.stateToken();
  qualityError = "";
  renderAnalysis();
  try {
    const result = await api("/api/quality-review", { resume }, { signal: controller.signal });
    if (stateIsCurrent(stateToken)) [qualityReview, qualityStateToken] = [{ ...result, resumeId: resume.id }, stateToken];
  } catch (error) {
    if (error.name === "AbortError") return;
    if (stateIsCurrent(stateToken)) [qualityError, qualityErrorToken] = [error.message, stateToken];
  } finally {
    if (qualityController === controller) qualityController = null;
  }
  // The resume changed while this review ran: review the new version once editing stops.
  if (!stateIsCurrent(stateToken)) scheduleQualityReview(store.stateToken());
  renderAnalysis();
}

function scheduleAnalysis() {
  clearTimeout(analysisTimer);
  analysisTimer = setTimeout(runAnalysis, 250);
}

function responsiveWorkspace() {
  return matchMedia(COMPACT_WORKSPACE).matches;
}

function onePaneWorkspace() {
  return matchMedia(ONE_PANE_WORKSPACE).matches;
}

function syncArrangeMode() {
  if (!els.preview) return;
  for (const module of $$(".preview-module[data-draggable-node]", els.preview)) {
    module.draggable = false;
    const label = module.dataset.moduleLabel || "Resume item";
    module.setAttribute("aria-label", label);
    if (previewEditing) {
      module.removeAttribute("aria-describedby");
      module.removeAttribute("aria-description");
      continue;
    }
    module.setAttribute("aria-describedby", "outline-help");
    module.setAttribute("aria-description", module.matches(".resume-bullet") ? "Select text to refine this bullet. Drag its marker or use Shift plus Up or Down to move it." : "Drag to move, or hold then drag on touch. Shift plus Up or Down moves this item. While editing text, press Escape first.");
  }
}

function updatePreviewScale() {
  if (!els.preview) return;
  const stage = $(".paper-stage");
  const stageStyle = getComputedStyle(stage);
  const measurementOnly = els.previewPane.classList.contains("is-measurement-only");
  const availableWidth = Math.max(0, (stage?.clientWidth || window.innerWidth) - parseFloat(stageStyle.paddingLeft) - parseFloat(stageStyle.paddingRight) - 8);
  const availableHeight = Math.max(0, (stage?.clientHeight || window.innerHeight) - parseFloat(stageStyle.paddingTop) - parseFloat(stageStyle.paddingBottom));
  const logicalWidth = els.preview.offsetWidth || (bootstrap?.template.page.widthIn * 96) || 816;
  const logicalHeight = els.preview.offsetHeight || (bootstrap?.template.page.heightIn * 96) || 1056;
  const fitScale = measurementOnly ? 1 : Math.min(1, availableWidth / logicalWidth, availableHeight / logicalHeight);
  const scale = measurementOnly ? 1 : previewZoom === "fit" ? fitScale : previewZoom === "width" ? Math.min(1.5, availableWidth / logicalWidth) : Number(previewZoom);
  const scaledOverview = scale < 1;
  els.preview.style.zoom = String(scale);
  if (scale !== fullLineScale) {
    fullLineScale = scale;
    scheduleFitCheck(); // a new zoom re-measures the full lines
  }
  els.preview.style.setProperty("--preview-outline-width", `${2 / (scale || 1)}px`);
  $("#preview-zoom").value = previewZoom;
  els.preview.classList.toggle("is-fit-overview", scaledOverview && !previewEditing);
  els.preview.classList.toggle("is-page-editing", previewEditing);
  const inlineEditable = previewEditing;
  for (const field of $$(".preview-field", els.preview)) {
    field.setAttribute("contenteditable", inlineEditable ? field.matches(".bullet-text") ? "true" : "plaintext-only" : "false");
    if (!inlineEditable) field.removeAttribute("role");
    else field.setAttribute("role", "textbox");
    if (!inlineEditable) {
      if (field.hasAttribute("aria-label")) field.dataset.editableLabel = field.getAttribute("aria-label");
      field.removeAttribute("aria-label");
    } else if (field.dataset.editableLabel) field.setAttribute("aria-label", field.dataset.editableLabel);
  }
  syncArrangeMode();
  positionRefineTools();
  positionSelectedLine({ animate: false });
  $("#page-toolbar").hidden = !previewEditing;
  if (activeDesign) {
    for (const control of $$("[data-page-design]")) control.value = activeDesign.format[control.dataset.pageDesign];
    for (const button of $$("[data-page-size-step]")) button.disabled = !validDesignValue("fontSize", activeDesign.format.fontSize + Number(button.dataset.pageSizeStep) * DESIGN_FIELDS.fontSize.step);
  }
}

function setPreviewEditing(editing, { restoreWorkspace = true } = {}) {
  if (editing === previewEditing) return;
  if (editing) {
    clearDragState();
    previewReadZoom = previewZoom;
    previewReturnMode = document.body.dataset.workspaceMode || "editor";
  }
  previewEditing = editing;
  previewZoom = editing ? "1" : previewReadZoom;
  document.body.classList.toggle("document-editing", editing);
  const button = $("#preview-edit"), focused = document.activeElement === button;
  $("span", button).textContent = editing ? "Done editing" : "Edit document";
  button.setAttribute("aria-label", editing ? "Done editing" : "Edit document");
  button.setAttribute("aria-pressed", String(editing));
  $(editing ? "#page-zoom-tools" : ".preview-actions").append($(".preview-zoom"));
  for (const menu of $$(".page-toolbar-menu")) menu.open = false;
  pageEditor?.reset();
  hideRefineTools();
  if (editing) selectWorkspaceMode("preview");
  else {
    if (restoreWorkspace) selectWorkspaceMode(previewReturnMode);
    renderPreview();
  }
  updatePreviewScale();
  if (focused) (button.closest("[inert]") ? $("button[data-workspace-view][aria-current='page']") : button)?.focus({ preventScroll: true });
}

function selectWorkspaceMode(mode, { focus = false } = {}) {
  if (!["editor", "preview", "inspector"].includes(mode)) return;
  // Contextual actions can reopen a pane before its outgoing animation finishes.
  if (document.body.dataset.workspaceMode !== mode) { workspaceTransition?.skipTransition(); dismissStaleToast(); endFitFlow(); }
  if (previewEditing && mode !== "preview") setPreviewEditing(false, { restoreWorkspace: false });
  document.body.dataset.workspaceMode = mode;
  const tool = WRITING_TABS.find(id => !$(`#panel-${id}`).hidden) || "content";
  const view = mode === "editor" ? tool : mode;
  const showEditor = mode === "editor";
  if (view !== "design" && !$("#template-gallery").hidden) setTemplateGallery(false, { focus: false });
  const showInspector = mode === "inspector";
  const mobile = onePaneWorkspace();
  const showPreview = !mobile || mode === "preview";
  // Keep document views reachable when the phone preview is off-screen and inert.
  const viewSwitcher = $(".workspace-view-switcher");
  const viewHost = $(mobile ? ".workspace-navigation" : ".workspace-bar");
  const focusedView = viewSwitcher.contains(document.activeElement) ? document.activeElement : null;
  if (viewSwitcher.parentElement !== viewHost) {
    if (mobile) viewHost.append(viewSwitcher);
    else viewHost.insertBefore(viewSwitcher, $(".export-controls"));
  }
  const templateButton = $("#design-templates");
  const templateFocused = document.activeElement === templateButton;
  templateButton.hidden = view !== "design";
  document.body.dataset.workspaceView = view;
  if (showEditor) lastEditorTool = tool;
  $("#sidebar-toggle").setAttribute("aria-label", showEditor ? "Collapse editor panel" : "Expand editor panel");
  $("#sidebar-toggle").title = showEditor ? "Click to collapse. Drag to resize." : "Click or drag to expand the editor.";
  $("#sidebar-toggle").setAttribute("aria-expanded", String(showEditor));
  document.body.classList.toggle("editor-collapsed", !showEditor);
  document.body.classList.toggle("inspector-collapsed", !showInspector);
  els.workspaceEditor.hidden = !showEditor;
  els.workspaceEditor.inert = !showEditor;
  els.editorPanels.inert = !showEditor;
  els.workspaceEditor.setAttribute("aria-labelledby", `tab-${tool}`);
  els.inspector.hidden = !showInspector;
  els.inspector.inert = !showInspector;
  els.inspectorPanels.inert = !showInspector;
  // Keep the real paper measurable while a phone-only editor is open.
  // It is off-screen, invisible and inert; export still uses its real geometry.
  els.previewPane.classList.toggle("is-measurement-only", !showPreview);
  els.previewPane.inert = !showPreview;
  els.previewPane.setAttribute("aria-hidden", String(!showPreview));
  for (const button of $$("button[data-workspace-view]")) {
    const active = button.dataset.workspaceView === view;
    button.tabIndex = 0;
    if (active) button.setAttribute("aria-current", "page");
    else button.removeAttribute("aria-current");
    if (active && focus) button.focus({ preventScroll: true });
  }
  if (focusedView && document.activeElement !== focusedView) focusedView.focus({ preventScroll: true });
  syncResizeHandles();
  applyLayoutWidths();
  syncCoachVisibility();
  if (!$("#template-gallery").hidden) els.workspaceEditor.inert = matchMedia("(max-width: 960px)").matches;
  if (templateFocused && view === "design") (templateButton.closest("[inert]") ? $("#template-gallery-close") : templateButton).focus({ preventScroll: true });
}

function syncHeaderToolsPosition() {
  for (const [menu, trigger] of [[els.headerToolsMenu, els.toggleHeaderTools], [els.downloadMenu, els.toggleDownload]]) {
    if (menu.hidden) continue;
    const rect = trigger.getBoundingClientRect();
    const top = rect.bottom + 8;
    Object.assign(menu.style, {
      top: `${top}px`,
      right: `${Math.max(8, Math.min(window.innerWidth - rect.right, window.innerWidth - menu.offsetWidth - 8))}px`,
      maxHeight: `${Math.max(0, window.innerHeight - top - 8)}px`,
    });
  }
}

function setHeaderToolsOpen(open, { restoreFocus = false } = {}) {
  if (open) setDownloadOpen(false);
  document.body.classList.toggle("header-tools-open", open);
  els.headerToolsMenu.hidden = !open;
  if (open) els.headerToolsMenu.showPopover?.();
  else els.headerToolsMenu.hidePopover?.();
  if (!open) $("#header-workspace-tools").open = false;
  syncHeaderToolsPosition();
  els.toggleHeaderTools.setAttribute("aria-expanded", String(open));
  els.toggleHeaderTools.setAttribute("aria-label", open ? "Close resume actions" : "Open resume actions");
  if (restoreFocus) els.toggleHeaderTools.focus({ preventScroll: true });
}

function setDownloadOpen(open, { restoreFocus = false } = {}) {
  if (open) {
    setHeaderToolsOpen(false);
    selectWorkspaceMode("preview");
    updatePreviewScale();
    scheduleFitCheck();
    syncExportControls();
  }
  els.downloadMenu.hidden = !open;
  if (open) els.downloadMenu.showPopover?.();
  else els.downloadMenu.hidePopover?.();
  syncHeaderToolsPosition();
  els.toggleDownload.setAttribute("aria-expanded", String(open));
  els.toggleDownload.setAttribute("aria-label", open ? "Close download formats" : "Open download formats");
  if (restoreFocus) els.toggleDownload.focus({ preventScroll: true });
}

function syncResponsiveState() {
  $(".inspector-tabs").setAttribute("aria-orientation", "horizontal");
  selectWorkspaceMode(document.body.dataset.workspaceMode || "editor");
}

function focusField(nodeId, field, surface = "editor") {
  if (surface === "editor") selectTab("content");
  else selectWorkspaceMode("preview");
  const target = (surface === "editor" && field === "text" ? $(`.bullet-editor-input[data-bullet-id="${selectorValue(nodeId)}"]`) : null)
    || $(`[data-node-id="${selectorValue(nodeId)}"][data-field="${selectorValue(field)}"][data-surface="${selectorValue(surface)}"]`)
    || $(`[data-node-id="${selectorValue(nodeId)}"][data-surface="editor"]`);
  if (!target) {
    toast("That field is not currently visible. Show its section first.", "warn");
    return;
  }
  if (surface === "editor") revealEditorTarget(target);
  const reveal = () => {
    if (!target.isConnected) return;
    target.scrollIntoView({ behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth", block: target.matches(".section-title-input") ? "nearest" : "center" });
    target.focus({ preventScroll: true });
    if (target.matches(".section-title-input")) target.select();
  };
  // Let newly opened native disclosures become focusable before entering a field.
  requestAnimationFrame(reveal);
}

function matchKeywords(title, note, keywords) {
  return keywords?.length ? `<section class="match-keywords"><h3>${title}</h3><p>${note}</p><ul>${keywords.map(keyword => `<li>${escapeHtml(keyword)}</li>`).join("")}</ul></section>` : "";
}

function renderJobMatch() {
  els.jobSummary.innerHTML = jobMatchError ? `<p role="alert">Couldn’t check the match. ${escapeHtml(jobMatchError)}</p>`
    : jobMatch ? `<p>${escapeHtml(jobMatch.explanation)}</p>${matchKeywords("Missing keywords", "Job terms this resume never uses. Add one only where it is true.", jobMatch.missingKeywords)}${matchKeywords("In your base resume, not this copy", "Tailoring left these out. Add back any that fit this job.", jobMatch.baseKeywords)}` : "";
  els.jobResults.innerHTML = jobMatch ? jobMatchMarkup(jobMatch, { escapeHtml }) : "";
}

function proposalFitStatus(count, target, unit) {
  const exact = count > 0 && count <= target;
  const guidance = exact ? "within limit" : count === 0 ? "add bullet text" : "over limit";
  return { exact, count, target, unit, text: `${count} of ${target} ${target === 1 ? unit.replace(/s$/, "") : unit} — ${guidance}` };
}

// Measures text as a bullet in the off-screen line-fit fixture: the page font and width, unscaled.
function fixtureBulletLayout(text, formatting, node) {
  measureBulletLines(text, node?.level || 0);
  const element = $(".bullet-text", lineFitFixture);
  element.innerHTML = renderInlineFormat({ text, formatting });
  element.style.textAlign = formatting?.align || node?.formatting?.align || "";
  return markFullLine(element, bootstrap.marginPolicy);
}

function measureProposalOption(option, text = option.text) {
  if (proposalBundle?.fitMode === "margin") {
    const node = findNode(store.current(), proposalBundle.nodeId)?.node;
    const formatting = option.formatting?.text === text ? option.formatting : null;
    const layout = fixtureBulletLayout(text, formatting, node);
    const changedFormatting = Boolean(node?.formatting?.runs?.length && !formatting);
    const exact = !changedFormatting && !option.rendererRejected && marginFits(layout, proposalBundle.targetLines, bootstrap.marginPolicy);
    option.exactFit = exact;
    option.lineCount = layout.lines;
    const verified = text === option.verifiedText && option.layout?.fits;
    return { exact, text: changedFormatting ? "Use Rewrite below to preserve this bullet’s formatting and links."
      : !layout.measurable ? "Cannot verify this font or text. Apply is blocked."
      : `${layout.lines} ${layout.lines === 1 ? "line" : "lines"} · ${Math.max(0, layout.rightEdgeGapPt).toFixed(1)} pt from margin · ${exact ? verified ? "Preview + PDF checked" : "Fits preview; PDF checked on Apply" : "Does not fit — Apply blocked"}` };
  }
  const node = findNode(store.current(), proposalBundle?.nodeId)?.node;
  const characters = proposalBundle?.fitMode === "characters";
  const target = characters ? Number(proposalBundle.targetCharacters) : Number(proposalBundle?.targetLines) || 2;
  const count = characters ? unicodeLength(text) : measureBulletLines(text, node?.level || 0);
  const status = proposalFitStatus(count, target, characters ? "characters" : "lines");
  if (characters) option.characterCount = count;
  else option.lineCount = count;
  option.exactFit = status.exact;
  return status;
}

function proposalIsStale() {
  return !proposalBundle
    || !stateIsCurrent(proposalBundle.stateToken)
    || els.aiTarget.value !== proposalBundle.nodeId
    || evidenceInputVersion !== proposalBundle.evidenceVersion
    || els.aiEvidence.value.trim() !== proposalBundle.evidenceNote
    || (marginRefine ? "margin" : els.aiFitMode?.value || "lines") !== proposalBundle.fitMode
    || (proposalBundle.fitMode !== "margin" && (proposalBundle.fitMode === "characters"
      ? Number(els.aiCharacterTarget?.value) !== Number(proposalBundle.targetCharacters)
      : Number(els.aiLineTarget?.value) !== Number(proposalBundle.targetLines)));
}

function syncProposalLineFit(optionId, text) {
  const option = proposalBundle?.options.find((item) => item.id === optionId);
  if (!option) return false;
  option.text = cleanInline(text);
  if (option.rejectedText !== option.text) option.rendererRejected = false;
  const status = measureProposalOption(option, option.text);
  const proposal = $(`[data-proposal-id="${selectorValue(optionId)}"]`, els.proposalList);
  const output = $("[data-proposal-fit]", proposal);
  const buttons = $$("[data-accept-proposal]", proposal);
  if (output) {
    output.textContent = status.text;
    output.dataset.state = status.exact ? "ok" : "warn";
    output.hidden = status.exact;
  }
  buttons.forEach(button => { button.disabled = proposalIsStale() || !status.exact || Boolean(proposalValidationController); });
  return status.exact;
}

function intakeIsStale(bundle = proposalBundle) {
  return !bundle || bundle.type !== "intake" || !stateIsCurrent(bundle.stateToken) || els.intakeNotes.value !== bundle.sourceText;
}

function intakeChangeSummary(change) {
  if (change.kind === "replace-field") return `Replace ${change.field} with “${change.value}”`;
  if (change.kind === "add-bullet") return `Add bullet: ${change.text}`;
  return `Add ${change.role} at ${change.organization}`;
}

function renderIntakeProposals() {
  const bundle = proposalBundle;
  const proposal = bundle.proposal;
  const stale = intakeIsStale(bundle);
  const evidence = Object.fromEntries(proposal.evidence.map((item) => [item.id, item.text]));
  const sections = new Map();
  for (const change of proposal.changes) {
    if (!sections.has(change.sectionId)) sections.set(change.sectionId, []);
    sections.get(change.sectionId).push(change);
  }
  const groups = [...sections.entries()].map(([sectionId, changes]) => {
    const section = findNode(store.current(), sectionId)?.node;
    return `<section class="proposal-group" aria-labelledby="proposal-group-${escapeHtml(sectionId)}">
      <h3 id="proposal-group-${escapeHtml(sectionId)}">${escapeHtml(section?.title || "Resume section")}</h3>
      ${changes.map((change) => {
        const status = stale ? "Stale" : change.status === "ready" ? "Ready" : "Blocked";
        const disabled = status !== "Ready";
        return `<article class="intake-change" data-intake-change="${escapeHtml(change.id)}" data-status="${status.toLowerCase()}">
          <label class="proposal-choice"><input type="checkbox" value="${escapeHtml(change.id)}"${disabled ? " disabled" : " checked"} /><span><strong>${status}</strong>${escapeHtml(intakeChangeSummary(change))}</span></label>
          <p>${escapeHtml(change.rationale)}</p>
          <details><summary>Evidence</summary><ul>${change.evidenceIds.map((id) => `<li>${escapeHtml(evidence[id] || "Evidence unavailable")}</li>`).join("")}</ul></details>
          <button type="button" class="quiet compact" data-intake-view="${escapeHtml(change.id)}">View on resume</button>
        </article>`;
      }).join("")}
    </section>`;
  }).join("");
  const warnings = proposal.questions.length ? `<section class="proposal-questions"><h3>Warning</h3>${proposal.questions.map((item) => `<article><strong>${escapeHtml(item.question)}</strong><p>${escapeHtml(item.evidenceGap)}</p></article>`).join("")}</section>` : "";
  els.proposalList.innerHTML = `${groups}${warnings}<div class="proposal-apply-actions"><button id="intake-apply-selected" type="button" class="primary">Apply selected</button><button id="intake-apply-all" type="button" class="secondary">Apply all eligible</button></div>`;
  if (stale) setStatus(els.aiState, "Stale — the resume or notes changed. Build a new draft; nothing was applied.", "warn");
  updateIntakeApplyControls();
}

function selectedIntakeChangeIds() {
  const checked = new Set($$(`[data-intake-change] input[type="checkbox"]:checked`, els.proposalList).map((input) => input.value));
  if (proposalBundle?.type !== "intake") return [...checked];
  return proposalBundle.proposal.changes.map((change) => change.id).filter((id) => checked.has(id));
}

function sameOrderedIds(left, right) {
  return Array.isArray(left) && Array.isArray(right)
    && left.length === right.length
    && left.every((id, index) => id === right[index]);
}

function cancelIntakeValidation() {
  if (!intakeValidationController) return;
  intakeValidationController.abort();
  setStatus(els.aiState, "Validation cancelled because the notes or selection changed. Nothing was applied.", "warn");
}

function updateIntakeApplyControls() {
  const selected = selectedIntakeChangeIds();
  const stale = intakeIsStale();
  const pending = Boolean(intakeValidationController);
  const apply = $("#intake-apply-selected");
  const all = $("#intake-apply-all");
  if (apply) {
    apply.disabled = coachPermission === "read-only" || stale || pending || !selected.length;
    apply.textContent = pending ? "Validating…" : "Apply selected";
  }
  if (all) all.disabled = coachPermission === "read-only" || stale || pending || !$("[data-intake-change] input:not(:disabled)", els.proposalList);
}

function intakeTargetIds() {
  if (selectedPreviewNodeId === RESUME_ROOT_ID) return [];
  const found = findNode(store.current(), selectedPreviewNodeId);
  if (!found) return [];
  const target = ["bullet", "detail"].includes(found.node.type) ? found.parent : found.node;
  const sectionId = selectionPathIds(target.id)[1];
  const section = findNode(store.current(), sectionId)?.node;
  return section?.type === "personal" ? [] : [target.id];
}

async function generateIntakeProposals() {
  const sourceText = els.intakeNotes.value;
  if (!sourceText.trim()) {
    setStatus(els.intakeState, "Describe at least one activity first.", "warn");
    els.intakeNotes.focus();
    return;
  }
  intakeController?.abort();
  const controller = new AbortController();
  intakeController = controller;
  const resume = deepClone(store.current());
  const stateToken = store.stateToken();
  const targetIds = intakeTargetIds();
  syncBuildControls();
  setStatus(els.intakeState, "Building an evidence-bound draft…", "loading");
  try {
    const proposal = await api("/api/intake-proposals", { resume, sourceText, targetIds }, { signal: controller.signal });
    if (intakeController !== controller || !stateIsCurrent(stateToken) || els.intakeNotes.value !== sourceText) {
      setStatus(els.intakeState, "The resume or notes changed. Build the draft again; nothing was applied.", "warn");
      return;
    }
    proposalBundle = { type: "intake", proposal, sourceText, targetIds, stateToken };
    openProposalPanel();
    renderProposals();
    setStatus(els.intakeState, "Draft ready for review. Your resume has not changed.", "ok");
    setStatus(els.aiState, `${proposal.changes.length} proposed change${proposal.changes.length === 1 ? "" : "s"}. Select what to apply.`, "ok");
  } catch (error) {
    if (intakeController === controller && error.name !== "AbortError") {
      if (!stateIsCurrent(stateToken) || els.intakeNotes.value !== sourceText) setStatus(els.intakeState, "The resume or notes changed. Build the draft again; nothing was applied.", "warn");
      else setStatus(els.intakeState, `${error.message} Your notes are still here.`, "error");
    }
  } finally {
    if (intakeController === controller) {
      intakeController = null;
      syncBuildControls();
      els.intakeNotes.focus({ preventScroll: true });
    }
  }
}

async function applyIntakeChanges(selectedChangeIds) {
  if (!coachEditsAllowed()) return;
  const permissionVersion = coachPermissionVersion;
  const bundle = proposalBundle;
  if (!bundle || bundle.type !== "intake" || intakeIsStale(bundle) || !selectedChangeIds.length || intakeValidationController) return;
  const eligibleIds = new Set(bundle.proposal.changes.filter((change) => change.status === "ready").map((change) => change.id));
  const selectedSnapshot = [...new Set(selectedChangeIds)];
  if (selectedSnapshot.length !== selectedChangeIds.length || selectedSnapshot.some((id) => !eligibleIds.has(id))) {
    setStatus(els.aiState, "Blocked or stale changes cannot be applied.", "warn");
    return;
  }
  const sourceTextSnapshot = els.intakeNotes.value;
  const checkboxSnapshot = selectedIntakeChangeIds();
  if (sourceTextSnapshot !== bundle.sourceText || !sameOrderedIds(checkboxSnapshot, selectedSnapshot)) {
    setStatus(els.aiState, "The notes or selection changed. Review the draft again before applying.", "warn");
    return;
  }
  const controller = new AbortController();
  intakeValidationController = controller;
  const stateToken = store.stateToken();
  updateIntakeApplyControls();
  syncBuildControls();
  setStatus(els.aiState, "Validating selected changes against your notes…", "loading");
  try {
    const validation = await api("/api/validate-intake-proposal", {
      resume: deepClone(store.current()),
      sourceText: sourceTextSnapshot,
      targetIds: bundle.targetIds,
      sourceHash: bundle.proposal.sourceHash,
      proposal: bundle.proposal,
      selectedChangeIds: selectedSnapshot,
    }, { signal: controller.signal });
    const authorized = () => coachPermission !== "read-only" && coachPermissionVersion === permissionVersion
      && intakeValidationController === controller
      && !controller.signal.aborted
      && proposalBundle === bundle
      && stateIsCurrent(stateToken)
      && els.intakeNotes.value === sourceTextSnapshot
      && sameOrderedIds(selectedIntakeChangeIds(), selectedSnapshot);
    if (!authorized()) {
      setStatus(els.aiState, "The resume, notes, or selection changed during validation. Nothing was applied.", "warn");
      return;
    }
    if (!sameOrderedIds(validation.selectedChangeIds, selectedSnapshot)) {
      setStatus(els.aiState, "The validated selection did not match your current selection. Nothing was applied.", "warn");
      return;
    }
    await store.applyValidatedCandidate(validation, { authorize: authorized });
    proposalBundle = null;
    pendingScoreMessage = true;
    renderAll({ preserveFocus: false });
    renderProposals();
    closeProposalPanel({ restoreFocus: false });
    scheduleSave();
    await runAnalysis();
    selectTab("consistency", { focus: true });
    toast(`${selectedSnapshot.length} validated change${selectedSnapshot.length === 1 ? "" : "s"} applied as one undoable edit.`, "ok");
  } catch (error) {
    if (intakeValidationController === controller) {
      if (error.name === "AbortError") setStatus(els.aiState, "Validation cancelled because the notes or selection changed. Nothing was applied.", "warn");
      else if (error.code === "candidate-authorization-revoked" || proposalBundle !== bundle || !stateIsCurrent(stateToken)
        || els.intakeNotes.value !== sourceTextSnapshot || !sameOrderedIds(selectedIntakeChangeIds(), selectedSnapshot)) setStatus(els.aiState, "The resume, notes, or selection changed during validation. Nothing was applied; your notes are preserved.", "warn");
      else setStatus(els.aiState, `${error.message} Nothing was applied; your notes and selections are preserved.`, "error");
    }
  } finally {
    if (intakeValidationController === controller) {
      intakeValidationController = null;
      updateIntakeApplyControls();
      syncBuildControls();
    }
  }
}

function renderProposals() {
  const intake = proposalBundle?.type === "intake";
  $("#copilot-settings").hidden = intake;
  if (!proposalBundle) $("#copilot-settings").open = true;
  $("#proposal-heading").textContent = intake ? "Review draft" : marginRefine ? "Rewrite to fit" : "Rewrite with AI";
  $("#copilot-margin-rule").hidden = !marginRefine || intake;
  $("#copilot-lines").closest("label").hidden = marginRefine;
  $("#close-proposals").setAttribute("aria-label", intake ? "Close draft review" : "Close Bullet Coach");
  $("#proposal-context").hidden = intake;
  const sourceText = findNode(store.current(), els.aiTarget.value)?.node.text || "";
  const needsFacts = !sourceText.trim() || isBulletGuide(sourceText);
  $(".copilot-source").hidden = intake || needsFacts;
  $("#copilot-facts-hint").textContent = needsFacts ? "Start here" : els.aiEvidence.value.trim() ? "Added" : "Optional";
  $("#copilot-evidence").required = !intake && needsFacts;
  const connectionFailure = ["AI_AUTH_CONFIGURATION", "AI_CREDITS_REQUIRED", "AI_RATE_LIMITED", "AI_NETWORK", "AI_TIMEOUT", "AI_MODEL_UNAVAILABLE", "AI_CONFIGURATION_ERROR", "AI_UNAVAILABLE", "AI_RENDERER_UNAVAILABLE", "AI_VISION_REQUIRED"].includes(bootstrap.ai.code);
  $("#copilot-connection").hidden = intake || !bootstrap.ai.configured || !connectionFailure;
  const connectionStatus = bootstrap.ai.renderer?.available === false ? "Renderer unavailable" : bootstrap.ai.status === "Request succeeded" ? "Request succeeded" : "Configured—not verified";
  $("#copilot-provider").textContent = bootstrap.ai.configured ? `${bootstrap.ai.provider || "AI"} · ${connectionStatus}` : AI_OFF;
  $("#copilot-controls").hidden = intake;
  $("#copilot-settings-summary").textContent = $("#copilot-goal").value !== "improve" || $("#copilot-instruction").value.trim() || els.aiEvidence.value.trim() ? "Custom settings" : "";
  $("#copilot-generate").disabled = Boolean(proposalController || proposalValidationController) || !bootstrap.ai.configured;
  $("#copilot-generate").textContent = proposalController ? "Rewriting…" : els.aiState.dataset.state === "error" ? "Try again" : proposalBundle?.type === "bullet" ? "Rewrite again" : "Rewrite";
  $("#copilot-generate").classList.toggle("primary", proposalBundle?.type !== "bullet");
  $("#copilot-generate").classList.toggle("secondary", proposalBundle?.type === "bullet");
  $("#copilot-cancel").hidden = !proposalController;
  if (!proposalBundle) {
    els.proposalList.innerHTML = proposalController ? `<div class="proposal-loading" role="status" aria-label="Generating rewrite alternatives">
      <div class="proposal-skeleton"><span></span><span></span><span></span><span></span></div>
    </div>` : "";
    return;
  }
  if (proposalBundle.type === "intake") {
    renderIntakeProposals();
    return;
  }
  const focus = els.proposalList.contains(document.activeElement) ? captureFocus() : null;
  if (!proposalBundle.options.some(option => option.id === proposalBundle.activeOptionId)) proposalBundle.activeOptionId = proposalBundle.options[0]?.id;
  const opened = new Set($$("details[open][data-proposal-disclosure]", els.proposalList).map(el => el.dataset.proposalDisclosure));
  const stale = proposalIsStale();
  const pending = Boolean(proposalController || proposalValidationController);
  const evidence = Object.fromEntries(proposalBundle.evidence.map((item) => [item.id, item.text]));
  els.proposalList.innerHTML = `${proposalBundle.options.length > 1 ? `<label class="proposal-versions" for="proposal-version">Version<select id="proposal-version"${pending ? " disabled" : ""}>${proposalBundle.options.map((option, index) => `<option value="${escapeHtml(option.id)}"${option.id === proposalBundle.activeOptionId ? " selected" : ""}>${index + 1} of ${proposalBundle.options.length}</option>`).join("")}</select></label>` : ""}${proposalBundle.options.map((option) => {
    const id = escapeHtml(option.id);
    const label = "Suggested rewrite";
    const characters = proposalBundle.fitMode === "characters";
    const fitStatus = proposalBundle.fitMode === "margin" ? measureProposalOption(option) : proposalFitStatus(
      Number(characters ? option.characterCount : option.lineCount) || 0,
      Number(characters ? proposalBundle.targetCharacters : proposalBundle.targetLines) || 2,
      characters ? "characters" : "lines",
    );
    option.exactFit = fitStatus.exact;
    return `<article class="proposal" data-proposal-id="${id}"${option.id !== proposalBundle.activeOptionId ? " hidden" : ""}>
    <textarea id="proposal-text-${id}" rows="4" data-proposal-text="${id}" aria-label="Edit ${label.toLowerCase()}">${escapeHtml(option.text)}</textarea>
    <p class="proposal-line-fit" data-proposal-fit data-state="${fitStatus.exact ? "ok" : "warn"}"${fitStatus.exact ? " hidden" : ""}>${escapeHtml(fitStatus.text)}</p>
    <div class="proposal-primary-actions">
      <button type="button" class="primary" data-accept-proposal="${id}" data-apply-mode="replace"${coachPermission === "read-only" || stale || !fitStatus.exact || pending ? " disabled" : ""}>Replace bullet</button>
      <button id="proposal-regenerate-${id}" type="button" class="secondary" data-regenerate="${id}"${pending || stale ? " disabled" : ""}>Try another</button>
    </div>
    ${option.applied ? `<p class="proposal-applied" role="status">${escapeHtml(option.applied)}</p>` : ""}
    <details class="proposal-more" data-proposal-disclosure="more-${id}"><summary>More options</summary>
    <details data-proposal-disclosure="reason-${id}"><summary>View reason</summary><p>${escapeHtml(option.rationale)}</p>
      <ul>${option.evidenceIds.map((key) => `<li>${escapeHtml(evidence[key] || "Source unavailable")}</li>`).join("")}</ul>
      <div class="word-diff">${option.diff.map((part) => `<span class="${escapeHtml(part.type)}">${escapeHtml(part.text)}</span>`).join(" ")}</div>
    </details>
    <div class="proposal-actions">
      <div class="proposal-tool-actions" role="group" aria-label="Actions for ${label.toLowerCase()}">
        <button type="button" class="quiet icon-button" data-feedback="positive" data-option-id="${id}" aria-label="Helpful" title="Helpful" aria-pressed="${option.feedback === "positive"}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 10v11H3V10h4Zm4 11H8.5V10.4L12.6 3c.3-.6 1-.9 1.6-.6l.4.2c.9.5 1.4 1.5 1.2 2.5L15 9h4.3c1.2 0 2.1 1.1 1.9 2.3l-1.4 7.2c-.3 1.4-1.5 2.5-3 2.5H11Z"/></svg></button>
        <button type="button" class="quiet icon-button" data-feedback="negative" data-option-id="${id}" aria-label="Not helpful" title="Not helpful" aria-pressed="${option.feedback === "negative"}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 14V3H3v11h4Zm4-11H8.5v10.6l4.1 7.4c.3.6 1 .9 1.6.6l.4-.2c.9-.5 1.4-1.5 1.2-2.5L15 15h4.3c1.2 0 2.1-1.1 1.9-2.3l-1.4-7.2c-.3-1.4-1.5-2.5-3-2.5H11Z"/></svg></button>

        <button type="button" class="quiet icon-button" data-copy-proposal="${id}" aria-label="Copy" title="Copy"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="8" y="8" width="12" height="13" rx="2"/><path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h3"/></svg></button>
        <button type="button" class="quiet icon-button" data-edit-proposal="${id}" aria-label="Edit" title="Edit"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m4 20 4.2-1 10.6-10.6a2.1 2.1 0 0 0-3-3L5.2 16 4 20Z"/><path d="m14.5 6.5 3 3"/></svg></button>
      </div>
      <div class="proposal-choice-actions">
        <button type="button" class="secondary compact" data-accept-proposal="${id}" data-apply-mode="add"${proposalBundle.fitMode === "margin" ? " hidden" : ""}${coachPermission === "read-only" || stale || !fitStatus.exact || pending ? " disabled" : ""}>Add as new bullet</button>
      </div>
    </div>
    <details class="proposal-refine" data-proposal-disclosure="refine-${id}"><summary>Refine this alternative</summary>
      <label>Rewrite<select data-rewrite-style="${id}"><option value="shorter">Shorter</option><option value="grammar">Fix grammar</option><option value="longer">Longer</option><option value="quantitative">Add or change a metric</option><option value="casual">Casual</option><option value="professional">Professional</option><option value="custom">Custom prompt</option></select></label>
      <label>Follow-up instructions<textarea id="proposal-followup-${id}" rows="2" maxlength="1800" data-rewrite-instruction="${id}" placeholder="Optional details about the change you want">${escapeHtml(option.followup || "")}</textarea></label>
      <button id="proposal-rewrite-${id}" type="button" class="secondary full" data-refine-proposal="${id}"${pending || stale ? " disabled" : ""}>Rewrite</button>
    </details>
    </details>
  </article>`;
  }).join("")}
  ${proposalController ? `<div class="proposal-loading proposal-loading-more" role="status" aria-label="Generating more rewrite alternatives"><div class="proposal-skeleton"><span></span><span></span><span></span><span></span></div></div>` : ""}
  ${proposalBundle.questions.length ? `<section class="evidence-questions"><h3>Facts to clarify</h3>${proposalBundle.questions.map((question) => `<p>${escapeHtml(question.question)}</p>`).join("")}</section>` : ""}`;
  $$("details[data-proposal-disclosure]", els.proposalList).forEach(el => { el.open = opened.has(el.dataset.proposalDisclosure); });
  proposalBundle.options.forEach(option => { $(`[data-rewrite-style="${selectorValue(option.id)}"]`, els.proposalList).value = option.rewriteStyle || "shorter"; });
  if (focus) restoreFocus(focus);
  if (stale) setStatus(els.aiState, "The resume changed. Your alternatives are kept here; draft again to use the current content.", "warn");
}

// One bullet is one /api/proposals call (~5k tokens), not a full Coach turn (~25k, three calls).
function openBulletCoach(nodeId, { fillMargin = false, generate = true, goalLines = null } = {}) {
  const node = findNode(store.current(), nodeId)?.node;
  if (node?.type !== "bullet" || proposalController || proposalValidationController) return;
  marginGoalLines = goalLines;
  const evidenceTarget = `${store.current().id}/${nodeId}`;
  if (els.aiEvidence.dataset.target !== evidenceTarget) {
    els.aiEvidence.value = "";
    els.aiEvidence.dataset.target = evidenceTarget;
    evidenceInputVersion++;
  }
  const goal = fillMargin ? "fit" : "improve";
  marginRefine = fillMargin;
  proposalBundle = null;
  selectPreviewNode(nodeId);
  proposalReturnFocus = `#preview [data-draggable-node="${selectorValue(nodeId)}"]`;
  $("#copilot-goal").value = goal;
  $("#copilot-instruction").value = "";
  openProposalPanel({ bullet: true });
  if (bootstrap.ai.configured) setStatus(els.aiState, "");
  else setStatus(els.aiState, AI_OFF, "error");
  renderProposals();
  if (generate) void generateProposals({ rewriteInstruction: REWRITE_GOALS[goal] });
}

// Write with AI on a job or section: one /api/proposals call per bullet, as Rewrite with AI makes,
// two at a time. Not a Coach turn: a Coach edit of many bullets fails its validation.
let writeAi = null;

function openWriteWithAi(nodeId, opener) {
  const node = findNode(store.current(), nodeId)?.node;
  if (!node) return;
  // A hidden job or section (or one inside a hidden section) isn't on the page: nothing to rewrite or ask about.
  for (let found = findNode(store.current(), nodeId); found; found = found.parent && findNode(store.current(), found.parent.id)) {
    if (found.node.hidden) { toast("This is hidden on your resume. Show it first to use Write with AI.", "warn"); return; }
  }
  const section = Array.isArray(node.entries), rows = [];
  const walk = (items, groupId, group) => {
    for (const item of items || []) {
      if (item.hidden) continue;
      if (item.type !== "bullet") walk(item.bullets, groupId, group);
      else if (item.text?.trim() && !isBulletGuide(item.text)) {
        rows.push({ nodeId: item.id, groupId, group, source: item.text, targetLines: aiTargetLines(item.id), instruction: "", status: "queued", text: "", use: true, run: 0, controller: null });
      }
    }
  };
  if (section) node.entries.forEach(entry => { if (!entry.hidden) walk(entry.bullets, entry.id, cleanInline(entry.organization || entry.title || "") || "New experience"); });
  else walk(node.bullets, "", "");
  if (!rows.length) {
    prepareCoachRequest(`Help me write bullets for ${nodeName(nodeId)}. Ask for the details of my work and results, then draft from the facts I provide.`, nodeId, { send: true });
    return;
  }
  if (proposalController || proposalValidationController || coachController || writeAi) {
    toast("Wait for the current AI rewrite or Coach reply to finish.", "warn");
    return;
  }
  if (!coachEditsAllowed()) return;
  writeAi = { opener: { action: opener.dataset.action, nodeId }, rows, stateToken: store.stateToken() };
  $("#write-ai-target").textContent = nodeName(nodeId);
  $("#write-ai-instruction").value = "";
  let html = "", groupId = null;
  rows.forEach((row, index) => {
    if (section && row.groupId !== groupId) {
      html += `${groupId === null ? "" : "</section>"}<section class="write-ai-group" aria-labelledby="write-ai-group-${index}"><h3 id="write-ai-group-${index}">${escapeHtml(row.group)}</h3>`;
      groupId = row.groupId;
    }
    html += `<div class="write-ai-row"><span class="write-ai-label">Now</span><p id="write-ai-now-${index}" class="write-ai-now">${escapeHtml(row.source)}</p>
      <span class="write-ai-label">Rewrite</span><div class="write-ai-result" data-write-ai-result="${index}" tabindex="-1"></div></div>`;
  });
  $("#write-ai-rows").innerHTML = html + (groupId === null ? "" : "</section>");
  rows.forEach(paintWriteAiRow);
  syncWriteAi();
  $("#write-ai-dialog").showModal();
  $("#write-ai-title").focus();
  pumpWriteAi();
}

// The rewrite's words that aren't in the current bullet, in <mark> (word-level LCS; punctuation stays on its word).
function markedRewrite(before, after) {
  const a = before.split(/\s+/).filter(Boolean), b = after.split(/\s+/).filter(Boolean);
  const lcs = Array.from({ length: a.length + 1 }, () => new Array(b.length + 1).fill(0));
  for (let i = a.length - 1; i >= 0; i--) for (let j = b.length - 1; j >= 0; j--) lcs[i][j] = a[i] === b[j] ? lcs[i + 1][j + 1] + 1 : Math.max(lcs[i + 1][j], lcs[i][j + 1]);
  const words = [];
  for (let i = 0, j = 0; j < b.length;) {
    if (i < a.length && a[i] === b[j]) { words.push([b[j], false]); i++; j++; }
    else if (i < a.length && lcs[i + 1][j] >= lcs[i][j + 1]) i++;
    else words.push([b[j++], true]);
  }
  return words.map(([word, added], index) => `${added && !words[index - 1]?.[1] ? "<mark>" : ""}${escapeHtml(word)}${added && !words[index + 1]?.[1] ? "</mark>" : ""}`).join(" ");
}

function paintWriteAiRow(row) {
  const index = writeAi.rows.indexOf(row), slot = $(`[data-write-ai-result="${index}"]`);
  const focused = slot.contains(document.activeElement) && document.activeElement !== slot;
  const retry = `<button type="button" class="quiet compact" data-write-ai-retry="${index}" aria-describedby="write-ai-now-${index}">Try again</button>`;
  slot.innerHTML = row.status === "done" ? `<p id="write-ai-text-${index}" class="write-ai-text">${markedRewrite(row.source, row.text)}</p><label class="write-ai-use"><input type="checkbox" data-write-ai-use="${index}"${row.use ? " checked" : ""} aria-describedby="write-ai-text-${index}" /><span>Use this rewrite</span></label>${retry}`
    : row.status === "same" ? `<p class="write-ai-text">Already strong. No change.</p>${retry}`
    : row.status === "failed" ? `<p class="write-ai-text">This one didn’t work.</p>${retry}`
    : `<p class="write-ai-text">Writing…</p>`;
  if (focused) slot.focus({ preventScroll: true });
}

function syncWriteAi() {
  const rows = writeAi.rows, count = rows.filter(row => row.status === "done" && row.use).length;
  setStatus($("#write-ai-progress"), `${rows.filter(row => !["queued", "running"].includes(row.status)).length} of ${rows.length} written`);
  $("#write-ai-apply").textContent = `Use ${count} ${count === 1 ? "rewrite" : "rewrites"}`;
  $("#write-ai-apply").disabled = !count;
}

function pumpWriteAi() {
  for (const row of writeAi?.rows || []) {
    if (writeAi.rows.filter(item => item.controller).length >= 2) return;
    if (row.status === "queued") void writeAiRewrite(row);
  }
}

async function writeAiRewrite(row) {
  const session = writeAi, run = ++row.run, controller = new AbortController();
  Object.assign(row, { controller, status: "running" });
  const timeout = setTimeout(() => controller.abort(new DOMException("This rewrite took too long.", "TimeoutError")), 45_000);
  const current = () => writeAi === session && row.run === run;
  try {
    const result = await api("/api/proposals", {
      resume: store.current(),
      nodeId: row.nodeId,
      field: "text",
      rewriteInstruction: [REWRITE_GOALS.improve, row.instruction].filter(Boolean).join(" "),
      sourceDraft: "", feedback: "",
      evidence: "",
      jobText: store.current().target.jobText || "",
      fitMode: "lines",
      targetLines: row.targetLines,
    }, { signal: controller.signal });
    const text = cleanInline(result.options?.[0]?.text || "");
    if (!current()) return;
    if (!text) throw new Error("No rewrite came back.");
    Object.assign(row, { text, use: true, status: text === cleanInline(row.source) ? "same" : "done" });
    bootstrap.ai.status = "Request succeeded";
    bootstrap.ai.code = null;
    syncCoachContext();
  } catch {
    if (current()) row.status = "failed";
  } finally {
    clearTimeout(timeout);
    if (current()) {
      row.controller = null;
      paintWriteAiRow(row);
      syncWriteAi();
      pumpWriteAi();
    }
  }
}

function rewriteWithAiAgain(rows) {
  const instruction = $("#write-ai-instruction").value.trim();
  for (const row of rows) {
    row.run += 1;
    row.controller?.abort();
    Object.assign(row, { controller: null, status: "queued", instruction });
    paintWriteAiRow(row);
  }
  syncWriteAi();
  pumpWriteAi();
}

function applyWriteAi() {
  if (!writeAi || !coachEditsAllowed()) return;
  const chosen = writeAi.rows.filter(row => row.status === "done" && row.use);
  if (!chosen.length) return;
  if (!stateIsCurrent(writeAi.stateToken)) {
    toast("The resume changed while rewriting. Nothing was changed.", "warn");
    $("#write-ai-dialog").close();
    return;
  }
  // As Rewrite with AI applies one bullet: plain text, inline formatting dropped, line target kept.
  store.mutate(resume => {
    for (const row of chosen) {
      const node = findNode(resume, row.nodeId)?.node;
      if (node?.type !== "bullet") continue;
      node.text = row.text;
      delete node.formatting;
      node.fitMode = "lines";
      node.targetLines = row.targetLines;
    }
  }, { versionLabel: "Rewrote bullets with AI" });
  $("#write-ai-dialog").close();
  renderAll({ preserveFocus: false });
  scheduleSave();
  scheduleAnalysis();
  const count = chosen.length;
  toast(`${count} ${count === 1 ? "bullet" : "bullets"} rewritten. Undo brings ${count === 1 ? "it" : "them"} back.`, "ok");
}

function closeWriteAi() {
  if (!writeAi) return;
  const { opener, rows } = writeAi;
  writeAi = null;
  rows.forEach(row => row.controller?.abort());
  $("#write-ai-rows").replaceChildren();
  requestAnimationFrame(() => $(`[data-action="${opener.action}"][data-node-id="${selectorValue(opener.nodeId)}"]`)?.focus({ preventScroll: true }));
}

function refineProposal(optionId, regenerate = false) {
  const option = proposalBundle?.options.find(item => item.id === optionId);
  if (!option || proposalIsStale() || proposalController) return;
  const style = $(`[data-rewrite-style="${selectorValue(optionId)}"]`).value;
  option.rewriteStyle = style;
  const custom = $(`[data-rewrite-instruction="${selectorValue(optionId)}"]`).value.trim();
  const regeneratePrompt = "Try a different approach to this alternative.";
  const rewriteInstruction = regenerate
    ? option.prompt?.startsWith(regeneratePrompt) ? option.prompt : [regeneratePrompt, option.prompt].filter(Boolean).join(" ")
    : [REWRITE_GOALS[style], custom].filter(Boolean).join(" ");
  if (!rewriteInstruction) { $(`[data-rewrite-instruction="${selectorValue(optionId)}"]`).focus(); return; }
  generateProposals({ rewriteInstruction, sourceDraft: option.text, feedback: option.feedback || "", promptLabel: regenerate ? "Another version" : (custom || $(`[data-rewrite-style="${selectorValue(optionId)}"]`).selectedOptions[0].textContent) });
}

function generateProposalsFromControls() {
  const choice = $("#copilot-goal"), goal = choice.value;
  const instruction = $("#copilot-instruction").value.trim();
  if (goal === "custom" && !instruction) {
    $("#copilot-advanced").open = true;
    setStatus(els.aiState, "Add an instruction, or choose a rewrite goal.", "warn");
    $("#copilot-instruction").focus(); return;
  }
  if (marginRefine !== (goal === "fit")) proposalBundle = null;
  marginRefine = goal === "fit";
  generateProposals({ rewriteInstruction: [REWRITE_GOALS[goal], instruction].filter(Boolean).join(" "), promptLabel: instruction || (goal === "improve" ? "" : choice.selectedOptions[0].textContent) });
}

function selectedTab(ids) {
  return ids.find((id) => $(`#tab-${id}`)?.getAttribute("aria-selected") === "true");
}

function openProposalPanel({ bullet = false } = {}) {
  if (!bullet && $("#bullet-copilot").open) closeProposalPanel({ restoreFocus: false });
  if (bullet) {
    const dock = $("#bullet-copilot");
    const text = findNode(store.current(), els.aiTarget.value)?.node.text || "";
    $("#proposal-context").textContent = text.trim() && !isBulletGuide(text) ? text : "Add your facts below to draft a new bullet.";
    $("#copilot-evidence").value = els.aiEvidence.value;
    $("#copilot-lines").value = els.aiLineTarget.value;
    dock.append(els.panelProposals);
    els.panelProposals.hidden = false;
    els.panelProposals.inert = false;
    els.panelProposals.setAttribute("role", "region");
    els.panelProposals.setAttribute("aria-labelledby", "proposal-heading");
    if (!dock.open) dock.showModal();
    document.body.classList.add("bullet-copilot-open");
    applyLayoutWidths(); updatePreviewScale();
    return;
  }
  const current = selectedTab(INSPECTOR_TABS);
  if (current && current !== "proposals") proposalReturnTab = current;
  els.tabProposals.hidden = false;
  els.buildDraft?.classList.remove("primary");
  els.buildDraft?.classList.add("secondary");
  selectTab("proposals", { focus: true });
}

function closeProposalPanel({ restoreFocus = true } = {}) {
  const dock = $("#bullet-copilot");
  if (dock.open) {
    proposalController?.abort(); proposalController = null;
    proposalValidationController?.abort(); proposalValidationController = null;
    els.panelProposals.setAttribute("aria-busy", "false");
    els.generateProposals.disabled = !bootstrap.ai.configured || !els.aiTarget.value;
    els.generateProposals.textContent = "Draft two proposals";
    setStatus(els.aiState, "Your alternatives are kept. Pending changes were cancelled.");
    dock.close();
    document.body.classList.remove("bullet-copilot-open");
    applyLayoutWidths(); updatePreviewScale();
    els.inspectorPanels.append(els.panelProposals);
    els.panelProposals.hidden = true;
    els.panelProposals.inert = true;
    els.panelProposals.setAttribute("role", "tabpanel");
    els.panelProposals.setAttribute("aria-labelledby", "tab-proposals");
    if (restoreFocus) {
      const target = $(proposalReturnFocus);
      if (target?.closest("#inspector")) selectTab(proposalReturnTab);
      else if (target?.closest("#panel-content")) selectTab("content");
      if (target?.getClientRects().length) target.focus({ preventScroll: true });
    }
    return;
  }
  selectTab(proposalReturnTab, { activateWorkspace: false });
  els.tabProposals.hidden = !proposalBundle;
  els.buildDraft?.classList.remove("secondary");
  els.buildDraft?.classList.add("primary");
  if (!restoreFocus) return;
  const intake = proposalBundle?.type === "intake";
  const target = intake ? els.buildDraft : $(proposalReturnFocus) || els.generateProposals;
  if (target.closest("#inspector")) selectTab(proposalReturnTab);
  else if (target.closest("#panel-content")) selectTab("content");
  else {
    selectTab("ai");
    openCoachConversation();
  }
  requestAnimationFrame(() => target.focus({ preventScroll: true }));
}

async function generateProposals({ rewriteInstruction = "", sourceDraft = "", feedback = "", promptLabel = "" } = {}) {
  const returnFocus = captureFocus();
  const nodeId = els.aiTarget.value;
  if (!nodeId) {
    toast("Select a bullet first.", "warn");
    return;
  }
  if (!bootstrap.ai.configured) { setStatus(els.aiState, `${AI_OFF} Your draft is kept here.`, "error"); return; }
  const sourceText = findNode(store.current(), nodeId)?.node.text || "";
  if ((!sourceText.trim() || isBulletGuide(sourceText)) && !els.aiEvidence.value.trim()) {
    openProposalPanel({ bullet: true });
    $("#copilot-facts").open = true;
    setStatus(els.aiState, "Describe what you did in Supporting facts before generating a bullet.", "warn");
    $("#copilot-evidence").focus();
    return;
  }
  proposalController?.abort();
  const controller = new AbortController();
  proposalController = controller;
  const resume = store.current();
  const stateToken = store.stateToken();
  const fitMode = marginRefine ? "margin" : els.aiFitMode?.value === "characters" ? "characters" : "lines";
  const targetLines = fitMode === "lines" ? clamp(Number(els.aiLineTarget?.value) || aiTargetLines(nodeId), 1, 6) : undefined;
  const targetCharacters = fitMode === "characters"
    ? clamp(Number(els.aiCharacterTarget?.value) || aiFitSettings(nodeId).targetCharacters, 1, Number(bootstrap.template.limits.maxProposalChars) || 500)
    : undefined;
  const goalLines = fitMode === "margin" ? marginGoalLines : null;
  els.generateProposals.disabled = true;
  els.generateProposals.textContent = "Drafting proposals…";
  openProposalPanel({ bullet: true });
  els.panelProposals.setAttribute("aria-busy", "true");
  setStatus(els.aiState, "Writing your suggestion…", "loading");
  const previous = proposalBundle?.type === "bullet" && !proposalIsStale() ? proposalBundle : null;
  if (!previous) proposalBundle = null;
  renderProposals();
  const evidenceNote = els.aiEvidence.value.trim();
  const evidenceVersion = evidenceInputVersion;
  const jobText = store.current().target.jobText || "";
  let firstNewOption = "";
  const slowNotice = setTimeout(() => {
    if (proposalController === controller && !controller.signal.aborted) {
      setStatus(els.aiState, "Still working on your rewrite. You can cancel; your original is unchanged.", "loading");
    }
  }, 15_000);
  const timeout = setTimeout(() => controller.abort(new DOMException(
    "This rewrite took too long. Try again; your original bullet is unchanged.", "TimeoutError",
  )), 45_000);
  try {
    const result = await api("/api/proposals", {
      resume,
      nodeId,
      field: "text",
      rewriteInstruction, sourceDraft, feedback,
      evidence: evidenceNote,
      jobText,
      fitMode,
      ...(fitMode === "characters" ? { targetCharacters } : { targetLines }),
      ...(goalLines ? { goalLines } : {}),
    }, { signal: controller.signal });
    if (proposalController !== controller) return;
    if (controller.signal.aborted) throw controller.signal.reason;
    await document.fonts?.ready;
    if (proposalController !== controller) return;
    if (controller.signal.aborted) throw controller.signal.reason;
    if (!stateIsCurrent(stateToken) || els.aiTarget.value !== nodeId
      || evidenceInputVersion !== evidenceVersion || els.aiEvidence.value.trim() !== evidenceNote
      || (marginRefine ? "margin" : els.aiFitMode?.value || "lines") !== fitMode
      || (fitMode !== "margin" && (fitMode === "characters" ? Number(els.aiCharacterTarget?.value) !== targetCharacters : Number(els.aiLineTarget?.value) !== targetLines))) {
      setStatus(els.aiState, "The resume or selected bullet changed. Draft new proposals.", "warn");
      return;
    }
    if (fitMode === "margin" && (result.fitMode !== "margin" || ![1, 2].includes(result.targetLines))) throw new Error("The server did not verify the required margin fit. Nothing was changed.");
    firstNewOption = result.options[0]?.id || "";
    bootstrap.ai.status = "Request succeeded";
    bootstrap.ai.code = null;
    syncCoachContext();
    proposalBundle = { ...result, type: "bullet", fitMode, targetLines: fitMode === "margin" ? result.targetLines : targetLines, targetCharacters, evidenceNote, evidenceVersion, jobText, stateToken };
    for (const option of proposalBundle.options) { option.verifiedText = option.text; measureProposalOption(option); option.prompt = rewriteInstruction; option.promptLabel = promptLabel; }
    if (previous && fitMode !== "margin") proposalBundle.options = [...previous.options, ...proposalBundle.options];
    proposalBundle.activeOptionId = firstNewOption;
    $("#copilot-settings").open = false;
    renderProposals();
    const exactCount = proposalBundle.options.filter((option) => option.exactFit).length;
    const targetLabel = fitMode === "characters" ? `${targetCharacters} characters` : `${targetLines} ${targetLines === 1 ? "line" : "lines"}`;
    setStatus(els.aiState, fitMode === "margin" ? "Review a rewrite, then Apply." : exactCount === proposalBundle.options.length
      ? `Within ${targetLabel}. Review, then Add or Replace.`
      : `${exactCount} of ${proposalBundle.options.length} proposals fit ${targetLabel}. Shorten an option to stay within the limit.`, exactCount === proposalBundle.options.length ? "ok" : exactCount ? "warn" : "error");
  } catch (error) {
    if (proposalController === controller && (error.name !== "AbortError" || controller.signal.reason?.name === "TimeoutError")) {
      if (!stateIsCurrent(stateToken) || evidenceInputVersion !== evidenceVersion || els.aiEvidence.value.trim() !== evidenceNote) setStatus(els.aiState, "The resume or supporting evidence changed. Draft new proposals; your evidence is still here.", "warn");
      else setStatus(els.aiState, controller.signal.reason?.name === "TimeoutError" ? controller.signal.reason.message : error.message, "error");
    }
  } finally {
    clearTimeout(slowNotice);
    clearTimeout(timeout);
    if (proposalController === controller) {
      proposalController = null;
      els.panelProposals.setAttribute("aria-busy", "false");
      renderProposals();
      if (document.activeElement === document.body) restoreFocus(returnFocus);
      if (firstNewOption && $("#bullet-copilot").open) requestAnimationFrame(() => {
        const field = $(`[data-proposal-text="${selectorValue(firstNewOption)}"]`);
        if (els.panelProposals.contains(document.activeElement) || document.activeElement === document.body) field?.focus({ preventScroll: true });
        field?.scrollIntoView({ block: "nearest" });
      });
      els.generateProposals.disabled = !bootstrap.ai.configured || !els.aiTarget.value;
      els.generateProposals.textContent = "Draft two proposals";
    }
  }
}

async function acceptProposal(optionId, applyMode = "replace") {
  if (!coachEditsAllowed()) return;
  const permissionVersion = coachPermissionVersion;
  const bundle = proposalBundle;
  const option = bundle?.options.find((item) => item.id === optionId);
  if (!option) return;
  if (proposalIsStale()) {
    renderProposals();
    setStatus(els.aiState, "The resume, bullet, or fit target changed. Draft new proposals.", "warn");
    return;
  }
  const textarea = $(`[data-proposal-text="${selectorValue(optionId)}"]`);
  if (!syncProposalLineFit(optionId, textarea.value)) {
    const targetLabel = bundle.fitMode === "characters" ? `${bundle.targetCharacters} characters` : `${bundle.targetLines} lines`;
    setStatus(els.aiState, `This proposal must stay within ${targetLabel} before it can be applied.`, "warn");
    return;
  }
  const editedTextSnapshot = textarea.value;
  const draftVersion = proposalDraftVersion;
  const edited = { ...option, text: cleanInline(editedTextSnapshot) };
  const button = $(`[data-accept-proposal="${selectorValue(optionId)}"][data-apply-mode="${applyMode}"]`);
  const stateToken = store.stateToken();
  proposalValidationController?.abort();
  const controller = new AbortController();
  proposalValidationController = controller;
  const authorized = () => coachPermission !== "read-only" && coachPermissionVersion === permissionVersion
    && proposalValidationController === controller
    && proposalBundle === bundle
    && bundle.options.find((item) => item.id === optionId) === option
    && stateIsCurrent(stateToken)
    && proposalDraftVersion === draftVersion
    && textarea.value === editedTextSnapshot
    && !proposalIsStale();
  $$("[data-accept-proposal], [data-regenerate], [data-refine-proposal], #proposal-version", els.proposalList).forEach(control => { control.disabled = true; });
  button.textContent = "Checking…";
  els.panelProposals.setAttribute("aria-busy", "true");
  let rendererMismatch = false;
  try {
    const result = await api("/api/validate-proposal", {
      resume: deepClone(store.current()),
      nodeId: bundle.nodeId,
      field: bundle.field,
      sourceHash: bundle.sourceHash,
      evidence: bundle.evidenceNote,
      jobText: bundle.jobText,
      fitMode: bundle.fitMode,
      ...(bundle.fitMode === "characters" ? { targetCharacters: bundle.targetCharacters } : { targetLines: bundle.targetLines }),
      option: edited, applyMode,
    }, { signal: controller.signal });
    if (proposalValidationController !== controller) return;
    if (!authorized()) {
      setStatus(els.aiState, "The resume, proposal, evidence, or fit target changed during validation. No changes were applied.", "warn");
      return;
    }
    if (bundle.fitMode === "margin" && (result.fitMode !== "margin" || result.targetLines !== bundle.targetLines || result.layout?.fits !== true
      || !marginFits(result.layout.html, bundle.targetLines, bootstrap.marginPolicy)
      || !marginFits(result.layout.pdf, bundle.targetLines, bootstrap.marginPolicy))) {
      throw new Error("The server did not verify this rewrite's margin fit. Nothing was applied.");
    }
    const adding = applyMode === "add";
    const source = childCollection(store.current(), bundle.nodeId);
    if (result?.valid !== true || result.patch?.op !== (adding ? "add_bullet" : "replace_text")
      || result.patch.value !== edited.text || typeof result.nextSourceHash !== "string"
      || (adding ? result.patch.parentId !== source?.parent?.id || result.patch.afterNodeId !== bundle.nodeId
        : result.patch.nodeId !== bundle.nodeId || result.patch.field !== bundle.field)) {
      throw new Error("The validated proposal did not match this edit. Nothing was applied.");
    }
    let appliedId = bundle.nodeId;
    store.mutate((resume) => {
      const found = childCollection(resume, bundle.nodeId);
      const node = found.list[found.index];
      const target = adding ? { id: uid("bullet"), type: "bullet", text: edited.text, level: node.level, hidden: false,
        ...(node.targetLines ? { targetLines: node.targetLines } : {}), ...(node.targetCharacters ? { targetCharacters: node.targetCharacters } : {}) } : node;
      if (adding) { found.list.splice(found.index + 1, 0, target); appliedId = target.id; }
      target.text = edited.text;
      if (bundle.fitMode === "margin" && result.patch.formatting) target.formatting = deepClone(result.patch.formatting);
      else delete target.formatting;
      target.fitMode = bundle.fitMode === "margin" ? "lines" : bundle.fitMode;
      if (bundle.fitMode === "characters") target.targetCharacters = bundle.targetCharacters;
      else target.targetLines = bundle.targetLines;
    }, { versionLabel: adding ? "Added Coach bullet" : "Replaced Coach bullet" });
    if (bundle.fitMode !== "margin") bundle.stateToken = store.stateToken();
    bundle.sourceHash = result.nextSourceHash;
    bundle.revision = store.current().revision;
    option.applied = adding ? "Added as a new bullet" : "Replaced the original bullet";
    selectedPreviewNodeId = appliedId;
    selectedPreviewField = "";
    renderAll({ preserveFocus: false });
    els.aiFitMode.value = bundle.fitMode === "margin" ? "lines" : bundle.fitMode;
    if (bundle.fitMode === "characters") els.aiCharacterTarget.value = bundle.targetCharacters;
    else els.aiLineTarget.value = bundle.targetLines;
    renderProposals();
    scheduleSave();
    scheduleAnalysis();
    requestAnimationFrame(() => $(`[data-accept-proposal="${selectorValue(optionId)}"][data-apply-mode="${applyMode}"]`)?.focus({ preventScroll: true }));
    setStatus(els.aiState, `${option.applied}. Undo is available.`, "ok");

  } catch (error) {
    if (proposalValidationController !== controller) return;
    if (!authorized()) {
      setStatus(els.aiState, "The resume, proposal, evidence, or fit target changed during validation. No changes were applied; your current input is still available.", "warn");
      return;
    }
    if (error.code === "AI_LAYOUT_MISS") {
      rendererMismatch = true;
      option.exactFit = false;
      option.rendererRejected = true;
      option.rejectedText = option.text;
      const output = $(`[data-proposal-id="${selectorValue(optionId)}"] [data-proposal-fit]`);
      if (output) {
        output.textContent = bundle.fitMode === "characters"
          ? "The validated character count no longer matches. Edit the proposal and try again."
          : "The export renderer measured a different line count. Edit the proposal and try again.";
        output.dataset.state = "error";
        output.hidden = false;
      }
    }
    setStatus(els.aiState, error.message, "error");
  } finally {
    if (proposalValidationController !== controller) return;
    proposalValidationController = null;
    els.panelProposals.setAttribute("aria-busy", "false");
    renderProposals();
    if (button.isConnected) {
      button.textContent = applyMode === "add" ? "Add as new bullet" : "Replace bullet";
      button.disabled = rendererMismatch || !syncProposalLineFit(optionId, textarea.value);
    }
  }
}

function selectTab(tab, { focus = false, activateWorkspace = true } = {}) {
  if (tab === "consistency") { // the consistency checks live on the Whole page step
    [checkStep, reviewDetail, scoreView] = ["page", "analysis", "resume"];
    selectTab("score", { activateWorkspace });
    renderAnalysis();
    $("#panel-consistency").scrollIntoView({ block: "nearest" });
    if (focus) $("#panel-consistency").focus({ preventScroll: true });
    return;
  }
  const writing = WRITING_TABS.includes(tab);
  const ids = writing ? WRITING_TABS : INSPECTOR_TABS.includes(tab) ? INSPECTOR_TABS : [];
  if (!ids.length) return;
  if ($(`#panel-${tab}`)?.hidden) dismissStaleToast();
  const side = writing ? "editor" : "inspector";
  if (tab === "proposals") els.tabProposals.hidden = false;
  else if (!writing) proposalReturnTab = tab;
  for (const id of ids) {
    const selected = id === tab;
    const button = $(`#tab-${id}`);
    const panel = $(`#panel-${id}`);
    if (!writing) {
      button.setAttribute("aria-selected", String(selected));
      button.tabIndex = selected ? 0 : -1;
    }
    panel.hidden = !selected;
    panel.inert = !selected;
  }
  if (activateWorkspace) selectWorkspaceMode(side);
  if (focus) $(`#tab-${tab}`).focus();
  if (writing) {
    syncArrangeMode();
    syncArrangeSelection();
    updatePreviewScale();
    syncCoachVisibility();
  }
}

function moveTabFocus(event, ids) {
  const vertical = event.currentTarget.getAttribute("aria-orientation") === "vertical";
  const forward = vertical ? ["ArrowDown", "ArrowRight"] : ["ArrowRight"];
  const backward = vertical ? ["ArrowUp", "ArrowLeft"] : ["ArrowLeft"];
  if (!["Home", "End", ...forward, ...backward].includes(event.key)) return;
  const available = ids.filter((id) => !$(`#tab-${id}`).hidden);
  const current = Math.max(0, available.findIndex((id) => $(`#tab-${id}`) === document.activeElement || $(`#tab-${id}`).getAttribute("aria-selected") === "true"));
  const next = event.key === "Home" ? 0
    : event.key === "End" ? available.length - 1
      : (current + (forward.includes(event.key) ? 1 : -1) + available.length) % available.length;
  event.preventDefault();
  selectTab(available[next], { focus: true });
}

function clearTransientResults() {
  if ($("#bullet-copilot").open) closeProposalPanel({ restoreFocus: false });
  clearTimeout(analysisTimer);
  analysisController?.abort();
  proposalController?.abort();
  proposalValidationController?.abort();
  if (coachResumeId && coachThreads.has(coachResumeId)) stopCoachForNavigation(coachResumeId);
  if ($("#coach-history-dialog").open) $("#coach-history-dialog").close();
  intakeController?.abort();
  intakeValidationController?.abort();
  analysisController = null;
  proposalController = null;
  proposalValidationController = null;
  coachController = null;
  intakeController = null;
  intakeValidationController = null;
  analysisRequestId += 1;
  pendingScoreMessage = false;
  analysis = null;
  analysisError = "";
  jobMatch = null;
  jobMatchError = "";
  proposalBundle = null;
  if (els.generateProposals) {
    els.generateProposals.disabled = !bootstrap.ai.configured || !els.aiTarget.value;
    els.generateProposals.textContent = "Draft two proposals";
  }
  els.panelProposals?.setAttribute("aria-busy", "false");
}

function deleteCurrentResume() {
  const id = store.current().id;
  if (coachResumeId && coachThreads.has(coachResumeId)) stopCoachForNavigation(coachResumeId);
  store.deleteCurrent();
  void coachArchive(id).persistence.remove();
}

const jobCityFilters = [
  ["New York", /\b(?:new york|nyc|manhattan)\b/i],
  ["Chicago", /\bchicago\b/i],
  ["Boston", /\bboston\b/i],
  ["San Francisco", /\b(?:san francisco|sf)\b/i],
  ["Los Angeles", /\blos angeles\b/i],
  ["Houston", /\bhouston\b/i],
  ["London", /\blondon\b/i],
  ["Paris", /\bparis\b/i],
  ["Frankfurt", /\bfrankfurt\b/i],
  ["Toronto", /\btoronto\b/i],
  ["Hong Kong", /\bhong kong\b/i],
  ["Singapore", /\bsingapore\b/i],
];
// ponytail: city aliases use the feed's location only; structured ATS offices can replace this when available.
function jobCities(job) {
  return jobCityFilters.filter(([, pattern]) => pattern.test(job.location || "")).map(([city]) => city);
}

function jobTitleLevel(job) {
  const title = job.role || "";
  return [
    ["Intern / student", /\b(?:intern(?:ship)?|summer|graduate|apprentice)\b/i],
    ["Managing director", /\bmanaging director\b/i],
    ["Vice president", /\b(?:vice president|vp)\b/i],
    ["Director", /\bdirector\b/i],
    ["Associate", /\bassociate\b/i],
    ["Analyst", /\banalyst\b/i],
  ].find(([, pattern]) => pattern.test(title))?.[0] || "Other roles";
}

// The Wall Street Prep workspace embeds this app from the same origin; its Progress page keeps the interview date.
function workspaceParent() {
  try { return window.parent !== window && window.parent.location.origin === location.origin ? window.parent : null; }
  catch { return null; }
}

const localToday = () => new Date(Date.now() - new Date().getTimezoneOffset() * 60000).toISOString().slice(0, 10);

function jobStageMarkup(job, stages) {
  const stage = jobStage(stages, job.id), name = `${escapeHtml(job.role)} at ${escapeHtml(job.company)}`, id = escapeHtml(job.id);
  const action = stage !== "Interviewing" || !workspaceParent() ? "" : interviewDate.jobId === job.id
    ? `<label><span>Interview date</span><input type="date" data-interview-date-input min="${localToday()}" value="${escapeHtml(interviewDate.value)}" aria-label="Interview date for ${name}" /></label><button type="button" class="secondary" data-save-interview-date="${id}">Save date</button><button type="button" class="quiet" data-cancel-interview-date>Cancel</button>`
    : `<button type="button" class="quiet" data-open-interview-date="${id}" aria-label="Set interview date for ${name}">Set interview date</button>`;
  return `<div class="tailor-job-stage"><label><span class="visually-hidden">Application stage for ${name}</span><select data-job-stage="${id}">${JOB_STAGES.map(value => `<option${value === stage ? " selected" : ""}>${value}</option>`).join("")}</select></label>${action}</div>`;
}

function interviewDateAction(button) {
  const jobId = button.dataset.openInterviewDate || button.dataset.saveInterviewDate || interviewDate.jobId;
  if (button.hasAttribute("data-save-interview-date")) {
    const date = interviewDate.value, parent = workspaceParent();
    let job;
    try { job = readSavedJobs(localStorage).find(item => item.id === jobId); }
    catch (error) { setStatus($("#clone-state"), error.message, "error"); return; }
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || date < localToday()) {
      setStatus($("#clone-state"), "Choose today or a later date for the interview.", "error");
      $("[data-interview-date-input]")?.focus();
      return;
    }
    if (!job || !parent) {
      setStatus($("#clone-state"), job ? "Open Resume Builder from the Wall Street Prep workspace to set the interview date." : "This saved job changed in another window. Choose it again from the job list.", "error");
      return;
    }
    parent.postMessage({ type: "wsp-resume-interview-date", date, company: job.company }, location.origin);
  }
  interviewDate = { jobId: button.hasAttribute("data-open-interview-date") ? jobId : "", value: "" };
  renderSavedJobs();
  $(interviewDate.jobId ? "[data-interview-date-input]" : `[data-open-interview-date="${CSS.escape(jobId)}"]`)?.focus({ preventScroll: true });
}

function renderSavedJobs() {
  let saved = [], stages = null;
  try { saved = readSavedJobs(localStorage); }
  catch (error) {
    setStatus($("#clone-state"), error.message, "error");
  }
  if (jobScope === "saved") {
    try { stages = readJobStages(localStorage); }
    catch (error) { setStatus($("#clone-state"), error.message, "error"); }
  }
  const matchesScope = item => jobScope === "all" || item.firmType === jobScope;
  const feedUrls = new Set(jobCatalog.jobs.map(job => job.url));
  const discovered = jobWatch.webJobs.filter(job => !feedUrls.has(job.url));
  const jobs = jobScope === "saved" ? saved : [...jobCatalog.jobs, ...discovered].filter(matchesScope);
  for (const button of $$("[data-job-scope]")) button.setAttribute("aria-pressed", String(button.dataset.jobScope === jobScope));
  $("#clone-refresh-jobs").hidden = jobScope === "saved";
  $("#clone-refresh-jobs").disabled = Boolean(catalogController);
  const sources = jobCatalog.sources.filter(matchesScope);
  const companyGroup = name => sources.find(source => source.company === name)?.group || jobs.find(job => job.company === name)?.group || jobs.find(job => job.company === name)?.firmType || "saved";
  const matchesCompany = job => !$("#clone-job-filter").value || ($("#clone-job-filter").value.startsWith("group:") ? companyGroup(job.company) === $("#clone-job-filter").value.slice(6) : job.company === $("#clone-job-filter").value);
  const selectedSource = sources.find(source => source.company === $("#clone-job-filter").value);
  const unavailable = [...new Set(sources.filter(source => matchesCompany(source) && (source.error || source.stale)).map(source => source.company))];
  const catalogStatus = $("#clone-catalog-state");
  catalogStatus.textContent = jobScope === "saved" ? stages && saved.length ? JOB_STAGES.map(stage => [stage, saved.filter(job => jobStage(stages, job.id) === stage).length]).filter(([, count]) => count).map(([stage, count]) => `${stage} ${count}`).join(" · ") : "" : catalogController ? "Loading openings…" : jobCatalogError || (unavailable.length ? selectedSource ? `Couldn't refresh ${selectedSource.company}. Check its website for current openings.` : "Some firms couldn’t refresh. Previously loaded jobs are still available." : "");
  catalogStatus.hidden = !catalogStatus.textContent;
  const filter = $("#clone-job-filter"), company = filter.value;
  const companies = [...new Set([...jobs.map(job => job.company), ...sources.map(source => source.company)])].sort((a, b) => a.localeCompare(b));
  const groups = [["bb", "Bulge brackets"], ["eb", "Elite boutiques"], ["mm", "Middle-market banks"], ["ib", "Other investment banks"], ["pe", "Private equity"], ["saved", "Saved companies"]];
  filter.innerHTML = '<option value="">All companies</option>' + groups.map(([key, label]) => {
    const members = companies.filter(name => companyGroup(name) === key);
    return members.length ? `<optgroup label="${label}">${["bb", "eb", "mm"].includes(key) ? `<option value="group:${key}">All ${label.toLowerCase()}</option>` : ""}${members.map(value => `<option value="${escapeHtml(value)}">${escapeHtml(value)}</option>`).join("")}</optgroup>` : "";
  }).join("");
  filter.value = [...filter.options].some(option => option.value === company) ? company : "";
  const levels = new Set(jobs.map(jobTitleLevel));
  for (const [id, label, values] of [
    ["clone-job-location", "All cities", jobCityFilters.map(([city]) => city)],
    ["clone-job-level", "All levels", ["Intern / student", "Analyst", "Associate", "Vice president", "Director", "Managing director", "Other roles"].filter(level => levels.has(level))],
  ]) {
    const select = $("#" + id), previous = select.value;
    const options = values;
    select.innerHTML = `<option value="">${label}</option>` + options.map(value => `<option value="${escapeHtml(value)}">${escapeHtml(value)}</option>`).join("");
    select.value = options.includes(previous) ? previous : "";
  }
  const location = $("#clone-job-location").value, level = $("#clone-job-level").value;
  const query = $("#clone-job-search").value.trim().toLocaleLowerCase();
  const visible = jobs.filter(job => (!location || jobCities(job).includes(location)) && (!level || jobTitleLevel(job) === level) && matchesCompany(job) && (!query || query.split(/\s+/).every(term => `${job.role} ${job.company} ${job.location || ""}`.toLocaleLowerCase().includes(term))));
  if (jobScope !== "saved") {
    // ponytail: title hints rank/filter roles; verified seniority requires normalized feed metadata.
    const priority = job => Number(["bb", "eb", "mm"].includes(companyGroup(job.company))) * 8 + Number(jobTitleLevel(job) === "Intern / student") * 4 + Number(jobTitleLevel(job) === "Analyst") * 2 + Number(jobCities(job).length > 0);
    visible.sort((a, b) => priority(b) - priority(a) || a.company.localeCompare(b.company) || a.role.localeCompare(b.role));
  }
  $("#clone-job-count").textContent = `${visible.length} ${visible.length === 1 ? "job" : "jobs"}${jobScope === "saved" ? " saved" : location ? ` · ${location}` : " · All cities"}`;
  $("#clone-job-list").innerHTML = visible.length ? visible.map(job => `<article class="tailor-job-row">
    <button type="button" class="quiet tailor-job-select" ${jobScope === "saved" ? "data-use-job" : job.discovery ? "data-discovered-job" : "data-catalog-job"}="${escapeHtml(job.id)}" ${catalogJobController ? "disabled" : ""} aria-label="${jobScope === "saved" ? "Use" : "Import"} ${escapeHtml(job.role)} at ${escapeHtml(job.company)}">
      <span class="tailor-job-title">${escapeHtml(job.role)}${jobWatch.newIds.includes(job.id) ? '<span class="tailor-job-new">New</span>' : ""}</span>
      <span class="tailor-job-location">${escapeHtml(job.company)}${job.location ? ` · ${escapeHtml(jobCities(job).join(", ") || job.location)}` : ""}</span>
    </button>
    ${job.url ? `<a class="tailor-posting-link" href="${escapeHtml(job.url)}" target="_blank" rel="noopener noreferrer" aria-label="View ${escapeHtml(job.role)} at ${escapeHtml(job.company)} (opens in a new tab)">View job<img class="figma-icon" src="assets/figma/job-link.svg" width="20" height="20" alt="" aria-hidden="true" /></a>` : ""}
    ${stages ? jobStageMarkup(job, stages) : ""}
  </article>`).join("") : `<div class="tailor-jobs-empty"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="7" width="18" height="14" rx="2"/><path d="M8 7V4h8v3M3 12c5 3 13 3 18 0m-9 0v4"/></svg><h3>${catalogController && jobScope !== "saved" ? "Loading openings" : jobs.length || query || filter.value ? "No matching jobs" : jobScope === "saved" ? "Choose the job you want" : "No openings available"}</h3><p>${jobs.length || query || filter.value ? "Try a different title, company or location." : jobScope === "saved" ? "Save a job description, then use it to tailor a copy of your resume." : "You can also add a job description from any firm."}</p>${jobs.length || query || filter.value ? '<button type="button" class="secondary" data-clear-job-search>Clear filters</button>' : '<button type="button" class="secondary" data-create-job>Add a job</button>'}</div>`;
  if (selectedSource && !visible.length && !query && !location && !level && !catalogController && jobScope !== "saved") {
    $("#clone-job-list").innerHTML = `<div class="tailor-jobs-empty"><h3>${escapeHtml(selectedSource.company)}</h3><p>${selectedSource.coverage === "website" ? jobWatch.searchSources.some(source => source.company === selectedSource.company && source.searchPerformed && !source.error) ? "No verified postings were found in the latest web search. Check the firm’s website for other opportunities." : "Check the firm's website for opportunities. Its vacancies aren't synced here yet." : selectedSource.error || selectedSource.stale ? "The latest openings couldn't be loaded. You can check the firm’s website directly." : "No matching openings in the current feed. The firm may list other programmes on its website."}</p><a class="tailor-posting-link" href="${escapeHtml(selectedSource.url)}" target="_blank" rel="noopener noreferrer">${["M. Klein & Company", "Qatalyst Partners"].includes(selectedSource.company) ? "Visit firm website" : "View careers"}</a></div>`;
  }
}

async function loadJobWatch() {
  if (jobWatchBusy) return;
  jobWatchBusy = true;
  clearTimeout(jobWatchTimer);
  try {
    const next = await api("/api/job-watch", { action: "status" }, { signal: AbortSignal.timeout(10000) });
    const changed = JSON.stringify([next.webJobs, next.newIds]) !== JSON.stringify([jobWatch.webJobs, jobWatch.newIds]);
    const completed = next.lastChecked && next.lastChecked !== jobWatch.lastChecked;
    jobWatch = next;
    if (els.cloneDialog.open && els.cloneDialog.dataset.view === "jobs") {
      if (changed) renderSavedJobs();
      if (completed) loadJobCatalog();
    }
  } catch (error) {
    jobWatch.error = error.message || "Couldn't load the openings watch. Try again.";
  } finally {
    jobWatchBusy = false;
      if (els.cloneDialog.open) jobWatchTimer = setTimeout(() => loadJobWatch(), 10000);
  }
}

async function loadJobCatalog(refresh = false) {
  if (catalogController) return;
  const controller = new AbortController();
  catalogController = controller;
  jobCatalogError = "";
  renderSavedJobs();
  try {
    const data = await api("/api/jobs", { refresh }, { signal: AbortSignal.any([controller.signal, AbortSignal.timeout(45000)]) });
    if (controller.signal.aborted) return;
    if (!Array.isArray(data.jobs) || !Array.isArray(data.sources)) throw new Error("The job list could not be read. Try refreshing.");
    jobCatalog = data;
  } catch (error) {
    if (!controller.signal.aborted) jobCatalogError = "Couldn't load firm openings. Refresh to try again, or use a saved job.";
  } finally {
    if (catalogController === controller) {
      catalogController = null;
      if (els.cloneDialog.open && els.cloneDialog.dataset.view === "jobs") renderSavedJobs();
    }
  }
}

function filterTailorJobs() {
  tailorViewRevision += 1;
  catalogJobController?.abort();
  catalogJobController = null;
  setStatus($("#clone-state"), "", "idle");
  renderSavedJobs();
}

async function openCatalogJob(button) {
  if (catalogJobController || tailorController) return;
  const controller = new AbortController(), revision = tailorViewRevision;
  catalogJobController = controller;
  button.setAttribute("aria-busy", "true");
  for (const item of $$("[data-catalog-job]")) item.disabled = true;
  setStatus($("#clone-state"), "Loading the job description…", "loading");
  try {
    const { job } = await api("/api/job", { id: button.dataset.catalogJob }, { signal: AbortSignal.any([controller.signal, AbortSignal.timeout(20000)]) });
    if (controller.signal.aborted || !els.cloneDialog.open || revision !== tailorViewRevision) return;
    if (els.cloneDialog.dataset.coach === "true") void researchCoachJob({ ...job, id: "" });
    else showTailorJobForm({ job: { ...job, id: "" } });
  } catch (error) {
    if (!controller.signal.aborted && els.cloneDialog.open && revision === tailorViewRevision) setStatus($("#clone-state"), error.name === "TimeoutError" ? "The firm took too long to return the description. Try again." : error.message, "error");
  } finally {
    if (catalogJobController === controller) {
      catalogJobController = null;
      if (els.cloneDialog.open && revision === tailorViewRevision) {
        renderSavedJobs();
        $$("[data-catalog-job]").find(item => item.dataset.catalogJob === button.dataset.catalogJob)?.focus({ preventScroll: true });
      }
    }
  }
}

function showTailorJobs({ focus = true } = {}) {
  tailorViewRevision += 1;
  catalogJobController?.abort();
  catalogJobController = null;
  els.cloneDialog.dataset.view = "jobs";
  setStatus($("#clone-state"), "", "idle");
  renderSavedJobs();
  setTailoringBusy(false);
  if (focus) $("#clone-job-search").focus({ preventScroll: true });
}

function showTailorJobForm({ job = null, fresh = false } = {}) {
  tailorViewRevision += 1;
  catalogJobController?.abort();
  catalogJobController = null;
  if (job) {
    els.cloneRole.value = job.role;
    els.cloneCompany.value = job.company;
    els.cloneJobText.value = job.jobText;
    els.cloneDialog.dataset.jobId = job.id;
    tailorPosting = job.url ? { url: job.url, location: job.location || "", firmType: job.firmType || "" } : null;
  } else if (fresh) {
    tailorPosting = null;
    delete els.cloneDialog.dataset.jobId;
    els.cloneRole.value = "";
    els.cloneCompany.value = "";
    els.cloneJobText.value = "";
  }
  $("#clone-posting-source").hidden = !tailorPosting;
  $("#clone-posting-source").innerHTML = tailorPosting ? `<a href="${escapeHtml(tailorPosting.url)}" target="_blank" rel="noopener noreferrer">View original posting</a>${tailorPosting.location ? ` · ${escapeHtml(tailorPosting.location)}` : ""}` : "";
  for (const field of [els.cloneRole, els.cloneCompany, els.cloneJobText]) field.setCustomValidity("");
  els.cloneDialog.dataset.view = "form";
  setStatus($("#clone-state"), "", "idle");
  setTailoringBusy(false);
  els.cloneRole.focus({ preventScroll: true });
}

async function researchCoachJob(job) {
  if (coachController || activeDictation) return;
  try { job = { ...job, ...jobFields(job) }; }
  catch (error) {
    showTailorJobForm({ job: { role: typeof job?.role === "string" ? job.role.slice(0, 200) : "", company: typeof job?.company === "string" ? job.company.slice(0, 200) : "", jobText: typeof job?.jobText === "string" ? job.jobText.slice(0, 30000) : "", id: "" } });
    setStatus($("#clone-state"), error.message, "error");
    els.cloneJobText.focus();
    return;
  }
  tailorReturnFocus = null;
  els.cloneDialog.close();
  selectTab("ai");
  const session = coachSession(), resume = deepClone(store.current()), token = store.stateToken();
  const controller = new AbortController();
  coachController = controller;
  session.retryJob = null;
  session.retryContent = "";
  session.title ||= `Tailor for ${job.company}`.slice(0, 60);
  session.messages.push({ role: "user", content: `Tailor for ${job.role} at ${job.company}.` });
  session.status = { text: "Researching this role…", state: "loading" };
  session.updatedAt = new Date().toISOString();
  renderCoach({ scrollToLatest: true });
  try {
    const signal = AbortSignal.any([controller.signal, AbortSignal.timeout(55000)]);
    // ponytail: one grounded brief plus the existing matcher; multi-step research
    // only if a sourced brief proves insufficient. Public search receives only
    // the role/company query. The existing server
    // research path never forwards resume fields to Google Search.
    const query = `Research online: ${job.role.slice(0, 90)} at ${job.company.slice(0, 90)}. Find the role’s priorities and the firm’s focus. Use official sources.`;
    const [research, match] = await Promise.allSettled([
      api("/api/coach", { resume, messages: [{ role: "user", content: query }] }, { signal }),
      api("/api/job-match", { resume, jobText: job.jobText }, { signal }),
    ]);
    if (signal.aborted) throw signal.reason;
    if (session !== coachSession() || !stateIsCurrent(token)) throw new Error("The resume changed. Choose the job again for current evidence.");
    if (research.status === "rejected" && match.status === "rejected") throw new Error("Research couldn’t connect. Try again.");
    const requirements = match.status === "fulfilled" ? match.value.requirements.filter(r => !r.excluded).sort((a, b) => Number(b.category === "must-have") - Number(a.category === "must-have")).slice(0, 3) : [];
    const wording = value => cleanInline(value).replace(/[\\`*_[\]<>]/g, "").slice(0, 200);
    const evidence = requirements.find(r => r.evidence?.length)?.evidence[0];
    const priorities = requirements.map(r => `- **${wording(r.text)}** — ${r.status === "matched" ? "supported wording" : r.status === "partial" ? "partial evidence" : "needs your evidence"}`).join("\n");
    const publicFindings = research.status === "fulfilled" && typeof research.value.reply === "string"
      ? research.value.reply.slice(0, 4000) : "Public sources couldn’t be verified. Try research again.";
    session.messages.push({ role: "assistant", content: [priorities && `**Role priorities**\n${priorities}`, evidence && `**Your evidence**\n\n${wording(evidence.text)}`, `**Company research**\n\n${publicFindings}`].filter(Boolean).join("\n\n"),
      jobContext: deepClone(job), jobEvidence: evidence?.nodeId || "", researchRevision: resume.revision });
    session.status = { text: "", state: "" };
    if (evidence && findNode(store.current(), evidence.nodeId)) selectPreviewNode(evidence.nodeId);
    if (research.status === "rejected") session.retryJob = deepClone(job);
  } catch (error) {
    if (coachController !== controller || session !== coachSession()) return;
    session.retryJob = deepClone(job);
    session.status = { text: error.name === "AbortError" ? "Research stopped. Your resume is unchanged." : error.name === "TimeoutError" ? "Research took too long. Try again." : error.message, state: "warn" };
  } finally {
    if (coachController === controller) {
      coachController = null;
      session.updatedAt = new Date().toISOString();
      renderCoach({ scrollToLatest: true });
      els.coachInput.focus({ preventScroll: true });
    }
  }
}

async function openNativeJobCopy(resumeId, target = null) {
  if (nativeCopyPending) return;
  nativeCopyPending = true;
  try {
    const copy = await docsWorkspace.duplicate(resumeId, { target });
    await openLibraryResume(copy.id);
    if (store.data.activeResumeId !== copy.id) return;
    await docsWorkspace.open();
    await docsWorkspace.switchMode("docs");
    els.cloneDialog.close();
  } catch (error) { docsWorkspace.reportError(error); }
  finally { nativeCopyPending = false; }
}

function openCloneDialog(resumeId = store.data.activeResumeId, { browse = false, coach = false } = {}) {
  const resume = store.data.resumes.find(item => item.id === resumeId);
  if (!resume) return;
  els.cloneDialog.dataset.resumeId = resumeId;
  els.cloneDialog.dataset.coach = String(coach);
  tailorReturnFocus = document.activeElement;
  showTailorJobs({ focus: false });
  els.cloneDialog.showModal();
  $("#clone-job-search").focus();
  loadJobCatalog();
  loadJobWatch();
}

function setTailoringBusy(busy) {
  const form = els.cloneDialog.dataset.view === "form";
  const coach = els.cloneDialog.dataset.coach === "true";
  els.cloneRole.parentElement.firstChild.textContent = coach ? "Job title" : "Job title (optional for tailoring)";
  els.cloneCompany.parentElement.firstChild.textContent = coach ? "Company" : "Company (optional for tailoring)";
  els.cloneDialog.dataset.busy = String(busy);
  document.body.toggleAttribute("data-tailoring", busy);
  $("#clone-jobs").hidden = busy || form;
  $("#clone-fields").hidden = busy || !form;
  $("#clone-progress").hidden = !busy;
  $("#clone-dialog-title").textContent = busy ? "Tailoring your resume" : form ? (coach ? "Add a job" : els.cloneDialog.dataset.jobId || tailorPosting ? "Tailor for this job" : "Create a job") : coach ? "Choose a job" : "Find a job to tailor for";
  for (const input of $$("input, textarea", $("#clone-fields"))) input.disabled = busy || !form;
  for (const id of ["clone-back-jobs", "clone-save-job", "confirm-clone"]) $("#" + id).hidden = busy || !form;
  $("#clone-new-job").hidden = busy || form;
  $("#clone-check-match").hidden = busy || form || coach || els.cloneDialog.dataset.resumeId !== store.data.activeResumeId;
  $("#clone-new-job").lastChild.textContent = coach ? "Add a job" : "Create new job";
  $("#clone-cancel").hidden = !busy && form;
  els.confirmClone.disabled = busy;
  $("#clone-save-job").disabled = busy;
  const native = store.data.resumes.find(item => item.id === els.cloneDialog.dataset.resumeId)?.documentRef;
  els.confirmClone.textContent = coach ? "Research this job" : native ? "Edit copy for this job" : "Tailor and open copy";
  // AI off: Save job stays; the one note replaces the tailoring action.
  if (!bootstrap.ai.configured && !native && !coach) els.confirmClone.hidden = true;
  $("#clone-job-help").textContent = native ? "Job details will be saved with the copy for you to edit." : bootstrap.ai.configured ? "Include the responsibilities and requirements. AI uses your existing experience to tailor a new copy." : `${AI_OFF} Save this job now; tailoring a copy needs AI.`;
  $("#clone-job-help").classList.toggle("visually-hidden", coach);
  if (coach) $("#clone-job-help").textContent = "Research uses public job details. Your resume stays unchanged.";
  if (native && form && !coach) $("#clone-dialog-title").textContent = "Edit a copy for this job";
  if (native) $("#clone-check-match").hidden = true;
}

function validTailorJob({ requireDetails = false } = {}) {
  const jobText = els.cloneJobText.value.trim();
  els.cloneJobText.setCustomValidity(jobText.length < 30 ? "Paste the job description, including its responsibilities and requirements." : "");
  els.cloneRole.setCustomValidity(requireDetails && !els.cloneRole.value.trim() ? "Enter the job title to save this job." : "");
  els.cloneCompany.setCustomValidity(requireDetails && !els.cloneCompany.value.trim() ? "Enter the company name to save this job." : "");
  return $("#clone-form").reportValidity();
}

async function saveTailorJob() {
  const fields = { ...tailorPosting, role: els.cloneRole.value.trim(), company: els.cloneCompany.value.trim(), jobText: els.cloneJobText.value.trim() };
  const sourceId = els.cloneDialog.dataset.resumeId, viewRevision = tailorViewRevision;
  const job = await saveJob(localStorage, fields, { id: els.cloneDialog.dataset.jobId || "" });
  if (els.cloneDialog.open && viewRevision === tailorViewRevision && els.cloneDialog.dataset.resumeId === sourceId && fields.role === els.cloneRole.value.trim() && fields.company === els.cloneCompany.value.trim() && fields.jobText === els.cloneJobText.value.trim()) els.cloneDialog.dataset.jobId = job.id;
  return job;
}

async function saveJobToPicker() {
  if (!validTailorJob({ requireDetails: true }) || tailorController || $("#clone-save-job").disabled) return;
  $("#clone-save-job").disabled = true;
  els.confirmClone.disabled = true;
  const viewRevision = tailorViewRevision;
  try {
    const job = await saveTailorJob();
    if (!els.cloneDialog.open || viewRevision !== tailorViewRevision) return;
    $("#clone-job-search").value = "";
    $("#clone-job-filter").value = "";
    jobScope = "saved";
    showTailorJobs({ focus: false });
    $$("[data-use-job]", $("#clone-job-list")).find(button => button.dataset.useJob === job.id)?.focus({ preventScroll: true });
  } catch (error) {
    if (els.cloneDialog.open && viewRevision === tailorViewRevision) setStatus($("#clone-state"), error.message, "error");
  } finally {
    if (viewRevision === tailorViewRevision) { $("#clone-save-job").disabled = false; els.confirmClone.disabled = false; }
  }
}

async function tailorResume(event) {
  event.preventDefault();
  if (tailorController || els.cloneDialog.dataset.view !== "form" || $("#clone-save-job").disabled) return;
  if (!validTailorJob()) return;
  const jobText = els.cloneJobText.value.trim(), role = els.cloneRole.value.trim(), company = els.cloneCompany.value.trim();
  if (els.cloneDialog.dataset.coach === "true") {
    if (validTailorJob({ requireDetails: true })) void researchCoachJob({ ...tailorPosting, role, company, jobText });
    return;
  }
  if (store.data.resumes.find(item => item.id === els.cloneDialog.dataset.resumeId)?.documentRef) {
    await openNativeJobCopy(els.cloneDialog.dataset.resumeId, { role, company, jobText });
    return;
  }
  const saveBeforeTailoring = Boolean(role && company);
  if (!bootstrap.ai.configured) {
    setStatus($("#clone-state"), `${AI_OFF} Tailoring needs AI, so your resume is unchanged. Your job details are kept here.`, "error");
    return;
  }
  if (rejectedDrafts.size) {
    setStatus($("#clone-state"), "Resolve the highlighted fields in the editor before tailoring. Your job details are kept here.", "error");
    return;
  }
  const controller = new AbortController();
  tailorController = controller;
  setStatus($("#clone-state"), "", "idle");
  setTailoringBusy(true);
  $("#clone-cancel").focus({ preventScroll: true });
  const timeout = setTimeout(() => controller.abort(new DOMException("Tailoring took too long. Your resume is unchanged. Try again.", "TimeoutError")), 90000);
  try {
    if (els.cloneDialog.dataset.resumeId === store.data.activeResumeId && bulletEditors && !await bulletEditors.flush({ wait: true })) {
      throw new Error("Finish the current bullet edit before tailoring. Your job details are kept here.");
    }
    if (controller.signal.aborted || !els.cloneDialog.open) return;
    const source = store.data.resumes.find(item => item.id === els.cloneDialog.dataset.resumeId);
    if (!source) throw new Error("This resume is no longer in the library.");
    if (store.data.resumes.length >= bootstrap.limits.maxResumes) throw new Error("The library is full. Remove a copy before tailoring another.");
    if (saveBeforeTailoring) await saveTailorJob();
    if (controller.signal.aborted || tailorController !== controller || !els.cloneDialog.open) return;
    const snapshot = deepClone(source), sourceJSON = JSON.stringify(source), stateToken = store.stateToken();
    const result = await api("/api/tailor", {
      resume: snapshot, jobText, role, company,
    }, { signal: controller.signal });
    if (controller.signal.aborted || tailorController !== controller || !els.cloneDialog.open) return;
    if (!stateIsCurrent(stateToken) || JSON.stringify(store.data.resumes.find(item => item.id === source.id)) !== sourceJSON) {
      throw new Error("The resume changed while tailoring. Nothing was applied. Try again with the latest version.");
    }
    if (!result.resume || !result.target || typeof result.target.role !== "string" || !result.target.role.trim() || typeof result.target.company !== "string") {
      throw new Error("AI returned an incomplete copy. Your resume is unchanged. Try again.");
    }
    store.cloneCurrent({ sourceResumeId: source.id, candidate: result.resume, role: result.target.role, company: result.target.company, jobText });
    store.saveVersion("AI-tailored copy created");
    tailorReturnFocus = null;
    if (els.resumeLibraryDialog.open) {
      resumeLibraryReturnFocus = null;
      els.resumeLibraryDialog.close();
    }
    refreshActiveResume();
    selectTab("content");
    setTailoringBusy(false);
    els.cloneDialog.close();
    els.editorSections.focus({ preventScroll: true });
    const { reorderedGroups = 0, rewrittenBullets = 0 } = result.changes || {};
    const done = [rewrittenBullets && `${rewrittenBullets} bullet${rewrittenBullets > 1 ? "s" : ""} reworded`,
      reorderedGroups && `${reorderedGroups} list${reorderedGroups > 1 ? "s" : ""} reordered`].filter(Boolean).join(", ");
    const notes = (Array.isArray(result.warnings) ? result.warnings : []).filter(note => typeof note === "string" && !note.startsWith("AI found no safe"));
    toast([done ? `Your tailored copy is ready: ${done}.` : "Copy created. AI found no supported content changes for this job.", ...notes].join(" "), notes.length ? "warn" : "ok");
    if (!saveBeforeTailoring && result.target.company.trim()) {
      try { await saveJob(localStorage, { role: result.target.role, company: result.target.company, jobText }); }
      catch { toast("Your tailored copy is ready. The job could not be saved in this browser.", "warn"); }
    }
  } catch (error) {
    if (tailorController !== controller || !els.cloneDialog.open) return;
    const reason = controller.signal.aborted ? controller.signal.reason : error;
    if (reason?.name !== "AbortError") setStatus($("#clone-state"), reason?.message || "Tailoring failed. Your resume is unchanged. Try again.", "error");
  } finally {
    clearTimeout(timeout);
    if (tailorController === controller) {
      tailorController = null;
      setTailoringBusy(false);
    }
  }
}

function refreshActiveResume({ save = true } = {}) {
  els.toast.hidden = true; // A message about the previous resume must not linger on the next one.
  clearTransientResults();
  closeProposalPanel({ restoreFocus: false });
  renderAll({ preserveFocus: false });
  renderAnalysis();
  renderJobMatch();
  renderProposals();
  if (save) scheduleSave();
}

function invalidateDerivedResults() {
  syncUnreadNotices();
  if (analysis) renderAnalysis();
  else renderScoreShortcut({ failed: Boolean(analysisError) });
  if (proposalBundle) renderProposals();
  if (standardizationSession && !standardizationSession.opened && els.standardizeDialog?.open) renderStandardizationResult(standardizationSession);
  syncExportControls();
}

function addChildAndFocus(parentId, collection, add) {
  const focus = { nodeId: "", field: "" };
  structuralChange(() => {
    const before = store.stateToken();
    const child = add() || findNode(store.current(), parentId)?.node[collection]?.at(-1);
    if (!child) throw new Error("The new resume item could not be opened.");
    focus.nodeId = child.id;
    focus.field = ({ bullet: "text", detail: "label", labeled: "label", transaction: "title" })[child.type] || "organization";
    if (store.stateToken() === before) {
      focusField(focus.nodeId, focus.field);
      return false;
    }
  }, { focus });
}

function structuralChange(callback, { focus = null, focusSelector = "", animate = false, isCurrent = () => true } = {}) {
  const token = store.stateToken();
  const apply = () => {
    if (!stateIsCurrent(token) || !isCurrent()) { toast("The resume or action changed while saving. Nothing was applied.", "warn"); return false; }
    try {
      const before = animate && !matchMedia("(prefers-reduced-motion: reduce)").matches
        ? new Map($$("[data-selection-node]", els.editorSections).map(row => [row.dataset.selectionNode, row.getBoundingClientRect()])) : null;
      if (callback() === false) return false;
      renderAll({ preserveFocus: !focusSelector && !focus });
      if (before) $$("[data-selection-node]", els.editorSections).forEach(row => {
        const old = before.get(row.dataset.selectionNode), next = row.getBoundingClientRect();
        if (old?.height && next.height && next.bottom > 0 && next.top < innerHeight && old.top !== next.top) {
          row.animate([{ transform: `translateY(${old.top - next.top}px)` }, { transform: "translateY(0)" }], { duration: 180, easing: "cubic-bezier(0.16, 1, 0.3, 1)" });
        }
      });
      invalidateDerivedResults();
      scheduleSave();
      if (focus) requestAnimationFrame(() => focusField(focus.nodeId, focus.field));
      else if (focusSelector) requestAnimationFrame(() => $(typeof focusSelector === "function" ? focusSelector() : focusSelector)?.focus());
      return true;
    } catch (error) {
      toast(error.message, "error");
      return false;
    }
  };
  const flushed = !bulletEditors || bulletEditors.flush({ wait: true });
  if (!flushed?.then) return flushed ? apply() : false;
  const dialog = $("dialog:modal"), cancellation = new AbortController();
  let cancelled = false;
  for (const type of ["input", "change", "close"]) dialog?.addEventListener(type, () => { cancelled = true; }, { signal: cancellation.signal });
  return flushed.then(saved => saved && !cancelled ? apply() : false).finally(() => cancellation.abort());
}

function undoResumeChange(redo = false) {
  if (docsWorkspace?.active()) { docsWorkspace.historyStep(redo).catch(error => docsWorkspace.reportError(error)); return; }
  if (!(redo ? store.redo() : store.undo())) return;
  renderAll();
  invalidateDerivedResults();
  scheduleSave();
  toast(redo ? "Change redone." : "Change undone.", "ok");
}

async function removeResumeNode(nodeId, surface = "editor") {
  if (nodeDeletionPending) return;
  const source = childCollection(store.current(), nodeId);
  if (!source || source.parent?.type === "personal") return;
  const node = source.list[source.index], section = !source.parent;
  nodeDeletionPending = true;
  const token = store.stateToken();
  let skipConfirmation = false, remember = false;
  try {
    if (section) {
      try { skipConfirmation = localStorage.getItem(SKIP_SECTION_DELETE_KEY) === "true"; } catch { /* Confirmation remains available without storage. */ }
    }
    if (!skipConfirmation) {
      const dialog = $("#delete-section-dialog");
      $("#delete-section-title").textContent = node.type === "bullet" ? "Delete bullet?" : `Delete ${section ? node.title || "this section" : editorNodeLabel(node)}?`;
      $("#delete-section-description").textContent = `This removes ${section ? "the section and everything in it" : node.type === "bullet" ? "the selected bullet" : "the selected item and its contents"}. You can undo this until you switch resumes.`;
      $(".section-delete-preference", dialog).hidden = !section;
      $("#skip-section-delete").checked = false;
      $('button[value="delete"]', dialog).textContent = section ? "Delete section" : node.type === "bullet" ? "Delete bullet" : "Delete item";
      dialog.returnValue = "cancel";
      const closed = new Promise(resolve => dialog.addEventListener("close", resolve, { once: true }));
      dialog.showModal();
      await closed;
      if (dialog.returnValue !== "delete") {
        if (stateIsCurrent(token)) { selectPreviewNode(nodeId); focusSelection(surface); }
        return;
      }
      remember = section && $("#skip-section-delete").checked;
    }
    if (!stateIsCurrent(token)) { toast(`The resume changed. Select the ${section ? "section" : "item"} and try again.`, "warn"); return; }
    const candidates = [...source.list.slice(source.index + 1), ...source.list.slice(0, source.index).reverse(), ...(source.parent ? [source.parent] : [])];
    const next = candidates.find(item => $(reorderFocusSelector(item.id, surface)));
    const focusSelector = next ? reorderFocusSelector(next.id, surface) : surface === "preview" ? "#preview" : section ? "#add-section-bottom" : "#editor-sections";
    const removed = await structuralChange(() => {
      store.removeNode(nodeId);
      selectPreviewNode(next?.id || RESUME_ROOT_ID);
    }, { focusSelector });
    if (removed) {
      if (remember) {
        try { localStorage.setItem(SKIP_SECTION_DELETE_KEY, "true"); }
        catch { toast("Section deleted. Your confirmation preference could not be saved.", "warn"); return; }
      }
      if (section) toast("Section deleted. You can undo this until you switch resumes.", "ok");
    }
  } finally { nodeDeletionPending = false; }
}

// The Actions menu is the only path that moves a bullet to another job; drag stays within its job.
const moveOptions = nodeId => ({ toJob: findNode(store.current(), nodeId)?.node.type === "bullet" });

function moveTargets(nodeId) {
  const targets = [];
  const owners = new Set(selectionPathIds(nodeId)), options = moveOptions(nodeId);
  const visit = (nodes, path = []) => (nodes || []).forEach(node => {
    const name = [...path, editorNodeLabel(node) + (node.hidden ? " (hidden from resume)" : "")];
    if (!owners.has(node.id) && moveDestination(store.current(), nodeId, node.id, options)) targets.push({ id: node.id, label: name.join(" / ") });
    visit(node.entries || node.details || node.bullets, name);
  });
  visit(store.current().sections);
  return targets;
}

function updateMoveDescription() {
  const nodeId = $("#move-dialog").dataset.nodeId;
  const select = $("#move-destination");
  const type = moveDestination(store.current(), nodeId, select.value, moveOptions(nodeId))?.type;
  const found = findNode(store.current(), nodeId);
  $("#move-form button[type='submit']").disabled = !type;
  const contents = found?.node.bullets?.length;
  const description = found?.node.type === "bullet" ? "this bullet" : contents ? `the whole group and all ${contents} bullet${contents === 1 ? "" : "s"}` : "the whole item and its contents";
  $("#move-description").textContent = !type
    ? `Choose a destination for ${description}. To change its order within ${editorNodeLabel(found.parent)}, drag the row or focus its heading and press Shift+Up or Shift+Down.`
    : `Moves ${type !== found.node.type ? type === "bullet" ? "this item as a bullet, keeping its label and text," : "this item as a labeled row, keeping its text," : description} to the end of ${select.selectedOptions[0].textContent}. You can undo this move.`;
}

function openMoveDialog(nodeId) {
  const targets = moveTargets(nodeId);
  if (!targets.length) { toast("Add a compatible section or activity first."); return; }
  const dialog = $("#move-dialog");
  dialog.dataset.nodeId = nodeId;
  const found = findNode(store.current(), nodeId);
  $("#move-dialog-title").textContent = found.node.type === "bullet" ? "Move to another job" : found.node.type === "transaction" ? "Move transaction group" : ["experience", "education"].includes(found.node.type) ? "Move to another section" : "Move item";
  $("#move-form button[type='submit']").textContent = found.node.type === "bullet" ? "Move bullet" : found.node.type === "transaction" ? "Move group" : "Move item";
  $("#move-item-name").textContent = `${editorNodeLabel(found.node)} — currently in ${editorNodeLabel(found.parent)}.`;
  $("#move-destination").innerHTML = '<option value="">Choose a destination…</option>' + targets.map(target => `<option value="${escapeHtml(target.id)}">${escapeHtml(target.label)}</option>`).join("");
  updateMoveDescription();
  dialog.showModal();
  $("#move-destination").focus();
}

// A row's inline control (rename, show/hide) when this layout shows it, else the row's "…" button.
function rowControlSelector(className, nodeId) {
  const id = selectorValue(nodeId);
  return $(`${className}[data-node-id="${id}"]`, els.editorSections)?.checkVisibility({ visibilityProperty: true })
    ? `${className}[data-node-id="${id}"]` : `[data-action="item-options"][data-node-id="${id}"]`;
}

function moveToDestination(nodeId, parentId, targetId = "", position = "after", surface = "editor", isCurrent = () => true, options = {}) {
  return structuralChange(() => {
    const moved = store.transferNode(nodeId, parentId, targetId, position, options);
    if (!moved) return false;
    for (const id of selectionPathIds(parentId)) openNodes().add(id);
    selectedPreviewNodeId = nodeId;
    selectedPreviewField = "";
    return true;
  }, { focusSelector: reorderFocusSelector(nodeId, surface), animate: true, isCurrent });
}

function positionItemMenu(menu) {
  const trigger = menu.previousElementSibling;
  const rect = trigger.getBoundingClientRect();
  const panel = (trigger.closest(".resume-library-panel, .dialog-shell, .library-preview-shell") || els.editorPanels).getBoundingClientRect();
  if (rect.bottom <= panel.top || rect.top >= panel.bottom) {
    menu.hidePopover();
    return;
  }
  // Always below the button, never flipped over it: it keeps the room under the button and scrolls inside when short.
  menu.style.maxHeight = `${Math.max(44, menuFloor(trigger) - rect.bottom - 12)}px`;
  menu.style.left = `${Math.max(8, Math.min(rect.right - menu.offsetWidth, innerWidth - menu.offsetWidth - 8))}px`;
  menu.style.top = `${rect.bottom + 4}px`;
}

// On open, scroll the page and any scrolling box around the button just enough that the menu fits below it.
// An editor menu ends above the phone's bottom tab bar (the editor panel's bottom); other menus use the window.
function menuFloor(trigger) {
  return trigger.closest(".resume-library-panel, .dialog-shell, .library-preview-shell")
    ? innerHeight : Math.min(innerHeight, els.editorPanels.getBoundingClientRect().bottom);
}

function makeRoomBelow(trigger, menu) {
  const room = () => menuFloor(trigger) - trigger.getBoundingClientRect().bottom - 12;
  menu.style.maxHeight = "";
  const height = menu.scrollHeight + 16;
  const boxes = [];
  for (let e = trigger.parentElement; e; e = e.parentElement) {
    const { overflowY } = getComputedStyle(e);
    if ((overflowY === "auto" || overflowY === "scroll") && e.scrollHeight > e.clientHeight) boxes.push(e);
  }
  for (const box of [...boxes, document.scrollingElement]) {
    const short = height - room();
    if (short <= 0) break;
    box?.scrollBy({ top: short, behavior: "instant" });
  }
}

async function handleEditorAction(event) {
  const button = event.target.closest("button[data-action]");
  if (!button) return;
  const { action, nodeId } = button.dataset;
  if (action === "item-options") {
    event.preventDefault();
    const menu = button.nextElementSibling;
    if (menu.matches(":popover-open")) menu.hidePopover();
    else {
      // An open bullet already shows its editor: its menu leaves out Edit bullet.
      const edit = $('[data-action="edit-bullet"]', menu);
      if (edit) edit.hidden = Boolean(button.closest("[data-draggable-node]")?.querySelector(":scope > details")?.open);
      menu.showPopover({ source: button });
      makeRoomBelow(button, menu);
      positionItemMenu(menu);
      $("button:not(:disabled)", menu)?.focus({ preventScroll: true });
    }
    return;
  }
  button.closest(".item-action-menu")?.hidePopover();
  if (action === "move-to") openMoveDialog(nodeId);
  else if (action === "edit-bullet") focusField(nodeId, "text");
  else if (action === "copy-bullet") {
    const input = $(`.bullet-editor-input[data-bullet-id="${selectorValue(nodeId)}"]`, els.editorSections);
    const node = findNode(store.current(), nodeId)?.node;
    if (!node || button.dataset.copyPending) return;
    const text = input && (!input.dataset.bulletPlaceholder || input.dataset.bulletTouched)
      // A collapsed native disclosure can give its editor an empty innerText.
      // Keep the current draft text rather than copying an empty string.
      ? (input.innerText || input.textContent || "").replace(/\u00a0/g, " ").replace(/[\r\n]/g, " ") : node.text;
    const label = `Copy bullet: ${editorNodeLabel(node)}`;
    const glyph = '<img class="figma-icon" src="assets/figma/bullet-copy.svg" width="18" height="18" alt="" aria-hidden="true" />';
    // A menu item keeps its text; the row's icon button shows "copied" in place.
    const icon = button.matches(".icon-button") ? button : document.createElement("button");
    clearTimeout(icon.copyFeedbackTimer); delete icon.dataset.copied;
    icon.innerHTML = glyph; icon.setAttribute("aria-label", label); icon.title = "Copy bullet";
    button.dataset.copyPending = "true"; button.setAttribute("aria-busy", "true");
    try {
      await navigator.clipboard.writeText(text);
      icon.dataset.copied = "true";
      icon.innerHTML = '<img class="figma-icon" src="assets/figma/bullet-copied.svg" width="18" height="18" alt="" aria-hidden="true" />';
      icon.setAttribute("aria-label", "Bullet copied"); icon.title = "Bullet copied";
      toast("Bullet copied.", "ok");
      clearTimeout(icon.copyFeedbackTimer);
      icon.copyFeedbackTimer = setTimeout(() => {
        delete icon.dataset.copied;
        icon.innerHTML = glyph; icon.setAttribute("aria-label", label); icon.title = "Copy bullet";
      }, 1600);
    } catch {
      clearTimeout(icon.copyFeedbackTimer); delete icon.dataset.copied;
      icon.innerHTML = glyph; icon.setAttribute("aria-label", label); icon.title = "Copy bullet";
      toast("The bullet could not be copied. Try again or select the text to copy it.", "error");
    } finally {
      delete button.dataset.copyPending; button.removeAttribute("aria-busy");
    }
  }
  else if (action === "duplicate-bullet") {
    const parentId = findNode(store.current(), nodeId)?.parent?.id;
    addChildAndFocus(parentId, "bullets", () => store.duplicateBullet(nodeId));
  }
  else if (action === "rename-section") focusField(nodeId, "title");
  else if (action === "toggle-hidden") structuralChange(() => store.toggleHidden(nodeId), { focusSelector: () => rowControlSelector(".item-visibility", nodeId) });
  else if (action === "remove") await removeResumeNode(nodeId);
  else if (action === "add-entry") addChildAndFocus(nodeId, "entries", () => store.addEntry(nodeId));
  else if (action === "add-transaction") addChildAndFocus(nodeId, "bullets", () => store.addTransactionGroup(nodeId));
  else if (action === "group-bullet") {
    const parentId = findNode(store.current(), nodeId)?.parent?.id;
    addChildAndFocus(parentId, "bullets", () => store.groupBullet(nodeId));
  }
  else if (action === "add-bullet") addChildAndFocus(nodeId, "bullets", () => store.addBullet(nodeId));
  else if (action === "write-bullets" || action === "write-section") {
    const token = store.stateToken();
    if (bulletEditors && !await bulletEditors.flush({ wait: true })) return;
    if (!stateIsCurrent(token)) return;
    openWriteWithAi(nodeId, button);
  }
  else if (action === "add-detail") addChildAndFocus(nodeId, "details", () => store.addDetail(nodeId));
  else if (action === "ai-target") {
    openBulletCoach(nodeId);
  }
}

function handleReviewAction(event) {
  if (event.target.closest("button[data-action='review-standardization']")) {
    openStandardizationDialog({ reviewExisting: true });
    return;
  }
  const button = event.target.closest("button[data-action='confirm-review']");
  if (!button) return;
  structuralChange(() => store.clearReviewFlag(button.dataset.flagId), { focusSelector: "[data-action='confirm-review'], #tab-score" });
}

function focusPageField(nodeId, field = "text", offset = 0) {
  updatePreviewScale();
  const target = $(`[data-node-id="${selectorValue(nodeId)}"][data-field="${selectorValue(field)}"]`, els.preview);
  if (target && previewEditing) { target.focus({ preventScroll: true }); setCaret(target, offset); target.scrollIntoView({ block: "nearest", inline: "nearest" }); }
  else $("#preview-edit").focus({ preventScroll: true });
}

function changePageBullets(field, ids, contents, focusIndex = 0, offset = 0) {
  if (field.getAttribute("aria-invalid") === "true" || composing) return;
  const source = childCollection(store.current(), ids[0]);
  if (!source) return;
  const fallback = source.list[source.index - 1]?.type === "bullet" ? source.list[source.index - 1]
    : source.list[source.index + ids.length]?.type === "bullet" ? source.list[source.index + ids.length] : source.parent;
  const changed = structuralChange(() => {
    const nodes = store.replaceBullets(ids, contents);
    const focus = nodes[focusIndex] || fallback;
    const caret = !nodes.length && focus.type === "bullet" && focus === source.list[source.index - 1] ? focus.text.length : offset;
    requestAnimationFrame(() => focusPageField(focus.id, focus.type === "bullet" ? "text" : focus.type === "transaction" ? "title" : "role", caret));
  });
  return changed;
}

function handleFieldFocus(event) {
  if (event.target.matches("[data-node-id][data-field]")) {
    if (event.target.matches(".section-title-input")) event.target.dataset.originalTitle = event.target.value;
    if (event.target.isContentEditable && event.target.dataset.field === "date") {
      const node = findNode(store.current(), event.target.dataset.nodeId)?.node;
      if (node && event.target.textContent !== node.date) event.target.textContent = node.date;
    }
    store.beginTextEdit();
    selectPreviewNode(event.target.dataset.nodeId, { field: event.target.dataset.field });
  }
}

function handleFieldInput(event) {
  const target = event.target.closest("[data-node-id][data-field]");
  if (!target || composing) return;
  const value = target.matches("input, textarea") ? target.value : target.textContent;
  if (target.matches(".section-title-input") && !value.trim()) { fieldError(target, new Error("Enter a section title.")); return; }
  try {
    if (target.matches("#preview .bullet-text")) {
      store.setBulletContent(target.dataset.nodeId, readBulletEditor(target), { textEdit: true });
    } else store.setField(target.dataset.nodeId, target.dataset.field, value);
    fieldError(target);
    target.classList.toggle("is-empty", !value);
    target.classList.remove("is-line-guide");
    target.removeAttribute("aria-description");
    patchPeers(target, target.dataset.nodeId, target.dataset.field, value);
    if (target.matches("input, textarea") && ["organization", "location", "workPreferences"].includes(target.dataset.field)) renderPreview();
    invalidateDerivedResults();
    scheduleSave();
    scheduleAnalysis();
    scheduleFitCheck();
    els.undo.disabled = !store.undoStack.length;
  } catch (error) {
    fieldError(target, error);
  }
}

function handleFieldBlur(event) {
  const target = event.target.closest("[data-node-id][data-field]");
  if (!target) return;
  if (target.matches(".section-title-input")) {
    // Section titles are trimmed; an empty title restores the previous one.
    const title = target.value.trim() || (target.dataset.originalTitle || "").trim();
    if (title !== target.value) { target.value = title; handleFieldInput({ target }); }
  }
  if (target.getAttribute("aria-invalid") === "true") { store.endTextEdit(); return; }
  if (target.isContentEditable) {
    const value = cleanInline(target.textContent);
    if (value !== target.textContent && !target.matches("#preview .bullet-text")) {
      target.textContent = value;
      if (!updateInput(target, () => store.setField(target.dataset.nodeId, target.dataset.field, value))) return;
      patchPeers(target, target.dataset.nodeId, target.dataset.field, value);
      invalidateDerivedResults();
    }
    if (value) {
      updateBulletGuide(target, value);
      scheduleFitCheck();
    }
  }
  if (target.isContentEditable && target.dataset.field === "date") {
    const node = findNode(store.current(), target.dataset.nodeId)?.node;
    if (node) target.textContent = displayEntryDate(node, activeDesign.format);
    scheduleFitCheck();
  }
  // Keep the clicked field alive while writing; regroup layout when leaving document editing.
  if (!previewEditing && target.isContentEditable && ["organization", "location", "workPreferences"].includes(target.dataset.field)) renderPreview();
  const changed = store.endTextEdit();
  els.undo.disabled = !store.undoStack.length;
  if (changed) scheduleSave();
  target.closest(".section-name-field")?.setAttribute("hidden", "");
}

function pastePlainText(event) {
  const target = event.target.closest("[contenteditable]");
  if (!target) return;
  event.preventDefault();
  const text = cleanInline(event.clipboardData.getData("text/plain"));
  document.execCommand("insertText", false, text);
}

function downloadBlob(blob, filename) {
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 0);
}

function importConversionProblem(response) {
  if (auditFindings(response.audit).some(item => item.ruleId === "unclassified-source-content")) {
    return "Some text could not be placed reliably, so no resume was created. Try again, or choose Paste text instead and paste the text from your file.";
  }
  const sections = response.validation?.candidate?.sections || [];
  if (!sections.some(section => section.type !== "personal" && section.entries?.length)) {
    return "We couldn't find resume sections in this file. Choose a PDF or Word resume with selectable text.";
  }
  return "";
}

function renderStandardizationResult(session = standardizationSession) {
  if (!session?.response || !session.opened) return;
  const { source } = session.response;
  els.standardizeAudit.hidden = false;
  els.standardizeDropzone.hidden = true;
  els.standardizeReadiness.textContent = "Original file";
  els.standardizeSourceMeta.textContent = source.filename;
  els.standardizeSummary.textContent = session.file ? "Your imported resume is available in the editor." : "The original file is available only in the session where it was uploaded.";
  els.standardizeParsedText.textContent = source.parsedText;
  els.standardizeSourceDownload.disabled = !session.file;
}

function setImportBusy(busy, filename = "") {
  els.standardizeDialog.setAttribute("aria-busy", String(busy));
  els.standardizeDropzone.hidden = busy;
  $("#standardize-progress").hidden = !busy;
  $("#standardize-filename").textContent = filename;
  els.standardizeFile.disabled = busy;
  $("#standardize-retry").hidden = $("#standardize-paste").hidden = true;
}

function resetStandardizationDialog() {
  standardizationController?.abort();
  standardizationController = null;
  standardizationRequestId += 1;
  standardizationSession = null;
  standardizationFile = null;
  standardizationTitle = "";
  els.standardizeFile.value = "";
  els.standardizeAudit.hidden = true;
  els.standardizeSourceDownload.disabled = true;
  setImportBusy(false);
  els.standardizeDropzone.removeAttribute("data-drag-active");
  setStatus(els.standardizeState, "", "idle");
}

function openStandardizationDialog({ reviewExisting = false } = {}) {
  const lineage = reviewExisting ? activeImportLineage() : null;
  resetStandardizationDialog();
  if (lineage?.session) {
    standardizationSession = lineage.session;
    renderStandardizationResult();
  }
  if (!els.standardizeDialog.open) els.standardizeDialog.showModal();
  els.standardizeCancel.focus({ preventScroll: true });
}

function supportedResumeFile(file) {
  const extension = file?.name?.toLowerCase().match(/\.(pdf|docx)$/)?.[1];
  if (!extension) return false;
  if (!file.type || file.type === "application/octet-stream") return true;
  return IMPORT_MIME_TYPES.has(file.type)
    && ((extension === "pdf") === (file.type === "application/pdf"));
}

function resumeFileProblem(file) {
  if (!supportedResumeFile(file)) return "Choose a PDF or Word (.docx) file.";
  const limit = bootstrap.limits.maxImportSourceBytes;
  if (file.size === 0) return "This file is empty. Choose a resume containing text.";
  if (file.size > limit) return `Choose a file smaller than ${Math.round(limit / 1024 / 1024)} MB.`;
  return "";
}

async function standardizeResumeFile(file, { title = standardizationTitle } = {}) {
  if (!file || standardizationController) return;
  resetStandardizationDialog();
  const problem = resumeFileProblem(file);
  if (problem) {
    setStatus(els.standardizeState, problem, "error");
    return;
  }
  if (rejectedDrafts.size) {
    setStatus(els.standardizeState, "Finish the highlighted edits in your current resume before uploading another.", "error");
    return;
  }
  if (store.data.resumes.length >= bootstrap.limits.maxResumes) {
    setStatus(els.standardizeState, "Your resume library is full. Remove an unused copy before uploading another.", "error");
    return;
  }
  standardizationFile = file;
  standardizationTitle = title;
  const controller = new AbortController();
  const requestId = ++standardizationRequestId;
  standardizationController = controller;
  setImportBusy(true, file.name);
  const timeout = setTimeout(() => controller.abort(new DOMException("Conversion took too long. Try again.", "TimeoutError")), 90000);
  try {
    await docsWorkspace?.flush();
    if (bulletEditors && !await bulletEditors.flush({ wait: true })) throw new Error("Finish the current bullet edit before uploading another resume.");
    if (controller.signal.aborted || !els.standardizeDialog.open) return;
    const stateToken = store.stateToken();
    const activeResume = deepClone(store.current());
    const contentBase64 = await fileToBase64(file);
    if (controller.signal.aborted || standardizationController !== controller || !els.standardizeDialog.open) return;
    const response = await api("/api/import-audit", { filename: file.name, mime: file.type, contentBase64, activeResume, stateToken }, { signal: controller.signal });
    if (controller.signal.aborted || standardizationController !== controller || requestId !== standardizationRequestId || !els.standardizeDialog.open) return;
    if (!stateIsCurrent(stateToken)) throw new Error("Your current resume changed during upload. Try again; nothing was replaced.");
    if (!response.source?.parsedText || !response.audit?.groups || response.validation?.kind !== "import-standardization"
      || (response.validation.stateToken !== undefined && response.validation.stateToken !== stateToken)) {
      throw new Error("The file could not be converted completely. Try again; nothing was replaced.");
    }
    const problem = importConversionProblem(response);
    if (problem) throw new Error(problem);
    const session = { requestId, stateToken, file, response, applying: true, opened: false };
    standardizationSession = session;
    await docsWorkspace.navigate(() => store.applyValidatedCandidate(response.validation, { asNewResume: true, title, authorize: () =>
      standardizationSession === session && standardizationController === controller && !controller.signal.aborted
      && els.standardizeDialog.open && stateIsCurrent(stateToken) }));
    session.opened = true;
    session.applying = false;
    session.openStateToken = store.stateToken();
    session.lineageKey = importLineageKey();
    session.lineage = { audit: response.audit, file, parsedText: response.source.parsedText,
      lastAuditedStateToken: null, session };
    importLineages.set(session.lineageKey, session.lineage);
    refreshActiveResume();
    selectTab("content");
    if (responsiveWorkspace()) selectWorkspaceMode("editor");
    resumeLibraryReturnFocus = null;
    els.resumeLibraryDialog.close();
    els.standardizeDialog.close();
    els.editorSections.focus({ preventScroll: true });
    toast("Resume imported. Download → Word saves an editable DOCX.", "ok");
  } catch (error) {
    if (standardizationController !== controller || !els.standardizeDialog.open) return;
    const reason = controller.signal.aborted ? controller.signal.reason : error;
    if (reason?.name !== "AbortError") setStatus(els.standardizeState, reason?.message || "The upload couldn't finish. Try again.", "error");
  } finally {
    clearTimeout(timeout);
    if (standardizationController === controller) {
      standardizationController = null;
      els.standardizeFile.value = "";
      setImportBusy(false);
      $("#standardize-retry").hidden = $("#standardize-paste").hidden = !els.standardizeDialog.open || !els.standardizeState.textContent;
    }
  }
}

async function downloadResume(format) {
  if (store.current().documentRef || docsWorkspace?.active()) {
    try { await docsWorkspace.open(); await docsWorkspace.exportFile(format); }
    catch (error) { toast(error.message, "error"); }
    return;
  }
  if (exporting.has(format)) return;
  const gateReason = exportGateReason();
  if (gateReason) {
    toast(gateReason, overflowNodes.length ? "error" : "warn");
    return;
  }
  const button = format === "pdf" ? els.downloadPdf : els.downloadDocx;
  const original = button.innerHTML;
  const resume = deepClone(store.current());
  const stateToken = store.stateToken();
  const filename = `${resume.title.replace(/[^A-Za-z0-9]+/g, "-").replace(/^-|-$/g, "").toLowerCase() || "resume"}.${format}`;
  exporting.add(format);
  if (button === document.activeElement) els.toggleDownload.focus({ preventScroll: true });
  button.disabled = true;
  button.textContent = `Building ${format.toUpperCase()}…`;
  syncExportControls();
  try {
    const response = await fetch(`/api/${format}`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ resume }),
    });
    if (!response.ok) {
      const payload = await response.json().catch(() => ({ error: { message: "Export failed." } }));
      const error = new Error(payload.error?.message || "Export failed.");
      error.details = payload.error || {};
      throw error;
    }
    const blob = await response.blob();
    if (!stateIsCurrent(stateToken) || exportGateReason()) {
      toast(`${format.toUpperCase()} export was discarded because the resume or its validation changed.`, "warn");
      return;
    }
    downloadBlob(blob, filename);
    setDownloadOpen(false, { restoreFocus: els.downloadMenu.contains(document.activeElement) });
    toast(`${format.toUpperCase()} prepared. Check your browser’s downloads for the file.`, "ok");
  } catch (error) {
    toast(`${format.toUpperCase()} export failed: ${error.message}`, "error");
    if (error.details?.nodeId && stateIsCurrent(stateToken)) focusField(error.details.nodeId, error.details.field);
  } finally {
    exporting.delete(format);
    button.innerHTML = original;
    scheduleFitCheck();
  }
}

function fileToBase64(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error("The selected file could not be read."));
    reader.onload = () => resolve(String(reader.result).split(",", 2)[1]);
    reader.readAsDataURL(file);
  });
}

async function importResume(payload) {
  if (pasteImportController) return;
  if (!payload.text.trim()) {
    setStatus(els.importState, "Paste your resume text or upload a PDF or DOCX to continue.", "warn");
    els.pasteResume.focus();
    return;
  }
  if (payload.text.length > PASTE_LIMIT) {
    setStatus(els.importState, `Your text is ${payload.text.length.toLocaleString()} characters; the limit is ${PASTE_LIMIT.toLocaleString()}. Remove extra content, such as references or a cover letter, then try again.`, "error");
    els.pasteResume.focus();
    return;
  }
  const controller = new AbortController();
  pasteImportController = controller;
  els.newDialog.setAttribute("aria-busy", "true");
  const stateToken = store.stateToken();
  const title = $("#new-resume-name").value.trim();
  const controls = [$("#new-resume-name"), els.pasteResume, els.importUpload, els.newBlank];
  controls.forEach(button => { button.disabled = true; });
  els.newBlank.textContent = "Creating resume…";
  setStatus(els.importState, "Organizing your resume…", "loading");
  const timeout = setTimeout(() => controller.abort(new DOMException("Creating your resume took too long.", "TimeoutError")), 90000);
  try {
    const result = await api("/api/import", payload, { signal: controller.signal });
    if (controller.signal.aborted || !els.newDialog.open) return;
    if (!stateIsCurrent(stateToken)) throw new Error("Your resume changed during import. Try again; nothing was replaced.");
    if (result.unplacedText?.length) throw new Error("Some text could not be placed in your resume. Keep each school, role, and its details together, then try again. Your original text is still here.");
    if (title) result.resume.title = title;
    store.addResume(result.resume);
    els.pasteResume.value = $("#new-resume-name").value = "";
    store.saveVersion("Imported resume");
    if (result.source?.parsedText && result.audit?.groups) {
      const file = new File([result.source.parsedText], result.source.filename, { type: "text/plain" });
      const lineageKey = importLineageKey();
      const session = { opened: true, lineageKey, file, response: result };
      const lineage = { session, file, parsedText: result.source.parsedText, audit: result.audit, lastAuditedStateToken: null };
      session.lineage = lineage;
      importLineages.set(lineageKey, lineage);
    }
    refreshActiveResume();
    els.newDialog.close();
    toast(textToReview() ? "Draft created. Move each line in Text to review to the right section before downloading." : result.method === "source-preserved" ? "Draft created from your text. Review its sections and import notes." : "Resume imported. Review the flagged fields.", "ok");
  } catch (error) {
    const reason = controller.signal.aborted ? controller.signal.reason : error;
    if (els.newDialog.open && reason?.name !== "AbortError") {
      const evidenceFailure = ["AI_UNSUPPORTED_CLAIM", "AI_IMPORT_UNPLACED_TEXT", "AI_MALFORMED"].includes(reason?.code);
      const message = evidenceFailure
        ? "We couldn’t organize the text accurately. Your original text is still here. Try again or upload the PDF or Word file."
        : `${reason?.message || "The local server couldn’t complete the import."} Your pasted text is still here. Try again when you’re ready.`;
      setStatus(els.importState, message, "error");
      const heading = document.createElement("strong");
      heading.textContent = "Resume wasn’t created";
      const detail = document.createElement("span");
      detail.textContent = message;
      els.importState.replaceChildren(heading, detail);
      els.importState.focus({ preventScroll: true });
      els.importState.scrollIntoView({ block: "nearest" });
    }
  } finally {
    clearTimeout(timeout);
    if (pasteImportController === controller) {
      pasteImportController = null;
      els.newDialog.removeAttribute("aria-busy");
      controls.forEach(button => { button.disabled = false; });
      els.newBlank.textContent = els.importState.dataset.state === "error" ? "Try again" : newResumeLabel();
    }
  }
}

function bindVoice() {
  for (const button of [els.micToggle, els.intakeMic]) if (button) {
    button.disabled = !voiceSupported();
    button.title = voiceSupported() ? "Record with your microphone" : "Microphone capture is unavailable in this browser";
  }
  $("#coach-live").addEventListener("click", () => startVoice(els.coachInput, els.coachMic, els.coachVoiceState, "Dictate", "Stop", "live"));
  $("#coach-live-end").addEventListener("click", () => {
    voiceSession?.end();
    els.coachInput.focus({ preventScroll: true });
  });
  $("#coach-live-mute").addEventListener("click", () => {
    voiceSession?.mute();
    syncCoachControls();
  });
  $("#coach-recording-cancel").addEventListener("click", () => voiceSession?.cancel());
  $("#coach-voice-dismiss").addEventListener("click", dismissCoachVoiceFeedback);
  $("#coach-voice-type").addEventListener("click", dismissCoachVoiceFeedback);
  $("#coach-voice-retry").addEventListener("click", () => startVoice(els.coachInput, els.coachMic, els.coachVoiceState, "Dictate", "Stop", lastCoachVoiceMode));
  window.addEventListener("pagehide", () => voiceSession?.cancel());
  window.addEventListener("wsp-workspace-inactive", () => voiceSession?.cancel());
  document.addEventListener("visibilitychange", () => { if (document.hidden) voiceSession?.end(); });
}

function startVoice(target, button, status, startLabel, stopLabel, mode = "dictation") {
  if (activeDictation || coachController) return;
  if (target === els.coachInput) lastCoachVoiceMode = mode;
  if (mode !== "live" && !voiceSupported()) {
    status.hidden = false;
    setStatus(status, "Voice is off on this workspace. You can keep typing with Coach.", "error");
    syncCoachControls();
    return;
  }
  const chat = coachSession(), resumeId = store.current().id;
  const meter = mode === "live" ? $("#coach-live-session") : $("#coach-recording");
  const session = new VoiceSession({
    api,
    onState(phase) {
      if (voiceSession !== session) return;
      if (phase === "idle") {
        if (target !== els.coachInput) button.textContent = startLabel;
        activeDictation = null;
        if (status.dataset.state !== "limit") { setStatus(status, ""); status.hidden = true; }
      } else {
        activeDictation.phase = phase;
        if (target !== els.coachInput) button.textContent = phase === "transcribing" ? "Transcribing…" : stopLabel;
        const label = { starting: "Opening microphone…", connecting: "Connecting…", listening: "Listening", speaking: "Coach is speaking", transcribing: "Transcribing…" }[phase];
        $("#coach-recording-label").textContent = label;
        $("#coach-recording-label").classList.toggle("visually-hidden", phase !== "transcribing");
        $("#coach-recording").dataset.state = phase;
        if (target !== els.coachInput) { status.hidden = false; setStatus(status, label, phase); }
      }
      syncBuildControls(); syncCoachControls();
    },
    onLevel(level, seconds) {
      if (voiceSession !== session) return;
      meter.style.setProperty("--voice-level", level);
      if (target === els.coachInput) coachOrbLevel.current = Number.isFinite(level) ? Math.max(0, Math.min(1, level)) : 0;
      if (mode !== "live") $("[data-voice-time]", meter).textContent = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
    },
    onText(text) {
      if (voiceSession !== session || (target === els.coachInput && chat !== coachSession())) return;
      const separator = target === els.intakeNotes ? "\n" : " ";
      target.value = [target.value.trimEnd(), text].filter(Boolean).join(separator);
      target.dispatchEvent(new Event("input", { bubbles: true }));
    },
    onTranscript(role, content) {
      if (voiceSession !== session || !coachThreads.get(resumeId)?.chats.includes(chat) || coachThreads.get(resumeId)?.persistence.retired) return;
      // Capture the original chat, so late network frames never land in a new one.
      const characters = Array.from(content);
      const limit = role === "user" ? COACH_INPUT_LIMIT : 6000;
      for (let i = 0; i < characters.length; i += limit) chat.messages.push({ role, content: characters.slice(i, i + limit).join("") });
      // Live transcripts stay with Gemini; do not send them to the text provider just to name the chat.
      if (!chat.title && role === "user") chat.title = coachConversationTitle(chat);
      chat.updatedAt = new Date().toISOString();
      saveCoachSession(resumeId);
      if (chat === coachSession()) renderCoach({ scrollToLatest: true });
    },
    async onToolCall(name, { signal, userText }) {
      const current = () => voiceSession === session && chat === coachSession() && resumeId === store.current().id && !signal.aborted;
      if (!current()) throw new Error("This voice conversation has ended. Start voice again to continue.");
      if (name === "edit_resume" && (!userText || unicodeLength(userText) > COACH_INPUT_LIMIT)) throw new Error("Please repeat a shorter Coach request.");
      if (name === "edit_resume" && coachController) throw new Error("A Coach request is already being checked. Wait for it to finish.");
      if (name === "edit_resume" && (!bootstrap.ai.configured || bootstrap.ai.renderer?.available === false)) throw new Error("Resume editing couldn’t connect. Try again shortly.");
      const outcome = name === "edit_resume" ? await sendCoachMessage({ prompt: userText, voice: session, signal }) : { status: "current" };
      if (!current()) throw new Error("The voice request was cancelled.");
      const resume = store.current();
      return { ...(outcome || { status: "error", reply: "The request could not finish. Please try again." }),
        permission: coachPermission, selectedNodeId: selectedPreviewNodeId || RESUME_ROOT_ID,
        selectedText: selectedTextPart()?.text || null,
        resume: deepClone({ id: resume.id, revision: resume.revision, sections: resume.sections, presentation: resolveDesign(bootstrap.template, resumePresentation(resume)) }),
      };
    },
    onError(message) {
      if (voiceSession !== session) return;
      status.hidden = false; setStatus(status, message, "error"); syncCoachControls();
    },
  });
  voiceSession = session;
  activeDictation = { target, button, status, startLabel, stopLabel, phase: "starting" };
  setStatus(status, ""); status.hidden = true;
  session.start(mode, mode === "live" ? { resume: deepClone(store.current()), messages: chat.messages.slice(-8).map(({ role, content }) => ({ role, content })) } : undefined);
}

function stopDictation() { voiceSession?.finish(); }

function toggleDictation(target, button, status, startLabel, stopLabel) {
  if (!voiceSupported()) return;
  if (activeDictation) { stopDictation(); return; }
  startVoice(target, button, status, startLabel, stopLabel);
}

function clearDragState({ restoreFocus = false } = {}) {
  const drag = reorderDrag;
  if (!drag) return;
  reorderDrag = null;
  cancelAnimationFrame(drag.frame);
  clearTimeout(drag.holdTimer);
  document.body.classList.remove("is-reordering");
  $$(".is-dragging").forEach(item => item.classList.remove("is-dragging"));
  $("#resume-drop-indicator").hidden = true;
  $("#resume-drag-label").hidden = true;
  if (drag.capture.hasPointerCapture(drag.pointerId)) drag.capture.releasePointerCapture(drag.pointerId);
  if (restoreFocus && drag.active) requestAnimationFrame(() => $(drag.focusSelector)?.focus({ preventScroll: true }));
}

function previewSibling(nodeId, direction) {
  const source = childCollection(store.current(), nodeId);
  if (!source) return null;
  const visible = source.list.filter((node) => !node.hidden);
  const index = visible.findIndex((node) => node.id === nodeId);
  return visible[index + direction] || null;
}

function selectReorderNode(drag, nodeId) {
  drag.nodeId = nodeId;
  drag.focusSelector = reorderFocusSelector(nodeId, drag.surface);
  $$(".is-dragging").forEach(item => item.classList.remove("is-dragging"));
  selectPreviewNode(nodeId);
  $(drag.focusSelector)?.closest(".preview-module, [data-selection-node]")?.classList.add("is-dragging");
  // A drag shows no box: the instruction goes to the hidden live region; the line is the visual cue.
  els.arrangeSelection.textContent = `Moving ${nodeName(nodeId)}. ${findNode(store.current(), nodeId)?.node.type === "bullet" ? "Bullets stay with their job. " : ""}Release to place; Escape to cancel.`;
}

// Hit-test the whole group, including gaps, instead of requiring a precise row hit.
function reorderDestination(drag) {
  const hit = document.elementFromPoint(drag.x, drag.y);
  const pane = hit?.closest("#editor-panels, .paper-stage");
  if (!pane) return null;
  const preview = pane.classList.contains("paper-stage");
  const selector = preview ? ".preview-module[data-draggable-node]" : "[data-selection-node][data-draggable-node]";
  const nodes = $$(selector, pane);
  // Sidebar insertion follows the heading, even when its open fields fill the pane.
  const placementRect = node => (preview ? node : $(":scope > details > summary", node) || node).getBoundingClientRect();
  // The dragged item never changes: outside its group it may only land in a compatible parent.
  const source = childCollection(store.current(), drag.nodeId);
  if (!source) return null;
  // Each logical gap has one anchor, regardless of which side the pointer enters.
  const gap = destination => {
    const target = childCollection(store.current(), destination.node.dataset.draggableNode);
    const remaining = target.list.filter(node => node.id !== drag.nodeId);
    const index = remaining.findIndex(node => node.id === destination.node.dataset.draggableNode) + (destination.position === "after" ? 1 : 0);
    if (contactPinned(store.current(), target.list, source.index, index)) return null;
    const anchor = remaining[index - 1] || remaining[0];
    const node = nodes.find(node => node.dataset.draggableNode === anchor.id);
    return {
      ...destination,
      ...(node && placementRect(node).height > 0 ? { node, rect: placementRect(node), position: index ? "after" : "before" } : {}),
      unchanged: target.list === source.list && index === source.index,
    };
  };
  if (source.parent) {
    for (let target = hit.closest(selector); target && pane.contains(target); target = target.parentElement.closest(selector)) {
      const id = target.dataset.draggableNode;
      if (id === drag.nodeId || target.closest(".is-dragging")) continue;
      // Within the current parent, use sibling positions rather than appending.
      if (id === source.parent.id) break;
      const collection = childCollection(store.current(), id);
      if (collection?.parent && moveDestination(store.current(), drag.nodeId, collection.parent.id)) {
        const rect = placementRect(target);
        return gap({ pane, node: target, rect, parentId: collection.parent.id, position: drag.y < rect.top + rect.height / 2 ? "before" : "after" });
      }
      if (moveDestination(store.current(), drag.nodeId, id)) {
        const rect = target.getBoundingClientRect();
        return { pane, node: target, rect, parentId: id, position: "inside" };
      }
    }
  }
  const group = source.parent ? nodes.find(node => node.dataset.draggableNode === source.parent.id) : pane;
  if (!group) return null;
  const groupBounds = group.getBoundingClientRect();
  if (drag.y < groupBounds.top - 12 || drag.y > groupBounds.bottom + 12) return null;
  const siblingIds = new Set(source.list.filter(node => node.id !== drag.nodeId).map(node => node.id));
  const siblings = nodes.filter(node => siblingIds.has(node.dataset.draggableNode))
    .map(node => ({ node, rect: placementRect(node) })).filter(item => item.rect.height > 0 && item.rect.width > 0);
  if (!siblings.length) return null;
  const next = siblings.find(item => drag.y < item.rect.top + item.rect.height / 2);
  const { node, rect } = next || siblings.at(-1);
  return gap({ pane, node, rect, position: next ? "before" : "after" });
}

function paintReorder(drag, scroll = false, elapsed = 16) {
  if (scroll) {
    const pane = document.elementFromPoint(drag.x, drag.y)?.closest("#editor-panels, .paper-stage");
    if (pane) {
      const rect = pane.getBoundingClientRect();
      const speed = (point, start, end) => point < start + 48 ? -Math.min(1, (start + 48 - point) / 48)
        : point > end - 48 ? Math.min(1, (point - end + 48) / 48) : 0;
      pane.scrollTop += speed(drag.y, rect.top, rect.bottom) * elapsed * .8;
      if (pane.classList.contains("paper-stage")) pane.scrollLeft += speed(drag.x, rect.left, rect.right) * elapsed * .8;
    }
  }
  drag.destination = reorderDestination(drag);
  const marker = $("#resume-drop-indicator");
  marker.hidden = !drag.destination || drag.destination.unchanged;
  if (drag.destination && !drag.destination.unchanged) {
    const { pane, rect, position } = drag.destination;
    const clip = pane.getBoundingClientRect();
    const left = Math.max(clip.left + 4, rect.left);
    const right = Math.min(clip.right - 4, rect.right);
    const top = position === "before" ? rect.top : position === "inside" ? Math.min(rect.top + 48, rect.bottom) : rect.bottom;
    marker.hidden = top < clip.top || top > clip.bottom || right <= left;
    marker.style.cssText = `left:${left}px;top:${top - 1}px;width:${Math.max(0, right - left)}px`;
    marker.dataset.position = position;
    marker.dataset.targetId = drag.destination.node.dataset.draggableNode;
  }
  // The insertion line is the drag cue; the label only explains why the item can't land here.
  const label = $("#resume-drag-label");
  label.textContent = !drag.destination && document.elementFromPoint(drag.x, drag.y)?.closest("#editor-panels, .paper-stage") ? dragHint(drag.nodeId) : "";
  label.hidden = !label.textContent;
  label.style.left = `${Math.max(8, Math.min(drag.x + 16, innerWidth - label.offsetWidth - 8))}px`;
  label.style.top = `${Math.max(8, Math.min(drag.y + 18, innerHeight - label.offsetHeight - 8))}px`;
}

function activateReorder(drag) {
  if (reorderDrag !== drag || drag.active) return;
  drag.active = true;
  suppressReorderClick = true;
  document.activeElement?.blur();
  window.getSelection()?.removeAllRanges();
  drag.stateToken = store.stateToken();
  drag.capture.setPointerCapture(drag.pointerId);
  selectReorderNode(drag, drag.nodeId);
  document.body.classList.add("is-reordering");
  const tick = time => {
    if (reorderDrag !== drag) return;
    paintReorder(drag, true, Math.min(32, time - (drag.lastFrame || time - 16)));
    drag.lastFrame = time;
    drag.frame = requestAnimationFrame(tick);
  };
  drag.frame = requestAnimationFrame(tick);
}

function bindReordering() {
  document.addEventListener("pointerdown", event => {
    suppressReorderClick = false;
    if (previewEditing || event.button !== 0 || !event.isPrimary || reorderDrag || $("dialog:modal")) return;
    if (event.target.closest(".item-actions, button, input, textarea, select, a")) return;
    // Bullet text owns native selection; drag its marker or use the move controls.
    if (event.target.closest("#preview .bullet-text")) return;
    // An existing caret owns text selection. Escape returns to block movement.
    const field = event.target.closest("[contenteditable='plaintext-only']");
    if (field && field === document.activeElement) return;
    const capture = event.target.closest("#editor-sections .editor-disclosure-summary, #preview .preview-module");
    if (!capture) return;
    let nodeId = capture.closest("[data-draggable-node]")?.dataset.draggableNode;
    const selected = findNode(store.current(), nodeId);
    if (selected?.node.type === "transaction" && Array.isArray(selected.parent?.bullets)) nodeId = selected.parent.id;
    if (!nodeId || ((childCollection(store.current(), nodeId)?.list.length || 0) < 2 && !moveTargets(nodeId).length && store.current().sections.length < 2)) return;
    const surface = capture.closest("#preview") ? "preview" : "editor";
    const drag = reorderDrag = {
      nodeId,
      capture, surface, pointerId: event.pointerId, pointerType: event.pointerType,
      startX: event.clientX, startY: event.clientY, x: event.clientX, y: event.clientY,
      active: false, frame: 0, focusSelector: reorderFocusSelector(nodeId, surface),
    };
    if (event.pointerType === "touch") drag.holdTimer = setTimeout(() => activateReorder(drag), 350);
  });
  document.addEventListener("pointermove", event => {
    const drag = reorderDrag;
    if (!drag || drag.pointerId !== event.pointerId) return;
    drag.x = event.clientX;
    drag.y = event.clientY;
    if (!drag.active) {
      const distance = Math.hypot(drag.x - drag.startX, drag.y - drag.startY);
      if (drag.pointerType === "touch") {
        if (distance > 8) clearDragState(); // A swipe before the hold keeps native scrolling.
        return;
      }
      if (distance < 6) return;
      activateReorder(drag);
    }
    event.preventDefault();
    paintReorder(drag);
  }, { passive: false });
  // Cancel native panning only after a deliberate hold, not on ordinary touch scrolls.
  document.addEventListener("touchmove", event => {
    if (reorderDrag?.active && event.cancelable) event.preventDefault();
  }, { passive: false });
  document.addEventListener("contextmenu", event => {
    if (reorderDrag?.pointerType === "touch") event.preventDefault();
  });
  document.addEventListener("pointerup", event => {
    const drag = reorderDrag;
    if (!drag || drag.pointerId !== event.pointerId) return;
    drag.x = event.clientX;
    drag.y = event.clientY;
    const destination = drag.active && reorderDestination(drag);
    const unchanged = !drag.active || drag.stateToken === store.stateToken();
    clearDragState({ restoreFocus: true });
    if (!drag.active) return;
    if (!unchanged || !destination) {
      toast(unchanged ? `Move canceled. ${dragHint(drag.nodeId)}` : "Move canceled. The resume changed while dragging.");
      return;
    }
    if (destination.unchanged) return;
    const targetId = destination.node.dataset.draggableNode;
    if (destination.parentId) {
      moveToDestination(drag.nodeId, destination.parentId, destination.position === "inside" ? "" : targetId, destination.position === "inside" ? "after" : destination.position, drag.surface);
      return;
    }
    // One canonical mutation on release keeps preview, exports and Undo in sync.
    structuralChange(() => store.moveNode(drag.nodeId, targetId, destination.position),
      { focusSelector: drag.focusSelector, animate: true });
  });
  const cancel = () => {
    if (reorderDrag?.active) toast("Move canceled.");
    clearDragState({ restoreFocus: true });
  };
  document.addEventListener("pointercancel", cancel);
  document.addEventListener("lostpointercapture", event => { if (event.pointerId === reorderDrag?.pointerId) cancel(); });
  window.addEventListener("blur", cancel);
  window.addEventListener("resize", cancel);
  document.addEventListener("keydown", event => {
    if (!reorderDrag || event.key !== "Escape") return;
    event.preventDefault();
    event.stopPropagation();
    cancel();
  }, true);
  document.addEventListener("click", event => {
    if (!suppressReorderClick || event.detail === 0) return;
    suppressReorderClick = false;
    event.preventDefault();
    event.stopImmediatePropagation();
  }, true);
  document.addEventListener("dragstart", event => { if (reorderDrag) event.preventDefault(); });
}

function dragHint(nodeId) {
  return findNode(store.current(), nodeId)?.node.type === "bullet"
    ? "Bullets stay with their job. To move one, use Move to another job… in its Actions menu."
    : "Release over a compatible section or activity.";
}

function reorderFocusSelector(nodeId, surface) {
  const id = selectorValue(nodeId);
  return surface === "preview" ? `#preview .preview-module[data-draggable-node="${id}"]`
    : `#editor-sections [data-selection-node="${id}"] > details > summary`;
}

async function moveSelectedNode(nodeId, direction, surface = "editor") {
  if (!nodeId || nodeId === RESUME_ROOT_ID) return;
  const source = childCollection(store.current(), nodeId);
  const preview = surface === "preview";
  const visibleTarget = preview ? previewSibling(nodeId, direction) : null;
  const targetIndex = source?.index + direction;
  if (!source || (preview ? !visibleTarget : targetIndex < 0 || targetIndex >= source.list.length)) {
    toast(`${nodeName(nodeId)} is already ${direction < 0 ? "first" : "last"} in this group.`, "warn");
    return;
  }
  const label = nodeName(nodeId);
  selectPreviewNode(nodeId);
  const moved = await structuralChange(() => store.moveNode(nodeId, visibleTarget?.id || direction), {
    animate: true, focusSelector: reorderFocusSelector(nodeId, surface),
  });
  if (!moved) return;
  requestAnimationFrame(() => { els.arrangeSelection.textContent = `${label} moved ${direction < 0 ? "up" : "down"}.`; });
}

function syncResizeHandles() {
  const compact = responsiveWorkspace();
  for (const side of Object.keys(LAYOUT)) {
    const handle = els[`${side}Resizer`];
    if (!handle) continue;
    const unavailable = compact || document.body.classList.contains(`${side}-collapsed`);
    handle.tabIndex = unavailable ? -1 : 0;
    handle.inert = unavailable;
  }
}

function bindResizer(side, handle = els[`${side}Resizer`]) {
  if (!handle) return;
  const toggle = handle.id === "sidebar-toggle";
  const separator = els[`${side}Resizer`];
  const config = LAYOUT[side];
  let pointerId = null;
  let startX = 0;
  let startWidth = config.default;
  let pendingWidth = startWidth;
  let resizeFrame = 0;
  let keyboardStart = startWidth;
  let startPreference = startWidth;
  let startMode = "editor";
  let dragging = false;
  let suppressClick = false;

  const flush = () => {
    resizeFrame = 0;
    setLayoutWidth(side, pendingWidth);
  };
  const finish = (cancelled) => {
    if (pointerId === null) return;
    cancelAnimationFrame(resizeFrame);
    resizeFrame = 0;
    if (dragging) {
      if (cancelled) {
        layoutWidths[side] = startPreference;
        if (toggle && startMode !== "editor") selectWorkspaceMode(startMode);
        applyLayoutWidths();
      } else setLayoutWidth(side, pendingWidth);
      saveLayoutWidths();
    }
    const capturedId = pointerId;
    pointerId = null;
    dragging = false;
    document.body.classList.remove("is-resizing");
    window.removeEventListener("keydown", cancelPointerResize, true);
    if (handle.hasPointerCapture?.(capturedId)) handle.releasePointerCapture(capturedId);
  };
  const cancelPointerResize = (event) => {
    if (event.key !== "Escape") return;
    event.preventDefault();
    event.stopPropagation();
    finish(true);
    toast("Resize canceled.");
  };

  handle.addEventListener("focus", () => {
    keyboardStart = Number(separator.getAttribute("aria-valuenow")) || layoutWidths[side];
  });
  handle.addEventListener("pointerdown", (event) => {
    if (event.button !== 0 || !event.isPrimary || pointerId !== null || onePaneWorkspace() || (!toggle && responsiveWorkspace())) return;
    event.preventDefault();
    handle.focus({ preventScroll: true });
    workspaceTransition?.skipTransition();
    pointerId = event.pointerId;
    startX = event.clientX;
    startPreference = layoutWidths[side];
    startMode = document.body.dataset.workspaceMode;
    startWidth = toggle && startMode !== "editor"
      ? handle.getBoundingClientRect().left - $(".workspace").getBoundingClientRect().left
      : Number(separator.getAttribute("aria-valuenow")) || layoutWidths[side];
    pendingWidth = startWidth;
    dragging = false;
    suppressClick = false;
    handle.setPointerCapture(pointerId);
    window.addEventListener("keydown", cancelPointerResize, true);
  });
  handle.addEventListener("pointermove", (event) => {
    if (event.pointerId !== pointerId) return;
    event.preventDefault();
    if (!dragging) {
      if (Math.abs(event.clientX - startX) < 5) return;
      dragging = true;
      suppressClick = toggle;
      if (toggle && startMode !== "editor") selectTab(lastEditorTool);
      document.body.classList.add("is-resizing");
    }
    const direction = side === "editor" ? 1 : -1;
    pendingWidth = startWidth + ((event.clientX - startX) * direction);
    if (!resizeFrame) resizeFrame = requestAnimationFrame(flush);
  });
  handle.addEventListener("pointerup", (event) => {
    if (event.pointerId === pointerId) finish(false);
  });
  handle.addEventListener("pointercancel", (event) => {
    if (event.pointerId === pointerId) finish(true);
  });
  handle.addEventListener("lostpointercapture", () => finish(true));
  window.addEventListener("blur", () => finish(true));
  window.addEventListener("resize", () => finish(true));
  handle.addEventListener("click", event => {
    if (!suppressClick || event.detail === 0) return;
    suppressClick = false;
    event.preventDefault();
    event.stopImmediatePropagation();
  }, true);
  handle.addEventListener("dblclick", () => {
    if (toggle) return;
    setLayoutWidth(side, config.default, { persist: true });
    toast(`${side === "editor" ? "Resume" : "Review"} workspace width reset.`, "ok");
  });
  handle.addEventListener("keydown", (event) => {
    if (toggle && ["Enter", " "].includes(event.key)) return;
    if (!["ArrowLeft", "ArrowRight", "Home", "End", "Enter", " ", "Escape"].includes(event.key)) return;
    event.preventDefault();
    if (event.key === "Escape") {
      setLayoutWidth(side, keyboardStart, { persist: true });
      toast("Resize canceled.");
      return;
    }
    if (event.key === "Enter" || event.key === " ") {
      setLayoutWidth(side, config.default, { persist: true });
      toast(`${side === "editor" ? "Resume" : "Review"} workspace width reset.`, "ok");
      return;
    }
    if (toggle && document.body.dataset.workspaceMode !== "editor") selectTab(lastEditorTool);
    const current = Number(separator.getAttribute("aria-valuenow")) || layoutWidths[side];
    const max = Number(separator.getAttribute("aria-valuemax")) || config.max;
    const next = event.key === "Home" ? config.min
      : event.key === "End" ? max
        : current + (event.key === "ArrowRight" ? 1 : -1) * (event.shiftKey ? 48 : 16);
    setLayoutWidth(side, next, { persist: true });
  });
}

function bindStaticEvents() {
  bindResizer("editor");
  bindResizer("editor", $("#sidebar-toggle"));
  bindResizer("inspector");
  els.resetWorkspaceLayout?.addEventListener("click", resetWorkspaceLayout);
  els.resumePicker.addEventListener("click", openResumeLibrary);
  els.resumeLibraryDialog.addEventListener("close", () => {
    showCoachStorageError();
    clearResumeLibraryDrag();
    els.resumePicker.setAttribute("aria-expanded", "false");
    const returnFocus = resumeLibraryReturnFocus;
    resumeLibraryReturnFocus = null;
    returnFocus?.focus?.({ preventScroll: true });
  });
  const previewDialog = $("#library-preview-dialog");
  $("#library-preview-close").addEventListener("click", () => previewDialog.close());
  previewDialog.addEventListener("close", () => {
    libraryPreviewExportController?.abort();
    const invoker = libraryPreviewReturnFocus;
    libraryPreviewReturnFocus = null;
    $("#library-preview-paper").replaceChildren();
    if (invoker && els.resumeLibraryDialog.open) (invoker.isConnected ? invoker : els.resumeLibrarySearch).focus({ preventScroll: true });
  });
  previewDialog.addEventListener("click", event => {
    if (event.target !== previewDialog) return;
    const rect = previewDialog.getBoundingClientRect();
    if (event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom) previewDialog.close();
  });
  $("#library-preview-open").addEventListener("click", () => {
    libraryPreviewReturnFocus = null;
    previewDialog.close();
    openLibraryResume(previewDialog.dataset.resumeId);
  });
  $("#library-preview-zoom").addEventListener("click", event => {
    const actualSize = event.currentTarget.getAttribute("aria-pressed") !== "true";
    event.currentTarget.setAttribute("aria-pressed", String(actualSize));
    $("span", event.currentTarget).textContent = actualSize ? "Fit width" : "Actual size";
    event.currentTarget.setAttribute("aria-label", actualSize ? "Fit preview to width" : "Preview at actual size");
    event.currentTarget.title = actualSize ? "Fit preview to width" : "Preview at actual size";
    sizeLibraryPreview();
    $("#library-preview-stage").scrollTo(0, 0);
  });
  $("#library-preview-download").addEventListener("click", event => handleEditorAction(event));
  $("#library-preview-download-menu").addEventListener("click", event => {
    const button = event.target.closest("[data-preview-download]");
    if (button) downloadLibraryPreview(button.dataset.previewDownload);
  });
  els.resumeLibrarySearch.addEventListener("input", renderResumeLibrary);
  for (const button of [els.resumeLibraryTabBase, els.resumeLibraryTabTailored]) {
    button.addEventListener("click", () => selectResumeLibraryTab(button.dataset.libraryKind));
  }
  $(".resume-library-tabs").addEventListener("keydown", (event) => {
    if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
    event.preventDefault();
    const next = event.key === "Home" ? "base" : event.key === "End" ? "tailored" : resumeLibraryTab === "base" ? "tailored" : "base";
    selectResumeLibraryTab(next, { focus: true });
  });
  els.resumeLibraryGrid.addEventListener("click", async event => {
    if (event.target.closest('[data-action="item-options"]')) { handleEditorAction(event); return; }
    const button = event.target.closest("[data-library-action]");
    if (!button || button.disabled) return;
    const action = button.dataset.libraryAction;
    const id = button.dataset.resumeId;
    const resume = store.data.resumes.find(item => item.id === id);
    if (!resume) return;
    const menu = button.closest(".item-action-menu");
    const returnFocus = menu?.previousElementSibling || button;
    menu?.hidePopover();
    try {
      if (action === "default") {
        store.setDefaultResume(id); scheduleSave(); renderResumeLibrary();
        $(`[popovertarget="library-actions-${selectorValue(id)}"]`).focus();
        setStatus(els.resumeLibraryState, "Default resume updated.", "ok");
        return;
      }
      if (action === "delete" && !confirm(`Delete “${resume.title}” and its saved chats from this browser? This cannot be undone. Back up your library first if you may need the resume later.`)) { returnFocus.focus(); return; }
      if ((action === "copy" || action === "tailor") && store.data.resumes.length >= bootstrap.limits.maxResumes) {
        setStatus(els.resumeLibraryState, `The library limit is ${bootstrap.limits.maxResumes} resumes. Back up the library, then remove a resume before creating another copy.`, "error");
        returnFocus.focus();
        return;
      }
      if (action === "tailor") { returnFocus.focus(); openCloneDialog(id); return; }
      if (action === "copy") { duplicateInLibrary(id); return; }
      if (action === "preview") { openLibraryPreview(resume, button); return; }
      await docsWorkspace.navigate(() => {
        if (id !== store.data.activeResumeId) store.activate(id);
        if (action === "delete") deleteCurrentResume();
      });
      refreshActiveResume();
      if (action === "delete") {
        renderResumeLibrary();
        ($(`[data-library-open="${selectorValue(store.data.activeResumeId)}"]`) || els.resumeLibrarySearch).focus();
        setStatus(els.resumeLibraryState, "Resume deleted.", "ok");
        return;
      }

    } catch (error) {
      setStatus(els.resumeLibraryState, error.message, "error");
      returnFocus.focus({ preventScroll: true });
    }
  });
  els.resumeLibraryDialog.addEventListener("scroll", () => $$(".library-action-menu:popover-open").forEach(positionItemMenu), { passive: true, capture: true });
  $("#section-preset").addEventListener("change", event => {
    const preset = event.target.value;
    const suggestedTitle = preset === "custom" ? "" : event.target.nextElementSibling.textContent;
    if (!els.sectionTitle.value.trim() || els.sectionTitle.value === (els.sectionTitle.dataset.suggestedTitle || "")) {
      els.sectionTitle.value = suggestedTitle;
      els.sectionTitle.setCustomValidity("");
    }
    els.sectionTitle.dataset.suggestedTitle = suggestedTitle;
    const types = { summary: "skills", education: "education", skills: "skills", languages: "skills", awards: "skills", certifications: "skills", publications: "skills", links: "skills" };
    els.sectionType.hidden = preset !== "custom";
    $("#section-layout-description").hidden = preset === "custom";
    if (preset === "custom") return;
    const type = types[preset] || "experience";
    $(`input[value="${type}"]`, els.sectionType).checked = true;
    $("#section-layout-description").textContent = preset === "summary" ? "A short paragraph introducing your experience and focus."
      : { experience: "Each item includes an organization, role, dates and bullets.", education: "Each school includes a degree, graduation date and academic details.", skills: "Each row has a name and details. Add as many rows as you need." }[type];
  });
  els.resumeLibraryGrid.addEventListener("click", (event) => {
    if (event.target.closest("[data-library-clear]")) {
      els.resumeLibrarySearch.value = "";
      renderResumeLibrary();
      els.resumeLibrarySearch.focus({ preventScroll: true });
      return;
    }
    const tab = event.target.closest("[data-library-kind]");
    if (tab) { selectResumeLibraryTab(tab.dataset.libraryKind, { focus: true }); return; }
    if (event.target.closest("[data-library-new]")) { els.resumeLibraryNew.click(); return; }
    const button = event.target.closest("[data-library-open]");
    if (!button) return;
    openLibraryResume(button.dataset.libraryOpen);
  });
  els.resumeLibraryNew.addEventListener("click", openNewResumeDialog);
  els.resumeLibraryDropzone.addEventListener("click", () => openNewResumeDialog({ importOnly: true }));
  for (const type of ["dragenter", "dragover"]) {
    els.resumeLibraryDialog.addEventListener(type, (event) => {
      if (!Array.from(event.dataTransfer?.types || []).includes("Files")) return;
      event.preventDefault();
      els.resumeLibraryDialog.dataset.dragActive = "true";
      if (event.dataTransfer) event.dataTransfer.dropEffect = "copy";
    });
  }
  els.resumeLibraryDialog.addEventListener("dragleave", (event) => {
    if (!els.resumeLibraryDialog.contains(event.relatedTarget)) clearResumeLibraryDrag();
  });
  els.resumeLibraryDialog.addEventListener("drop", (event) => {
    if (!Array.from(event.dataTransfer?.types || []).includes("Files")) return;
    event.preventDefault();
    event.stopPropagation();
    standardizeFromResumeLibrary(event.dataTransfer.files);
  });
  els.standardizeDropzone.setAttribute("role", "button");
  els.standardizeDropzone.setAttribute("aria-controls", "standardize-file");
  els.importFile.accept = ".pdf,.docx,application/pdf,application/vnd.openxmlformats-officedocument.wordprocessingml.document";
  els.standardizeReadiness.tabIndex = -1;
  els.standardizeResume.addEventListener("click", () => {
    setHeaderToolsOpen(false, { restoreFocus: true });
    openNewResumeDialog({ importOnly: true });
  });
  $("#standardize-paste").addEventListener("click", () => {
    els.standardizeDialog.close();
    openNewResumeDialog({ importOnly: true });
  });
  $("#edit-resume-fields").addEventListener("click", () => {
    setHeaderToolsOpen(false);
    selectTab("content", { focus: true });
  });
  $("#open-page-settings").addEventListener("click", () => {
    setHeaderToolsOpen(false);
    selectTab("design", { focus: true });
  });
  els.standardizeCancel.addEventListener("click", () => {
    standardizationController?.abort();
    els.standardizeDialog.close();
  });
  els.standardizeDialog.addEventListener("cancel", () => standardizationController?.abort());
  els.standardizeDropzone.addEventListener("keydown", (event) => {
    if (!["Enter", " "].includes(event.key)) return;
    event.preventDefault();
    els.standardizeFile.click();
  });
  for (const type of ["dragenter", "dragover"]) {
    els.standardizeDropzone.addEventListener(type, (event) => {
      event.preventDefault();
      event.stopPropagation();
      els.standardizeDropzone.dataset.dragActive = "true";
      if (event.dataTransfer) event.dataTransfer.dropEffect = "copy";
    });
  }
  els.standardizeDropzone.addEventListener("dragleave", (event) => {
    if (!els.standardizeDropzone.contains(event.relatedTarget)) els.standardizeDropzone.removeAttribute("data-drag-active");
  });
  els.standardizeDropzone.addEventListener("drop", (event) => {
    event.preventDefault();
    event.stopPropagation();
    els.standardizeDropzone.removeAttribute("data-drag-active");
    const files = event.dataTransfer?.files;
    if (files?.length > 1) {
      resetStandardizationDialog();
      setStatus(els.standardizeState, "Choose one PDF or DOCX at a time. No file was imported.", "error");
      return;
    }
    standardizeResumeFile(files?.[0]);
  });
  els.standardizeFile.addEventListener("change", () => standardizeResumeFile(els.standardizeFile.files[0]));
  els.standardizeSourceDownload.addEventListener("click", () => {
    if (standardizationSession?.file) downloadBlob(standardizationSession.file, standardizationSession.file.name);
  });
  $("#standardize-retry").addEventListener("click", () => standardizeResumeFile(standardizationFile, { title: standardizationTitle }));
  els.standardizeDialog.addEventListener("close", () => {
    standardizationController?.abort();
    if (standardizationSession?.opened) els.editorSections.focus({ preventScroll: true });
  });
  for (const link of $$(".skip-link[data-skip-mode]")) {
    link.addEventListener("click", (event) => {
      event.preventDefault();
      const mode = link.dataset.skipMode;
      if (mode === "editor") selectTab("content");
      else selectWorkspaceMode(mode);
      requestAnimationFrame(() => {
        const target = $(link.hash);
        target?.focus();
        target?.scrollIntoView({ block: "start" });
      });
    });
  }
  els.toggleHeaderTools.addEventListener("click", () => setHeaderToolsOpen(els.toggleHeaderTools.getAttribute("aria-expanded") !== "true"));
  els.toggleDownload.addEventListener("click", () => setDownloadOpen(els.downloadMenu.hidden));
  for (const [trigger, menu] of [[els.toggleHeaderTools, els.headerToolsMenu], [els.toggleDownload, els.downloadMenu]]) {
    trigger.addEventListener("keydown", event => {
      if (event.key !== "Tab" || event.shiftKey || menu.hidden) return;
      const next = $("button:not(:disabled), summary", menu);
      event.preventDefault();
      (next || menu).focus({ preventScroll: true });
    });
  }
  const dismissHeaderTools = (event) => {
    if (event.target.closest?.("dialog[open]")) return;
    // A loading label can replace the clicked child before this event bubbles.
    const path = event.composedPath();
    if (!els.headerToolsMenu.hidden && !path.includes(els.toggleHeaderTools) && !path.includes(els.headerToolsMenu)) setHeaderToolsOpen(false);
    if (!els.downloadMenu.hidden && !path.includes(els.toggleDownload) && !path.includes(els.downloadMenu)) setDownloadOpen(false);
  };
  document.addEventListener("focusin", dismissHeaderTools);
  document.addEventListener("click", dismissHeaderTools);
  $("#rename-resume").addEventListener("click", () => {
    setHeaderToolsOpen(false, { restoreFocus: true });
    fieldError(els.resumeTitle, rejectedDrafts.get(fieldDraftKey(els.resumeTitle)));
    $("#rename-dialog").showModal();
    els.resumeTitle.select();
  });
  $("#duplicate-resume").addEventListener("click", () => {
    try {
      setHeaderToolsOpen(false);
      duplicateInLibrary(store.data.activeResumeId);
    } catch (error) { toast(error.message, "error"); }
  });
  $("#preview-score").addEventListener("click", () => selectTab("score", { focus: true }));
  $("#preview-edit").addEventListener("click", () => {
    if (previewEditing) setPreviewEditing(false);
    docsWorkspace.editText().catch(error => docsWorkspace.reportError(error));
  });
  $("#preview-zoom").addEventListener("change", event => {
    previewZoom = event.target.value;
    updatePreviewScale();
  });
  $("#sidebar-toggle").addEventListener("click", () => {
    transitionWorkspace(() => {
      if (document.body.dataset.workspaceMode === "editor") selectWorkspaceMode("preview");
      else selectTab(lastEditorTool);
      updatePreviewScale();
    }, { direct: true });
  });
  const navigate = (view) => {
    const changesEditor = (document.body.dataset.workspaceMode === "editor") !== WRITING_TABS.includes(view);
    const update = () => {
      if (view === "ai") proposalReturnFocus = "#generate-proposals";
      if (WRITING_TABS.includes(view)) selectTab(view);
      else selectWorkspaceMode(view);
      if (view === "ai") els.coachInput.focus({ preventScroll: true });
    };
    if (changesEditor) transitionWorkspace(update, { direct: true });
    else {
      workspaceTransition?.skipTransition();
      update();
    }
  };
  document.addEventListener("click", (event) => {
    const button = event.target.closest("button[data-workspace-view]");
    if (button) navigate(button.dataset.workspaceView);
  });
  document.addEventListener("keydown", (event) => {
    if (!["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
    const group = event.target.closest(".workspace-navigation") || event.target.closest(".workspace-view-switcher");
    if (!group) return;
    const buttons = $$("[data-workspace-view]", group);
    const index = buttons.indexOf(event.target);
    if (index < 0) return;
    event.preventDefault();
    const next = event.key === "Home" ? 0 : event.key === "End" ? buttons.length - 1
      : (index + (["ArrowDown", "ArrowRight"].includes(event.key) ? 1 : -1) + buttons.length) % buttons.length;
    buttons[next].focus();
  });

  bulletEditors = bindBulletEditors(els.editorSections, {
    getScope: () => store.current().id,
    getNode: (id, scope) => scope === store.current().id ? findNode(store.current(), id)?.node : null,
    beginEdit: (id, scope) => { if (scope === store.current().id) store.beginTextEdit(); },
    endEdit: (id, scope) => {
      if (scope === store.current().id && store.endTextEdit()) renderHeader();
    },
    save: (id, content, scope) => {
      if (scope !== store.current().id) throw new Error("Return to this bullet's resume to continue editing.");
      store.setBulletContent(id, content, { textEdit: true });
      const node = findNode(store.current(), id).node;
      renderPreviewBullet(node);
      const row = $(`[data-selection-node="${selectorValue(id)}"]`, els.editorSections);
      if (row) $(":scope > details > summary .bullet-heading-preview", row).textContent = editorNodeLabel(node);
      invalidateDerivedResults();
      scheduleAnalysis();
      scheduleSave();
    },
    split: (id, contents, scope, caret) => {
      if (scope !== store.current().id) throw new Error("Return to this bullet's resume to continue editing.");
      if (findNode(store.current(), id)?.node.hidden) { toast("Show this bullet on the resume before splitting it.", "warn"); return; }
      let focusId = "";
      // Focus the new bullet before the next keystroke arrives.
      Promise.resolve(structuralChange(() => {
        focusId = store.replaceBullets([id], contents).at(-1).id;
        openNodes().add(focusId);
      })).then(changed => {
        const input = changed && $(`.bullet-editor-input[data-bullet-id="${selectorValue(focusId)}"]`, els.editorSections);
        if (!input) return;
        revealEditorTarget(input);
        input.focus({ preventScroll: true });
        setCaret(input, caret);
        input.scrollIntoView({ block: "nearest" });
      });
    },
    improve: openBulletCoach,
    notify: toast,
  });
  els.editorSections.addEventListener("focusin", handleFieldFocus);
  els.editorSections.addEventListener("focusin", (event) => {
    if (!event.target.matches(".editor-disclosure-summary")) return;
    const row = event.target.closest("[data-selection-node]");
    if (row && row.dataset.selectionNode !== selectedPreviewNodeId) selectPreviewNode(row.dataset.selectionNode);
  });
  els.editorSections.addEventListener("input", handleFieldInput);
  els.editorSections.addEventListener("focusout", handleFieldBlur);
  els.editorSections.addEventListener("click", handleEditorAction);
  els.editorSections.addEventListener("click", (event) => {
    const button = event.target.closest("[data-unread-action]");
    if (!button) return;
    const part = button.closest(".unread-notice").dataset.unreadPart, row = button.closest("[data-selection-node]").dataset.selectionNode;
    if (button.dataset.unreadAction === "fixed") {
      structuralChange(() => store.dismissUnread(part), { focusSelector: `[data-selection-node="${selectorValue(row)}"] > details > summary` });
      return;
    }
    if (button.dataset.unreadAction === "ai") els.pasteResume.value = activeImportLineage()?.parsedText || "";
    void openNewResumeDialog({ importOnly: true, returnFocus: button });
  });
  els.editorSections.addEventListener("click", (event) => {
    if (event.target.closest('[data-action="write-bullets"], [data-action="ai-target"], [data-bullet-action="improve"]')) return;
    const row = event.target.closest("[data-selection-node]");
    if (row) selectPreviewNode(row.dataset.selectionNode, { field: event.target.closest("[data-field]")?.dataset.field });
  });
  els.editorSections.addEventListener("keydown", (event) => {
    const menu = event.target.closest(".item-action-menu:popover-open");
    if (event.key === "Escape" && menu) {
      event.preventDefault(); event.stopPropagation();
      menu.hidePopover(); menu.previousElementSibling.focus({ preventScroll: true });
      return;
    }
    handleSelectionKeydown(event, "editor");
  });
  els.editorSections.addEventListener("toggle", (event) => {
    const disclosure = event.target;
    if (!disclosure.isConnected) return;
    if (!disclosure.matches?.("details.editor-disclosure")) return;
    if (disclosure.open) openNodes().add(disclosure.dataset.draggableNode);
    else openNodes().delete(disclosure.dataset.draggableNode);
    if (!disclosure.open && disclosure.contains(document.activeElement)) $("summary", disclosure).focus({ preventScroll: true });
    }, true);
  els.editorPanels.addEventListener("scroll", () => $$(".item-action-menu:popover-open").forEach(positionItemMenu), { passive: true });
  window.addEventListener("resize", () => $$(".item-action-menu:popover-open").forEach(positionItemMenu));
  $("#move-destination").addEventListener("change", updateMoveDescription);
  $("#move-dialog-close").addEventListener("click", () => $("#move-dialog").close());
  $("#move-dialog").addEventListener("close", () => {
    const nodeId = $("#move-dialog").dataset.nodeId;
    $(`[data-action="item-options"][data-node-id="${selectorValue(nodeId)}"]`, els.editorSections)?.focus({ preventScroll: true });
  });
  $("#move-form").addEventListener("submit", async event => {
    event.preventDefault();
    const nodeId = $("#move-dialog").dataset.nodeId, parentId = $("#move-destination").value;
    const label = $("#move-destination").selectedOptions[0]?.textContent;
    if (!await moveToDestination(nodeId, parentId, "", "after", "editor", () => $("#move-dialog").open && $("#move-dialog").dataset.nodeId === nodeId && $("#move-destination").value === parentId, moveOptions(nodeId))) return;
    $("#move-dialog").close();
    toast(`Moved to the end of ${label}. Undo restores it.`, "ok");
  });
  els.editorSections.addEventListener("change", (event) => {
    const select = event.target.closest("select[data-action='bullet-level']");
    if (!select) return;
    structuralChange(() => store.mutate((resume) => { findNode(resume, select.dataset.nodeId).node.level = Number(select.value); }, { versionLabel: "Changed bullet level" }));
  });
  els.reviewFlags.addEventListener("click", handleReviewAction);

  for (const control of $$("[data-page-design]")) {
    const key = control.dataset.pageDesign, rule = DESIGN_FIELDS[key];
    if (rule.options) control.innerHTML = Object.entries(rule.options).map(([value, label]) => `<option value="${escapeHtml(value)}">${escapeHtml(label)}</option>`).join("");
    else for (const attr of ["min", "max", "step"]) control[attr] = rule[attr];
    control.addEventListener("change", () => {
      const value = rule.options ? control.value : Number(control.value);
      if (!control.value || !control.checkValidity() || !validDesignValue(key, value)) { control.reportValidity(); control.value = activeDesign.format[key]; return; }
      structuralChange(() => store.setFormatting(key, value), { focusSelector: "#" + control.id });
    });
  }
  for (const button of $$("[data-page-size-step]")) button.addEventListener("click", () => {
    const value = activeDesign.format.fontSize + Number(button.dataset.pageSizeStep) * DESIGN_FIELDS.fontSize.step;
    if (validDesignValue("fontSize", value)) structuralChange(() => store.setFormatting("fontSize", value));
  });
  const pageMenus = $$(".page-toolbar-menu");
  for (const menu of pageMenus) $("summary", menu).addEventListener("click", event => {
    event.preventDefault();
    menu.open = !menu.open;
    if (!menu.open) return;
    for (const other of pageMenus) if (other !== menu) other.open = false;
    const panel = $(".page-menu-panel", menu), rect = $("summary", menu).getBoundingClientRect();
    panel.style.left = `${Math.max(8, Math.min(rect.left, innerWidth - panel.offsetWidth - 8))}px`;
    panel.style.top = `${rect.bottom + 6}px`;
    panel.style.maxHeight = `${Math.max(100, innerHeight - rect.bottom - 14)}px`;
  });
  document.addEventListener("pointerdown", event => {
    for (const menu of pageMenus) if (!menu.contains(event.target)) menu.open = false;
  });
  document.addEventListener("keydown", event => {
    if (event.key !== "Escape" || event.target.closest("select")?.matches(":open")) return;
    const menu = pageMenus.find(menu => menu.open);
    if (menu) { menu.open = false; $("summary", menu).focus(); event.preventDefault(); event.stopImmediatePropagation(); }
  }, true);
  window.addEventListener("resize", () => { for (const menu of pageMenus) menu.open = false; });
  pageEditor = bindPageEditor(els.preview, $("#page-toolbar"), {
    enabled: () => previewEditing,
    setSelection: setCaret,
    save: handleFieldInput,
    bulletLevel: field => findNode(store.current(), field.dataset.nodeId)?.node.level || 0,
    indent: (field, level) => structuralChange(() => store.mutate(resume => {
      const node = findNode(resume, field.dataset.nodeId)?.node;
      if (node?.type === "bullet") node.level = level;
    }, { versionLabel: "Changed bullet indent" })),
    replaceBullet: (field, pieces, offset = 0) => changePageBullets(field, [field.dataset.nodeId], pieces, pieces.length - 1, offset),
    removeBullet: field => changePageBullets(field, [field.dataset.nodeId], []),
    canAdd: field => ["bullet", "experience", "transaction"].includes(findNode(store.current(), field.dataset.nodeId)?.node.type),
    addBullet: field => structuralChange(() => {
      store.addBullet(field.dataset.nodeId);
      const bullet = findNode(store.current(), field.dataset.nodeId).node.bullets.at(-1);
      requestAnimationFrame(() => focusPageField(bullet.id));
    }),
    mergeBullet: (field, direction) => {
      const source = childCollection(store.current(), field.dataset.nodeId);
      const adjacent = source?.list[source.index + direction];
      if (adjacent?.type !== "bullet" || adjacent.hidden) return;
      const current = source.list[source.index];
      const pair = direction < 0 ? [adjacent, current] : [current, adjacent];
      const wrapper = document.createElement("span");
      wrapper.innerHTML = pair.map(renderInlineFormat).join("");
      wrapper.style.textAlign = pair[0].formatting?.align || activeDesign.format.bulletAlign;
      changePageBullets(field, pair.map(node => node.id), [readBulletEditor(wrapper)], 0, pair[0].text.length);
    },
    undo: (redo, field) => {
      const id = field.dataset.nodeId, key = field.dataset.field;
      const offset = captureFocus()?.offset || 0, length = field.textContent.length;
      undoResumeChange(redo);
      const value = findNode(store.current(), id)?.node[key];
      requestAnimationFrame(() => focusPageField(id, key, offset + String(value || "").length - length));
    },
  });
  els.preview.addEventListener("focusin", handleFieldFocus);
  els.preview.addEventListener("focusin", handlePreviewSelection);
  els.preview.addEventListener("click", handlePreviewSelection);
  document.addEventListener("click", event => {
    if (event.target.matches(".paper-stage, #preview-pane, .preview-header, #editor-sections, #editor-panels")) clearPreviewSelection();
  });
  els.preview.addEventListener("pointerup", event => { previewPointerPosition = { clientX: event.clientX, clientY: event.clientY }; });
  els.preview.addEventListener("pointermove", event => {
    if (event.pointerType !== "mouse" || reorderDrag?.active) return;
    const target = previewModuleAtPoint(event), previous = $(".is-hovered", els.preview);
    if (target === previous) return;
    previous?.classList.remove("is-hovered");
    target?.classList.add("is-hovered");
    positionSelectedLine();
  });
  els.preview.addEventListener("pointerleave", () => {
    $(".is-hovered", els.preview)?.classList.remove("is-hovered");
    positionSelectedLine();
  });
  $("#preview-refine").addEventListener("click", () => refineSelectedBullet());
  $("#preview-fit-margin").addEventListener("click", () => {
    // The header fallback uses the toolbar flow too, after scrolling the bullet into view.
    if ($("#preview-refine-tools").hidden && !previewEditing) {
      selectedPreviewModule()?.scrollIntoView({ block: "center", behavior: "instant" });
      showRefineTools();
    }
    if ($("#preview-refine-tools").hidden) refineSelectedBullet({ fillMargin: true });
    else startFitLine();
  });
  $("#selection-refine").addEventListener("click", () => refineSelectedBullet());
  $("#selection-fit").addEventListener("click", () => startFitLine());
  $("#selection-open-section").addEventListener("click", () => { hideRefineTools(); focusField(selectedPreviewNodeId, "text"); });
  $("#fit-cancel").addEventListener("click", discardFit);
  $("#fit-discard").addEventListener("click", discardFit);
  $("#fit-keep").addEventListener("click", keepFitOption);
  $("#fit-next").addEventListener("click", () => showFitOption((fitFlow.index + 1) % fitFlow.options.length));
  $("#fit-retry").addEventListener("click", () => startFitLine({ shorter: Boolean(fitFlow?.goal), detail: fitDetail() }));
  $("#fit-shorten").addEventListener("click", () => startFitLine({ shorter: true, detail: fitDetail() }));
  $("#fit-detail-go").addEventListener("click", () => startFitLine({ detail: fitDetail() }));
  $("#fit-detail").addEventListener("input", growFitDetail);
  $("#fit-detail").addEventListener("keydown", event => {
    if (event.key !== "Enter" || event.shiftKey || event.isComposing) return;
    event.preventDefault();
    $("#fit-detail-go").click();
  });
  $("#fit-more").addEventListener("click", openFitOptions);
  document.addEventListener("selectionchange", syncNativePreviewSelection);
  // A previewed suggestion reverts as soon as anything outside its card is pressed or focused.
  for (const type of ["pointerdown", "focusin"]) {
    document.addEventListener(type, event => {
      if (fitFlow?.state === "review" && !event.target.closest?.("#preview-refine-tools")) endFitFlow();
    }, true);
  }
  document.addEventListener("pointerdown", event => {
    if (!event.target.closest("#preview, #preview-refine-tools")) hideRefineTools();
  });
  document.addEventListener("keydown", event => {
    if (event.key === "Escape" && !$("#preview-refine-tools").hidden) {
      const restore = $("#preview-refine-tools").contains(document.activeElement);
      if (fitFlow) {
        endFitFlow();
        if (restore) $("#selection-fit").focus({ preventScroll: true });
        return;
      }
      hideRefineTools();
      if (restore) selectedPreviewModule()?.focus({ preventScroll: true });
    }
  });
  window.addEventListener("resize", positionRefineTools);
  window.addEventListener("resize", () => positionSelectedLine({ animate: false }));
  document.addEventListener("scroll", () => positionSelectedLine({ animate: false }), { capture: true, passive: true });
  document.addEventListener("scroll", () => { if (!$("#preview-refine-tools").hidden) positionRefineTools(); }, { capture: true, passive: true });
  els.preview.addEventListener("input", handleFieldInput);
  els.preview.addEventListener("focusout", handleFieldBlur);
  els.preview.addEventListener("paste", pastePlainText);
  els.preview.addEventListener("keydown", (event) => {
    if (handleSelectionKeydown(event, "preview")) return;
    if (event.key === "Enter" && !event.isComposing && !composing && event.target.isContentEditable) {
      event.preventDefault();
      event.target.blur();
    }
  });
  document.addEventListener("compositionstart", () => { composing = true; });
  document.addEventListener("compositionend", (event) => { composing = false; handleFieldInput(event); });

  bindReordering();

  els.resumeTitle.addEventListener("focus", () => store.beginTextEdit());
  els.resumeTitle.addEventListener("input", () => updateInput(els.resumeTitle, () => store.setResumeField("title", els.resumeTitle.value)));
  els.resumeTitle.addEventListener("blur", () => {
    if (store.endTextEdit()) { renderHeader(); scheduleSave(); }
  });

  const targetFields = [[els.targetRole, "role"], [els.targetCompany, "company"], [els.jobText, "jobText"]];
  for (const [element, field] of targetFields) {
    element.addEventListener("focus", () => store.beginTextEdit());
    element.addEventListener("input", () => updateInput(element, () => store.setTarget(field, element.value)));
    element.addEventListener("blur", () => store.endTextEdit());
  }
  // A saved job goes through the same edit as typing: one undo step, then save and the job match request.
  $("#job-saved").addEventListener("change", event => {
    let job;
    try { job = readSavedJobs(localStorage).find(item => item.id === event.target.value); }
    catch (error) { toast(error.message, "error"); }
    // setTarget's own rule (state.mjs isText), checked first so a job applies all three fields or none.
    const fits = (value, maximum) => [...value].length <= maximum && !/[\u0000-\u0008\u000e-\u001f\ud800-\udfff]/u.test(value);
    if (job && !targetFields.every(([, field]) => fits(job[field], field === "jobText" ? bootstrap.limits.maxJobTextChars : bootstrap.limits.maxFieldChars))) {
      toast("Target text is invalid or too long.", "error");
      job = null;
    }
    if (job) {
      store.beginTextEdit();
      updateInput(event.target, () => { for (const [, field] of targetFields) store.setTarget(field, job[field]); });
      store.endTextEdit();
      renderHeader();
    }
    renderSavedJobSelect();
  });

  els.undo.addEventListener("click", () => undoResumeChange());
  els.redo.addEventListener("click", () => undoResumeChange(true));
  document.addEventListener("keydown", (event) => {
    if (!(event.metaKey || event.ctrlKey) || event.altKey) return;
    if (event.target.closest('#docs-workspace')) return;
    const editable = event.target.matches("input, textarea, [contenteditable]");
    if (editable) return;
    if (event.key.toLowerCase() === "z") {
      event.preventDefault();
      undoResumeChange(event.shiftKey);
    } else if (event.key.toLowerCase() === "y") {
      event.preventDefault();
      undoResumeChange(true);
    }
  });

  $("#open-version-history").addEventListener("click", () => {
    setHeaderToolsOpen(false);
    renderVersions();
    setStatus($("#version-history-status"), "", "idle");
    $("#version-history-dialog").showModal();
    $("#version-history-close").focus();
  });
  $("#version-history-close").addEventListener("click", () => $("#version-history-dialog").close());
  $("#version-history-dialog").addEventListener("close", () => els.toggleHeaderTools.focus({ preventScroll: true }));
  let versionReturnFocus = null;
  const versionDialog = $("#save-version-dialog");
  const saveNamedVersion = () => {
    versionReturnFocus = document.activeElement;
    $("#version-name").value = `Version ${new Date().toLocaleString()}`;
    setStatus($("#save-version-state"), "", "idle");
    versionDialog.showModal();
    $("#version-name").select();
  };
  $("#save-version-close").addEventListener("click", () => versionDialog.close());
  $("#save-version-cancel").addEventListener("click", () => versionDialog.close());
  versionDialog.addEventListener("close", () => versionReturnFocus?.focus({ preventScroll: true }));
  $("#save-version-form").addEventListener("submit", event => {
    event.preventDefault();
    const label = $("#version-name").value.trim();
    if (!label) {
      setStatus($("#save-version-state"), "Enter a version name.", "error");
      $("#version-name").focus();
      return;
    }
    try {
      store.saveVersion(label);
      renderVersions();
      scheduleSave();
      versionDialog.close();
      if ($("#version-history-dialog").open) setStatus($("#version-history-status"), "Version added. Saving…", "ok");
      else toast("Version added. Saving…");
    } catch (error) {
      setStatus($("#save-version-state"), error.message, "error");
    }
  });
  els.saveVersion.addEventListener("click", () => {
    setHeaderToolsOpen(false, { restoreFocus: true });
    saveNamedVersion();
  });
  els.saveVersionPanel.addEventListener("click", saveNamedVersion);
  els.versionList.addEventListener("click", async (event) => {
    const button = event.target.closest("button[data-version-id]");
    if (!button || !confirm("Restore this version? The current state will be saved as “Before restore”.")) return;
    const restored = await structuralChange(() => store.restoreVersion(button.dataset.versionId), { focusSelector: "#save-version-panel" });
    setStatus($("#version-history-status"), restored ? "Version restored. Your previous state is saved as Before restore." : "Couldn’t restore this version. Try again.", restored ? "ok" : "error");
  });

  els.newResume.addEventListener("click", openNewResumeDialog);
  $("#new-resume-close").addEventListener("click", () => els.newDialog.close());
  $("#new-resume-form").addEventListener("submit", event => {
    event.preventDefault();
    if (pasteImportController) return;
    if (newResumeFile || els.pasteResume.value.trim() || els.newDialog.dataset.mode === "import") {
      // No label: the server names the draft from the parsed name; a typed name still wins below.
      if (!newResumeFile) { importResume({ text: els.pasteResume.value }); return; }
      const title = $("#new-resume-name").value.trim();
      openStandardizationDialog();
      els.newDialog.close();
      standardizeResumeFile(newResumeFile, { title });
      return;
    }
    try {
      store.createFromTemplate("blank", { title: $("#new-resume-name").value });
      $("#new-resume-name").value = "";
      refreshActiveResume();
      els.newDialog.close();
    }
    catch (error) { setStatus(els.importState, error.message, "error"); }
  });
  els.pasteResume.addEventListener("input", syncNewResumeSource);
  $("#import-remove").addEventListener("click", () => {
    newResumeFile = null;
    syncNewResumeSource();
    els.pasteResume.focus();
  });
  els.importUpload.addEventListener("click", () => els.importFile.click());
  els.importFile.addEventListener("change", () => {
    const file = els.importFile.files[0];
    els.importFile.value = "";
    stageNewResumeFile(file);
  });
  const composer = $("#new-resume-composer");
  els.newDialog.addEventListener("dragover", event => {
    if (!event.dataTransfer?.types.includes("Files")) return;
    event.preventDefault();
    if (!pasteImportController) composer.dataset.dragActive = "true";
  });
  els.newDialog.addEventListener("dragleave", event => {
    if (!els.newDialog.contains(event.relatedTarget)) delete composer.dataset.dragActive;
  });
  els.newDialog.addEventListener("drop", event => {
    if (!event.dataTransfer?.files.length) return;
    event.preventDefault();
    event.stopPropagation();
    delete composer.dataset.dragActive;
    if (pasteImportController) return;
    if (event.dataTransfer.files.length !== 1) { setStatus(els.importState, "Choose one resume file at a time.", "warn"); return; }
    stageNewResumeFile(event.dataTransfer.files[0]);
  });

  $("#clone-check-match").addEventListener("click", () => {
    if (els.cloneDialog.dataset.resumeId !== store.data.activeResumeId) return;
    tailorReturnFocus = null;
    els.cloneDialog.close();
    scoreView = "job";
    selectTab("score");
    renderAnalysis();
    els.jobText.focus();
  });
  $("#resume-library-jobs").addEventListener("click", () => {
    // Find jobs tailors the user's own resume (current, default, then latest), never an example.
    const latest = [...store.data.resumes].sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
    const own = [store.current(), store.data.resumes.find(item => item.id === store.data.defaultResumeId), ...latest].find(item => item && !isExample(item));
    if (own) { openCloneDialog(own.id, { browse: true }); return; }
    setStatus(els.resumeLibraryState, "Add your own resume first. Paste or upload it, then find jobs to tailor it for.", "warn");
    els.resumeLibraryDropzone.focus({ preventScroll: true });
  });
  els.cloneResume.addEventListener("click", () => {
    setHeaderToolsOpen(false, { restoreFocus: true });
    openCloneDialog();
  });
  $("#clone-form").addEventListener("submit", tailorResume);
  for (const field of [els.cloneRole, els.cloneCompany, els.cloneJobText]) field.addEventListener("input", () => field.setCustomValidity(""));
  $("#clone-job-search").addEventListener("input", filterTailorJobs);
  for (const id of ["clone-job-filter", "clone-job-location", "clone-job-level"]) $("#" + id).addEventListener("change", filterTailorJobs);
  $("#clone-refresh-jobs").addEventListener("click", () => loadJobCatalog(true));
  for (const button of $$("[data-job-scope]")) button.addEventListener("click", () => {
    jobScope = button.dataset.jobScope;
    for (const id of ["clone-job-filter", "clone-job-location", "clone-job-level"]) $("#" + id).value = "";
    showTailorJobs({ focus: false });
  });
  $("#clone-new-job").addEventListener("click", () => showTailorJobForm({ fresh: Boolean(els.cloneDialog.dataset.jobId || tailorPosting) }));
  $("#clone-back-jobs").addEventListener("click", () => showTailorJobs());
  $("#clone-save-job").addEventListener("click", saveJobToPicker);
  $("#clone-job-list").addEventListener("click", event => {
    if (event.target.closest("[data-create-job]")) { showTailorJobForm({ fresh: Boolean(els.cloneDialog.dataset.jobId || tailorPosting) }); return; }
    if (event.target.closest("[data-clear-job-search]")) {
      $("#clone-job-search").value = "";
      for (const id of ["clone-job-filter", "clone-job-location", "clone-job-level"]) $("#" + id).value = "";
      showTailorJobs();
      return;
    }
    const interviewDateButton = event.target.closest("[data-open-interview-date], [data-save-interview-date], [data-cancel-interview-date]");
    if (interviewDateButton) { interviewDateAction(interviewDateButton); return; }
    if (!event.target.closest("a, button, .tailor-job-stage") && event.target.closest(".tailor-job-row")) {
      event.target.closest(".tailor-job-row").querySelector("button")?.click();
      return;
    }
    const discoveredButton = event.target.closest("[data-discovered-job]");
    if (discoveredButton && !catalogJobController && !tailorController) {
      const job = jobWatch.webJobs.find(item => item.id === discoveredButton.dataset.discoveredJob);
      if (job) {
        showTailorJobForm({ job: { ...job, id: "", jobText: "" } });
        els.cloneJobText.focus();
      }
      return;
    }
    const catalogButton = event.target.closest("[data-catalog-job]");
    if (catalogButton) { openCatalogJob(catalogButton); return; }
    const button = event.target.closest("[data-use-job]");
    if (!button || tailorController) return;
    try {
      const job = readSavedJobs(localStorage).find(item => item.id === button.dataset.useJob);
      if (!job) throw new Error("This job is no longer available. Choose another job.");
      if (els.cloneDialog.dataset.coach === "true") { void researchCoachJob(job); return; }
      showTailorJobForm({ job });
      $("#clone-form").requestSubmit();
    } catch (error) { setStatus($("#clone-state"), error.message, "error"); }
  });
  $("#clone-job-list").addEventListener("change", async event => {
    const select = event.target.closest("[data-job-stage]");
    if (!select) return;
    const id = select.dataset.jobStage;
    try {
      await setJobStage(localStorage, id, select.value);
      if (select.value !== "Interviewing" && interviewDate.jobId === id) interviewDate = { jobId: "", value: "" };
      setStatus($("#clone-state"), "", "idle");
    } catch (error) { setStatus($("#clone-state"), error.message, "error"); }
    renderSavedJobs();
    $$("[data-job-stage]").find(item => item.dataset.jobStage === id)?.focus({ preventScroll: true });
  });
  $("#clone-job-list").addEventListener("input", event => {
    if (event.target.matches("[data-interview-date-input]")) interviewDate.value = event.target.value;
  });
  $("#clone-job-list").addEventListener("keydown", event => {
    // Enter would submit the tailoring form; here it saves the date.
    if (event.key !== "Enter" || !event.target.matches("[data-interview-date-input]")) return;
    event.preventDefault();
    $("[data-save-interview-date]")?.click();
  });
  window.addEventListener("message", event => {
    const parent = workspaceParent(), date = event.data?.date;
    if (!parent || event.source !== parent || event.origin !== location.origin || event.data?.type !== "wsp-interview-date-saved" || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return;
    setStatus($("#clone-state"), `Interview date saved to Progress: ${new Date(`${date}T12:00:00`).toLocaleDateString(undefined, { month: "short", day: "numeric", year: "numeric" })}.`, "ok");
  });
  for (const id of ["clone-close", "clone-cancel"]) $("#" + id).addEventListener("click", () => els.cloneDialog.close());
  els.cloneDialog.addEventListener("cancel", () => tailorController?.abort());
  els.cloneDialog.addEventListener("close", () => {
    clearTimeout(jobWatchTimer);
    tailorViewRevision += 1;
    catalogController?.abort();
    catalogController = null;
    catalogJobController?.abort();
    catalogJobController = null;
    tailorController?.abort();
    tailorController = null;
    setTailoringBusy(false);
    if (tailorReturnFocus?.isConnected) tailorReturnFocus.focus({ preventScroll: true });
    tailorReturnFocus = null;
  });
  els.deleteResume.addEventListener("click", async () => {
    if (!confirm(`Delete “${store.current().title}” and its saved chats from this browser? This cannot be undone.`)) return;
    setHeaderToolsOpen(false, { restoreFocus: true });
    try { await docsWorkspace.navigate(deleteCurrentResume); } catch (error) { docsWorkspace.reportError(error); return; }
    refreshActiveResume();
  });

  $("#add-section-bottom").addEventListener("click", () => els.sectionDialog.showModal());
  $("#section-dialog-close").addEventListener("click", () => els.sectionDialog.close());
  els.sectionTitle.addEventListener("input", () => els.sectionTitle.setCustomValidity(""));
  $("#section-form").addEventListener("submit", async event => {
    event.preventDefault();
    els.sectionTitle.setCustomValidity(els.sectionTitle.value.trim() ? "" : "Enter a section title.");
    if (!els.sectionTitle.reportValidity() || !els.sectionTitle.value.trim()) { els.sectionTitle.focus(); return; }
    const focus = { nodeId: "", field: "title" };
    const title = els.sectionTitle.value, layout = $("input:checked", els.sectionType).value, preset = $("#section-preset input:checked").value;
    const added = await structuralChange(() => {
      store.addSection(layout, title.trim(), { paragraph: preset === "summary" });
      focus.nodeId = store.current().sections.at(-1)?.id || "";
    }, { focus, isCurrent: () => els.sectionDialog.open && els.sectionTitle.value === title && $("input:checked", els.sectionType).value === layout && $("#section-preset input:checked").value === preset });
    if (!added) return;
    $("#section-form").reset();
    delete els.sectionTitle.dataset.suggestedTitle;
    els.sectionType.hidden = false;
    $("#section-layout-description").hidden = true;
    els.sectionDialog.close();
  });

  els.downloadPdf.addEventListener("click", () => downloadResume("pdf"));
  $("#download-review").addEventListener("click", () => {
    const entry = textToReview()?.entries.find(item => !item.hidden);
    setDownloadOpen(false);
    if (entry) focusField(entry.id, "value");
  });
  els.downloadDocx.addEventListener("click", () => downloadResume("docx"));
  els.backupJson.addEventListener("click", async () => {
    try {
      const blob = new Blob([JSON.stringify(await docsWorkspace.backup())], { type: "application/json" });
      downloadBlob(blob, `resume-library-backup-${new Date().toISOString().slice(0, 10)}.json`);
    } catch (error) { storageFailure(error); }
  });
  els.restoreJson.addEventListener("click", () => els.restoreFile.click());
  els.restoreFile.addEventListener("change", async () => {
    const file = els.restoreFile.files[0];
    if (!file) return;
    const requestId = ++backupValidationRequestId;
    const stateToken = store.stateToken();
    try {
      if (file.size > 150 * 1024 * 1024) throw new Error("Backup exceeds the 150 MB limit.");
      const backup = JSON.parse(await file.text());
      if (requestId !== backupValidationRequestId || !stateIsCurrent(stateToken)) {
        toast("Restore cancelled because the resume library changed during validation.", "warn");
        return;
      }
      await docsWorkspace.restoreBackup(backup);
      storageError = null;
      renderStorageState();
      refreshActiveResume({ save: false });
      toast("Resume library restored.", "ok");
    } catch (error) {
      storageFailure(error);
      toast(`Restore failed: ${error.message}`, "error");
    } finally {
      if (requestId === backupValidationRequestId) els.restoreFile.value = "";
    }
  });

  for (const tab of INSPECTOR_TABS) $(`#tab-${tab}`).addEventListener("click", () => selectTab(tab));
  $(".inspector-tabs").addEventListener("keydown", (event) => moveTabFocus(event, INSPECTOR_TABS));
  els.closeProposals.addEventListener("click", () => closeProposalPanel());
  els.reanalyze.addEventListener("click", () => runAnalysis({ announce: true }));
  $("#resume-field").append(...[...RESUME_FIELDS].map(([value, label]) => new Option(label, value)));
  $("#resume-field").addEventListener("change", event => updateInput(event.target, () => store.setTarget("field", event.target.value)));
  for (const view of ["resume", "job"]) $(`#score-view-${view}`).addEventListener("click", () => { scoreView = view; renderAnalysis(); $("#review-detail-scroll").scrollTop = 0; });
  const reviewTabs = [...document.querySelectorAll("[data-review-detail]")];
  for (const button of reviewTabs) button.addEventListener("click", () => { reviewDetail = button.dataset.reviewDetail; renderAnalysis(); $("#review-detail-scroll").scrollTop = 0; });
  $(".review-detail-tabs").addEventListener("keydown", event => {
    if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
    event.preventDefault();
    const tabs = reviewTabs.filter(tab => !tab.hidden);
    const index = tabs.indexOf(document.activeElement);
    const next = event.key === "Home" ? 0 : event.key === "End" ? tabs.length - 1
      : (index + (event.key === "ArrowRight" ? 1 : -1) + tabs.length) % tabs.length;
    const target = tabs[next];
    target?.click(); target?.focus(); target?.scrollIntoView({block: "nearest", inline: "nearest"});
  });
  $("#review-assess").addEventListener("click", assessCurrentResume);
  $("#review-with-ai").addEventListener("click", () => fixAllWithAi());
  els.fixAllConsistency.addEventListener("click", () => applyConsistencyFindings(analysis?.consistency?.findings || []));
  els.consistencyList.addEventListener("click", (event) => {
    if (event.target.closest("[data-consistency-retry]")) {
      event.target.disabled = true;
      event.target.textContent = "Checking…";
      runAnalysis();
      return;
    }
    const fix = event.target.closest("[data-consistency-fix]");
    const go = event.target.closest("[data-consistency-go]");
    const findingId = fix?.dataset.consistencyFix || go?.dataset.consistencyGo;
    const finding = currentConsistencyFindings().find((item) => item.id === findingId);
    if (!finding) return;
    if (fix) applyConsistencyFindings([finding]);
    else focusField(finding.nodeId, finding.field);
  });
  $("#review-step-nav").addEventListener("click", (event) => {
    const button = event.target.closest("[data-check-step]");
    if (!button) return;
    checkStep = checkSteps[Number(button.dataset.checkStep)]?.id || checkStep;
    renderAnalysis();
    $("#review-detail-scroll").scrollTop = 0;
    // Focus stays on the same direction, or the section's name at either end.
    ($(`#review-step-nav [data-dir="${button.dataset.dir}"]`) || $("#review-step-title")).focus({ preventScroll: true });
  });
  els.issueList.addEventListener("toggle", (event) => {
    if (event.target.matches?.(".check-detail, .check-passed-all")) openChecks.keys[event.target.open ? "add" : "delete"](checkKey(event.target));
  }, true);
  // The step's rows and the AI assessment's checklist share one set of actions.
  const reviewActions = (event) => {
    const addDetails = event.target.closest("[data-check-add]");
    if (addDetails) {
      const type = addDetails.dataset.sectionType;
      if (!["personal", "education", "experience", "skills"].includes(type)) return;
      if (type === "personal") {
        const focus = { nodeId: "", field: "name" };
        structuralChange(() => store.mutate(resume => {
          let section = resume.sections.find(item => item.type === "personal");
          if (!section) {
            section = { id: uid("sec"), type: "personal", title: "Personal information", hidden: false, entries: [] };
            resume.sections.unshift(section);
          }
          section.hidden = false;
          let entry = section.entries[0];
          if (!entry) {
            entry = { id: uid("personal"), type: "personal", name: "", address: "", phone: "", email: "", hidden: false };
            section.entries.push(entry);
          }
          entry.hidden = false;
          focus.nodeId = entry.id;
        }, { versionLabel: "Added contact details" }), { focus });
      } else if (addDetails.dataset.checkAdd === "add-entry") {
        addChildAndFocus(addDetails.dataset.nodeId, "entries", () => store.addEntry(addDetails.dataset.nodeId));
      } else {
        const preset = $(`#section-preset input[value="${type}"]`);
        preset.checked = true;
        preset.dispatchEvent(new Event("change", { bubbles: true }));
        els.sectionDialog.showModal();
      }
      return;
    }
    if (event.target.closest("[data-review-assess]")) { assessCurrentResume(); return; }
    const focus = event.target.closest("[data-issue-node]");
    if (focus) focusField(focus.dataset.issueNode, focus.dataset.issueField);
    const add = event.target.closest("[data-add-issue-bullet]");
    if (add) {
      const focus = { nodeId: "", field: "text" };
      structuralChange(() => {
        const entryId = add.dataset.addIssueBullet;
        store.addBullet(entryId);
        focus.nodeId = findNode(store.current(), entryId)?.node.bullets.at(-1)?.id || "";
      }, { focus });
    }
    const ai = event.target.closest("[data-issue-ai]");
    if (ai) openBulletCoach(ai.dataset.issueAi);
    if (event.target.closest("[data-quality-run]")) runQualityReview();
    const fix = event.target.closest("[data-finding-fix]");
    if (fix && !fixAllRun) fixWithAi(currentFindings().filter(finding => finding.id === fix.dataset.findingFix));
  };
  for (const root of [els.issueList, $("#review-ai-list")]) root.addEventListener("click", reviewActions);
  els.jobResults.addEventListener("click", (event) => {
    const target = event.target.closest("[data-issue-node]");
    if (target) focusField(target.dataset.issueNode, target.dataset.issueField);
  });
  els.aiTarget.addEventListener("change", () => {
    if (coachController) { syncCoachContext(); return; }
    selectPreviewNode(els.aiTarget.value);
    syncAiLineTarget();
  });
  els.aiEvidence.addEventListener("input", () => {
    evidenceInputVersion += 1;
    if (proposalBundle) renderProposals();
  });
  els.aiFitMode?.addEventListener("change", () => {
    const nodeId = els.aiTarget.value;
    const fitMode = els.aiFitMode.value === "characters" ? "characters" : "lines";
    const node = findNode(store.current(), nodeId)?.node;
    if (!node || node.type !== "bullet" || node.fitMode === fitMode) {
      syncAiFitControls();
      return;
    }
    proposalController?.abort();
    structuralChange(() => store.mutate((resume) => {
      const bullet = findNode(resume, nodeId)?.node;
      if (!bullet || bullet.type !== "bullet") throw new Error("Select a resume bullet first.");
      bullet.fitMode = fitMode;
      if (fitMode === "characters" && !Number.isInteger(Number(bullet.targetCharacters))) {
        bullet.targetCharacters = clamp(unicodeLength(bullet.text) || 120, 1, Number(bootstrap.template.limits.maxProposalChars) || 500);
      }
    }, { versionLabel: "Changed proposal fit mode" }), { focusSelector: "#ai-fit-mode" });
  });
  els.aiLineTarget?.addEventListener("change", () => {
    const nodeId = els.aiTarget.value;
    const targetLines = clamp(Number(els.aiLineTarget.value) || 2, 1, 6);
    const node = findNode(store.current(), nodeId)?.node;
    if (!node || node.type !== "bullet" || (node.fitMode !== "characters" && node.targetLines === targetLines)) return;
    proposalController?.abort();
    structuralChange(() => store.mutate((resume) => {
      const bullet = findNode(resume, nodeId)?.node;
      if (!bullet || bullet.type !== "bullet") throw new Error("Select a resume bullet first.");
      bullet.fitMode = "lines";
      bullet.targetLines = targetLines;
    }, { versionLabel: "Changed line target" }), { focusSelector: "#ai-line-target" });
  });
  els.aiCharacterTarget?.addEventListener("change", () => {
    const nodeId = els.aiTarget.value;
    const max = Number(bootstrap.template.limits.maxProposalChars) || 500;
    const targetCharacters = clamp(Math.round(Number(els.aiCharacterTarget.value)) || aiFitSettings(nodeId).targetCharacters, 1, max);
    const node = findNode(store.current(), nodeId)?.node;
    if (!node || node.type !== "bullet" || (node.fitMode === "characters" && node.targetCharacters === targetCharacters)) return;
    proposalController?.abort();
    structuralChange(() => store.mutate((resume) => {
      const bullet = findNode(resume, nodeId)?.node;
      if (!bullet || bullet.type !== "bullet") throw new Error("Select a resume bullet first.");
      bullet.fitMode = "characters";
      bullet.targetCharacters = targetCharacters;
    }, { versionLabel: "Changed character target" }), { focusSelector: "#ai-character-target" });
  });
  $("#coach-save-recovery").addEventListener("click", async event => {
    const button = event.target.closest("[data-coach-recover]");
    if (!button) return;
    const id = button.closest("[data-coach-recovery]").dataset.coachRecovery;
    const archive = coachThreads.get(id);
    if (!archive) return;
    const action = button.dataset.coachRecover;
    try {
      if (action === "draft" || action === "original") {
        const raw = action === "draft" ? serializeCoachArchive(archive) : archive.persistence.original();
        downloadBlob(new Blob([raw], { type: "application/json" }), `coach-${id}-${action === "draft" ? "local" : "saved"}.json`);
      } else if (action === "restart") {
        if (!archive.deletedHistory || archive.persistence.retired || archive.persistence.pending
            || !confirm("Start new Coach history for this restored resume? This saves this tab's current chats and draft. Previously deleted chats cannot be restored.")) return;
        archive.deletedHistory = false;
        archive.persistence.blocked = false;
        archive.persistence.error = "";
        // Keep the loaded deletion marker: save still compares it under the lock.
        const saved = await archive.persistence.save();
        showCoachStorageError();
        if (saved) (els.resumeLibraryDialog.open ? els.resumeLibrarySearch : els.coachInput.getClientRects().length ? els.coachInput : els.resumePicker).focus({ preventScroll: true });
      } else if (action === "retry") {
        const saved = await (archive.persistence.retired ? archive.persistence.remove() : archive.persistence.save());
        if (saved) (els.resumeLibraryDialog.open ? els.resumeLibrarySearch : els.coachInput.getClientRects().length ? els.coachInput : els.resumePicker).focus({ preventScroll: true });
      } else if (action === "reload") {
        if (!confirm("Replace this tab's chats with the saved copy? Download local chats first to keep any unsaved messages.")) return;
        if (id === store.current().id) stopCoachForNavigation(id);
        archive.persistence.retired = true;
        if (archive.persistence.pending) await archive.persistence.pending;
        coachThreads.delete(id);
        coachArchive(id);
        if (id === store.current().id) renderCoach();
        showCoachStorageError();
        (els.resumeLibraryDialog.open ? els.resumeLibrarySearch : els.coachInput.getClientRects().length ? els.coachInput : els.resumePicker).focus({ preventScroll: true });
      }
    } catch (error) { archive.persistence.fail(error); }
  });
  $("#coach-new-chat").addEventListener("click", startCoachConversation);
  // Keep options below the toolbar; the composer has its own layout row.
  const coachLayoutObserver = new ResizeObserver(() => {
    $("#panel-ai").style.setProperty("--coach-header-height", `${$(".coach-header").offsetHeight}px`);
  });
  coachLayoutObserver.observe($(".coach-header"));
  $("#coach-history").addEventListener("click", () => {
    renderCoachHistory();
    $("#coach-history-dialog").returnValue = "";
    $("#coach-history-dialog").showModal();
  });
  $("#coach-history-close").addEventListener("click", () => $("#coach-history-dialog").close());
  $("#coach-history-dialog").addEventListener("close", () => {
    const target = $("#coach-history-dialog").returnValue === "selected" ? els.coachInput : $("#coach-history");
    if (target.getClientRects().length) target.focus({ preventScroll: true });
  });
  $("#coach-history-list").addEventListener("click", event => {
    const open = event.target.closest("[data-open-chat]");
    const remove = event.target.closest("[data-delete-chat]");
    if (open) {
      $("#coach-history-dialog").close("selected");
      selectCoachConversation(open.dataset.openChat);
    } else if (remove) deleteCoachConversation(remove.dataset.deleteChat);
  });

  els.coachInput?.addEventListener("input", () => {
    coachSession().draft = els.coachInput.value;
    coachSession().updatedAt = new Date().toISOString();
    saveCoachSession();
    syncCoachControls();
  });
  els.coachMessages.addEventListener("change", event => {
    const input = event.target.closest("[data-coach-change]");
    if (!input) return;
    const card = input.closest("[data-coach-draft]");
    const message = coachSession().messages[Number(card.dataset.coachDraft)];
    message.excludedChanges = $$("[data-coach-change]:not(:checked)", card).map(item => item.dataset.coachChange);
    message.reviewRejected = false;
    if (message.proposal.runId) {
      const changeId = input.dataset.coachChange;
      renderCoach();
      $(`[data-coach-draft="${card.dataset.coachDraft}"] [data-coach-change="${CSS.escape(changeId)}"]`)?.focus({ preventScroll: true });
    }
    else $("[data-apply-coach]", card).disabled = !$("[data-coach-change]:checked", card);
    saveCoachSession();
  });
  els.coachMessages.addEventListener("click", event => {
    const jobAction = event.target.closest("[data-coach-job-tailor]");
    if (jobAction && !coachController) {
      const job = coachSession().messages[Number(jobAction.dataset.coachJobTailor)]?.jobContext;
      if (job) {
        openCloneDialog(store.current().id, { browse: true });
        showTailorJobForm({ job });
        $("#clone-form").requestSubmit();
      }
      return;
    }
    const evidence = event.target.closest("[data-coach-job-evidence]");
    if (evidence && findNode(store.current(), evidence.dataset.coachJobEvidence)) {
      selectPreviewNode(evidence.dataset.coachJobEvidence);
      selectedPreviewModule()?.scrollIntoView({ block: "nearest" });
      return;
    }
    const undo = event.target.closest("[data-undo-coach]");
    if (undo) {
      const message = coachSession().messages[Number(undo.dataset.undoCoach)];
      if (coachCanUndoApplied(message)) undoResumeChange();
      return;
    }
    const check = event.target.closest("[data-check-coach]");
    if (check) { checkCoachSelection(Number(check.dataset.checkCoach)); return; }
    const preview = event.target.closest("[data-coach-page-preview]");
    if (preview) { openCoachPagePreview(Number(preview.dataset.coachPagePreview)); return; }
    const version = event.target.closest("[data-coach-version]");
    if (version) {
      const comparison = version.closest(".coach-comparison");
      $$("[data-coach-version]", comparison).forEach(button => button.setAttribute("aria-pressed", String(button === version)));
      $$("[data-coach-wording]", comparison).forEach(text => { text.hidden = text.dataset.coachWording !== version.dataset.coachVersion; });
      return;
    }
    const apply = event.target.closest("[data-apply-coach]");
    if (apply) { applyCoachDraft(Number(apply.dataset.applyCoach)); return; }
    const button = event.target.closest("[data-grade-node]");
    if (!button || !findNode(store.current(), button.dataset.gradeNode)) return;
    selectTab("content");
    const node = findNode(store.current(), button.dataset.gradeNode).node;
    focusField(node.id, node.type === "bullet" ? "text" : node.organization !== undefined ? "organization" : "title");
  });
  els.coachMessages.addEventListener("scroll", () => {
    if (coachResumeId && els.coachMessages.getClientRects().length) coachSession(coachResumeId).scrollTop = els.coachMessages.scrollTop;
  });
  $("#coach-panel-ask").addEventListener("click", (event) => {
    const button = event.target.closest("[data-coach-prompt], [data-coach-tailor]");
    if (!button || button.disabled) return;
    if (button.hasAttribute("data-coach-tailor")) { openCloneDialog(store.current().id, { browse: true, coach: true }); return; }
    els.coachInput.focus({ preventScroll: true }); // the starter itself is gone once the message renders
    void sendCoachMessage({ prompt: button.dataset.coachPrompt });
  });
  els.coachMic.addEventListener("click", () => {
    els.coachVoiceState.hidden = false;
    toggleDictation(els.coachInput, els.coachMic, els.coachVoiceState, "Dictate", "Stop dictation");
  });
  els.coachInput?.addEventListener("keydown", (event) => {
    if (event.key !== "Enter" || event.shiftKey || event.altKey || event.isComposing) return;
    event.preventDefault();
    if (voiceSession?.mode === "live" && voiceSession.phase !== "idle") {
      if (!coachController && voiceSession.sendText(els.coachInput.value.trim())) {
        els.coachInput.value = "";
        els.coachInput.dispatchEvent(new Event("input"));
      }
      return;
    }
    sendCoachMessage();
  });
  resizeCoachInput();
  els.coachSend?.addEventListener("click", () => {
    if (fixAllRun) fixAllRun.stopped = true;
    if (coachController) coachController.abort();
    else sendCoachMessage();
  });
  els.coachRetry?.addEventListener("click", () => coachSession().retryJob ? researchCoachJob(coachSession().retryJob) : sendCoachMessage({ retry: true }));
  $("#coach-page-zoom").addEventListener("click", event => {
    const actual = $("#coach-page-preview").classList.toggle("is-actual-size");
    event.currentTarget.textContent = actual ? "Fit page" : "Actual size";
    if (!actual) $(".coach-page-stage").scrollTo(0, 0);
  });
  $("#coach-page-close").addEventListener("click", () => $("#coach-page-preview").close());
  $("#coach-page-preview").addEventListener("close", () => $("#coach-page-image").removeAttribute("src"));
  $("#coach-page-preview").addEventListener("click", event => {
    const button = event.target.closest("[data-coach-page-version]");
    if (!button) return;
    const preview = coachPagePreviews.get($("#coach-page-preview").dataset.proposalHash);
    if (!preview) return;
    const version = button.dataset.coachPageVersion;
    $("#coach-page-image").src = preview[version];
    $("#coach-page-image").alt = version === "before" ? "Original resume before these changes" : "Resume with the selected proposed changes";
    $$("[data-coach-page-version]").forEach(item => item.setAttribute("aria-pressed", String(item === button)));
  });
  syncCoachPermission();
  const permissionMenu = $("#coach-permission-menu"), permissionTrigger = $("#coach-permission");
  const positionPermissionMenu = () => {
    if (!permissionMenu.matches(":popover-open")) return;
    const rect = permissionTrigger.getBoundingClientRect();
    permissionMenu.style.left = `${clamp(rect.left, 12, Math.max(12, innerWidth - permissionMenu.offsetWidth - 12))}px`;
    permissionMenu.style.top = `${Math.max(12, rect.top - permissionMenu.offsetHeight - 8)}px`;
  };
  permissionMenu.addEventListener("toggle", event => {
    permissionTrigger.setAttribute("aria-expanded", String(event.newState === "open"));
  });
  permissionTrigger.addEventListener("click", event => {
    event.preventDefault();
    if (permissionMenu.matches(":popover-open")) permissionMenu.hidePopover();
    else {
      permissionMenu.showPopover({ source: permissionTrigger });
      positionPermissionMenu();
      $$("[data-coach-permission]", permissionMenu).forEach(button => { button.tabIndex = button.getAttribute("aria-checked") === "true" ? 0 : -1; });
      $('[aria-checked="true"]', permissionMenu).focus({ preventScroll: true });
    }
  });
  window.addEventListener("resize", positionPermissionMenu);
  permissionMenu.addEventListener("keydown", event => {
    const buttons = $$("[data-coach-permission]", permissionMenu);
    const index = buttons.indexOf(document.activeElement);
    if (["ArrowDown", "ArrowUp", "Home", "End"].includes(event.key)) {
      event.preventDefault();
      const next = event.key === "Home" ? 0 : event.key === "End" ? buttons.length - 1 : (index + (event.key === "ArrowDown" ? 1 : -1) + buttons.length) % buttons.length;
      buttons.forEach((button, i) => { button.tabIndex = i === next ? 0 : -1; });
      buttons[next].focus();
    } else if (event.key === "Escape") {
      event.preventDefault(); permissionMenu.hidePopover(); permissionTrigger.focus({ preventScroll: true });
    } else if (event.key === "Tab") {
      permissionMenu.hidePopover(); permissionTrigger.focus({ preventScroll: true });
    }
  });
  permissionMenu.addEventListener("click", event => {
    const option = event.target.closest("[data-coach-permission]");
    if (!option) return;
    if (option.dataset.coachPermission !== coachPermission) {
      updateCoachPermission(option.dataset.coachPermission);
      try { localStorage.setItem(COACH_PERMISSION_KEY, coachPermission); }
      catch { toast("Permission changed for this tab, but could not be saved.", "warn"); }
    }
    permissionMenu.hidePopover(); permissionTrigger.focus({ preventScroll: true });
  });
  $("#coach-fit-margin").addEventListener("click", () => openBulletCoach(els.aiTarget.value, { fillMargin: true }));
  $("#coach-options").addEventListener("keydown", event => {
    if (event.key !== "Escape" || event.target.closest("select")?.matches(":open")) return;
    event.preventDefault();
    event.currentTarget.open = false;
    $("summary", event.currentTarget).focus();
  });
  document.addEventListener("click", event => {
    const options = $("#coach-options");
    if (options.open && !options.contains(event.target)) options.open = false;
  });
  els.intakeNotes?.addEventListener("input", () => {
    cancelIntakeValidation();
    if (proposalBundle?.type === "intake") renderProposals();
    syncBuildControls();
  });
  $("#copilot-advanced").addEventListener("toggle", renderProposals);
  $("#copilot-goal").addEventListener("change", renderProposals);
  $("#copilot-cancel").addEventListener("click", () => {
    proposalController?.abort();
    setStatus(els.aiState, "Rewrite cancelled. Your bullet is unchanged.");
    $("#copilot-advanced > summary").focus();
  });
  $("#bullet-copilot").addEventListener("cancel", event => { event.preventDefault(); closeProposalPanel(); });
  const writeAiDialog = $("#write-ai-dialog");
  writeAiDialog.addEventListener("close", closeWriteAi); // Cancel, Esc and Close stop every rewrite.
  $("#write-ai-close").addEventListener("click", () => writeAiDialog.close());
  $("#write-ai-cancel").addEventListener("click", () => writeAiDialog.close());
  $("#write-ai-apply").addEventListener("click", applyWriteAi);
  $("#write-ai-again").addEventListener("click", () => { if (writeAi) rewriteWithAiAgain(writeAi.rows); });
  $("#write-ai-rows").addEventListener("click", event => {
    const retry = event.target.closest("[data-write-ai-retry]");
    if (retry && writeAi) rewriteWithAiAgain([writeAi.rows[retry.dataset.writeAiRetry]]);
  });
  $("#write-ai-rows").addEventListener("change", event => {
    const use = event.target.closest("[data-write-ai-use]");
    if (use && writeAi) { writeAi.rows[use.dataset.writeAiUse].use = use.checked; syncWriteAi(); }
  });
  $("#copilot-evidence").addEventListener("input", event => {
    els.aiEvidence.value = event.target.value;
    evidenceInputVersion += 1;
    renderProposals();
  });
  $("#copilot-lines").addEventListener("change", event => {
    els.aiFitMode.value = "lines";
    els.aiLineTarget.value = event.target.value;
    if (proposalBundle) renderProposals();
  });
  els.proposalList.addEventListener("input", (event) => {
    if (event.target.matches("[data-rewrite-instruction]")) {
      const option = proposalBundle?.options.find(item => item.id === event.target.dataset.rewriteInstruction);
      if (option) option.followup = event.target.value;
    }
    const textarea = event.target.closest("[data-proposal-text]");
    if (textarea) {
      proposalDraftVersion += 1;
      syncProposalLineFit(textarea.dataset.proposalText, textarea.value);
    }
    if (event.target.matches("[data-intake-change] input[type='checkbox']")) {
      cancelIntakeValidation();
      updateIntakeApplyControls();
    }
  });
  els.proposalList.addEventListener("change", event => {
    if (event.target.matches("[data-rewrite-style]")) {
      const option = proposalBundle?.options?.find(item => item.id === event.target.dataset.rewriteStyle);
      if (option) option.rewriteStyle = event.target.value;
    }
    if (event.target.id === "proposal-version" && proposalBundle?.type === "bullet" && !proposalValidationController && !proposalController) {
      proposalBundle.activeOptionId = event.target.value;
      renderProposals();
    }
  });
  els.proposalList.addEventListener("click", async (event) => {
    const copy = event.target.closest("[data-copy-proposal]");
    if (copy) {
      const field = $(`[data-proposal-text="${selectorValue(copy.dataset.copyProposal)}"]`);
      try { await navigator.clipboard.writeText(field.value); toast("Bullet copied.", "ok"); }
      catch { field.focus(); field.select(); toast("Copy is unavailable here. The bullet is selected for copying.", "warn"); }
      return;
    }
    const edit = event.target.closest("[data-edit-proposal]");
    if (edit) {
      const field = $(`[data-proposal-text="${selectorValue(edit.dataset.editProposal)}"]`);
      field?.focus();
      field?.setSelectionRange(field.value.length, field.value.length);
      return;
    }
    const feedback = event.target.closest("[data-feedback]");
    if (feedback) {
      const option = proposalBundle?.options.find(item => item.id === feedback.dataset.optionId);
      if (option) {
        option.feedback = option.feedback === feedback.dataset.feedback ? "" : feedback.dataset.feedback;
        $$('[data-feedback]', feedback.parentElement).forEach(button => button.setAttribute("aria-pressed", String(button.dataset.feedback === option.feedback)));
        toast("Feedback saved for the next rewrite.", "ok");
      }
      return;
    }
    const refine = event.target.closest("[data-refine-proposal], [data-regenerate]");
    if (refine) { refineProposal(refine.dataset.refineProposal || refine.dataset.regenerate, Boolean(refine.dataset.regenerate)); return; }
    const view = event.target.closest("[data-intake-view]");
    if (view && proposalBundle?.type === "intake") {
      const change = proposalBundle.proposal.changes.find((item) => item.id === view.dataset.intakeView);
      const targetId = change?.targetId || change?.sectionId;
      if (targetId) {
        selectTab("content");
        selectEditorNode(targetId);
        requestAnimationFrame(() => focusField(targetId, change?.field || "title"));
      }
    }
    if (event.target.closest("#intake-apply-selected")) applyIntakeChanges(selectedIntakeChangeIds());
    if (event.target.closest("#intake-apply-all") && proposalBundle?.type === "intake") {
      const eligible = proposalBundle.proposal.changes.filter((change) => change.status === "ready").map((change) => change.id);
      $$(`[data-intake-change] input:not(:disabled)`, els.proposalList).forEach((input) => { input.checked = eligible.includes(input.value); });
      applyIntakeChanges(eligible);
    }
    const accept = event.target.closest("[data-accept-proposal]");
    if (accept) acceptProposal(accept.dataset.acceptProposal, accept.dataset.applyMode);
    const reject = event.target.closest("[data-reject-proposal]");
    if (reject && proposalBundle) {
      proposalValidationController?.abort();
      proposalValidationController = null;
      els.panelProposals.setAttribute("aria-busy", "false");
      proposalBundle.options = proposalBundle.options.filter((option) => option.id !== reject.dataset.rejectProposal);
      if (!proposalBundle.options.length) proposalBundle = null;
      renderProposals();
      setStatus(els.aiState, proposalBundle ? "Proposal rejected. One remains." : "All proposals rejected.", "ok");
      if (!proposalBundle) {
        toast("All proposals rejected.", "ok");
        closeProposalPanel();
      }
    }
  });
  els.micToggle.addEventListener("click", () => toggleDictation(els.aiEvidence, els.micToggle, els.voiceState, "Dictate evidence", "Stop recording"));
  els.intakeMic?.addEventListener("click", () => toggleDictation(els.intakeNotes, els.intakeMic, els.intakeState, "Record notes", "Stop recording"));

  document.addEventListener("keydown", (event) => {
    if (event.key !== "Escape" || event.target.closest("select")?.matches(":open")) return;
    if ($("#bullet-copilot").open) { event.preventDefault(); closeProposalPanel(); return; }
    if (document.querySelector("dialog[open]")) return;
    if (els.toggleHeaderTools.getAttribute("aria-expanded") === "true") {
      event.preventDefault();
      setHeaderToolsOpen(false, { restoreFocus: true });
      return;
    }
    if (!els.downloadMenu.hidden) {
      event.preventDefault();
      setDownloadOpen(false, { restoreFocus: true });
      return;
    }
    if (!els.panelProposals.hidden) {
      event.preventDefault();
      closeProposalPanel();
      return;
    }
    if (!event.target.closest?.("#inspector") || els.inspectorPanels.inert) return;
    event.preventDefault();
    selectWorkspaceMode("preview", { focus: true });
  });
  // The parent sidebar can resize this iframe one frame before its window resize event.
  new ResizeObserver(updatePreviewScale).observe($(".paper-stage"));
  window.addEventListener("resize", () => { workspaceTransition?.skipTransition(); sizeTemplateGallery(); sizeLibraryPreview(); syncResponsiveState(); syncHeaderToolsPosition(); updatePreviewScale(); resizeCoachInput(); scheduleFitCheck(); });
  // A reload or close within the save delay must not lose typing: write synchronously as the page hides.
  const flushSave = () => {
    const flushed = !bulletEditors || bulletEditors.flush();
    if (!store.dirty || store.recovery || store.conflict || docsWorkspace?.active()) return flushed;
    clearTimeout(saveTimer);
    try {
      const token = store.stateToken();
      store.saveNowSync();
      if (token !== store.stateToken()) renderSyncedLibrary();
      storageError = null;
      setStatus(els.saveState, "Saved", "ok");
      renderStorageState();
    } catch (error) { storageFailure(error); }
    return flushed;
  };
  window.addEventListener("beforeunload", event => {
    if (flushSave() && !store.dirty && !store.recovery && !store.conflict && !rejectedDrafts.size && ![...coachThreads.values()].some(archive => archive.persistence.unsaved)) return;
    event.preventDefault();
    event.returnValue = "";
  });
  window.addEventListener("pagehide", flushSave);
  document.addEventListener("visibilitychange", () => { if (document.hidden) flushSave(); });
  window.addEventListener("storage", (event) => {
    if (event.key === COACH_PERMISSION_KEY || event.key === null) updateCoachPermission(loadCoachPermission());
    for (const archive of coachThreads.values()) archive.persistence.observe(event);
    if (event.key === STORAGE_KEY || event.key === null) syncLibraryFromStorage();
  });
  window.addEventListener("focus", () => {
    syncLibraryFromStorage();
    for (const archive of coachThreads.values()) archive.persistence.observe({ key: archive.persistence.key });
  });
  const downloadRecoveryDraft = async () => {
    if (store.data.resumes.some(resume => resume.documentRef) || docsWorkspace.active()) {
      try { downloadBlob(new Blob([JSON.stringify(await docsWorkspace.recoveryBackup())], { type: 'application/json' }), 'resume-document-recovery.json'); }
      catch (error) { docsWorkspace.reportError(error); }
      return;
    }
    const recovery = { ...JSON.parse(store.recoveryDraft()), recoveryInputs: Object.fromEntries(rejectedDrafts), recoveryBullets: bulletEditors?.recoveryDrafts() || {} };
    downloadBlob(new Blob([JSON.stringify(recovery)], { type: "application/json" }), "resume-recovery-copy.json");
  };
  $("#recovery-draft").addEventListener("click", downloadRecoveryDraft);
  $("#reload-library-backup").addEventListener("click", downloadRecoveryDraft);
  $("#recovery-original").addEventListener("click", () => downloadBlob(new Blob([store.recoveryOriginal()], { type: "application/json" }), "resume-original-storage.json"));
  for (const [id, action] of [["recovery-reload", "reloadLatest"], ["recovery-safe-copy", "openRecoveryCopy"], ["recovery-reset", "resetRecovery"], ["recovery-retry", "retryRecovery"]]) {
    $(`#${id}`).addEventListener("click", async () => {
      if (action === "reloadLatest") {
        const dialog = $("#reload-library-dialog");
        dialog.returnValue = "";
        dialog.showModal();
        const confirmed = await new Promise(resolve => dialog.addEventListener("close", () => resolve(dialog.returnValue === "reload"), { once: true }));
        if (!confirmed) return;
      }
      if (action === "resetRecovery" && !confirm("Replace the unreadable library with a fresh library? Download the original first. This cannot be undone.")) return;
      try {
        if (action === "retryRecovery" && !store.recovery) await persistLibrary();
        else { await store[action](); if (action !== "openRecoveryCopy") rejectedDrafts.clear(); refreshActiveResume({ save: false }); }
        storageError = null;
        if (!store.recovery && !store.conflict) setStatus(els.saveState, store.dirty ? "Unsaved changes" : "Saved", store.dirty ? "saving" : "ok");
        renderStorageState();
        if (!rejectedDrafts.size) $("#field-draft-state").hidden = true;
        if (action === "openRecoveryCopy") $("#storage-recovery-message").textContent = "Safe copy open. The original stored data is preserved. Saving remains blocked until you recover the original library or explicitly reset it.";
        els.resumePicker.focus();
      } catch (error) { storageFailure(error); }
    });
  }

}

function collectElements() {
  const ids = [
    "resume-picker", "new-resume", "clone-resume", "delete-resume", "resume-title", "undo", "redo", "save-version", "save-state", "toggle-header-tools", "header-tools-menu", "toggle-download", "download-menu",
    "resume-library-dialog", "resume-library-search", "resume-library-results", "resume-library-grid", "resume-library-panel", "resume-library-new",
    "resume-library-tab-base", "resume-library-tab-tailored", "resume-library-count-base", "resume-library-count-tailored", "resume-library-dropzone", "resume-library-state",
    "download-state", "download-pdf", "download-docx", "backup-json", "restore-json", "restore-file", "review-flags", "editor-sections", "arrange-selection",
    "preview", "preview-scale-toggle", "fit-state", "score-summary", "reanalyze", "issue-list", "target-role", "target-company", "job-text",
    "job-summary", "job-results", "ai-configuration", "ai-target", "ai-fit-mode", "ai-line-target", "ai-character-target", "ai-evidence", "mic-toggle", "generate-proposals", "voice-state",
    "coach-messages", "coach-input", "coach-send", "coach-retry", "coach-mic", "coach-voice-state", "intake-notes", "intake-mic", "build-draft", "intake-state",
    "consistency-summary", "consistency-list", "fix-all-consistency",
    "ai-state", "proposal-list", "save-version-panel", "version-list", "new-dialog", "new-blank", "paste-resume",
    "import-file", "import-upload", "import-state", "clone-dialog", "clone-role", "clone-company", "clone-job-text", "confirm-clone",
    "section-dialog", "section-title", "section-type", "confirm-section", "toast", "workspace-editor", "preview-pane", "inspector",
    "editor-panels", "inspector-panels", "tab-proposals", "panel-proposals", "close-proposals",
    "editor-resizer", "inspector-resizer", "reset-workspace-layout",
    "standardize-resume", "standardize-file", "standardize-dialog", "standardize-dropzone", "standardize-state", "standardize-audit",
    "standardize-source-meta", "standardize-source-download", "standardize-parsed-text", "standardize-readiness", "standardize-summary",
    "standardize-cancel",
  ];
  for (const id of ids) els[id.replace(/-([a-z])/g, (_, letter) => letter.toUpperCase())] = document.getElementById(id);
}

export async function init() {
  collectElements();
  initializeCoachOrb();
  try {
    const signal = AbortSignal.timeout(15000);
    let response;
    // Only this read-only request is retried; saves and provider actions are not.
    for (let attempt = 0; attempt < 2; attempt++) {
      response = await fetch("/api/bootstrap", { headers: { accept: "application/json" }, signal });
      if (attempt || ![502, 503, 504].includes(response.status)) break;
      await response.body?.cancel();
    }
    if (!response.ok) throw new Error("The server did not respond.");
    bootstrap = await response.json();
    const page = bootstrap.template.page;
    document.documentElement.style.setProperty("--paper-width", `${page.widthIn}in`);
    document.documentElement.style.setProperty("--paper-height", `${page.heightIn}in`);
    document.documentElement.style.setProperty("--paper-pad-top", `${page.marginTopIn}in`);
    document.documentElement.style.setProperty("--paper-pad-right", `${page.marginRightIn}in`);
    document.documentElement.style.setProperty("--paper-pad-bottom", `${page.marginBottomIn}in`);
    document.documentElement.style.setProperty("--paper-pad-left", `${page.marginLeftIn}in`);
    // The example library may name no selection, and an example is never the default.
    const seedLibrary = bootstrap.initialLibrary?.resumes?.length ? { ...bootstrap.initialLibrary } : bootstrap.initialLibrary;
    if (seedLibrary?.resumes?.length) {
      seedLibrary.activeResumeId ||= seedLibrary.resumes[0].id;
      if (!seedLibrary.resumes.some(resume => resume.id === seedLibrary.defaultResumeId && !isExample(resume))) delete seedLibrary.defaultResumeId;
    }
    store = new ResumeStore(bootstrap.canonicalResume, bootstrap.blankResume, localStorage, { limits: bootstrap.limits, locks: navigator.locks, seedLibrary });
    docsWorkspace = createDocumentWorkspace({ store, api, download: downloadBlob, notify: toast,
      onProjection: () => { renderHeader(); invalidateDerivedResults(); },
      onFinish: () => { renderAll(); selectTab(lastEditorTool); $("#preview-edit").focus({ preventScroll: true }); },
      onStatus: (message, state) => setStatus(els.saveState, message, state),
    });
    docsWorkspace.discoverDrafts();
    for (const mode of ["ai", "docs"]) $(`#docs-mode-${mode}`).addEventListener("click", async () => {
      setHeaderToolsOpen(false);
      if (mode === "ai" && !docsWorkspace.active()) { selectTab("ai"); $("#coach-input").focus(); return; }
      try { await docsWorkspace.switchMode(mode); $("#preview-edit").focus({ preventScroll: true }); }
      catch (error) { docsWorkspace.reportError(error); }
    });
    document.addEventListener("click", event => {
      if (!docsWorkspace.active()) return;
      if (event.target.closest("#open-version-history, #save-version, #save-version-panel")) {
        event.preventDefault(); event.stopImmediatePropagation(); setHeaderToolsOpen(false); docsWorkspace.showHistory().catch(error => docsWorkspace.reportError(error));
      }
    }, true);
    bindStaticEvents();
    crmWorkspace = mountCrm({
      storage: localStorage,
      escapeHtml,
      getResumes: () => store.data.resumes,
      showResumes: openResumeLibrary,
      openResume: openLibraryResume,
      openTailor: (resumeId, jobId) => {
        const id = store.data.resumes.some(resume => resume.id === resumeId) ? resumeId : store.data.activeResumeId;
        const job = readSavedJobs(localStorage).find(item => item.id === jobId);
        if (!job) { toast("That saved job is no longer available.", "warn"); return; }
        openCloneDialog(id);
        showTailorJobForm({ job });
      },
    });
    installWorkspaceNavigation({ docsWorkspace, crmWorkspace, store, flushFields: () => bulletEditors?.flush({ wait: true }), openResumeLibrary, cancelVoice: () => voiceSession?.cancel(), reportError: error => { docsWorkspace.reportError(error); toast(error.message, "error"); } });
    selectTab("content", { activateWorkspace: false });
    openCoachConversation();
    selectTab("score", { activateWorkspace: false });
    syncResponsiveState();
    bindVoice();
    renderAll({ preserveFocus: false });
    updatePreviewScale();
    renderAnalysis();
    renderJobMatch();
    renderProposals();
    if (!store.recovery && (store.dirty || localStorage.getItem(STORAGE_KEY) === null)) scheduleSave();
    else if (!store.recovery) setStatus(els.saveState, "Saved", "ok");
    renderStorageState();
    renderDesignControls();
    applyResumePresentation();
    document.fonts?.ready.then(() => { syncAiLineTarget(); scheduleFitCheck(); });
    document.fonts?.addEventListener?.("loadingdone", scheduleFitCheck);
    // The library preview and the template gallery re-measure their full lines once a font arrives, as the paper does.
    document.fonts?.addEventListener?.("loadingdone", () => { sizeLibraryPreview(); sizeTemplateGallery(); });
    if (!store.recovery) {
      resumeLibraryTab = libraryKind(store.current());
      renderResumeLibrary();
    }
    if (store.loadError) toast(store.loadError, "warn");
    // Startup opens the modal only after the prepared view is ready to paint.
    return store.recovery ? null : openResumeLibrary;
  } catch (error) {
    throw error;
  }
}
