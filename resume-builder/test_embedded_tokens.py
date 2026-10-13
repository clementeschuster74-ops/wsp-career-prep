"""The Resume Builder iframe's color tokens in embedded.css must mirror src/index.css (The Twin Token Rule)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COLOR = re.compile(r"(--color-[\w-]+)\s*:\s*([^;]+?)\s*;")
HEX = re.compile(r"#[0-9a-fA-F]{3,8}")
LIGHT, DARK = ":root", ':root[data-wsp-theme="dark"]'


def blocks(css, selector):
    """The --color-* declarations of each block whose selector is exactly `selector`, in order."""
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    return [
        dict((name, value.lower()) for name, value in COLOR.findall(match.group(2)))
        for match in re.finditer(r"(?:^|(?<=[;}]))\s*([^{};]+?)\s*\{([^{}]*)\}", css)
        if match.group(1).strip().replace("'", '"') == selector  # Prettier may single-quote attributes
    ]


def app_tokens(css, selector):
    return {name: value for block in blocks(css, selector) for name, value in block.items() if HEX.fullmatch(value)}


def mirror_tokens(css, selector):
    """The token block is the first block for its selector; later ones map upstream names onto it."""
    found = blocks(css, selector)
    return found[0] if found else {}


class EmbeddedTokenParityTest(unittest.TestCase):
    def setUp(self):
        self.app = (ROOT / "src/index.css").read_text()
        self.mirror = {selector: mirror_tokens((ROOT / "resume-builder/embedded.css").read_text(), selector) for selector in (LIGHT, DARK)}

    def test_tokens_are_hex_literals(self):
        for selector, mirror in self.mirror.items():
            self.assertTrue(mirror, f"no tokens in {selector}")
            for name, value in mirror.items():
                self.assertRegex(value, f"^{HEX.pattern}$", f"{selector} {name}")

    def test_both_themes_declare_the_same_tokens(self):
        self.assertEqual(set(self.mirror[LIGHT]), set(self.mirror[DARK]))

    def test_tokens_match_the_app(self):
        for app_selector, selector in (("@theme", LIGHT), (".dark", DARK)):
            source = app_tokens(self.app, app_selector)
            for name, value in self.mirror[selector].items():
                self.assertEqual(source.get(name), value, f"{selector} {name}")

    def test_later_blocks_do_not_override_the_tokens(self):
        css = (ROOT / "resume-builder/embedded.css").read_text()
        for selector, mirror in self.mirror.items():
            for block in blocks(css, selector)[1:]:
                self.assertFalse(set(block) & set(mirror), f"{selector} redeclares {set(block) & set(mirror)}")

    def test_every_block_closes(self):
        # One missing "}" silently nests every later rule (all of Networking) in the block before it.
        css = re.sub(r"/\*.*?\*/", "", (ROOT / "resume-builder/embedded.css").read_text(), flags=re.S)
        self.assertEqual(css.count("{"), css.count("}"))


if __name__ == "__main__":
    unittest.main()
