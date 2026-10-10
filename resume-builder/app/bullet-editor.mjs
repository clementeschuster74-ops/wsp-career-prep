import { normalizeBulletFormatting, renderInlineFormat, safeInlineHref } from "./inline-format.mjs";

const drafts = new Map();
const escape = value => String(value).replace(/[&<>"']/g, char => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[char]));
const marks = ["bold", "italic", "underline", "strike"];
const alignments = ["left", "center", "right", "justify"];

function content(node) {
  const text = String(node.text ?? ""), format = normalizeBulletFormatting(text, node.formatting);
  return { text, formatting: format };
}

const isGuide = text => /^[_`]{3,}$/.test(String(text || "").replace(/\s/g, ""));
const rewriteLabel = text => !text.trim() || isGuide(text) ? "Draft a bullet with AI" : "Rewrite with AI";
const icon = paths => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths}</svg>`;
const alignmentPaths = { left: "M4 5h16M4 10h10M4 15h16M4 20h10", center: "M4 5h16M7 10h10M4 15h16M7 20h10", right: "M4 5h16M10 10h10M4 15h16M10 20h10", justify: "M4 5h16M4 10h16M4 15h16M4 20h16" };

const alignmentCycle = ["default", ...alignments];
const alignmentName = value => value === "default" ? "Follow document" : value[0].toUpperCase() + value.slice(1);
const alignmentLabel = value => `Alignment: ${alignmentName(value)}. Next: ${alignmentName(alignmentCycle[(alignmentCycle.indexOf(value) + 1) % alignmentCycle.length])}`;
const alignmentIcon = value => icon(`<path d="${value === "default" ? "M6 3h9l3 3v15H6V3Zm9 0v4h3M9 11h6M9 15h6" : alignmentPaths[value]}"/>`);

export function renderBulletEditor(node, { scope = "", defaultAlign = "left", ai = true } = {}) {
  if (!alignments.includes(defaultAlign)) defaultAlign = "left";
  const key = JSON.stringify([scope, node.id]);
  const canonical = content(node), source = JSON.stringify(canonical);
  let draft = drafts.get(key);
  if (!draft || !draft.dirty) drafts.set(key, draft = { source, value: canonical, dirty: false });
  const id = escape(node.id), align = draft.value.formatting?.align || "default";
  return `<div class="bullet-rich-editor" data-bullet-editor="${id}" data-bullet-scope="${escape(scope)}" data-bullet-source="${escape(draft.source)}" data-bullet-draft="${escape(key)}" data-bullet-default-align="${defaultAlign}">
    <div class="bullet-editor-toolbar" role="group" aria-label="Bullet formatting">
      <div class="bullet-format-controls">
      ${[["bold", "Bold", "<b>B</b>"], ["italic", "Italic", "<i>I</i>"], ["underline", "Underline", "<u>U</u>"], ["strikeThrough", "Strikethrough", "<s>S</s>"]].map(([action, label, glyph]) => `<button type="button" class="quiet icon-button" data-bullet-action="${action}" aria-label="${label}" title="${label}" aria-pressed="false">${glyph}</button>`).join("")}
      <button type="button" class="quiet icon-button" data-bullet-action="link" aria-label="Add or edit link" title="Add or edit link"><img class="figma-icon" src="assets/figma/bullet-link.svg" width="18" height="18" alt="" aria-hidden="true" /></button>
      <button type="button" class="quiet icon-button" data-bullet-action="align" aria-label="${alignmentLabel(align)}" title="${alignmentLabel(align)}">${align === "default" ? '<img class="figma-icon" src="assets/figma/bullet-alignment.svg" width="18" height="18" alt="" aria-hidden="true" />' : alignmentIcon(align)}</button>
      <button type="button" class="quiet icon-button" data-bullet-action="clear" aria-label="Clear formatting" title="Clear formatting"><img class="figma-icon" src="assets/figma/bullet-clear.svg" width="18" height="18" alt="" aria-hidden="true" /></button>
      </div>
      ${ai ? `<button type="button" class="quiet icon-button bullet-rewrite" data-bullet-action="improve" aria-label="${rewriteLabel(draft.value.text)}" title="${rewriteLabel(draft.value.text)}"><span class="workspace-coach-icon" aria-hidden="true"></span></button>` : ""}
    </div>
    <div class="bullet-editor-link" role="group" aria-label="Edit link" hidden>
      <label><span>Link address</span><input type="url" data-bullet-link placeholder="https://example.com" autocomplete="off" aria-label="Link address" /></label>
      <button type="button" class="secondary compact" data-bullet-action="apply-link">Apply link</button>
      <button type="button" class="quiet compact" data-bullet-action="remove-link">Remove link</button>
      <button type="button" class="quiet compact" data-bullet-action="cancel-link">Cancel link</button>
    </div>
    <div class="bullet-editor-input" id="bullet-text-${id}" data-bullet-id="${id}" data-bullet-align="${align}"${isGuide(draft.value.text) ? ' data-bullet-placeholder="true"' : ""} contenteditable="true" role="textbox" aria-multiline="true" aria-label="Bullet text" aria-describedby="bullet-help-${id}" data-placeholder="Describe what you did and the result." spellcheck="true" style="text-align:${align === "default" ? defaultAlign : align}">${isGuide(draft.value.text) ? "" : renderInlineFormat(draft.value)}</div>
    <div class="bullet-editor-actions"${draft.error || draft.dirty ? "" : " hidden"}>
      <p class="bullet-editor-status" role="status" id="bullet-help-${id}">${draft.error ? escape(`Not saved. ${draft.error}`) : draft.dirty ? "Not saved. Continue editing to retry." : ""}</p>
      <button type="button" class="quiet compact" data-bullet-action="recover"${draft.recoverable ? "" : " hidden"}>Use current text</button>
    </div>
  </div>`;
}

// Serialize only supported inline marks. Browser editing markup never enters the resume model.
export function readBulletEditor(input) {
  const characters = [], styles = [];
  const append = (text, style) => { for (const character of text.replace(/\u00a0/g, " ").replace(/[\r\n]/g, " ")) { characters.push(character); styles.push(style); } };
  const walk = (node, inherited = {}) => {
    if (node.nodeType === 3) return append(node.nodeValue || "", inherited);
    if (node.nodeType !== 1 || /^(SCRIPT|STYLE|IFRAME|OBJECT|SVG|IMG|TEMPLATE)$/.test(node.tagName)) return;
    if (node.tagName === "BR") return append(" ", inherited);
    const style = { ...inherited }, css = node.style;
    if (/^(B|STRONG)$/.test(node.tagName)) style.bold = true;
    if (/^(I|EM)$/.test(node.tagName)) style.italic = true;
    if (node.tagName === "U") style.underline = true;
    if (/^(S|STRIKE|DEL)$/.test(node.tagName)) style.strike = true;
    if (css.fontWeight) style.bold = /^(bold|bolder|[6-9]00)$/.test(css.fontWeight);
    if (css.fontStyle) style.italic = /^(italic|oblique)$/.test(css.fontStyle);
    if (css.textDecorationLine || css.textDecoration) {
      const decoration = css.textDecorationLine || css.textDecoration;
      style.underline = decoration.includes("underline"); style.strike = decoration.includes("line-through");
    }
    if (node.tagName === "A") {
      delete style.href;
      if (safeInlineHref(node.getAttribute("href"))) style.href = node.getAttribute("href");
    }
    const block = /^(DIV|P|LI|H[1-6])$/.test(node.tagName);
    if (block && characters.length && characters.at(-1) !== " ") append(" ", {});
    for (const child of node.childNodes) walk(child, style);
    if (block && node.nextSibling && characters.at(-1) !== " ") append(" ", {});
  };
  for (const child of input.childNodes) walk(child);
  const text = characters.join(""), runs = [];
  for (let start = 0; start < styles.length;) {
    const style = {};
    for (const mark of marks) if (styles[start][mark]) style[mark] = true;
    if (styles[start].href) style.href = styles[start].href;
    const signature = JSON.stringify(style);
    let end = start + 1;
    while (end < styles.length) {
      const next = {};
      for (const mark of marks) if (styles[end][mark]) next[mark] = true;
      if (styles[end].href) next.href = styles[end].href;
      if (JSON.stringify(next) !== signature) break;
      end++;
    }
    if (Object.keys(style).length) runs.push({ start, end, ...style });
    start = end;
  }
  const align = alignments.includes(input.style.textAlign) ? input.style.textAlign : "left";
  const explicitAlignment = alignments.includes(input.dataset.bulletAlign);
  const formatting = runs.length || explicitAlignment || (!input.dataset.bulletAlign && align !== "left") ? normalizeBulletFormatting(text, { text, runs, align }) : null;
  if ((runs.length && !formatting)) throw new Error("This bullet is too long or has too much formatting. Shorten it before saving.");
  return { text, formatting };
}

export function bindBulletEditors(root, { getNode, getScope, save, split, beginEdit = () => {}, endEdit = () => {}, improve, notify = () => {} }) {
  const doc = root.ownerDocument || root, ranges = new WeakMap(), composing = new WeakSet(), controller = new AbortController();
  let applyingCommand = false;
  const on = (target, type, listener, options = {}) => target.addEventListener(type, listener, { ...options, signal: controller.signal });
  const inputFor = editor => editor.querySelector(".bullet-editor-input");
  const inScope = editor => !getScope || String(getScope()) === editor.dataset.bulletScope;
  const nodeFor = editor => inScope(editor) ? getNode(inputFor(editor).dataset.bulletId, editor.dataset.bulletScope) : null;
  const status = (editor, message, invalid = false) => {
    editor.querySelector(".bullet-editor-status").textContent = message;
    editor.querySelector(".bullet-editor-actions").hidden = !invalid;
    inputFor(editor).setAttribute("aria-invalid", String(invalid));
  };
  const report = (editor, error) => {
    const message = error.message || "The bullet could not be saved. Keep this editor open and try again.";
    const draft = drafts.get(editor.dataset.bulletDraft), node = nodeFor(editor), input = inputFor(editor);
    let pending = Boolean(draft?.dirty);
    if (!input.dataset.bulletPlaceholder || input.dataset.bulletTouched) {
      try { pending ||= JSON.stringify(readBulletEditor(input)) !== editor.dataset.bulletSource; } catch { pending = true; }
    }
    status(editor, pending ? `Not saved. ${message}` : message, true);
    const recoverable = Boolean(node && editor.dataset.bulletSource !== JSON.stringify(content(node)));
    editor.querySelector('[data-bullet-action="recover"]').hidden = !recoverable;
    if (draft?.error !== message) notify(message, "error");
    if (draft) { draft.error = message; draft.recoverable = recoverable; }
    return false;
  };
  const remember = editor => {
    const input = inputFor(editor), node = nodeFor(editor), key = editor.dataset.bulletDraft;
    const draft = drafts.get(key) || { source: editor.dataset.bulletSource };
    draft.source = editor.dataset.bulletSource;
    const value = readBulletEditor(input);
    // Empty line guides remain canonical until the user types; focus alone must not erase them.
    if (!input.dataset.bulletTouched) {
      const previous = draft.value || JSON.parse(editor.dataset.bulletSource);
      value.text = previous.text;
      if ((previous.formatting?.align || "default") === input.dataset.bulletAlign) value.formatting = previous.formatting;
      else if (value.formatting) value.formatting = normalizeBulletFormatting(value.text, { ...value.formatting, text: value.text, runs: previous.formatting?.runs || [] });
    }
    draft.value = value; draft.dirty = draft.persistFailed || JSON.stringify(value) !== draft.source;
    drafts.set(key, draft);
    const rewrite = editor.querySelector('[data-bullet-action="improve"]');
    rewrite.title = rewriteLabel(value.text);
    rewrite.setAttribute("aria-label", rewrite.title);
    if (!node) throw new Error("This bullet is no longer active. Return to its resume to continue editing.");
    return draft;
  };
  const capture = editor => {
    const selection = doc.getSelection(), input = inputFor(editor);
    if (selection?.rangeCount && input.contains(selection.anchorNode) && input.contains(selection.focusNode)) ranges.set(editor, selection.getRangeAt(0).cloneRange());
  };
  const restore = editor => {
    const input = inputFor(editor), selection = doc.getSelection();
    input.focus({ preventScroll: true });
    let range = ranges.get(editor);
    if (!range || !input.contains(range.commonAncestorContainer)) { range = doc.createRange(); range.selectNodeContents(input); range.collapse(false); }
    selection.removeAllRanges(); selection.addRange(range);
  };
  const pressed = editor => {
    for (const action of ["bold", "italic", "underline", "strikeThrough"]) editor.querySelector(`[data-bullet-action="${action}"]`).setAttribute("aria-pressed", String(doc.queryCommandState(action)));
  };
  const commit = editor => {
    if (composing.has(editor)) return false;
    const node = nodeFor(editor);
    if (!node) throw new Error("This bullet is no longer active. Return to its resume to continue editing.");
    const draft = remember(editor);
    if (draft.dirty && draft.source !== JSON.stringify(content(node))) throw new Error("This bullet changed elsewhere. Copy your text or use the current version.");
    if (!draft.dirty) {
      if (draft.error) { delete draft.error; delete draft.recoverable; status(editor, "Saved"); editor.querySelector('[data-bullet-action="recover"]').hidden = true; }
      return true;
    }
    const id = inputFor(editor).dataset.bulletId, scope = editor.dataset.bulletScope;
    beginEdit(id, scope);
    const value = draft.value;
    const failed = error => {
      if (JSON.stringify(content(nodeFor(editor) || {})) === JSON.stringify(value)) {
        draft.source = JSON.stringify(value); editor.dataset.bulletSource = draft.source;
      }
      draft.persistFailed = true; draft.dirty = true;
      if (editor.isConnected) report(editor, error);
    };
    let completion;
    try { completion = save(id, value, scope); }
    catch (error) { failed(error); throw error; }
    draft.source = JSON.stringify(value); editor.dataset.bulletSource = draft.source;
    draft.dirty = false; draft.persistFailed = false; delete draft.error; delete draft.recoverable;
    const saved = () => {
      if (draft.pending !== completion) return;
      delete draft.pending;
      if (editor.isConnected && !draft.dirty && !draft.persistFailed) { status(editor, "Saved"); editor.querySelector('[data-bullet-action="recover"]').hidden = true; }
    };
    if (completion?.then) {
      draft.pending = completion;
      status(editor, "Saving…");
      completion.then(saved, error => { if (draft.pending === completion) { delete draft.pending; failed(error); } });
    } else saved();
    return true;
  };
  const finish = (editor, wait = false) => {
    if (!inScope(editor)) return false;
    try {
      if (!commit(editor)) return false;
      endEdit(inputFor(editor).dataset.bulletId, editor.dataset.bulletScope);
      const draft = drafts.get(editor.dataset.bulletDraft);
      if (!wait || !draft?.pending) return !draft?.pending;
      const pending = draft.pending, source = draft.source;
      return pending.then(() => editor.isConnected && inScope(editor) && !composing.has(editor)
        && drafts.get(editor.dataset.bulletDraft) === draft && !draft.dirty && !draft.persistFailed
        && !draft.pending && draft.source === source && JSON.stringify(content(nodeFor(editor) || {})) === source,
      () => false);
    } catch (error) { return report(editor, error); }
  };
  const command = (editor, action, value = null) => {
    // Fast typing outruns selectionchange: a live caret in this editor wins over the cached range.
    const input = inputFor(editor), selection = doc.getSelection();
    if (doc.activeElement !== input || !selection?.rangeCount || !input.contains(selection.anchorNode)) restore(editor);
    applyingCommand = true;
    try {
      doc.execCommand("styleWithCSS", false, false);
      if (action === "clear") { doc.execCommand("removeFormat", false); doc.execCommand("unlink", false); }
      else doc.execCommand(action, false, value);
    } finally { applyingCommand = false; }
    inputFor(editor).dataset.bulletTouched = "true";
    commit(editor); capture(editor); pressed(editor);
  };
  // Enter and multi-line paste split the bullet at the caret into new bullets, as on the paper.
  const splitBullet = (editor, lines, caret) => {
    const input = inputFor(editor), selection = doc.getSelection();
    if (!selection?.rangeCount || !input.contains(selection.anchorNode)) restore(editor);
    input.dataset.bulletTouched = "true";
    if (!commit(editor)) return;
    const range = doc.getSelection().getRangeAt(0);
    const part = before => {
      const piece = doc.createRange();
      piece.selectNodeContents(input);
      if (before) piece.setEnd(range.startContainer, range.startOffset); else piece.setStart(range.endContainer, range.endOffset);
      return piece.cloneContents();
    };
    const contents = lines.map((line, index) => {
      const span = doc.createElement("span");
      span.style.textAlign = input.style.textAlign;
      span.dataset.bulletAlign = input.dataset.bulletAlign;
      span.append(index ? "" : part(true), line, index === lines.length - 1 ? part(false) : "");
      return readBulletEditor(span);
    });
    split(input.dataset.bulletId, contents, editor.dataset.bulletScope, caret);
  };
  const syncAlignment = editor => {
    const button = editor.querySelector('[data-bullet-action="align"]');
    const value = inputFor(editor).dataset.bulletAlign;
    button.title = alignmentLabel(value);
    button.setAttribute("aria-label", button.title);
    button.innerHTML = value === "default" ? '<img class="figma-icon" src="assets/figma/bullet-alignment.svg" width="18" height="18" alt="" aria-hidden="true" />' : alignmentIcon(value);
  };
  on(doc, "selectionchange", () => {
    const editor = doc.getSelection()?.anchorNode?.parentElement?.closest(".bullet-rich-editor");
    if (editor && root.contains(editor)) { capture(editor); pressed(editor); }
  });
  on(root, "pointerdown", event => {
    const button = event.target.closest("button[data-bullet-action]"), editor = button?.closest(".bullet-rich-editor");
    if (editor) { capture(editor); event.preventDefault(); }
  });
  on(root, "compositionstart", event => {
    const editor = event.target.closest(".bullet-editor-input")?.closest(".bullet-rich-editor");
    if (editor) composing.add(editor);
  });
  on(root, "compositionend", event => {
    const editor = event.target.closest(".bullet-editor-input")?.closest(".bullet-rich-editor");
    if (!editor) return;
    composing.delete(editor); inputFor(editor).dataset.bulletTouched = "true";
    try { commit(editor); if (!editor.contains(doc.activeElement)) finish(editor); } catch (error) { report(editor, error); }
  });
  on(root, "input", event => {
    const editor = event.target.closest(".bullet-editor-input")?.closest(".bullet-rich-editor");
    if (!editor || applyingCommand) return;
    inputFor(editor).dataset.bulletTouched = "true";
    try {
      remember(editor);
      if (event.isComposing || composing.has(editor)) status(editor, "Editing…");
      else commit(editor);
    } catch (error) { report(editor, error); }
  });
  on(root, "focusout", event => {
    const editor = event.target.closest(".bullet-rich-editor");
    if (!editor || editor.contains(event.relatedTarget)) return;
    if (event.relatedTarget) finish(editor);
    else queueMicrotask(() => { if (editor.isConnected && !editor.contains(doc.activeElement)) finish(editor); });
  });
  on(root, "click", async event => {
    const button = event.target.closest("button[data-bullet-action]"), editor = button?.closest(".bullet-rich-editor");
    if (!editor) return;
    event.preventDefault(); event.stopPropagation();
    const action = button.dataset.bulletAction, input = inputFor(editor), link = editor.querySelector(".bullet-editor-link");
    try {
      if (action === "recover") {
        const node = nodeFor(editor);
        if (!node || !doc.defaultView.confirm("Replace this unsaved draft with the current resume text?")) return;
        const value = content(node), source = JSON.stringify(value);
        drafts.set(editor.dataset.bulletDraft, { source, value, dirty: false }); editor.dataset.bulletSource = source;
        input.innerHTML = isGuide(value.text) ? "" : renderInlineFormat(value);
        if (isGuide(value.text)) input.dataset.bulletPlaceholder = "true"; else delete input.dataset.bulletPlaceholder;
        delete input.dataset.bulletTouched; input.dataset.bulletAlign = value.formatting?.align || "default";
        input.style.textAlign = value.formatting?.align || editor.dataset.bulletDefaultAlign;
        syncAlignment(editor);
        link.hidden = true; button.hidden = true; ranges.delete(editor); status(editor, "Current text restored");
        const rewrite = editor.querySelector('[data-bullet-action="improve"]');
        rewrite.title = rewriteLabel(value.text); rewrite.setAttribute("aria-label", rewrite.title);
        restore(editor); pressed(editor); return;
      }
      if (action === "improve") { if (await finish(editor, true)) await improve(input.dataset.bulletId); return; }
      if (action === "align") {
        if (composing.has(editor)) return;
        const value = alignmentCycle[(alignmentCycle.indexOf(input.dataset.bulletAlign) + 1) % alignmentCycle.length];
        input.dataset.bulletAlign = value;
        input.style.textAlign = value === "default" ? editor.dataset.bulletDefaultAlign : value;
        syncAlignment(editor);
        button.focus({ preventScroll: true });
        commit(editor);
        notify(`Alignment: ${alignmentName(value)}`, "info");
        return;
      }
      if (action === "link") {
        restore(editor);
        const range = doc.getSelection().getRangeAt(0), anchor = range.startContainer.parentElement?.closest("a");
        if (range.collapsed && !anchor) return notify("Select the words you want to link first.", "info");
        if (range.collapsed && anchor) { range.selectNodeContents(anchor); ranges.set(editor, range.cloneRange()); }
        link.hidden = false; const address = link.querySelector("input"); address.value = anchor?.getAttribute("href") || ""; address.focus(); return;
      }
      if (action === "apply-link") {
        const href = link.querySelector("input").value.trim();
        if (!safeInlineHref(href)) return notify("Enter a full https://, http:// or mailto: address.", "error");
        command(editor, "createLink", href); link.hidden = true; return;
      }
      if (action === "remove-link") { command(editor, "unlink"); link.hidden = true; return; }
      if (action === "cancel-link") { link.hidden = true; restore(editor); return; }
      command(editor, action);
    } catch (error) { report(editor, error); }
  });
  on(root, "keydown", event => {
    const editor = event.target.closest(".bullet-rich-editor");
    if (!editor || event.isComposing || composing.has(editor)) return;
    try {
      if (event.key === "Escape") {
        event.preventDefault(); event.stopPropagation();
        if (!editor.querySelector(".bullet-editor-link").hidden) { editor.querySelector(".bullet-editor-link").hidden = true; restore(editor); }
        else if (finish(editor)) editor.closest("details")?.querySelector(":scope > summary")?.focus();
      } else if (event.key === "Enter" && (event.ctrlKey || event.metaKey)) {
        event.preventDefault(); event.stopPropagation(); finish(editor);
      } else if (event.key === "Enter" && event.target.matches(".bullet-editor-input")) {
        event.preventDefault(); splitBullet(editor, ["", ""], 0);
      } else if (event.key === "Enter" && event.target.matches("[data-bullet-link]")) {
        event.preventDefault(); editor.querySelector('[data-bullet-action="apply-link"]').click();
      }
    } catch (error) { report(editor, error); }
  });
  for (const type of ["paste", "drop"]) on(root, type, event => {
    const input = event.target.closest(".bullet-editor-input");
    if (!input) return;
    event.preventDefault(); event.stopPropagation();
    const text = (event.clipboardData || event.dataTransfer)?.getData("text/plain") || "";
    // Blank lines (and the trailing newline Word and Docs add) never become empty bullets.
    const editor = input.closest(".bullet-rich-editor"), lines = text.replace(/\r\n?/g, "\n").split("\n").filter(line => line.trim());
    try {
      if (type === "paste" && lines.length > 1) splitBullet(editor, lines, lines.at(-1).length);
      else { capture(editor); command(editor, "insertText", lines.join(" ")); }
    } catch (error) { report(editor, error); }
  });
  const cleanup = () => controller.abort();
  cleanup.syncNode = node => {
    for (const editor of root.querySelectorAll(".bullet-rich-editor")) {
      if (inputFor(editor).dataset.bulletId !== node.id || editor.contains(doc.activeElement) || drafts.get(editor.dataset.bulletDraft)?.dirty) continue;
      editor.outerHTML = renderBulletEditor(node, { scope: editor.dataset.bulletScope, defaultAlign: editor.dataset.bulletDefaultAlign, ai: !!editor.querySelector(".bullet-rewrite") });
    }
  };
  cleanup.recoveryDrafts = () => Object.fromEntries([...drafts].filter(([, draft]) => draft.dirty || draft.persistFailed || draft.error).map(([key, draft]) => [key, { value: draft.value, error: draft.error }]));
  cleanup.flush = ({ wait = false } = {}) => {
    const results = [...root.querySelectorAll(".bullet-rich-editor")].map(editor => finish(editor, wait));
    return results.some(result => result?.then) ? Promise.all(results).then(values => values.every(Boolean)) : results.every(Boolean);
  };
  return cleanup;
}
