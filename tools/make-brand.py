#!/usr/bin/env python3
"""logo.svg and the social image page: square, ordered dither. Run from the repository root."""
import pathlib
B = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
STOPS = ['#8A1C00', '#D63A00', '#FF6700', '#FF9900', '#FFC53D']
def cell(x, y, t):
    p = min(1, max(0, t)) * (len(STOPS) - 1); i = min(len(STOPS) - 2, int(p))
    return STOPS[i + 1] if p - i > (B[(y % 4) * 4 + x % 4] + .5) / 16 else STOPS[i]
def svg(w, h, colour):
    out = ''
    for y in range(h):
        x = 0
        while x < w:
            e = x
            while e < w and colour(e, y) == colour(x, y): e += 1
            out += f'<rect x="{x}" y="{y}" width="{e - x}" height="1" fill="{colour(x, y)}"/>'; x = e
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="100%" height="100%" shape-rendering="crispEdges">{out}</svg>\n'
BARS = {y: end for rows, end in (((5, 6, 7), 19), ((11, 12, 13), 15), ((17, 18, 19), 11)) for y in rows}
logo = svg(24, 24, lambda x, y: '#FFF' if 5 <= x < BARS.get(y, 0) else cell(x, y, (x + y) / 46))
pathlib.Path('logo.svg').write_text(logo.replace(' width="100%" height="100%"', ''))
