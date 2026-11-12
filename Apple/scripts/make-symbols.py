"""Builds the app's custom SF Symbols from the website's own icon packages, lucide-react and
@phosphor-icons/react (pinned by package-lock.json), so these icons are the web's shapes, not the
nearest SF Symbol. Run after `npm ci`; picosvg outlines Lucide's strokes, which symbols can't draw:

    uv run --with picosvg==0.23.0 python3 Apple/scripts/make-symbols.py

Also the marks the web draws itself, read from their files and stroked as Lucide's are: the study
marks (MetaIcons.tsx `mark(...)`: the crown, star and weak triangle) and the AI Coach mark
(CoachMark.tsx: its stroked bubble and filled sparkles, in a 32 box), and the Coach bundle's own
copy, check, share, more, read, stop, branch, chevron-left, chevron-right and regenerate action
icons (coach/index.html `kK`, Lucide's box and strokes; regenerate in its image's own box and stroke), and the study session's
concept marks (SessionRail.tsx `ConceptMark`, in a 16 box at the web's fixed strokes), and the
Resume Builder's own icons (resume-builder/app/assets/figma/*.svg, as `web.rb-<file>`, in their own
boxes; Regular draws the file's stroke and the other weights scale it as Lucide's do), with its
inline Templates grid and Hide/Show eyes. Each `-active` file is its plain twin in another
colour, so it isn't a symbol of its own: the view tints.

Writes Apple/App/Assets.xcassets/{Lucide,Phosphor,Web}/<name>.symbolset, used as
`Image(icon: "lucide.save")`.
The symbols are derived from those packages, so their licenses ship in
Apple/App/THIRD_PARTY_NOTICES.md.
Each is a static template with all 27 variants. The icon's box is the point size, so
`.font(.system(size: 16, weight: .medium))` draws the web's 16 px icon. The weight picks Lucide's
strokeWidth: Regular 1.75, Medium 2 (Lucide's default), Semibold 2.25, Bold 2.5. Phosphor keeps its
regular outline at every weight; its `.fill` twin adds the duotone fill area, for LessonIcon to lay
under the outline as it does an SF Symbol's .fill (the web's .icon-duotone, index.css). The lesson
status icons are Phosphor's fill weight, as the web draws them. A mark's
`.fill` twin adds its first path filled (the web's `.mark-fill`), for MarkIcon to lay under it."""
import json
import math
import re
from pathlib import Path
import shutil
import subprocess
from urllib.parse import unquote
import xml.etree.ElementTree as ET

