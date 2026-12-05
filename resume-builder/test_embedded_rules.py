"""Every rule in embedded.css must be one the browser can file under an id, class, tag or attribute.

A browser tries a rule on an element only when the rule's last compound names something the element
has. A last compound that is only `:is(.a, .b)` names nothing, so the rule is tried on every element
of every style pass: 156 such rules were a fifth of the Resume Builder's style work (2026-12-04).
Write `.a, .b` instead, or, where the arguments differ in weight or have combinators, put a
one-argument `:where()` in front, once per argument: `:where(.a):is(.a, #b), :where(#b):is(.a, #b)`.

And no rule may end in a bare tag after a `:has()` on an ancestor. The packaged app's own
`body:has(#resume-library-dialog[open]) ...` rule makes the body such an ancestor, so on every change
anywhere in the page the browser restyles whatever the last compounds of all such rules name:
`label:has(:checked) span` meant every span, some 150 elements on each of a dozen style passes as
the Resume Builder starts and on every key typed (2026-12-05). Put the `:has()` on the element
styled (`p:not(:has(~ * #x))`), use a sibling (`:checked + span`), or end in a class or id.
"""
import re
import unittest
from pathlib import Path

CSS = Path(__file__).resolve().parent / "embedded.css"
# Rules with nothing to file them under that are meant for whatever is there.
ALLOWED = {
    "#docs-workspace .v2-context-menu__section:has([data-sd-context-menu-item='comment']) + *",
    "::selection",
    ":root .section-editor-row > .editor-disclosure > .editor-disclosure-content > :not(.entries)",
    ":root :is(.entry-editor, .detail-editor) > .editor-disclosure > .editor-disclosure-content > :not(.bullet-list, .detail-list)",
    "#crm-workspace *",
    "#crm-workspace *::before",
    "#crm-workspace *::after",
    ".copilot-dialog .proposal-list > *",
    ".copilot-dialog .proposal:not([hidden]) > *",
    ".copilot-ask :disabled",
    ":root .copilot-dialog .proposal-panel > *",
    ":root #fit-review > *",
}
# Tags the packaged app's own rules already name after a `:has()`: one more rule adds no element.
RESTYLED_ANYWAY = {"summary", "strong"}
FILED = re.compile(r"[a-zA-Z#.\[]|:(?:root|focus|focus-visible|link|visited|any-link)(?![\w-])")


def split(text, separators):
    """`text` cut at the separators that are outside parentheses and brackets."""
    parts, depth, start = [], 0, 0
    for i, char in enumerate(text):
        if char in "([":
            depth += 1
        elif char in ")]":
            depth -= 1
        elif depth == 0 and char in separators:
            parts.append(text[start:i])
            start = i + 1
    return parts + [text[start:]]


def filed(selector):
    """Whether the selector's last compound names an id, class, tag or attribute."""
    compound = split(selector, " >+~")[-1]
    # The compound's simple selectors: cut before each "#", ".", "[" and ":" outside parentheses.
    simple = split(re.sub(r"(?<!:)(?=[#.\[:])", "\0", compound), "\0")
    for part in simple:
        if FILED.match(part):
            return True
        one = re.match(r":(?:where|is)\((.*)\)$", part, flags=re.S)
        if one and len(split(one.group(1), ",")) == 1 and filed(one.group(1).strip()):
            return True
    return False


def bare_tag_after_has(selector):
    """The tag a selector ends in, when that is all its last compound names and a `:has()` sits on an ancestor.

    Not looked for inside `:is()`, `:where()` or `:not()` (`:is(label:has(:checked) span)`): the adapter has none.
    """
    *before, last = split(selector, " >+~")
    sibling = selector[: len(selector) - len(last)].rstrip().endswith(("+", "~"))  # Only its siblings are restyled.
    if sibling or not any(":has(" in compound for compound in before):
        return None
    named = re.sub(r"\(.*\)", "", last, flags=re.S)  # Without what its pseudo-classes hold.
    tag = re.match(r"[a-zA-Z][\w-]*|\*", named)
    return tag.group() if tag and not re.search(r"[#.\[]", named) else None


def selectors():
    css = re.sub(r"\s+", " ", re.sub(r"/\*.*?\*/", "", CSS.read_text(), flags=re.S))
    preludes = [p.strip() for p in re.findall(r"(?:^|[{};])([^{};]+)\{", css)]
    rules = [p for p in preludes if not p.startswith("@") and not p.endswith("%")]  # not keyframes
    return {s.strip() for p in rules for s in split(p, ",")}


class EmbeddedRulesTest(unittest.TestCase):
    def test_rules_name_something_to_file_them_under(self):
        loose = {s for s in selectors() if not filed(s)}
        self.assertEqual(loose - ALLOWED, set(), "tried on every element")

    def test_no_rule_ends_in_a_bare_tag_after_has_on_an_ancestor(self):
        wide = {s: tag for s in selectors() if (tag := bare_tag_after_has(s)) and tag not in RESTYLED_ANYWAY}
        self.assertEqual(wide, {}, "restyles every such tag in the page on every change")

    def test_reads_a_bare_tag_after_has(self):
        for selector in ("label:has(:checked) span", ".a:not(:has(#b)) > p", "x:has(y) z:hover", ".a:has(.b) *"):
            self.assertTrue(bare_tag_after_has(selector), selector)
        for selector in ("label > :checked + span", "p:not(:has(~ * #b))", ".a:has(.b) .c", ".a:has(.b) img.c",
                         ".a:has(.b) + *", "a:has(b)", ".a:has(.b) :where(.c):is(.c, #d)", ".a:has(.b) #c"):
            self.assertIsNone(bare_tag_after_has(selector), selector)

    def test_reads_a_last_compound(self):
        for selector in ("a:hover", ".a:is(.b, .c)", ":where(.a):is(.a, #b)", ":is(.a > b)::after", "[data-x]", ":root"):
            self.assertTrue(filed(selector), selector)
        for selector in (":is(.a, .b)", ".a :is(.b, .c):focus-within", "x > :not(.a)", "*", ":where(.a, .b)"):
            self.assertFalse(filed(selector), selector)


if __name__ == "__main__":
    unittest.main()
