"""Every rule in embedded.css must be one the browser can file under an id, class, tag or attribute.

A browser tries a rule on an element only when the rule's last compound names something the element
has. A last compound that is only `:is(.a, .b)` names nothing, so the rule is tried on every element
of every style pass: 156 such rules were a fifth of the Resume Builder's style work (2026-12-04).
Write `.a, .b` instead, or, where the arguments differ in weight or have combinators, put a
one-argument `:where()` in front, once per argument: `:where(.a):is(.a, #b), :where(#b):is(.a, #b)`.
"""
import re
import unittest
from pathlib import Path

CSS = Path(__file__).resolve().parent / "embedded.css"
# Rules with nothing to file them under that are meant for every element: resets and the like.
ALLOWED = 12
FILED = re.compile(r"[a-zA-Z#.\[]|:(?:root|focus|focus-visible|link|visited|any-link)\b")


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
    compound = split(selector.strip(), " >+~")[-1]
    # The compound's simple selectors: cut before each "#", ".", "[" and ":" outside parentheses.
    simple = split(re.sub(r"(?<!:)(?=[#.\[:])", "\0", compound), "\0")
    for part in simple:
        if FILED.match(part):
            return True
        one = re.match(r":(?:where|is)\((.*)\)$", part, flags=re.S)
        if one and len(split(one.group(1), ",")) == 1 and filed(one.group(1)):
            return True
    return False


class EmbeddedRulesTest(unittest.TestCase):
    def test_rules_name_something_to_file_them_under(self):
        css = re.sub(r"/\*.*?\*/", "", CSS.read_text(), flags=re.S)
        preludes = [p.strip() for p in re.findall(r"(?:^|[{};])([^{};]+)\{", css)]
        rules = [p for p in preludes if not p.startswith("@") and not p.endswith("%")]  # not keyframes
        loose = [s.strip() for p in rules for s in split(p, ",") if not filed(s)]
        self.assertLessEqual(len(loose), ALLOWED, "tried on every element:\n" + "\n".join(loose))


if __name__ == "__main__":
    unittest.main()
