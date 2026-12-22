"""Draws the library's logo: an open book, the sign of a library, and over it what the library
holds: a cut gem and gold coins (LibForeverLoot), a heraldic shield (LibForeverFactions) or a cog
and a smith's hammer (LibForeverProfessions). Drawn from shapes and gradients here, nothing taken
from the game's art. The same script is in each of the three libraries; it draws the one whose .toc
is in the repository root.

Writes:
    .github/logo.png   400x400, in a gold bevelled frame (CurseForge, GitHub)
Run from the repository root with Pillow installed:
    python3 tools/make_logo.py
"""

import glob
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
S = 1024  # drawing size; scaled down at the end for smooth edges

INK = (26, 14, 8, 255)
CLEAR = (0, 0, 0, 0)


def P(x, y):
    return (x * S, y * S)


def B(x0, y0, x1, y1):
    return [x0 * S, y0 * S, x1 * S, y1 * S]


def solid(color, size=(S, S)):
    return Image.new("RGBA", size, color)


def vgrad(top, bottom, y0=0.0, y1=1.0):
    """A full-size image going from `top` at y0 to `bottom` at y1 (flat beyond them)."""
    ramp = Image.linear_gradient("L").resize((1, max(1, int((y1 - y0) * S))))
    mask = Image.new("L", (1, S), 0)
    mask.paste(255, (0, int(y1 * S), 1, S))
    mask.paste(ramp, (0, int(y0 * S)))
    return Image.composite(solid(bottom), solid(top), mask.resize((S, S)))


def hgrad(left, right, x0=0.0, x1=1.0):
    return vgrad(left, right, x0, x1).transpose(Image.Transpose.TRANSPOSE)


def radial(inner, outer, cx, cy, r):
    """`inner` at (cx, cy) fading to `outer` at radius r and beyond."""
    size = max(2, int(2 * r * S))
    ring = Image.radial_gradient("L").resize((size, size))
    mask = Image.new("L", (S, S), 255)
    mask.paste(ring, (int((cx - r) * S), int((cy - r) * S)))
    return Image.composite(solid(outer), solid(inner), mask)


def shape(draw_fn):
    """A mask drawn by draw_fn(ImageDraw)."""
    mask = Image.new("L", (S, S), 0)
    draw_fn(ImageDraw.Draw(mask))
    return mask


def put(image, fill, mask, alpha=1.0):
    if alpha < 1.0:
        mask = mask.point(lambda v: int(v * alpha))
    image.alpha_composite(Image.composite(fill, solid(CLEAR), mask))


def texture(image, strength, seed, blur=1.2):
    """Soft-light noise over the image: the grain of a painted icon."""
    rnd = random.Random(seed)
    n = S // 2
    noise = Image.frombytes("L", (n, n), bytes(rnd.randrange(256) for _ in range(n * n)))
    noise = noise.resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(blur))
    noise = noise.point(lambda v: int(128 + (v - 128) * strength))
    rgb = image.convert("RGB")
    lit = ImageChops.soft_light(rgb, Image.merge("RGB", (noise, noise, noise)))
    out = lit.convert("RGBA")
    out.putalpha(image.getchannel("A"))
    return out


def outline(image, mask, width, color=INK):
    grown = mask.filter(ImageFilter.MaxFilter(width | 1))
    put(image, solid(color), ImageChops.subtract(grown, mask))


def bar(x0, y0, x1, y1, half):
    """The four corners of a bar `half` thick either side of the line (x0, y0)-(x1, y1)."""
    dx, dy = x1 - x0, y1 - y0
    n = math.hypot(dx, dy)
    nx, ny = -dy / n * half, dx / n * half
    return [P(x0 + nx, y0 + ny), P(x1 + nx, y1 + ny), P(x1 - nx, y1 - ny), P(x0 - nx, y0 - ny)]


GOLD_HI = (255, 222, 112, 255)
GOLD_LO = (112, 60, 10, 255)


def gold_fill(y0, y1):
    return vgrad(GOLD_HI, GOLD_LO, y0, y1)


# ----------------------------------------------------------------------------------------------
# The ground, the light and the book
# ----------------------------------------------------------------------------------------------

