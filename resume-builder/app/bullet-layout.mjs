const PX_TO_PT = 72 / 96;
const finite = value => typeof value === "number" && Number.isFinite(value);
const rounded = value => Math.round(value * 10_000) / 10_000;

function unavailable(extra = {}) {
  return {
    lines: 0,
    availableWidthPt: 0,
    lastLineAdvancePt: 0,
    lastLineGapPt: 0,
    rightEdgeGapPt: 0,
    horizontalOverflow: false,
    forcedWordBreak: false,
    measurable: false,
    stretched: false,
    ...extra,
  };
}

function fontWeight(value) {
  if (value === "normal") return 400;
  if (value === "bold") return 700;
  return Number.parseInt(value, 10) || 400;
}

function descriptorWeight(value) {
  const numbers = String(value).match(/\d+/g)?.map(Number) || [];
  return numbers.length === 2 ? numbers : [numbers[0] || fontWeight(value), numbers[0] || fontWeight(value)];
}

function exactFontLoaded(node, text) {
  const document = node.ownerDocument;
  const styles = getComputedStyle(node);
  const family = styles.fontFamily.split(",", 1)[0].trim().replace(/^['"]|['"]$/g, "");
  const query = `${styles.fontStyle} ${styles.fontWeight} ${styles.fontSize} "${family.replaceAll('"', '\\"')}"`;
  if (document.fonts?.status !== "loaded" || !document.fonts.check(query, text || "M")) return false;
  if (!family.startsWith("Resume ")) return false;
  const weight = fontWeight(styles.fontWeight);
  return [...document.fonts].some(face => {
    const faceFamily = face.family.trim().replace(/^['"]|['"]$/g, "");
    const [minimum, maximum] = descriptorWeight(face.weight);
    return faceFamily === family && face.status === "loaded"
      && (face.style === "normal" ? styles.fontStyle === "normal" : face.style === styles.fontStyle)
      && minimum <= weight && weight <= maximum;
  });
}

function textNodes(element) {
  const nodes = [];
  const document = element.ownerDocument;
  const walker = document.createTreeWalker(element, document.defaultView.NodeFilter.SHOW_TEXT, {
    acceptNode(node) {
      const parent = node.parentElement;
      const excluded = parent?.closest("[aria-hidden='true'],[data-layout-exclude],script,style");
      if (!node.data || !parent || (excluded && element.contains(excluded))) {
        return document.defaultView.NodeFilter.FILTER_REJECT;
      }
      return getComputedStyle(parent).display === "none"
        ? document.defaultView.NodeFilter.FILTER_REJECT
        : document.defaultView.NodeFilter.FILTER_ACCEPT;
    },
  });
  while (walker.nextNode()) nodes.push(walker.currentNode);
  return nodes;
}

function fragments(element, scaleX, scaleY, requireExactFont = true) {
  const document = element.ownerDocument;
  const root = element.getBoundingClientRect();
  const segmenter = new Intl.Segmenter(undefined, { granularity: "grapheme" });
  const result = [];
  let logicalOffset = 0;
  for (const node of textNodes(element)) {
    if (requireExactFont && !exactFontLoaded(node.parentElement, node.data)) return null;
    for (const segment of segmenter.segment(node.data)) {
      if (/^\s+$/u.test(segment.segment)) continue;
      const range = document.createRange();
      range.setStart(node, segment.index);
      range.setEnd(node, segment.index + segment.segment.length);
      const rects = [...range.getClientRects()].filter(rect => rect.width > .001 && rect.height > .001);
      if (rects.length) {
        const rect = rects[0];
        result.push({
          text: segment.segment,
          start: logicalOffset + segment.index,
          end: logicalOffset + segment.index + segment.segment.length,
          left: (rect.left - root.left) / scaleX,
          right: (rect.right - root.left) / scaleX,
          top: (rect.top - root.top) / scaleY,
          bottom: (rect.bottom - root.top) / scaleY,
        });
      }
    }
    logicalOffset += node.data.length;
  }
  return result;
}

function groupLines(rects, lineHeight) {
  const lines = [];
  for (const rect of rects.sort((left, right) => left.top - right.top || left.left - right.left)) {
    let line = lines.find(candidate => {
      // Glyph ink boxes can overlap adjacent lines with tight document leading.
      return Math.abs((candidate.top + candidate.bottom - rect.top - rect.bottom) / 2) <= lineHeight * .4;
    });
    if (!line) {
      line = { top: rect.top, bottom: rect.bottom, left: rect.left, right: rect.right, rects: [] };
      lines.push(line);
    }
    line.top = Math.min(line.top, rect.top);
    line.bottom = Math.max(line.bottom, rect.bottom);
    line.left = Math.min(line.left, rect.left);
    line.right = Math.max(line.right, rect.right);
    line.rects.push(rect);
    rect.line = line;
  }
  return lines.sort((left, right) => left.top - right.top);
}

function forcedBreak(rects, lines, text) {
  const byPosition = [...rects].sort((left, right) => left.start - right.start);
  const word = /[\p{L}\p{M}\p{N}]/u;
  for (let index = 1; index < byPosition.length; index += 1) {
    const left = byPosition[index - 1], right = byPosition[index];
    if (lines.indexOf(left.line) === lines.indexOf(right.line)) continue;
    const boundary = text.slice(left.end, right.start);
    if (!/[\s\-–—/]/u.test(boundary) && word.test(left.text.at(-1)) && word.test(right.text[0])) return true;
  }
  return false;
}

/** Visible line targets for navigation; never used to certify export fit. */
export function renderedTextLines(element) {
  if (!element?.isConnected) return [];
  const root = element.getBoundingClientRect();
  const scale = root.width / element.offsetWidth;
  if (!finite(scale) || scale <= 0) return [];
  const styles = getComputedStyle(element);
  const lineHeight = parseFloat(styles.lineHeight) || parseFloat(styles.fontSize);
  const words = [...new Intl.Segmenter(undefined, { granularity: "word" }).segment(element.textContent)].filter(word => word.isWordLike);
  return groupLines(fragments(element, scale, scale, false), lineHeight).map(line => {
    const start = Math.min(...line.rects.map(rect => rect.start));
    const end = Math.max(...line.rects.map(rect => rect.end));
    // Glyph boxes spill beyond tight leading; select the disjoint CSS line row.
    const top = root.top + Math.round(line.top / lineHeight) * lineHeight * scale;
    return { start, end, text: element.textContent.slice(start, end), left: root.left,
      top, width: root.width, height: lineHeight * scale,
      words: words.filter(word => word.index < end && word.index + word.segment.length > start).flatMap(word => {
        const letters = line.rects.filter(rect => rect.start >= word.index && rect.end <= word.index + word.segment.length);
        if (!letters.length) return [];
        const left = Math.min(...letters.map(rect => rect.left)), right = Math.max(...letters.map(rect => rect.right));
        const start = Math.min(...letters.map(rect => rect.start)), end = Math.max(...letters.map(rect => rect.end));
        return { start, end, text: element.textContent.slice(start, end), left: root.left + left * scale,
          top, width: (right - left) * scale, height: lineHeight * scale };
      }),
    };
  });
}

// A justified bullet whose natural last line ends within the policy's stretchGapPt is drawn flush: this attribute
// gives it text-align-last: justify (styles.css). Only markFullLine sets it, from the natural layout.
const FULL_LINE = "data-full-line";

function measure(textElement, { flush = false } = {}) {
  const text = textElement.textContent || "";
  const styles = getComputedStyle(textElement);
  const root = textElement.getBoundingClientRect();
  const scaleX = root.width / Math.max(1, parseFloat(styles.width) + (styles.boxSizing === "border-box" ? 0 : parseFloat(styles.paddingLeft) + parseFloat(styles.paddingRight)));
  const scaleY = scaleX;
  const paddingLeft = Number.parseFloat(styles.paddingLeft) || 0;
  const paddingRight = Number.parseFloat(styles.paddingRight) || 0;
  const contentLeft = textElement.clientLeft + paddingLeft;
  const availableWidth = root.width / scaleX - paddingLeft - paddingRight - 2 * textElement.clientLeft;
  const contentRight = contentLeft + availableWidth;
  const lineHeight = Number.parseFloat(styles.lineHeight) || Number.parseFloat(styles.fontSize) || 16;
  const spacingCheat = value => value !== "normal" && Math.abs(Number.parseFloat(value) || 0) > .001;
  const unsupported = !text.trim() || text !== text.trim() || textElement.classList.contains("is-line-guide")
    || !finite(scaleX) || !finite(scaleY) || scaleX <= 0 || scaleY <= 0 || availableWidth <= 0
    || spacingCheat(styles.letterSpacing) || spacingCheat(styles.wordSpacing)
    || Math.abs(Number.parseFloat(styles.textIndent) || 0) > .001
    || (styles.textAlignLast === "justify" && !flush) || ["ellipsis"].includes(styles.textOverflow)
    || textElement.querySelector("br") || /[\r\n\t]/u.test(text);
  if (unsupported) return unavailable({ forcedWordBreak: Boolean(textElement.querySelector("br") || /[\r\n]/u.test(text)) });

  const rects = fragments(textElement, scaleX, scaleY);
  if (!rects?.length) return unavailable();
  const lines = groupLines(rects, lineHeight);
  const last = lines.at(-1);
  const advance = last.right - last.left;
  const naturalGap = availableWidth - advance;
  const physicalGap = contentRight - last.right;
  const horizontalOverflow = textElement.scrollWidth > textElement.clientWidth + .01
    || lines.some(line => line.left < contentLeft - .01 || line.right > contentRight + .01);
  const lastText = text.slice(Math.min(...last.rects.map(rect => rect.start)), Math.max(...last.rects.map(rect => rect.end)));
  return {
    lines: lines.length,
    availableWidthPt: rounded(availableWidth * PX_TO_PT),
    lastLineAdvancePt: rounded(advance * PX_TO_PT),
    lastLineGapPt: rounded(naturalGap * PX_TO_PT),
    rightEdgeGapPt: rounded(physicalGap * PX_TO_PT),
    horizontalOverflow,
    forcedWordBreak: forcedBreak(rects, lines, text),
    measurable: true,
    stretched: false,
    lastLineWords: lastText.trim().split(/\s+/u).length,
  };
}

function natural(textElement) {
  const marked = textElement.hasAttribute(FULL_LINE);
  if (marked) textElement.removeAttribute(FULL_LINE);
  try {
    return measure(textElement);
  } finally {
    if (marked) textElement.setAttribute(FULL_LINE, "");
  }
}

function withoutWords({ lastLineWords, ...layout }) {
  return layout;
}

/** Measure text-only bullet geometry in CSS pixels normalized to physical points. The gap and advance are always the
 * natural last line's (the full-line mark removed while measuring); a marked bullet adds stretched: true and the
 * right edge as drawn. */
export function measureBulletLayout(textElement) {
  if (!textElement || !(textElement instanceof textElement.ownerDocument.defaultView.Element) || !textElement.isConnected) return unavailable();
  return reported(textElement, natural(textElement));
}

// The layout as reported: the natural one, plus the drawn right edge when the bullet is marked.
function reported(textElement, layout) {
  if (!layout.measurable || !textElement.hasAttribute(FULL_LINE)) return withoutWords(layout);
  const drawn = measure(textElement, { flush: true });
  if (!drawn.measurable || drawn.lines !== layout.lines) return unavailable();
  return withoutWords({ ...layout, rightEdgeGapPt: drawn.rightEdgeGapPt, horizontalOverflow: layout.horizontalOverflow || drawn.horizontalOverflow, stretched: true });
}

/** The full-line rule for one rendered bullet: measure its natural layout, then mark it so CSS draws the last line
 * flush when the bullet is justified, the natural gap is from minGapPt to stretchGapPt, the last line has more than
 * one word, and nothing overflows or breaks a word. Returns the layout as measureBulletLayout reports it. */
export function markFullLine(textElement, policy) {
  if (!textElement?.isConnected) return unavailable();
  textElement.removeAttribute(FULL_LINE);
  const layout = measure(textElement); // the one natural measure of this pass
  const flush = layout.measurable && !layout.horizontalOverflow && !layout.forcedWordBreak && layout.lastLineWords > 1
    && getComputedStyle(textElement).textAlign === "justify"
    && [policy?.minGapPt, policy?.stretchGapPt].every(finite)
    && layout.lastLineGapPt >= policy.minGapPt && layout.lastLineGapPt <= policy.stretchGapPt;
  textElement.toggleAttribute(FULL_LINE, flush);
  return reported(textElement, layout);
}

/** Advisory gate. The server independently remeasures using its own policy. A bullet drawn flush passes with a natural
 * gap up to stretchGapPt and its last glyph on the margin. */
export function marginFits(layout, targetLines, policy) {
  const epsilon = policy?.epsilonPt;
  if (!layout?.measurable || layout.horizontalOverflow || layout.forcedWordBreak
    || !Number.isInteger(targetLines) || targetLines < 1 || layout.lines !== targetLines
    || ![layout.availableWidthPt, layout.lastLineAdvancePt, layout.lastLineGapPt, layout.rightEdgeGapPt,
      policy?.minGapPt, policy?.maxGapPt, epsilon].every(finite)
    || policy.minGapPt < 0 || policy.maxGapPt < policy.minGapPt || epsilon < 0
    || layout.availableWidthPt <= 0 || layout.lastLineAdvancePt < 0
    || Math.abs(layout.availableWidthPt - layout.lastLineAdvancePt - layout.lastLineGapPt) > epsilon) return false;
  if (layout.stretched === true) {
    return finite(policy.stretchGapPt) && layout.lastLineGapPt >= policy.minGapPt - epsilon
      && layout.lastLineGapPt <= policy.stretchGapPt + epsilon && Math.abs(layout.rightEdgeGapPt) <= epsilon;
  }
  return layout.lastLineGapPt >= policy.minGapPt - epsilon
    && layout.lastLineGapPt <= policy.maxGapPt + epsilon
    && layout.rightEdgeGapPt >= 0
    && layout.rightEdgeGapPt <= policy.maxGapPt + epsilon;
}
