import { readBulletEditor } from './bullet-editor.mjs';
import { safeInlineHref } from './inline-format.mjs';

// The paper edits canonical fields; it never becomes an independently saved HTML document.
export function bindPageEditor(paper, toolbar, { enabled, save, replaceBullet, removeBullet, mergeBullet, addBullet, canAdd, bulletLevel, indent, undo, setSelection }) {
  let input = null, range = null, scope = null, composing = false;
  const selection = () => paper.ownerDocument.getSelection();
  const active = () => enabled() && input?.isConnected && input.closest('#preview') === paper && scope === paper.dataset.resumeId;
  const capture = () => {
    const selected = selection();
    const anchor = selected?.anchorNode;
    const field = (anchor?.nodeType === 1 ? anchor : anchor?.parentElement)?.closest('.preview-field');
    if (!enabled() || !field || !paper.contains(field)) return;
    if (!field.contains(selected.focusNode)) { input=null; range=null; sync(); return; }
    input = field; scope = paper.dataset.resumeId;
    range = selected.getRangeAt(0).cloneRange();
    sync();
  };
  const sync = () => {
    const bullet = active() && input.matches('.bullet-text');
    for (const button of toolbar.querySelectorAll('[data-page-command]')) {
      button.disabled = composing || (button.dataset.pageCommand === "add" ? !active() || !canAdd(input) : !bullet);
      if (bullet && button.dataset.pageCommand === 'indent') button.disabled ||= bulletLevel(input) >= 1;
      if (bullet && button.dataset.pageCommand === 'outdent') button.disabled ||= bulletLevel(input) <= 0;
      if (bullet && button.dataset.pageCommand === 'link') button.disabled ||= range?.collapsed && !selectedLink();
      if (button.hasAttribute('aria-pressed')) button.setAttribute('aria-pressed', String(bullet && document.queryCommandState(button.dataset.pageCommand)));
    }
    const align = toolbar.querySelector('[data-page-align]');
    align.disabled = !bullet || composing;
    if (bullet) align.value = input.style.textAlign || 'left';
  };
  const restore = () => {
    if (!active() || composing) return false;
    const savedRange = range;
    input.focus({preventScroll:true});
    range = savedRange;
    if (!range || !input.contains(range.commonAncestorContainer)) return false;
    selection().removeAllRanges(); selection().addRange(range);
    return true;
  };
  const selectedLink = () => {
    const node = range?.commonAncestorContainer;
    const link = (node?.nodeType === 1 ? node : node?.parentElement)?.closest('a');
    return link && input?.contains(link) ? link : null;
  };
  const linkDialog = document.querySelector('#page-link-dialog');
  const linkUrl = document.querySelector('#page-link-url');
  const openLink = () => {
    if (!active() || !input.matches('.bullet-text') || !restore()) return;
    const link = selectedLink();
    if (link) { range.selectNodeContents(link); selection().removeAllRanges(); selection().addRange(range); }
    if (range.collapsed) return;
    linkUrl.value = link?.getAttribute('href') || '';
    linkUrl.setCustomValidity('');
    document.querySelector('#page-link-remove').disabled = !link;
    linkDialog.showModal();
  };
  const applyLink = href => {
    linkDialog.close();
    if (!restore()) return;
    document.execCommand(href ? 'createLink' : 'unlink', false, href || undefined);
    save({ target: input }); capture();
  };
  document.querySelector('#page-link-form').addEventListener('submit', event => {
    event.preventDefault();
    const href = linkUrl.value.trim();
    if (!safeInlineHref(href)) { linkUrl.setCustomValidity('Enter a valid http://, https:// or mailto: address.'); linkUrl.reportValidity(); return; }
    applyLink(href);
  });
  linkUrl.addEventListener('input', () => linkUrl.setCustomValidity(''));
  document.querySelector('#page-link-remove').addEventListener('click', () => applyLink(null));
  for (const button of linkDialog.querySelectorAll('[data-page-link-cancel]')) button.addEventListener('click', () => linkDialog.close());
  linkDialog.addEventListener('close', () => restore());
  const bookmark = () => {
    if (!active() || !range || !input.contains(range.commonAncestorContainer)) return null;
    const prefix = range.cloneRange();
    prefix.selectNodeContents(input); prefix.setEnd(range.startContainer, range.startOffset);
    const start = prefix.toString().length;
    return { nodeId: input.dataset.nodeId, field: input.dataset.field, scope, start,
      end: start + range.toString().length, focused: document.activeElement === input };
  };
  const restoreBookmark = saved => {
    if (!saved || !enabled() || saved.scope !== paper.dataset.resumeId) return;
    input = [...paper.querySelectorAll('.preview-field')].find(field => field.dataset.nodeId === saved.nodeId && field.dataset.field === saved.field);
    if (!input) return;
    scope = saved.scope;
    // Rebind the saved range to new nodes without stealing focus from a toolbar control.
    range = setSelection(input, saved.start, saved.end, false);
    if (saved.focused) restore();
    sync();
  };
  const readRange = fragment => {
    const wrapper = document.createElement('span');
    wrapper.style.textAlign = input.style.textAlign;
    wrapper.append(fragment);
    return readBulletEditor(wrapper);
  };
  const pieces = () => {
    if (!restore()) return null;
    const before = range.cloneRange(), after = range.cloneRange();
    before.selectNodeContents(input); before.setEnd(range.startContainer, range.startOffset);
    after.selectNodeContents(input); after.setStart(range.endContainer, range.endOffset);
    return [readRange(before.cloneContents()), readRange(after.cloneContents())];
  };
  document.addEventListener('selectionchange', capture);
  paper.addEventListener('focusin', capture);
  paper.addEventListener('compositionstart', () => { composing = true; sync(); });
  paper.addEventListener('compositionend', () => { composing = false; capture(); });
  toolbar.addEventListener('pointerdown', event => {
    capture();
    if (event.target.closest('button[data-page-command]')) event.preventDefault();
  });
  toolbar.addEventListener('click', event => {
    const button = event.target.closest('[data-page-command]');
    if (!button || button.disabled || !restore()) return;
    const command = button.dataset.pageCommand;
    if (command === 'link') { openLink(); return; }
    if (command === 'indent' || command === 'outdent') { indent(input, command === 'indent' ? 1 : 0); return; }
    if (command === 'delete') { removeBullet(input); return; }
    if (command === 'add') {
      if (!input.matches('.bullet-text')) { addBullet(input); return; }
      const value = readBulletEditor(input);
      replaceBullet(input, [value, {text:'',formatting:null}]); return;
    }
    document.execCommand('styleWithCSS', false, false);
    document.execCommand(command, false);
    if (command === 'removeFormat') document.execCommand('unlink', false);
    save({target:input}); capture();
  });
  toolbar.querySelector('[data-page-align]').addEventListener('change', event => {
    const value = event.target.value;
    if (!restore()) return;
    input.style.textAlign = value;
    input.dataset.bulletAlign = value;
    save({target:input}); capture();
  });
  paper.addEventListener('keydown', event => {
    const field = event.target.closest('.preview-field');
    if (!enabled() || !field || composing || event.isComposing) return;
    capture();
    const modifier = event.metaKey || event.ctrlKey;
    if (modifier && event.key.toLowerCase() === 'k' && field.matches('.bullet-text')) {
      event.preventDefault(); event.stopImmediatePropagation(); openLink(); return;
    }
    if (modifier && ['z','y'].includes(event.key.toLowerCase())) {
      event.preventDefault(); event.stopImmediatePropagation();
      undo(event.key.toLowerCase() === 'y' || event.shiftKey, field); return;
    }
    if (modifier && ['b','i','u'].includes(event.key.toLowerCase()) && !field.matches('.bullet-text')) {
      event.preventDefault(); return; // Headings and metadata retain their template typography.
    }
    if (!modifier && !event.altKey) editStructure(event, event.key);
  }, true);
  function editStructure(event, key) {
    const field = event.target.closest('.bullet-text');
    if (!enabled() || !field || composing || event.isComposing) return;
    capture();
    if (key === 'Enter') {
      event.preventDefault(); event.stopImmediatePropagation();
      const split = pieces(); if (split) replaceBullet(field, split);
    } else if (['Backspace','Delete'].includes(key) && range?.collapsed) {
      // Let the browser handle ordinary deletion without resetting its caret or typing marks.
      const edge = range.cloneRange();
      edge.selectNodeContents(field);
      if (key === 'Backspace') edge.setEnd(range.startContainer, range.startOffset);
      else edge.setStart(range.endContainer, range.endOffset);
      if (!field.textContent.trim() || !edge.toString()) {
        event.preventDefault(); event.stopImmediatePropagation();
        if (!field.textContent.trim()) removeBullet(field);
        else mergeBullet(field, key === 'Backspace' ? -1 : 1);
      }
    }
  }
  // Mobile keyboards may send beforeinput without a keyboard event.
  paper.addEventListener('beforeinput', event => {
    const key = {insertParagraph:'Enter',insertLineBreak:'Enter',deleteContentBackward:'Backspace',deleteContentForward:'Delete'}[event.inputType];
    if (key) editStructure(event, key);
  }, true);
  // Native rich paste is never allowed to insert foreign layout or executable markup.
  paper.addEventListener('paste', event => {
    if (!enabled() || !event.target.closest('.preview-field')) return;
    capture();
    const text = event.clipboardData.getData('text/plain');
    if (!input?.matches('.bullet-text') || !/[\r\n]/.test(text)) return;
    event.preventDefault(); event.stopImmediatePropagation();
    const split = pieces(); if (!split) return;
    const lines = text.replace(/\r\n?/g,'\n').split('\n').filter(line => line.trim());
    if (!lines.length) return; // Only blank lines: nothing to paste.
    const join = (prefix, value, suffix) => {
      const span = document.createElement('span');
      span.style.textAlign = input.style.textAlign;
      span.append(prefix, document.createTextNode(value), suffix);
      return readBulletEditor(span);
    };
    const before = range.cloneRange(), after = range.cloneRange();
    before.selectNodeContents(input); before.setEnd(range.startContainer, range.startOffset);
    after.selectNodeContents(input); after.setStart(range.endContainer, range.endOffset);
    const patches = lines.map((line,index)=>join(index===0?before.cloneContents():document.createDocumentFragment(),line,index===lines.length-1?after.cloneContents():document.createDocumentFragment()));
    replaceBullet(input, patches, lines.at(-1).length);
  }, true);
  return { sync, bookmark, restoreBookmark, reset() { input=null; range=null; scope=null; if (linkDialog.open) linkDialog.close(); sync(); } };
}