def ground(hue):
    light, dark = hue
    image = radial(light, dark, 0.5, 0.40, 0.80)
    # faint shelves of books behind, out of focus
    rnd = random.Random(7)
    shelves = Image.new("RGBA", (S, S), CLEAR)
    sd = ImageDraw.Draw(shelves)
    for top in (0.04, 0.30):
        x = -0.02
        while x < 1.0:
            w = rnd.uniform(0.035, 0.07)
            h = rnd.uniform(0.17, 0.23)
            sd.rectangle(B(x, top + 0.24 - h, x + w - 0.006, top + 0.24), fill=(0, 0, 0, rnd.randint(40, 95)))
            sd.line([P(x + 0.004, top + 0.27 - h), P(x + w - 0.01, top + 0.27 - h)], fill=(255, 230, 180, 22), width=int(S * 0.006))
            x += w
        sd.rectangle(B(0, top + 0.24, 1, top + 0.262), fill=(0, 0, 0, 110))
    image.alpha_composite(shelves.filter(ImageFilter.GaussianBlur(S * 0.006)))
    return texture(image, 0.5, 11, 2.0)


def halo(image, color):
    mask = shape(lambda d: d.ellipse(B(0.16, 0.06, 0.84, 0.72), fill=255)).filter(ImageFilter.GaussianBlur(S * 0.08))
    put(image, solid(color), mask, 0.55)
    rays = Image.new("RGBA", (S, S), CLEAR)
    rd = ImageDraw.Draw(rays)
    for i, (a, b) in enumerate([(-0.55, -0.45), (-0.30, -0.22), (-0.06, 0.02), (0.18, 0.26), (0.42, 0.52)]):
        rd.polygon([P(0.5, 0.66), P(0.5 + a, -0.05), P(0.5 + b, -0.05)], fill=color[:3] + (70 if i % 2 == 0 else 45,))
    image.alpha_composite(rays.filter(ImageFilter.GaussianBlur(S * 0.02)))


def page_edge(side, y_spine, drop, lift, steps=24):
    """Points along a page's edge from the spine out to its corner, bowed up in the middle."""
    pts = []
    for i in range(steps + 1):
        t = i / steps
        x = 0.5 + side * 0.36 * t
        y = y_spine - drop * t - lift * math.sin(math.pi * t * 0.9)
        pts.append((x, y))
    return pts


