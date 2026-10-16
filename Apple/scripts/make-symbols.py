"""Builds the app's custom SF Symbols from the website's own icon packages, lucide-react and
@phosphor-icons/react (pinned by package-lock.json), so these icons are the web's shapes, not the
nearest SF Symbol. Run after `npm ci`; picosvg outlines Lucide's strokes, which symbols can't draw:

    uv run --with picosvg==0.23.0 python3 Apple/scripts/make-symbols.py

Also the marks the web draws itself, read from their files and stroked as Lucide's are: the study
marks (MetaIcons.tsx `mark(...)`: the crown, star and weak triangle) and the AI Coach mark
(CoachMark.tsx: its stroked bubble and filled sparkles, in a 32 box), and the Coach bundle's own
copy and check action icons (coach/index.html `kK`, Lucide's box and strokes).

Writes Apple/App/Assets.xcassets/{Lucide,Phosphor,Web}/<name>.symbolset, used as
`Image(icon: "lucide.save")`.
The symbols are derived from those packages, so their licenses ship in
Apple/App/THIRD_PARTY_NOTICES.md.
Each is a static template with all 27 variants. The icon's box is the point size, so
`.font(.system(size: 16, weight: .medium))` draws the web's 16 px icon. The weight picks Lucide's
strokeWidth: Regular 1.75, Medium 2 (Lucide's default), Semibold 2.25, Bold 2.5. Phosphor keeps its
regular outline at every weight; its `.fill` twin adds the duotone fill area, for LessonIcon to lay
under the outline as it does an SF Symbol's .fill (the web's .icon-duotone, index.css). A mark's
`.fill` twin adds its first path filled (the web's `.mark-fill`), for MarkIcon to lay under it."""
import json
import re
from pathlib import Path
import shutil
import subprocess

from picosvg.svg import SVG
from picosvg.svg_pathops import bounding_box, transform, union
from picosvg.svg_transform import Affine2D
from picosvg.svg_types import SVGPath

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "Apple/App/Assets.xcassets"
# The web icons no SF Symbol matches (design-review/web-fidelity/findings.md §1 and §3), and the
# web's own glyph clemente chose for Explore (the phone menu's Menu).
LUCIDE = [
    "chart-no-axes-column-increasing", "clipboard-check", "download",
    "gauge", "goal", "library-big", "list-plus", "menu", "message-square-plus",
    "message-square-text", "messages-square", "notebook-pen", "refresh-cw", "save",
    "sliders-horizontal", "upload", "users-round",
]
PHOSPHOR = {
    "Bridge": "bridge", "Calculator": "calculator", "CoinVertical": "coin-vertical", "Coins": "coins",
    "Factory": "factory", "Handshake": "handshake", "RocketLaunch": "rocket-launch", "Scales": "scales",
    "Strategy": "strategy",
}
# The web's own mark components (src/components/questions/MetaIcons.tsx) and their symbol names.
MARKS = {"Crown": "crown", "Star": "star", "Weak": "weak"}
# The Coach's response action icons drawn here as its bundle draws them.
COACH_ACTIONS = ["copy", "check"]
WEIGHTS = ["Ultralight", "Thin", "Light", "Regular", "Medium", "Semibold", "Bold", "Heavy", "Black"]
STROKES = [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 2.75, 3]
COLUMNS = [559.711, 856.422, 1153.13, 1449.84, 1746.56, 2043.27, 2339.98, 2636.69, 2933.4]
SCALES = {"S": (0.783, 696), "M": (1.0, 1126), "L": (1.29, 1556)}  # Apple's factor; template baseline
SOURCES = {"Lucide": "lucide-react", "Phosphor": "@phosphor-icons/react", "Web": "own"}
BOXES = {"Phosphor": 256, "web.coach-mark": 32}  # viewBox sizes other than Lucide's 24
CAP = 70.459  # San Francisco's cap height at 100 pt; the system centres a symbol on it

