#!/usr/bin/env python3
"""Writes the streak's fire as image assets: Assets.xcassets/Flame/flame-<stage>.imageset, one per
stage of src/components/home/StreakFlame.tsx (0 is out, 1 to 11 build with the run), lit, in the
colors of `.streak-flame` in src/index.css. The app greys an unlit one itself. The paths and looks
below are copied from StreakFlame.tsx: when it changes, change them here and run this again.
Never hand-edit the generated files."""
import json, pathlib, shutil

CALM = [
    'M24 4C26 12 36 17 36 29C36 37 30.6 44 24 44C17.4 44 12 37 12 29C12 23 15 19 17 16C18 19 19.5 20.5 21 21C20 15 21 9 24 4Z',
    'M24 19C25.5 24 31 26.5 31 33C31 39 28 43 24 43C20 43 17 39 17 33C17 29.5 18.5 27 20 25.5C20.5 27.5 21.5 28.5 22.5 29C22 25.5 22.5 22 24 19Z',
    'M24 31C25.2 33.5 28 35 28 38.2C28 41 26.2 43 24 43C21.8 43 20 41 20 38.2C20 35 22.8 33.5 24 31Z',
]
FIRE = [
    'M25 2C26 9 33 12 34 19C35.5 17.5 37 15 37.5 12C41 17 42 23 41 29C40 38 33 45 24 45C15 45 7.5 38 7 29C6.6 23 8 18 11 14C11.5 18 13 20.5 15.5 22C15 14 19 7 25 2Z',
    'M24.5 15C25.5 20 30 22 31 27C32 26 32.8 24.5 33 23C35 26 35.5 30 35 33.5C34 40 30 44 24 44C18 44 13.5 40 13 33.5C12.8 30 13.8 27 15.5 25C16 27.5 17 29 18.5 30C18.5 24.5 20.5 19 24.5 15Z',
    'M24 28C25 31 29 33 29 38C29 41.5 26.8 44 24 44C21.2 44 19 41.5 19 38C19 36 19.8 34.5 21 33.5C21.3 34.8 21.9 35.5 22.7 35.9C22.4 33.2 22.8 30.4 24 28Z',
]
BLAZE = [
    'M26 1C25 6 29 9 32 12C33 10 33.5 8 33 6C38 9 40 14 39.5 19C41 18 42.5 16 43 13.5C46 19 47 25 45.5 31C43.5 40 35 46 24 46C13 46 4.5 40 2.5 31C1.3 25.5 2.5 20 5 16C5.5 19 7 21 9 22C8 17 9.5 12 13 8.5C13.5 11.5 15 14 17.5 15.5C17 9.5 20.5 4 26 1Z',
    'M25 13C24.5 17 27.5 19 29.5 21.5C30.3 20.2 30.6 18.8 30.5 17.5C34 20 35.5 24 35 28C36 27.3 36.8 26 37.2 24.5C39 28 39.3 32 38 35.5C36 41.5 30.5 45 24 45C17.5 45 12 41.5 10 35.5C8.8 31.8 9.3 28 11 25C11.5 27.2 12.6 28.6 14 29.4C13.6 25.6 14.8 22 17.5 19.5C18 21.8 19 23.6 20.6 24.8C20.4 20.2 21.8 16 25 13Z',
    'M24.5 26C24.3 29 26.6 30.5 28 32.5C28.6 31.6 28.9 30.6 28.8 29.6C31.2 31.6 32.4 34.6 31.6 37.8C30.8 42 27.8 45 24 45C20.2 45 17.2 42 16.4 37.8C15.9 35 16.6 32.4 18.2 30.6C18.5 32.2 19.3 33.3 20.4 34C20.2 31 21.6 28 24.5 26Z',
]
SPARKS = [(41, 5, 1.3), (3, 13, 1.5), (17, 2, 1.2), (46, 12, 1)]
LICKS = [
    'M8 2C9.5 4 10.5 5.5 9.5 7.3C8.6 8.7 6.6 8.5 6 7C5.5 5.7 6.8 4 8 2Z',
    'M35 0.5C36.1 2 36.8 3.2 36.1 4.5C35.4 5.6 33.9 5.4 33.5 4.3C33.1 3.3 34.1 2 35 0.5Z',
]
WOOD, BARK, WOOD_END = '#a2683a', '#6f4324', '#ecc08a'
# tone 1, 2, 3 per heat
HEAT = {
    1: ('#da5233', '#f59e0b', '#ffe9a3'),
    2: ('#f97316', '#fbbf24', '#fff6cf'),
    3: ('#f4511e', '#ffb020', '#fffbe6'),
    4: ('#3b82f6', '#22d3ee', '#f0fdff'),
}
STROKE = 'fill="none" stroke-linecap="round" stroke-linejoin="round"'