from picosvg.svg import SVG
from picosvg.svg_pathops import bounding_box, difference, transform, union
from picosvg.svg_transform import Affine2D
from picosvg.svg_types import SVGPath

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "Apple/App/Assets.xcassets"
# The web icons no SF Symbol matches (design-review/web-fidelity/findings.md §1 and §3), and the
# web's own glyph clemente chose for Explore (the phone menu's Menu).
LUCIDE = [
    "arrow-down-up", "arrow-left", "arrow-right", "arrow-up", "arrow-up-right", "audio-lines",
    "award", "book-marked", "book-open", "briefcase-business", "calendar-clock", "calendar-days",
    "chart-no-axes-column-increasing", "check", "chevron-down", "chevron-left", "chevron-right",
    "circle-alert", "circle-check", "circle-dashed", "circle-off", "clipboard-check",
    "clipboard-list", "clipboard-paste", "clock", "compass", "corner-down-left", "download", "ellipsis",
    "external-link", "eye", "eye-off", "file-plus-2", "file-text", "files", "filter-x", "flag", "flame",
    "gauge", "goal", "graduation-cap", "house", "info", "keyboard", "landmark", "library-big",
    "lightbulb", "list-checks", "list-ordered", "list-plus", "lock", "menu", "message-circle-check",
    "message-circle-dashed", "message-square-plus", "message-square-text", "messages-square", "mic",
    "mic-off", "minus", "notebook-pen", "paperclip", "pen-line", "pencil", "pin", "pin-off", "play",
    "plus", "refresh-cw", "repeat", "rotate-ccw", "route", "save", "search", "search-x",
    "sliders-horizontal", "snowflake", "square", "square-pen", "star", "target", "trash", "trash-2",
    "triangle-alert", "trophy", "upload", "users-round", "x",
    # Home's By topic tiles (TopicIcon.swift).
    "receipt-text", "scale", "chart-candlestick", "merge", "layers", "table-2", "puzzle", "handshake",
    # The last SF Symbols in the app's own screens, one line family (package I, 2026-11-11).
    "mail", "copy", "archive", "archive-restore", "maximize-2", "panel-left", "circle-user-round",
    "network", "circle", "arrow-down", "bold", "italic", "underline", "strikethrough",
    "text-align-start", "text-align-center", "text-align-end", "text-align-justify",
    "list-indent-increase", "hand", "shield-check", "wifi-off", "share",
]
# Lucide glyphs the web also draws filled (`fill="currentColor"`: the composer's stop square), as a
# `.fill` twin with the first element filled.
LUCIDE_FILL = ["play", "square", "star"]
# Phosphor's regular outline, each with its duotone `.fill` twin: the lesson icons
# (src/data/chapters/*.ts) and the rest of the web's Phosphor glyphs.
PHOSPHOR = [
    "ArrowFatDown", "ArrowsClockwise", "ArrowsCounterClockwise", "ArrowsLeftRight", "ArrowsMerge",
    "ArrowsSplit", "Bank", "Barbell", "Bell", "BookOpenUser", "Bridge", "Briefcase", "Broadcast", "Bug",
    "BuildingOffice", "Buildings", "Calculator", "CalendarDots", "ChartBar", "ChartLine",
    "ChartLineUp", "ChartPie", "ChartPieSlice", "ChatsCircle", "CheckSquare", "Clock", "Cloud", "CoinVertical",
    "Coins", "Compass", "Crosshair", "CurrencyDollar", "Diamond", "DiceFive", "Drop", "Equals",
    "Factory", "FastForward", "FileText", "Files", "FirstAidKit", "Flame", "FlowArrow", "Function", "GasPump",
    "Gauge", "Gavel", "Gear", "GridFour", "Handshake", "Hourglass", "HourglassMedium", "HouseLine",
    "Infinity", "Lightbulb", "Link", "ListBullets", "MagnifyingGlass", "MapTrifold", "Megaphone",
    "Money", "Notebook", "Package", "PaintBrush", "Percent", "Receipt", "RocketLaunch", "Ruler",
    "Scales", "Shapes", "ShieldCheck", "ShieldWarning", "ShoppingCart", "SignOut", "Signature",
    "SlidersHorizontal", "Stack", "Storefront", "Strategy", "Target", "TreeStructure", "TrendDown",
    "Trophy", "User", "UserCheck", "UsersThree", "WarningCircle", "Warning", "Waveform", "Wrench",
]
# Phosphor's fill weight, without a twin: the lesson status icons (CurriculumSections.tsx StatusIcon).
PHOSPHOR_FILL = ["CheckCircle", "CircleHalf"]
# The badge emblems' icons (BadgeEmblem.tsx): the regular outline for an unearned badge and the
# solid Phosphor Fill weight for an earned one, as `phosphor.<name>.solid`.
PHOSPHOR_EMBLEM = [
    "ArrowsClockwise", "Bank", "Barbell", "Brain", "Calculator", "CalendarCheck", "ChartLine",
    "ChartLineUp", "ChatCircleDots", "Crown", "Diamond", "Factory", "Fire", "GameController",
    "Handshake", "Lightning", "LockKey", "MicrophoneStage", "PuzzlePiece", "Rocket", "Scales",
    "SealCheck", "Sparkle", "Star", "Table", "Trophy", "UserCircle",
]
# The web's own mark components (src/components/questions/MetaIcons.tsx) and their symbol names.
MARKS = {"Crown": "crown", "Star": "star", "Weak": "weak"}
# The Coach's response action icons drawn here as its bundle draws them.
COACH_ACTIONS = ["copy", "check", "share", "more", "read", "stop", "branch", "chevron-left", "chevron-right"]
WEIGHTS = ["Ultralight", "Thin", "Light", "Regular", "Medium", "Semibold", "Bold", "Heavy", "Black"]
STROKES = [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 2.75, 3]
COLUMNS = [559.711, 856.422, 1153.13, 1449.84, 1746.56, 2043.27, 2339.98, 2636.69, 2933.4]
SCALES = {"S": (0.783, 696), "M": (1.0, 1126), "L": (1.29, 1556)}  # Apple's factor; template baseline
SOURCES = {"Lucide": "lucide-react", "Phosphor": "@phosphor-icons/react", "Web": "own"}
BOXES = {"Phosphor": 256, "web.coach-mark": 32, "web.regenerate": 96} | {f"web.concept-{s}": 16 for s in ("understood", "shaky", "current", "not-started")}  # viewBox sizes other than Lucide's 24
CAP = 70.459  # San Francisco's cap height at 100 pt; the system centres a symbol on it

