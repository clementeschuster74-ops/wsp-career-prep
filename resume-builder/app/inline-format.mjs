// Ranges use Unicode code points, not UTF-16 units. Plain text remains authoritative.
const marks = ["bold", "italic", "underline", "strike"];
const alignments = new Set(["left", "center", "right", "justify"]);
const escape = value => String(value).replace(/[&<>"']/g, char => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[char]));

export function safeInlineHref(value) {
  if (typeof value !== "string" || value.length > 2048 || /[\s\u0000-\u001f\u007f]/u.test(value)) return false;
  if (/^https?:\/\//i.test(value)) {
    try { return Boolean(new URL(value).hostname); } catch { return false; }
  }
  return /^mailto:[^@?]+@[^@?]+(?:\?[^\s]*)?$/i.test(value);
}

export function normalizeBulletFormatting(text, formatting) {
  if (!formatting || typeof formatting !== "object" || Array.isArray(formatting)
    || formatting.text !== text || typeof text !== "string" || text.length > 10_000
    || Object.keys(formatting).some(key => !["text", "runs", "align"].includes(key))
    || !Array.isArray(formatting.runs) || formatting.runs.length > 1000
    || !alignments.has(formatting.align ?? "left")) return null;
  const length = Array.from(text).length, runs = [];
  let previousEnd = 0;
  for (const run of formatting.runs) {
    if (!run || typeof run !== "object" || Array.isArray(run)
      || Object.keys(run).some(key => !["start", "end", ...marks, "href"].includes(key))
      || !Number.isInteger(run.start) || !Number.isInteger(run.end)
      || run.start < previousEnd || run.start < 0 || run.end <= run.start || run.end > length
      || marks.some(mark => run[mark] !== undefined && typeof run[mark] !== "boolean")
      || (run.href !== undefined && !safeInlineHref(run.href))) return null;
    const value = { start: run.start, end: run.end };
    for (const mark of marks) if (run[mark]) value[mark] = true;
    if (run.href) value.href = run.href;
    if (Object.keys(value).length > 2) runs.push(value);
    previousEnd = run.end;
  }
  return { text, runs, align: formatting.align ?? "left" };
}

export function renderInlineFormat(node) {
  const text = String(node?.text ?? "");
  const formatting = normalizeBulletFormatting(text, node?.formatting);
  if (!formatting) return escape(text);
  const characters = Array.from(text);
  let result = "", offset = 0;
  for (const run of formatting.runs) {
    result += escape(characters.slice(offset, run.start).join(""));
    let content = escape(characters.slice(run.start, run.end).join(""));
    for (const [mark, tag] of [["bold", "strong"], ["italic", "em"], ["underline", "u"], ["strike", "s"]]) {
      if (run[mark]) content = `<${tag}>${content}</${tag}>`;
    }
    if (run.href) content = `<a href="${escape(run.href)}" target="_blank" rel="noopener noreferrer">${content}</a>`;
    result += content;
    offset = run.end;
  }
  return result + escape(characters.slice(offset).join(""));
}