def branch(behind=False):
    c = BARK if behind else WOOD
    return (f'<path {STROKE} stroke="{c}" stroke-width="2.2" d="M34 42.2L41.5 36.5"/>'
            f'<path {STROKE} stroke="{c}" stroke-width="3" d="M5 46.5L26 43.2L43 41"/>'
            f'<circle fill="{WOOD_END}" cx="5" cy="46.5" r="1.1"/>')


LOG = (f'<rect fill="{WOOD}" x="7" y="37" width="34" height="8" rx="4"/>'
       f'<path fill="{BARK}" d="M7.3 42.5H40.7A4 4 0 0 1 37 45H11A4 4 0 0 1 7.3 42.5Z"/>'
       f'<path {STROKE} stroke="{BARK}" stroke-width="0.8" d="M12 39.8h5M21 41h6"/>'
       f'<ellipse fill="{WOOD_END}" cx="38" cy="41" rx="2.4" ry="3.4"/>'
       f'<ellipse {STROKE} stroke="{BARK}" stroke-width="0.8" cx="38" cy="41" rx="1" ry="1.5"/>')
MIRROR = 'translate(48 0) scale(-1 1)'
FUEL = {
    'twig': f'<g transform="rotate(4 24 43.6)">{branch()}</g>',
    'twigs': f'<g transform="{MIRROR}">{branch(True)}</g>{branch()}',
    'logs': f'<g transform="rotate(14 24 41)">{LOG}</g><g transform="rotate(-14 24 41) {MIRROR}">{LOG}</g>',
}
# flame, fit, lift, heat, fuel, sparks, licks (StreakFlame.tsx `LOOKS`; its scale is HomeRules')
LOOKS = [
    (CALM, 0.7, 0, None, None, 0, False),
    (CALM, 0.5, 0, 1, None, 0, False),
    (CALM, 0.75, 0, 1, None, 0, False),
    (CALM, 1, 0, 1, None, 0, False),
    (FIRE, 0.88, 0, 2, None, 0, False),
    (FIRE, 1, 0, 2, None, 0, False),
    (FIRE, 1, 0, 2, None, 2, False),
    (FIRE, 0.9, 1, 2, 'twig', 2, False),
    (FIRE, 0.9, 1.5, 2, 'twigs', 2, False),
    (BLAZE, 0.86, 2, 3, 'twigs', 3, False),
    (BLAZE, 0.84, 7, 3, 'logs', 4, False),
    (BLAZE, 0.84, 7, 4, 'logs', 4, True),
]


def svg(stage):
    flame, fit, lift, heat, fuel, sparks, licks = LOOKS[stage]
    out = ['<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">']
    if heat:
        tones = HEAT[heat]
        out += [f'<circle fill="{tones[1]}" cx="{x}" cy="{y}" r="{r}"/>' for x, y, r in SPARKS[:sparks]]
        if licks:
            out += [f'<path fill="{tones[0]}" d="{d}"/>' for d in LICKS]
    out.append(f'<g transform="translate(24 {45 - lift}) scale({fit}) translate(-24 -45)">')
    if stage == 0:
        # Out: a hollow outline, drawn as a template the app tints.
        out.append(f'<path fill="none" stroke="#000000" stroke-width="3.4" stroke-linejoin="round" d="{flame[0]}"/>')
    else:
        out += [f'<path fill="{c}" d="{d}"/>' for c, d in zip(HEAT[heat], flame)]
    out.append('</g>')
    if fuel:
        out.append(FUEL[fuel])
    out.append('</svg>')
    return '\n'.join(out) + '\n'


root = pathlib.Path(__file__).resolve().parent.parent / 'App/Assets.xcassets/Flame'
shutil.rmtree(root, ignore_errors=True)
root.mkdir(parents=True)
info = {'author': 'xcode', 'version': 1}
(root / 'Contents.json').write_text(json.dumps({'info': info}, indent=2) + '\n')
for stage in range(len(LOOKS)):
    d = root / f'flame-{stage}.imageset'
    d.mkdir()
    (d / 'flame.svg').write_text(svg(stage))
    props = {'preserves-vector-representation': True}
    if stage == 0:
        props['template-rendering-intent'] = 'template'
    (d / 'Contents.json').write_text(json.dumps(
        {'images': [{'filename': 'flame.svg', 'idiom': 'universal'}], 'info': info, 'properties': props}, indent=2) + '\n')
print(f'wrote {len(LOOKS)} flames to {root}')