# Prints each icon's elements as [tag, attributes]: Lucide's node list, and Phosphor's regular and
# duotone React fragments (the duotone's fill area is the child with opacity 0.2), or its fill.
DUMP = """
const [lucide, phosphor, phosphorFill, emblem] = JSON.parse(process.argv[1])
const kebab = n => n.replace(/(?<!^)(?=[A-Z])/g, '-').toLowerCase()
const kids = el => [el.props.children].flat().filter(Boolean).map(({ type, props: { children, ...a } }) => [type, a])
const out = {}
for (const n of lucide) {
  // Some names are aliases (book-marked is book-bookmark): follow the re-export
  let m = await import(`./node_modules/lucide-react/dist/esm/icons/${n}.mjs`)
  if (!m.__iconData) m = await import(`./node_modules/lucide-react/dist/esm/icons/${(await import('node:fs')).readFileSync(`./node_modules/lucide-react/dist/esm/icons/${n}.mjs`, 'utf8').match(/from '\.\/(.+?)\.mjs'/)[1]}.mjs`)
  out['lucide.' + n] = m.__iconData.node
}
for (const n of phosphor) {
  const weights = (await import(`./node_modules/@phosphor-icons/react/dist/defs/${n}.es.js`)).default
  out['phosphor.' + kebab(n)] = kids(weights.get('regular'))
  out['phosphor.' + kebab(n) + '.fill'] = kids(weights.get('regular')).concat(kids(weights.get('duotone')).filter(([, a]) => a.opacity))
}
for (const n of phosphorFill) {
  const weights = (await import(`./node_modules/@phosphor-icons/react/dist/defs/${n}.es.js`)).default
  out['phosphor.' + kebab(n)] = kids(weights.get('fill'))
}
for (const n of emblem) {
  const weights = (await import(`./node_modules/@phosphor-icons/react/dist/defs/${n}.es.js`)).default
  out['phosphor.' + kebab(n)] ??= kids(weights.get('regular'))
  out['phosphor.' + kebab(n) + '.solid'] = kids(weights.get('fill'))
}
console.log(JSON.stringify(out))
"""


