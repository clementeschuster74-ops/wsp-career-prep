// Compare like-for-like blocks. Inline emphasis and first-item spacing are intentional.
export function presentationConsistencyFindings(root) {
  const type = { fontFamily: "font", fontSize: "type size", lineHeight: "line height", letterSpacing: "letter spacing" };
  const margins = { marginLeft: "left margin", marginRight: "right margin", paddingLeft: "left inset", paddingRight: "right inset" };
  const groups = [
    ["section headings", ".resume-section-title .preview-field", type],
    ["organizations", '[data-field="organization"]', type],
    ["role lines", '.resume-role [data-field="role"]', type],
    ["dates", '.date-field', type],
    ["locations", '[data-field="location"]', type],
    ["main bullets", '.resume-bullet:not(.sub-bullet) .bullet-text:not(.is-empty,.is-line-guide)', { ...type, textAlign: "alignment" }],
    ["sub-bullets", '.sub-bullet .bullet-text:not(.is-empty,.is-line-guide)', { ...type, textAlign: "alignment" }],
    ["sections", '.resume-section', { ...margins, marginTop: "section spacing" }],
    ["entries after another entry", '.resume-entry + .resume-entry', { ...margins, marginTop: "entry spacing" }],
    ["main bullets", '.resume-bullet:not(.sub-bullet)', { ...margins, gridTemplateColumns: "bullet indentation" }],
    ["sub-bullets", '.resume-bullet.sub-bullet', { ...margins, gridTemplateColumns: "bullet indentation" }],
    ["consecutive bullets", '.resume-bullet + .resume-bullet', { marginTop: "bullet spacing" }],
  ];
  const findings = new Map();
  for (const [role, selector, properties] of groups) {
    const entries = [...root.querySelectorAll(selector)].map(element => ({ element, style: getComputedStyle(element) }));
    if (entries.length < 2) continue;
    for (const [property, label] of Object.entries(properties)) {
      const values = entries.map(({ style }) => property === "gridTemplateColumns" ? style[property].split(" ")[0] : style[property]);
      const counts = new Map();
      for (const value of values) counts.set(value, (counts.get(value) || 0) + 1);
      if (counts.size < 2) continue;
      const preferred = [...counts].sort((a, b) => b[1] - a[1])[0][0];
      entries.forEach(({ element }, index) => {
        if (values[index] === preferred) return;
        const field = element.matches("[data-node-id]") ? element : element.querySelector("[data-node-id]");
        if (!field) return;
        const { nodeId, field: fieldName } = field.dataset;
        const id = `presentation:${nodeId}:${fieldName}`;
        if (!findings.has(id)) findings.set(id, { id, rule: "presentation", nodeId, field: fieldName,
          safeToAutoFix: false, differences: [], message: "Review this difference; it may be intentional." });
        findings.get(id).differences.push(`${label}: ${values[index]} (other ${role}: ${preferred})`);
      });
    }
  }
  return [...findings.values()];
}
