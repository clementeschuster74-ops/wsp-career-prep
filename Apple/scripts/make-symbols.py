"""Builds the app's custom SF Symbols from the website's own icon packages, lucide-react and
@phosphor-icons/react (pinned by package-lock.json), so these icons are the web's shapes, not the
nearest SF Symbol. Run after `npm ci`; picosvg outlines Lucide's strokes, which symbols can't draw:

    uv run --with picosvg==0.23.0 python3 Apple/scripts/make-symbols.py

Writes Apple/App/Assets.xcassets/{Lucide,Phosphor}/<name>.symbolset, used as `Image("lucide.save")`.
The symbols are derived from those packages, so their licenses ship in
Apple/App/THIRD_PARTY_NOTICES.md.
Each is a static template with all 27 variants. The icon's box is the point size, so
`.font(.system(size: 16, weight: .medium))` draws the web's 16 px icon. The weight picks Lucide's
strokeWidth: Regular 1.75, Medium 2 (Lucide's default), Semibold 2.25, Bold 2.5. Phosphor keeps its
regular outline at every weight; its `.fill` twin adds the duotone fill area, for LessonIcon to lay
under the outline as it does an SF Symbol's .fill (the web's .icon-duotone, index.css)."""
import json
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
# web's own glyphs clemente chose for Home (Progress's chart) and Explore (the phone menu's Menu).
LUCIDE = [
    "chart-column-increasing", "chart-no-axes-column-increasing", "clipboard-check", "download",
    "gauge", "goal", "library-big", "list-plus", "menu", "message-square-plus",
    "message-square-text", "messages-square", "notebook-pen", "refresh-cw", "save",
    "sliders-horizontal", "upload", "users-round",
]
PHOSPHOR = {
    "Bridge": "bridge", "Calculator": "calculator", "CoinVertical": "coin-vertical", "Coins": "coins",
    "Factory": "factory", "Handshake": "handshake", "RocketLaunch": "rocket-launch", "Scales": "scales",
    "Strategy": "strategy",
}
WEIGHTS = ["Ultralight", "Thin", "Light", "Regular", "Medium", "Semibold", "Bold", "Heavy", "Black"]
STROKES = [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 2.75, 3]
COLUMNS = [559.711, 856.422, 1153.13, 1449.84, 1746.56, 2043.27, 2339.98, 2636.69, 2933.4]
SCALES = {"S": (0.783, 696), "M": (1.0, 1126), "L": (1.29, 1556)}  # Apple's factor; template baseline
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


def template(name, elements, box, lucide):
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
            cmds = list(transform(outline(elements, box, stroke if lucide else 0), Affine2D(unit, 0, 0, unit, 0, top)))
            x0, y0, x1, y1 = bounding_box(cmds)
            assert -0.01 <= x0 and x1 <= width + 0.01 and top - 0.01 <= y0 and y1 <= top + width + 0.01, f"{name} {weight}-{scale} leaves its box"
            symbols.append(f'  <g id="{weight}-{scale}" transform="matrix(1 0 0 1 {left} {baseline})">\n   <path d="{SVGPath.from_commands(cmds).round_floats(3).d}"/>\n  </g>')
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd">
<!--Generated by Apple/scripts/make-symbols.py from the web's {"lucide-react" if lucide else "@phosphor-icons/react"} icon; don't edit by hand.-->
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


def main():
    icons = json.loads(subprocess.check_output(["node", "--input-type=module", "-e", DUMP, json.dumps([LUCIDE, PHOSPHOR])], cwd=ROOT, text=True))
    contents = {"info": {"author": "xcode", "version": 1}}
    for folder in ("Lucide", "Phosphor"):
        shutil.rmtree(ASSETS / folder, ignore_errors=True)
        (ASSETS / folder).mkdir()
        (ASSETS / folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    for name, elements in icons.items():
        lucide = name.startswith("lucide.")
        folder = ASSETS / ("Lucide" if lucide else "Phosphor") / f"{name}.symbolset"
        folder.mkdir()
        (folder / f"{name}.svg").write_text(template(name, elements, 24 if lucide else 256, lucide))
        symbol = {**contents, "symbols": [{"filename": f"{name}.svg", "idiom": "universal"}]}
        (folder / "Contents.json").write_text(json.dumps(symbol, indent=2) + "\n")
    print(f"{len(icons)} symbols written to {ASSETS.relative_to(ROOT)}")


main()