def outline(elements, box, stroke):
    """The icon as one filled path in its own box: strokes outlined, overlaps merged, and the
    elements marked `knockout` (drawn in the page colour on the web) cut out."""
    paint = f'fill="none" stroke="black" stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round"' if stroke else 'fill="black"'

    def scaled(a):
        # `weight`: the web's own stroke, drawn at Regular and scaled with the other weights.
        return a | {"stroke-width": round(float(a["weight"]) * stroke / STROKES[3], 4)} if "weight" in a else a

    def shapes(part):
        body = "".join(f"<{tag} " + " ".join(f'{k}="{v}"' for k, v in scaled(a).items() if k not in ("key", "opacity", "knockout", "weight")) + "/>" for tag, a in part)
        svg = SVG.fromstring(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {box} {box}" {paint}>{body}</svg>')
        return [s.as_cmd_seq() for s in svg.topicosvg(ndigits=4).shapes()]

    drawn = shapes([e for e in elements if "knockout" not in e[1]])
    shape = list(union(drawn, ["nonzero"] * len(drawn)))
    cut = shapes([e for e in elements if "knockout" in e[1]])
    return list(difference([shape, *cut], ["nonzero"] * (len(cut) + 1))) if cut else shape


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
                    for tag, attrs in re.findall(r"\(`(path|rect|circle)`,\{([^}]*)\}", found.group(1))]
        assert elements, f"{name} has no paths in kK"
        out["web." + name] = (elements, False)
    return out


def coach_regenerate():
    """kK's regenerate, which the bundle draws as an image: its inline SVG's arcs and arrowheads,
    the rotated pair included, in its own 96 box at its fixed stroke."""
    src = (ROOT / "coach/index.html").read_text()
    image = re.search(r"e===`regenerate`\?.*?src:(\w+)", src[src.index("function kK("):]).group(1)
    url = re.search(rf"\b{image}=`data:image/svg\+xml,([^`]*)`", src).group(1)
    svg = ET.fromstring(unquote(url))
    x, y, box, height = (float(v) for v in svg.get("viewBox").split())
    assert box == height, "the regenerate image isn't square"
    group = svg.find("{*}g")
    elements = []

    def walk(node, moves):
        for child in node:
            here = moves + ([child.get("transform")] if child.get("transform") else [])
            if child.tag.endswith("path"):
                elements.append(["path", {"d": child.get("d"), "transform": " ".join(here), "stroke-width": group.get("stroke-width")}])
            walk(child, here)

    walk(group, [f"translate({-x} {-y})"])
    assert elements, "the regenerate image has no paths"
    return {"web.regenerate": (elements, False)}


def concept_marks():
    """SessionRail.tsx's ConceptMark, one symbol per state, at its own fixed strokes: understood is
    the filled disc with its check cut out; the rest are the ring, with the shaky half or the
    current dot filled."""
    src = (ROOT / "src/components/session/SessionRail.tsx").read_text()
    mark = src[src.index("function ConceptMark("):]
    mark = mark[:mark.index("\n}\n")]

    def els(tag):
        return [{k.replace("strokeWidth", "stroke-width").replace("strokeLinecap", "stroke-linecap").replace("strokeLinejoin", "stroke-linejoin"): v
                 for k, v in re.findall(r'(\w+)="([^"]*)"', a)} for a in re.findall(rf"<{tag}\b(.*?)/>", mark, re.S)]

    disc, ring, dot = els("circle")
    check, half = els("path")
    assert disc.get("fill") == "currentColor" and ring.get("fill") == "none" and dot.get("fill") == "currentColor", "ConceptMark's circles changed"
    assert "stroke-width" in check and half.get("fill") == "currentColor", "ConceptMark's paths changed"
    fill = {"fill": "black", "stroke": "none"}
    ring = ring | {"stroke": "black"}
    return {
        "web.concept-understood": ([["circle", disc | fill], ["path", check | {"stroke": "black", "knockout": "1"}]], False),
        "web.concept-shaky": ([["circle", ring], ["path", half | fill]], False),
        "web.concept-current": ([["circle", ring], ["circle", dot | fill]], False),
        "web.concept-not-started": ([["circle", ring]], False),
    }


