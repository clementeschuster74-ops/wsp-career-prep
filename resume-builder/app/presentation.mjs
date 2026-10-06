import fields from "./design.json" with { type: "json" };

export const DESIGN_FIELDS = fields;
export function validDesignValue(key, value) {
  const rule = Object.hasOwn(fields, key) && fields[key];
  return Boolean(rule && (rule.color ? typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value) : rule.options ? typeof value === "string" && Object.hasOwn(rule.options, value)
    : typeof value === "number" && Number.isFinite(value) && value >= rule.min && value <= rule.max && (!rule.binary || Number.isInteger(value))));
}
export function validFormatting(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    && Object.entries(value).every(([key, item]) => validDesignValue(key, item));
}
export function resolveDesign(template, presentation = {}) {
  const roles = structuredClone(template.typography.roles);
  const spacing = { ...template.spacing };
  const page = { ...template.page };
  const preset = template.presets?.[presentation.preset] || {};
  for (const [key, value] of Object.entries(preset.roles || {})) Object.assign(roles[key], value);
  Object.assign(spacing, preset.spacing || {});
  const raw = presentation.format || {};
  const format = Object.fromEntries(Object.entries(fields).map(([key, rule]) => [key, rule.default]));
  Object.assign(format, { accentColor: { ink: "#303030", "primary-blue": "#0B8ECC", "program-blue": "#203766", "corporate-slate": "#22384E", orange: "#FF501A" }[presentation.accent] || "#303030", nameSize: roles.name.sizePt, sectionGap: spacing.sectionBeforePt, entryGap: spacing.entryBeforePt, contactGap: spacing.contactBeforePt }, preset.format || {}, raw);
  for (const [name, role] of Object.entries(roles)) {
    role.font = format.font;
    if (name !== "name") {
      const sizeKey = name === "contact" ? "contactSize" : name === "sectionHeading" ? "sectionSize" : "fontSize";
      role.sizePt = format[sizeKey];
      if (Object.hasOwn(raw, "lineHeight") || Object.hasOwn(raw, sizeKey) || Object.hasOwn(preset.format || {}, "lineHeight") || Object.hasOwn(preset.format || {}, sizeKey)) role.lineHeightPt = role.sizePt * format.lineHeight;
    }
  }
  roles.name.sizePt = format.nameSize;
  roles.name.lineHeightPt = format.nameSize;
  const overrides = { ...preset.format, ...raw };
  for (const [key, style] of Object.entries({ roleBold: "bold", roleItalic: "italic", roleUnderline: "underline", roleStrike: "strike" })) {
    format[key] = Object.hasOwn(overrides, key) ? overrides[key] : Number(format.roleStyle === style);
    roles.role[style] = Boolean(format[key]);
  }
  if (format.paper === "a4") Object.assign(page, { widthIn: 210 / 25.4, heightIn: 297 / 25.4 });
  Object.assign(page, { marginLeftIn: format.marginX, marginRightIn: format.marginX, marginTopIn: format.marginY, marginBottomIn: format.marginY });
  Object.assign(spacing, { sectionBeforePt: format.sectionGap, sectionAfterPt: format.sectionAfter, entryBeforePt: format.entryGap, contactBeforePt: format.contactGap, roleToBulletsPt: format.roleGap, bulletToBulletPt: format.bulletGap, detailGapPt: format.detailGap, bulletInsetPt: format.bulletIndent, subBulletInsetPt: format.subBulletIndent });
  if (format.bulletStyle === "none") spacing.bulletInsetPt = 0;
  format.headerAlign = format.headerAlign === "auto" ? presentation.preset === "wsp" ? "left" : "center" : format.headerAlign;
  return { roles, spacing, page, format };
}
export function bulletMarker(style, level, index = 0) {
  if (style === "number") return `${index + 1}.`;
  if (style === "none") return "";
  if (level === 1) return "o";
  return { square: "▪", disc: "•", circle: "○", dash: "–" }[style] || "▪";
}
export const contactDelimiter = style => ({ bar: " | ", dot: " • ", dash: " – ", diamond: " ◇ ", floral: " ❖ ", none: "   " })[style] || " | ";
const months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
export function displayDate(text, style) {
  if (!style || style === "original") return text;
  const formatted = (month, year, original) => month < 1 || month > 12 ? original
    : ({ numeric: `${String(month).padStart(2, "0")}/${year}`, dotted: `${String(month).padStart(2, "0")}.${year}`,
      shortYear: `${months[month - 1].slice(0, 3)} ’${year.slice(-2)}`, slash: `${months[month - 1].slice(0, 3)}/${year}`,
      year, short: `${months[month - 1].slice(0, 3)} ${year}` })[style] || `${months[month - 1]} ${year}`;
  return text.replace(/\b([A-Za-z]+)\.?\s+(\d{4})\b/g, (match, month, year) => {
    const index = months.findIndex(item => item.toLowerCase() === month.toLowerCase() || item.slice(0, 3).toLowerCase() === month.toLowerCase());
    return formatted(index + 1, year, match);
  }).replace(/(?<![\d/-])(\d{1,2})\/(\d{4})(?![\d/-])/g, (match, month, year) => formatted(Number(month), year, match))
    .replace(/(?<![\d/-])(\d{4})-(\d{2})(?![\d/-])/g, (match, year, month) => formatted(Number(month), year, match));
}

export function displayEntryDate(entry, format, today = new Date()) {
  const text = entry.type === "education" && format.educationCurrentDate === "on"
    ? (entry.date || "").replace(/\bPresent\b/gi, `${format.dateStyle === "original" ? months[today.getMonth()].slice(0, 3) : months[today.getMonth()]} ${today.getFullYear()}`) : entry.date || "";
  return displayDate(text, format.dateStyle);
}

// Group the displayed entries without changing the saved chronology or IDs.
export function experienceGroups(entries) {
  const groups = [], byOrganization = new Map();
  for (const entry of entries.filter(item => !item.hidden)) {
    const key = entry.type === "experience" ? entry.organization.trim().toLowerCase() : "";
    let group = key && byOrganization.get(key);
    if (!group) { group = []; groups.push(group); if (key) byOrganization.set(key, group); }
    group.push(entry);
  }
  return groups;
}