# Prints each icon's elements as [tag, attributes]: Lucide's node list, and Phosphor's regular and
# duotone React fragments (the duotone's fill area is the child with opacity 0.2).
DUMP = """
const [lucide, phosphor] = JSON.parse(process.argv[1])
const kids = el => [el.props.children].flat().filter(Boolean).map(({ type, props: { children, ...a } }) => [type, a])
const out = {}
for (const n of lucide) {
  out['lucide.' + n] = (await import(`./node_modules/lucide-react/dist/esm/icons/${n}.mjs`)).__iconData.node
}
for (const [n, name] of Object.entries(phosphor)) {
  const weights = (await import(`./node_modules/@phosphor-icons/react/dist/defs/${n}.es.js`)).default
  out['phosphor.' + name] = kids(weights.get('regular'))
  out['phosphor.' + name + '.fill'] = kids(weights.get('regular')).concat(kids(weights.get('duotone')).filter(([, a]) => a.opacity))
}
console.log(JSON.stringify(out))
"""


def outline(elements, box, stroke):
    """The icon as one filled path in its own box: strokes outlined, overlaps merged."""
    paint = f'fill="none" stroke="black" stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round"' if stroke else 'fill="black"'
    body = "".join(f"<{tag} " + " ".join(f'{k}="{v}"' for k, v in a.items() if k not in ("key", "opacity")) + "/>" for tag, a in elements)
    svg = SVG.fromstring(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {box} {box}" {paint}>{body}</svg>')
    shapes = [s.as_cmd_seq() for s in svg.topicosvg(ndigits=4).shapes()]
    return list(union(shapes, ["nonzero"] * len(shapes)))


def marks():
    """Each `export const <X>Icon = mark([...paths], fill?)` as elements; a filling mark also gets
    its `.fill` twin, marked by the third value."""
    src = (ROOT / "src/components/questions/MetaIcons.tsx").read_text()
    out = {}
    for component, name in MARKS.items():
        found = re.search(rf"export const {component}Icon = mark\(\s*\[(.*?)\]\s*(,\s*true)?\s*,?\s*\)", src, re.S)
        assert found, f"{component}Icon is not a mark() in MetaIcons.tsx"
        elements = [["path", {"d": d}] for d in re.findall(r"'([^']+)'", found.group(1))]
        out["web." + name] = (elements, False)
        if found.group(2):
            out["web." + name + ".fill"] = (elements, True)
    return out


def coach_mark():
    """CoachMark.tsx's two paths: the stroked bubble, then the sparkles it fills."""
    paths = re.findall(r'd="([^"]+)"', (ROOT / "src/components/shared/CoachMark.tsx").read_text())
    assert len(paths) == 2, "CoachMark.tsx is not a bubble and its sparkles"
    return {"web.coach-mark": ([["path", {"d": paths[0]}], ["path", {"d": paths[1], "fill": "black", "stroke": "none"}]], False)}


def template(name, elements, box, kind, fill_first=False):
    guides, symbols = [], []
    for scale, (factor, baseline) in SCALES.items():
        guides.append(f'  <g id="H-reference" style="fill:#27AAE1;stroke:none;" transform="matrix(1 0 0 1 339 {baseline})">\n   <path d="M0.993654 0L3.63775 0L29.3281-67.1323L30.0303-67.1323L30.0303-70.459L28.1226-70.459ZM11.6885-24.4799L46.9815-24.4799L46.2315-26.7285L12.4385-26.7285ZM55.1196 0L57.7637 0L30.6382-70.459L29.4326-70.459L29.4326-67.1323Z"/>\n  </g>')
        for guide, y in (("Baseline", baseline), ("Capline", round(baseline - CAP, 3))):
            guides.append(f'  <line id="{guide}-{scale}" style="fill:none;stroke:#27AAE1;opacity:1;stroke-width:0.5;" x1="263" x2="3036" y1="{y}" y2="{y}"/>')
        width = 100 * factor
        unit = width / box
        for weight, stroke, column in zip(WEIGHTS, STROKES, COLUMNS):
            left = round(column - width / 2, 3)
            for side, x in (("left", left), ("right", round(left + width, 3))):
                guides.append(f'  <line id="{side}-margin-{weight}-{scale}" style="fill:none;stroke:#00AEEF;stroke-width:0.5;opacity:1.0;" x1="{x}" x2="{x}" y1="{round(baseline - 95.216, 3)}" y2="{round(baseline + 24.121, 3)}"/>')
            top = -CAP / 2 - width / 2
            shape = outline(elements, box, 0 if kind == "Phosphor" else stroke)
            if fill_first:
                shape = list(union([shape, outline(elements[:1], box, 0)], ["nonzero"] * 2))
            cmds = list(transform(shape, Affine2D(unit, 0, 0, unit, 0, top)))
            x0, y0, x1, y1 = bounding_box(cmds)
            assert -0.01 <= x0 and x1 <= width + 0.01 and top - 0.01 <= y0 and y1 <= top + width + 0.01, f"{name} {weight}-{scale} leaves its box"
            symbols.append(f'  <g id="{weight}-{scale}" transform="matrix(1 0 0 1 {left} {baseline})">\n   <path d="{SVGPath.from_commands(cmds).round_floats(3).d}"/>\n  </g>')
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd">
<!--Generated by Apple/scripts/make-symbols.py from the web's {SOURCES[kind]} icon; don't edit by hand.-->
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="3300" height="2200">
 <g id="Notes">
  <rect height="2200" id="artboard" style="fill:white;opacity:1" width="3300" x="0" y="0"/>
  <text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;" text-anchor="end" transform="matrix(1 0 0 1 3036 1933)">Template v.3.0</text>
  <text id="descriptive-name" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;" text-anchor="end" transform="matrix(1 0 0 1 3036 1951)">{name}</text>
 </g>
 <g id="Guides">
{chr(10).join(guides)}
 </g>
 <g id="Symbols">
{chr(10).join(symbols)}
 </g>
</svg>
"""


def coach_actions():
    """Each action icon's elements from the frozen Coach bundle's `kK` icon map."""
    src = (ROOT / "coach/index.html").read_text()
    icons = src[src.index("function kK("):]
    out = {}
    for name in COACH_ACTIONS:
        found = re.search(rf'[{{,]"?{name}"?:(.*?)(?=,"?[a-z-]+"?:\(0,|}}\[e\])', icons, re.S)
        assert found, f"{name} is not in the Coach bundle's kK"
        elements = [[tag, dict(re.findall(r"(\w+):`([^`]*)`", attrs))]
                    for tag, attrs in re.findall(r"\(`(path|rect)`,\{([^}]*)\}", found.group(1))]
        assert elements, f"{name} has no paths in kK"
        out["web." + name] = (elements, False)
    return out


def main():
    icons = json.loads(subprocess.check_output(["node", "--input-type=module", "-e", DUMP, json.dumps([LUCIDE, PHOSPHOR])], cwd=ROOT, text=True))
    symbols = {name: (elements, False) for name, elements in icons.items()} | marks() | coach_mark() | coach_actions()
    contents = {"info": {"author": "xcode", "version": 1}}
    for folder in SOURCES:
        shutil.rmtree(ASSETS / folder, ignore_errors=True)
        (ASSETS / folder).mkdir()
        (ASSETS / folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    for name, (elements, fill_first) in symbols.items():
        kind = name.split(".")[0].capitalize()
        folder = ASSETS / kind / f"{name}.symbolset"
        folder.mkdir()
        box = BOXES.get(name, BOXES.get(kind, 24))
        (folder / f"{name}.svg").write_text(template(name, elements, box, kind, fill_first))
        symbol = {**contents, "symbols": [{"filename": f"{name}.svg", "idiom": "universal"}]}
        (folder / "Contents.json").write_text(json.dumps(symbol, indent=2) + "\n")
    print(f"{len(symbols)} symbols written to {ASSETS.relative_to(ROOT)}")


main()