def resume_icons():
    """Each Resume Builder icon's drawn paths: stroked ones keep the file's stroke as their Regular
    weight, filled ones fill, and a filled shape's strokes are cut out of it (review-warning's
    exclamation). `back`'s round button chrome (the unnamed paths) is left to the view, and its arrow
    sits in an 18 box like the other toolbar icons; a box that isn't square (job-chevron's) is
    centred in a square one."""
    out = {}
    for file in sorted((ROOT / "resume-builder/app/assets/figma").glob("*.svg")):
        if file.stem.endswith("-active"):
            assert file.with_name(file.stem.removesuffix("-active") + ".svg").exists(), f"{file.name} has no plain twin"
            continue
        svg = ET.fromstring(file.read_text())
        width, height = (float(v) for v in svg.get("viewBox").split()[2:])
        paths = [p for p in svg.findall(".//{*}path") if (p.get("id") or "").startswith("Vector")]
        assert paths, f"{file.name} has no Vector paths"
        if file.stem == "back":
            width = height = 18
            for p in paths:
                p.set("d", SVGPath(d=p.get("d")).move(-9, -9).d)
        # The Black stroke must stay inside the box: a file drawn closer to its edge than that
        # (bullet-link, preview, job-chevron) gets the least whole-unit growth that holds it.
        edges = [SVGPath(d=p.get("d")).bounding_box() for p in paths]
        margin = min(min(x, y, width - x - w, height - y - h) for x, y, w, h in edges)
        reach = max((float(p.get("stroke-width", "1")) for p in paths if p.get("fill", "none") == "none"), default=0) * STROKES[-1] / STROKES[3] / 2
        box = math.ceil(max(width, height) + 2 * max(0, reach - margin))
        move = f"translate({(box - width) / 2} {(box - height) / 2})"
        filled = any(p.get("fill", "none") != "none" for p in paths)
        elements = []
        for p in paths:
            a = {"d": p.get("d"), "transform": move}
            if p.get("fill", "none") != "none":
                a |= {"fill": "black", "stroke": "none"}
            else:
                a |= {"weight": p.get("stroke-width", "1")} | ({"stroke": "black", "knockout": "1"} if filled else {})
            elements.append(["path", a])
        name = "web.rb-" + file.stem
        BOXES[name] = box
        out[name] = (elements, False)
    return out | resume_inline()


def resume_inline():
    """The Resume Builder's inline icons that have no figma file, in a 24 box at its 1.7 stroke
    (styles.css): the Templates grid (index.html `#design-templates`) and an item's Hide and
    Show eyes (app.js `itemVisibility`: `eye` hides, `eye-off` shows a hidden item)."""
    app = ROOT / "resume-builder/app"
    templates = re.search(r'id="design-templates".*?<svg[^>]*>(.*?)</svg>', (app / "index.html").read_text(), re.S)
    visibility = re.search(r"function itemVisibility\(.*?\? '(.*?)'\s*: '(.*?)';", (app / "app.js").read_text(), re.S)
    assert templates and visibility, "the Resume Builder's Templates or Hide/Show icon moved"

    def elements(markup):
        found = [[tag, dict(re.findall(r'([\w-]+)="([^"]*)"', attrs)) | {"weight": "1.7"}]
                 for tag, attrs in re.findall(r"<(path|rect|circle)\b([^>]*?)/?>", markup)]
        assert found, f"no shapes in {markup[:40]}"
        return found

    return {
        "web.rb-templates": (elements(templates.group(1)), False),
        "web.rb-eye": (elements(visibility.group(2)), False),
        "web.rb-eye-off": (elements(visibility.group(1)), False),
    }


def main():
    icons = json.loads(subprocess.check_output(["node", "--input-type=module", "-e", DUMP, json.dumps([LUCIDE, PHOSPHOR, PHOSPHOR_FILL, PHOSPHOR_EMBLEM])], cwd=ROOT, text=True))
    symbols = {name: (elements, False) for name, elements in icons.items()}
    symbols |= {f"lucide.{n}.fill": (icons[f"lucide.{n}"], True) for n in LUCIDE_FILL}
    symbols |= marks() | coach_mark() | coach_actions() | coach_regenerate() | concept_marks() | resume_icons()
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