def book(image, cover):
    shadow = shape(lambda d: d.ellipse(B(0.08, 0.84, 0.92, 0.97), fill=255)).filter(ImageFilter.GaussianBlur(S * 0.02))
    put(image, solid((0, 0, 0, 255)), shadow, 0.7)
    # the cover under the pages, its leather and gold edge showing round them
    def cover_shape(d):
        top = page_edge(-1, 0.70, 0.07, 0.035) [::-1] + page_edge(1, 0.70, 0.07, 0.035)
        bottom = page_edge(1, 0.935, 0.07, 0.02)[::-1] + page_edge(-1, 0.935, 0.07, 0.02)
        pts = [(x + (0.02 if x > 0.5 else -0.02 if x < 0.5 else 0), y) for x, y in top] + bottom
        d.polygon([P(x, y) for x, y in pts], fill=255)
    cm = shape(cover_shape)
    put(image, texture(vgrad(cover[0], cover[1], 0.6, 0.95), 0.7, 21, 0.8), cm)
    edge = ImageChops.subtract(cm, cm.filter(ImageFilter.MinFilter(int(S * 0.016) | 1)))
    put(image, gold_fill(0.6, 0.95), edge)
    outline(image, cm, int(S * 0.012))
    # the pages: a block of them under each top page, then the top pages
    for side in (-1, 1):
        for k, (offset, tone) in enumerate([(0.022, (196, 178, 140, 255)), (0.011, (222, 206, 168, 255)), (0.0, None)]):
            top = page_edge(side, 0.70 + offset, 0.07, 0.035)
            bottom = page_edge(side, 0.89 + offset, 0.07, 0.02)
            pm = shape(lambda d, t=top, b=bottom: d.polygon([P(x, y) for x, y in t + b[::-1]], fill=255))
            if tone:
                put(image, solid(tone), pm)
                outline(image, pm, int(S * 0.006), (90, 66, 40, 255))
            else:
                paper = vgrad((252, 244, 222, 255), (214, 196, 156, 255), 0.62, 0.92)
                # darker toward the spine, where the page bends down into it
                spine = hgrad((150, 120, 80, 255), (150, 120, 80, 0), 0.5, 0.5 + side * 0.12) if side > 0 else \
                    hgrad((150, 120, 80, 0), (150, 120, 80, 255), 0.38, 0.5)
                paper.alpha_composite(spine)
                put(image, texture(paper, 0.35, 31 + side, 1.0), pm)
                outline(image, pm, int(S * 0.008), (70, 46, 24, 255))
                # lines of writing
                lines = Image.new("RGBA", (S, S), CLEAR)
                ld = ImageDraw.Draw(lines)
                for row in range(6):
                    dy = 0.035 + row * 0.024
                    pts = page_edge(side, 0.70 + dy, 0.07, 0.035 * (1 - row / 8))
                    pts = pts[3:-3]
                    if row == 5:
                        pts = pts[: len(pts) // 2] if side > 0 else pts[: len(pts) // 2]
                    ld.line([P(x, y) for x, y in pts], fill=(70, 46, 24, 150), width=max(2, int(S * 0.006)))
                image.alpha_composite(Image.composite(lines, solid(CLEAR), pm))
    # the spine's fold
    put(image, solid((60, 38, 18, 255)), shape(lambda d: d.line([P(0.5, 0.70), P(0.5, 0.89)], fill=255, width=int(S * 0.008))))


# ----------------------------------------------------------------------------------------------
# What each library holds
# ----------------------------------------------------------------------------------------------

def coin(layer, x, y, r):
    ld = ImageDraw.Draw(layer)
    ld.ellipse(B(x - r, y - r * 0.55, x + r, y + r * 0.62), fill=(90, 50, 10, 255))
    ld.ellipse(B(x - r * 0.9, y - r * 0.55, x + r * 0.9, y + r * 0.45), fill=(240, 186, 70, 255))
    ld.ellipse(B(x - r * 0.6, y - r * 0.36, x + r * 0.6, y + r * 0.26), outline=(176, 120, 30, 255), width=max(1, int(S * 0.004)))
    ld.arc(B(x - r * 0.7, y - r * 0.45, x + r * 0.7, y + r * 0.3), 200, 320, fill=(255, 245, 190, 255), width=max(1, int(S * 0.005)))


def loot(image):
    # gold coins heaped on the pages, an epic gem over them
    layer = Image.new("RGBA", (S, S), CLEAR)
    for x, y, r in [(0.36, 0.655, 0.05), (0.64, 0.655, 0.05), (0.44, 0.675, 0.052), (0.57, 0.68, 0.054),
                    (0.30, 0.69, 0.045), (0.70, 0.69, 0.045), (0.50, 0.70, 0.056)]:
        coin(layer, x, y, r)
    image.alpha_composite(layer)
    cx, cy, k = 0.50, 0.34, 1.75
    top = [P(cx - 0.075 * k, cy - 0.04 * k), P(cx + 0.075 * k, cy - 0.04 * k)]
    left, right = P(cx - 0.115 * k, cy + 0.01 * k), P(cx + 0.115 * k, cy + 0.01 * k)
    point = P(cx, cy + 0.13 * k)
    mid_l, mid_r = P(cx - 0.045 * k, cy + 0.01 * k), P(cx + 0.045 * k, cy + 0.01 * k)
    facets = [
        ([top[0], top[1], mid_r, mid_l], (226, 150, 255, 255)),     # the table
        ([top[0], mid_l, left], (196, 104, 250, 255)),
        ([top[1], right, mid_r], (122, 36, 186, 255)),
        ([left, mid_l, point], (150, 60, 214, 255)),
        ([mid_l, mid_r, point], (176, 82, 236, 255)),
        ([mid_r, right, point], (84, 20, 140, 255)),
    ]
    whole = shape(lambda d: d.polygon([top[0], top[1], right, point, left], fill=255))
    glow_mask = whole.filter(ImageFilter.MaxFilter(int(S * 0.05) | 1)).filter(ImageFilter.GaussianBlur(S * 0.025))
    put(image, solid((220, 140, 255, 255)), glow_mask, 0.6)
    layer = Image.new("RGBA", (S, S), CLEAR)
    ld = ImageDraw.Draw(layer)
    for points, color in facets:
        ld.polygon(points, fill=color)
    image.alpha_composite(layer)
    outline(image, whole, int(S * 0.012), (40, 8, 60, 255))
    sparkle(image, cx - 0.085, cy - 0.06, 0.09)


def sparkle(image, sx, sy, r):
    star = shape(lambda d: (d.polygon([P(sx, sy - r), P(sx + r * 0.17, sy), P(sx, sy + r), P(sx - r * 0.17, sy)], fill=255),
                            d.polygon([P(sx - r, sy), P(sx, sy - r * 0.17), P(sx + r, sy), P(sx, sy + r * 0.17)], fill=255)))
    put(image, solid((255, 255, 255, 255)), star.filter(ImageFilter.GaussianBlur(S * 0.002)))
    put(image, solid((255, 255, 255, 255)), shape(lambda d: d.ellipse(B(sx - r * 0.22, sy - r * 0.22, sx + r * 0.22, sy + r * 0.22), fill=255)).filter(ImageFilter.GaussianBlur(S * 0.006)))


def shield_outline(x0, x1, y_top, y_side, y_point, steps=24):
    cx = (x0 + x1) / 2
    pts = [(x0, y_top), (x1, y_top), (x1, y_side)]
    # the right side bowing out and down to the point, then the left back up
    for i in range(1, steps + 1):
        t = i / steps
        pts.append((x1 - (x1 - cx) * (1 - math.cos(t * math.pi / 2)), y_side + (y_point - y_side) * math.sin(t * math.pi / 2)))
    for i in range(steps - 1, -1, -1):
        t = i / steps
        pts.append((x0 + (cx - x0) * (1 - math.cos(t * math.pi / 2)), y_side + (y_point - y_side) * math.sin(t * math.pi / 2)))
    return pts


def star_points(cx, cy, r, inner=0.42, n=5):
    pts = []
    for i in range(n * 2):
        a = -math.pi / 2 + i * math.pi / n
        rr = r if i % 2 == 0 else r * inner
        pts.append(P(cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def factions(image):
    # a heraldic shield, parted blue and red, a gold star across the parting
    outer = shield_outline(0.30, 0.70, 0.13, 0.33, 0.60)
    inner = shield_outline(0.33, 0.67, 0.16, 0.33, 0.565)
    om = shape(lambda d: d.polygon([P(x, y) for x, y in outer], fill=255))
    im = shape(lambda d: d.polygon([P(x, y) for x, y in inner], fill=255))
    glow_mask = om.filter(ImageFilter.MaxFilter(int(S * 0.05) | 1)).filter(ImageFilter.GaussianBlur(S * 0.03))
    put(image, solid((255, 214, 130, 255)), glow_mask, 0.45)
    put(image, gold_fill(0.13, 0.60), om)
    left = ImageChops.multiply(im, shape(lambda d: d.rectangle(B(0, 0, 0.5, 1), fill=255)))
    right = ImageChops.subtract(im, left)
    put(image, texture(vgrad((70, 120, 230, 255), (18, 40, 110, 255), 0.16, 0.57), 0.5, 41, 1.0), left)
    put(image, texture(vgrad((220, 60, 50, 255), (100, 14, 14, 255), 0.16, 0.57), 0.5, 43, 1.0), right)
    # light on the shield's upper left
    shine = shape(lambda d: d.polygon([P(0.34, 0.17), P(0.47, 0.17), P(0.36, 0.36)], fill=255)).filter(ImageFilter.GaussianBlur(S * 0.02))
    put(image, solid((255, 255, 255, 255)), ImageChops.multiply(shine, im), 0.25)
    put(image, solid(INK), shape(lambda d: d.line([P(0.5, 0.16), P(0.5, 0.57)], fill=255, width=int(S * 0.01))), 0.8)
    outline(image, im, int(S * 0.010))
    outline(image, om, int(S * 0.012))
    # rivets on the gold rim
    layer = Image.new("RGBA", (S, S), CLEAR)
    ld = ImageDraw.Draw(layer)
    for x, y in [(0.315, 0.145), (0.685, 0.145), (0.315, 0.32), (0.685, 0.32), (0.5, 0.583)]:
        r = 0.011
        ld.ellipse(B(x - r, y - r, x + r, y + r), fill=(80, 46, 10, 255))
        ld.ellipse(B(x - r * 0.7, y - r * 0.8, x + r * 0.5, y + r * 0.4), fill=(255, 236, 160, 255))
    image.alpha_composite(layer)
    sm = shape(lambda d: d.polygon(star_points(0.5, 0.355, 0.115), fill=255))
    put(image, solid((40, 20, 4, 255)), sm.filter(ImageFilter.GaussianBlur(S * 0.012)), 0.7)
    put(image, gold_fill(0.24, 0.46), sm)
    outline(image, sm, int(S * 0.010))
    sparkle(image, 0.385, 0.20, 0.07)


def cog_points(cx, cy, r_out, r_in, teeth=10):
    pts = []
    step = 2 * math.pi / teeth
    for i in range(teeth):
        a = i * step
        for da, r in [(-0.30, r_in), (-0.18, r_out), (0.18, r_out), (0.30, r_in)]:
            pts.append(P(cx + r * math.cos(a + da * step * 1.6), cy + r * math.sin(a + da * step * 1.6)))
    return pts


def professions(image):
    # a gold cog, a smith's hammer laid across it
    cx, cy = 0.5, 0.37
    cm = shape(lambda d: (d.polygon(cog_points(cx, cy, 0.235, 0.185), fill=255), d.ellipse(B(cx - 0.19, cy - 0.19, cx + 0.19, cy + 0.19), fill=255)))
    hole = shape(lambda d: d.ellipse(B(cx - 0.07, cy - 0.07, cx + 0.07, cy + 0.07), fill=255))
    cm = ImageChops.subtract(cm, hole)
    glow_mask = cm.filter(ImageFilter.MaxFilter(int(S * 0.05) | 1)).filter(ImageFilter.GaussianBlur(S * 0.03))
    put(image, solid((255, 214, 130, 255)), glow_mask, 0.45)
    put(image, texture(gold_fill(0.13, 0.61), 0.4, 51, 1.0), cm)
    ring = shape(lambda d: d.ellipse(B(cx - 0.13, cy - 0.13, cx + 0.13, cy + 0.13), outline=255, width=int(S * 0.012)))
    put(image, solid((120, 70, 14, 255)), ring, 0.8)
    outline(image, cm, int(S * 0.012))
    # the hammer: a wooden haft from lower left to upper right, a steel head across its top
    x0, y0, x1, y1 = 0.27, 0.66, 0.66, 0.20
    haft = shape(lambda d: d.polygon(bar(x0, y0, x1, y1, 0.024), fill=255))
    put(image, solid((0, 0, 0, 255)), haft.filter(ImageFilter.GaussianBlur(S * 0.012)), 0.6)
    put(image, texture(hgrad((176, 110, 56, 255), (84, 44, 18, 255), 0.27, 0.66), 0.9, 53, 0.8), haft)
    grip = shape(lambda d: [d.polygon(bar(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, x0 + (x1 - x0) * (t + 0.03), y0 + (y1 - y0) * (t + 0.03), 0.026), fill=255) for t in (0.04, 0.10, 0.16, 0.22)])
    put(image, solid((60, 30, 12, 255)), grip)
    outline(image, haft, int(S * 0.010))
    # the head: along the line at right angles to the haft
    dx, dy = x1 - x0, y1 - y0
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n           # along the haft
    px, py = -uy, ux                  # across it
    hx, hy = x1 - ux * 0.035, y1 - uy * 0.035
    head = shape(lambda d: d.polygon(bar(hx - px * 0.13, hy - py * 0.13, hx + px * 0.10, hy + py * 0.10, 0.055), fill=255))
    face = shape(lambda d: d.polygon(bar(hx - px * 0.15, hy - py * 0.15, hx - px * 0.11, hy - py * 0.11, 0.064), fill=255))
    steel = ImageChops.lighter(head, face)
    put(image, solid((0, 0, 0, 255)), steel.filter(ImageFilter.GaussianBlur(S * 0.014)), 0.6)
    put(image, texture(vgrad((236, 240, 248, 255), (92, 100, 116, 255), 0.08, 0.36), 0.4, 57, 1.0), steel)
    edge = shape(lambda d: d.polygon(bar(hx - px * 0.13, hy - py * 0.13, hx + px * 0.10, hy + py * 0.10, 0.014), fill=255))
    put(image, solid((255, 255, 255, 255)), ImageChops.multiply(edge, head).filter(ImageFilter.GaussianBlur(S * 0.004)), 0.35)
    outline(image, steel, int(S * 0.012))
    sparkle(image, hx - px * 0.15 - ux * 0.06, hy - py * 0.15 - uy * 0.06, 0.08)


LIBRARIES = {
    # ground light and dark, the halo, the book's cover from top to bottom, the emblem
    "LibForeverLoot": (((150, 84, 40, 255), (20, 10, 8, 255)), (255, 200, 110, 255), ((120, 40, 30, 255), (52, 14, 10, 255)), loot),
    "LibForeverFactions": (((50, 76, 150, 255), (8, 10, 24, 255)), (190, 210, 255, 255), ((40, 60, 120, 255), (14, 20, 48, 255)), factions),
    "LibForeverProfessions": (((44, 120, 96, 255), (6, 18, 14, 255)), (200, 255, 210, 255), ((40, 96, 60, 255), (12, 34, 20, 255)), professions),
}


def vignette(image):
    dark = radial((0, 0, 0, 0), (0, 0, 0, 255), 0.5, 0.46, 0.80)
    image.alpha_composite(Image.blend(solid(CLEAR), dark, 0.7))


def art(name):
    hue, light, cover, emblem = LIBRARIES[name]
    image = ground(hue)
    halo(image, light)
    book(image, cover)
    emblem(image)
    vignette(image)
    return image


def gold_frame(inner):
    """The art in a gold frame, bevelled: lit along its top and left, in shadow along the others."""
    f = 0.075
    image = solid(INK)
    bevel = [
        ([P(0, 0), P(1, 0), P(1 - f, f), P(f, f)], vgrad((255, 236, 160, 255), (196, 140, 46, 255), 0, f)),
        ([P(0, 0), P(f, f), P(f, 1 - f), P(0, 1)], hgrad((250, 222, 140, 255), (186, 128, 40, 255), 0, f)),
        ([P(0, 1), P(f, 1 - f), P(1 - f, 1 - f), P(1, 1)], vgrad((150, 96, 26, 255), (84, 48, 10, 255), 1 - f, 1)),
        ([P(1, 0), P(1, 1), P(1 - f, 1 - f), P(1 - f, f)], hgrad((140, 88, 22, 255), (90, 52, 12, 255), 1 - f, 1)),
    ]
    for points, fill in bevel:
        put(image, fill, shape(lambda d, p=points: d.polygon(p, fill=255)))
    image = texture(image, 0.35, 17, 1.0)
    d = ImageDraw.Draw(image)
    for t, color in [(0.004, INK), (f * 0.5, (255, 240, 190, 90)), (f - 0.006, INK)]:
        d.rectangle(B(t, t, 1 - t, 1 - t), outline=color, width=max(2, int(S * 0.006)))
    size = int((1 - 2 * f) * S)
    image.paste(inner.resize((size, size), Image.LANCZOS), (int(f * S), int(f * S)))
    d = ImageDraw.Draw(image)
    d.rectangle(B(f, f, 1 - f, 1 - f), outline=INK, width=max(2, int(S * 0.008)))
    for cx, cy in [(f / 2, f / 2), (1 - f / 2, f / 2), (f / 2, 1 - f / 2), (1 - f / 2, 1 - f / 2)]:
        r = f * 0.34
        d.polygon([P(cx, cy - r), P(cx + r, cy), P(cx, cy + r), P(cx - r, cy)], fill=(150, 60, 214, 255), outline=INK)
        d.polygon([P(cx, cy - r), P(cx + r * 0.5, cy - r * 0.5), P(cx, cy), P(cx - r * 0.5, cy - r * 0.5)], fill=(226, 150, 255, 255))
    return image


def main():
    tocs = [os.path.splitext(os.path.basename(p))[0] for p in glob.glob(os.path.join(ROOT, "*.toc"))]
    names = [n for n in tocs if n in LIBRARIES]
    if not names:
        sys.exit("No LibForever*.toc in " + os.path.abspath(ROOT))
    os.makedirs(os.path.join(ROOT, ".github"), exist_ok=True)
    gold_frame(art(names[0])).resize((400, 400), Image.LANCZOS).convert("RGB").save(os.path.join(ROOT, ".github", "logo.png"), optimize=True)


if __name__ == "__main__":
    main()
