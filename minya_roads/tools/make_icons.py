#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Brand icon generator for Minya West-West Roads (مدقات غرب غرب المنيا).

Everything is drawn from scratch with Pillow, deterministically (no random
values), on a 4x supersampled canvas and then reduced with LANCZOS.  The same
master artwork is reused for the launcher icons and the transparent logo mark.

Outputs (path relative to the project root):
    build/logo_master_square.png       1024  (opaque master, preview)
    build/logo_master_circle.png       1024  (transparent-outside master)
    app/res/mipmap-{mdpi..xxxhdpi}/ic_launcher.png
    app/res/mipmap-{mdpi..xxxhdpi}/ic_launcher_round.png
    app/res/drawable-nodpi/logo_mark.png  512 transparent-outside circle
    app/assets/kmz_icons/{st_major,test_pass,test_fail,test_pending}.png 48

Usage:  python3 tools/make_icons.py
"""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "app" / "res"
ASSETS = ROOT / "app" / "assets"
KMZ_ICONS = ASSETS / "kmz_icons"
BUILD = ROOT / "build"

# ---------------------------------------------------------------------------
# Palette
# ---------------------------------------------------------------------------
NAVY = (6, 13, 24)
NAVY_SOFT = (10, 21, 38)
GOLD = (229, 174, 79)
GOLD_LIGHT = (247, 215, 154)
GOLD_DEEP = (168, 109, 28)
GOLD_DARKEST = (122, 77, 17)
TEAL = (45, 212, 191)
TEAL_LIGHT = (94, 234, 212)
WHITE = (255, 255, 255)
GREEN = (34, 197, 94)
GREEN_DARK = (21, 128, 61)
RED = (239, 68, 68)
RED_DARK = (185, 28, 28)
AMBER = (245, 158, 11)
AMBER_DARK = (180, 83, 9)

# ---------------------------------------------------------------------------
# Master geometry
# ---------------------------------------------------------------------------
S = 1024          # final master size
SS = 3            # supersampling factor (3x is plenty after LANCZOS)
C = S * SS        # working canvas
CX = CY = C // 2  # canvas centre
BG_RADIUS = 504 * SS
RING_RADIUS = 446 * SS
DASH_RADIUS = 408 * SS


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------
def rgba(color, alpha=255):
    """Return a 4-tuple colour from an RGB tuple plus alpha."""
    return (color[0], color[1], color[2], alpha)


def circle_mask(size, radius, centre=None):
    """Antialiased (by supersampling) filled-circle mask."""
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    cx, cy = centre if centre else (size / 2, size / 2)
    draw.ellipse([cx - radius, cy - radius, cx + radius, cy + radius], fill=255)
    return mask


def ellipse_box(radius, centre=(CX, CY)):
    cx, cy = centre
    return [cx - radius, cy - radius, cx + radius, cy + radius]


def mix(col_a, col_b, t):
    t = max(0.0, min(1.0, t))
    return tuple(round(a + (b - a) * t) for a, b in zip(col_a, col_b))


def sample_stops(t, stops):
    """Interpolate a list of (position, rgb) stops at position t."""
    t = max(0.0, min(1.0, t))
    for i in range(len(stops) - 1):
        p0, c0 = stops[i]
        p1, c1 = stops[i + 1]
        if t <= p1:
            local = 0.0 if p1 == p0 else (t - p0) / (p1 - p0)
            return mix(c0, c1, local)
    return stops[-1][1]


def radial_gradient(size, centre_rel, radius_rel, stops, preview=384):
    """
    Smooth radial gradient.  Built small (fast per-pixel loop) and upscaled to
    the requested size; gradients have no hard edges so this is lossless enough.
    centre_rel / radius_rel are fractions of the canvas size.
    """
    small = Image.new("RGB", (preview, preview))
    px = small.load()
    cx = centre_rel[0] * preview
    cy = centre_rel[1] * preview
    radius = radius_rel * preview
    for y in range(preview):
        for x in range(preview):
            dist = ((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2) ** 0.5
            px[x, y] = sample_stops(dist / radius, stops)
    return small.resize((size, size), Image.LANCZOS)


def vertical_gradient(size, y0, y1, stops):
    """Vertical linear gradient stretched over the whole square image."""
    strip = Image.new("RGB", (1, max(2, int(size))), stops[0][1])
    px = strip.load()
    for y in range(strip.height):
        t = (y - y0) / max(1.0, (y1 - y0))
        px[0, y] = sample_stops(t, stops)
    return strip.resize((size, size), Image.LANCZOS)


def bezier_points(p0, p1, p2, steps=180):
    """Sample a quadratic Bezier curve."""
    pts = []
    for i in range(steps + 1):
        t = i / steps
        u = 1.0 - t
        pts.append((
            u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
            u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1],
        ))
    return pts


def stroke_mask(points, width):
    """Draw a thick polyline with rounded joins and caps into an L mask."""
    mask = Image.new("L", (C, C), 0)
    draw = ImageDraw.Draw(mask)
    int_points = [(int(round(x)), int(round(y))) for x, y in points]
    draw.line(int_points, fill=255, width=int(width), joint="curve")
    r = width / 2.0
    for x, y in int_points:  # round caps / joins
        draw.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return mask


def tinted(mask, color, alpha=255, blur=0):
    """Colourise a mask into an RGBA layer."""
    layer = Image.new("RGBA", (C, C), rgba(color, 0))
    if alpha < 255:
        mask = mask.point(lambda v: int(v * alpha / 255))
    layer.putalpha(mask)
    if blur:
        layer = layer.filter(ImageFilter.GaussianBlur(blur))
    return layer


def offset_mask(mask, dx=0, dy=0):
    """Move a mask inside its canvas (keeps the same dimensions)."""
    moved = Image.new("L", (C, C), 0)
    moved.paste(mask, (int(dx), int(dy)))
    return moved


def dashed_polyline(points, width, on, off, color, radius=0.0):
    """Draw dashes along an arbitrary polyline on an RGBA layer."""
    layer = Image.new("RGBA", (C, C), rgba(color, 0))
    draw = ImageDraw.Draw(layer)
    pattern = on + off
    travelled = 0.0
    for (x0, y0), (x1, y1) in zip(points[:-1], points[1:]):
        seg_len = ((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5
        if seg_len <= 0:
            continue
        ux, uy = (x1 - x0) / seg_len, (y1 - y0) / seg_len
        pos = 0.0
        while pos < seg_len:
            phase = (travelled + pos) % pattern
            if phase < on:  # inside a dash
                dash_left = on - phase
                length = min(dash_left, seg_len - pos)
                ax, ay = x0 + ux * pos, y0 + uy * pos
                bx, by = x0 + ux * (pos + length), y0 + uy * (pos + length)
                draw.line([(ax, ay), (bx, by)], fill=rgba(color, 255),
                          width=int(width))
                if width:
                    for px, py in ((ax, ay), (bx, by)):
                        draw.ellipse(
                            [px - width / 2, py - width / 2,
                             px + width / 2, py + width / 2],
                            fill=rgba(color, 255))
                pos += length
            else:  # inside a gap; jump to the next dash
                pos += min(pattern - phase, seg_len - pos)
        travelled += seg_len
    if radius:
        layer = layer.filter(ImageFilter.GaussianBlur(radius))
    return layer


# ---------------------------------------------------------------------------
# Backgrounds
# ---------------------------------------------------------------------------
BG_STOPS = [
    (0.00, (18, 36, 60)),    # soft navy glow behind the mark
    (0.34, (12, 25, 44)),
    (0.62, (8, 17, 31)),
    (0.84, (6, 12, 22)),
    (1.00, (3, 7, 13)),
]


def make_background(shape):
    """Deep navy radial background.  'square' is full-bleed, 'circle' masked."""
    gradient = radial_gradient(
        C, centre_rel=(0.50, 0.43), radius_rel=0.84, stops=BG_STOPS
    ).convert("RGBA")

    if shape == "circle":
        base = Image.new("RGBA", (C, C), (0, 0, 0, 0))
        base.paste(gradient, (0, 0), circle_mask(C, BG_RADIUS))
        return base
    return gradient


# ---------------------------------------------------------------------------
# Logo elements
# ---------------------------------------------------------------------------
def draw_rings(base):
    """Outer gold ring with a soft halo + inner dashed ring."""
    # Halo
    halo = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    hd.ellipse(ellipse_box(RING_RADIUS), outline=rgba(GOLD, 60),
               width=int(24 * SS))
    base = Image.alpha_composite(base, halo.filter(
        ImageFilter.GaussianBlur(18 * SS)))

    # Solid ring
    ring = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    rd.ellipse(ellipse_box(RING_RADIUS), outline=rgba(GOLD, 255),
               width=int(11 * SS))
    # Warm highlight along the top of the ring
    rd.arc(ellipse_box(RING_RADIUS), start=196, end=344,
           fill=rgba(GOLD_LIGHT, 220), width=int(5 * SS))
    base = Image.alpha_composite(base, ring)

    # Inner dashed ring
    dashes = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    dd = ImageDraw.Draw(dashes)
    count = 56
    step = 360.0 / count
    for i in range(count):
        a0 = i * step + 1.0
        dd.arc(ellipse_box(DASH_RADIUS), start=a0, end=a0 + 3.0,
               fill=rgba(GOLD, 205), width=int(5 * SS))
    base = Image.alpha_composite(base, dashes)
    return base


def draw_sun(base):
    """Warm sun in the upper-right corner."""
    sun_c = (int(0.715 * C), int(0.305 * C))

    # Soft glow
    glow = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse(ellipse_box(126 * SS, sun_c), fill=rgba(GOLD_LIGHT, 65))
    base = Image.alpha_composite(base, glow.filter(
        ImageFilter.GaussianBlur(42 * SS)))

    # Disc with a bright core
    disc = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    dc = ImageDraw.Draw(disc)
    dc.ellipse(ellipse_box(52 * SS, sun_c), fill=rgba(GOLD, 255))
    dc.ellipse(ellipse_box(42 * SS, sun_c), fill=rgba(GOLD_LIGHT, 255))
    dc.ellipse(ellipse_box(30 * SS, sun_c), fill=rgba((255, 231, 176), 255))
    # Thin corona
    dc.ellipse(ellipse_box(64 * SS, sun_c), outline=rgba(GOLD_LIGHT, 130),
               width=int(2.5 * SS))
    base = Image.alpha_composite(base, disc)
    return base


def draw_horizon(base):
    """Teal horizon curve sweeping across the lower half, bulging upward."""
    curve = bezier_points(
        (int(0.155 * C), int(0.685 * C)),
        (int(0.500 * C), int(0.520 * C)),
        (int(0.845 * C), int(0.685 * C)),
        steps=220,
    )
    pts = [(int(x), int(y)) for x, y in curve]

    # Glow
    glow = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.line(pts, fill=rgba(TEAL, 70), width=int(30 * SS), joint="curve")
    base = Image.alpha_composite(base, glow.filter(
        ImageFilter.GaussianBlur(22 * SS)))

    # Main line + thin light edge
    line = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    ld = ImageDraw.Draw(line)
    ld.line(pts, fill=rgba(TEAL, 255), width=int(8 * SS), joint="curve")
    ld.line(pts, fill=rgba(TEAL_LIGHT, 230), width=int(2.5 * SS),
            joint="curve")
    base = Image.alpha_composite(base, line)

    # Faint second horizon line below, for depth
    curve2 = bezier_points(
        (int(0.225 * C), int(0.735 * C)),
        (int(0.500 * C), int(0.615 * C)),
        (int(0.775 * C), int(0.735 * C)),
        steps=160,
    )
    pts2 = [(int(x), int(y)) for x, y in curve2]
    faint = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    fd = ImageDraw.Draw(faint)
    fd.line(pts2, fill=rgba(TEAL, 90), width=int(3 * SS), joint="curve")
    base = Image.alpha_composite(base, faint)
    return base


def draw_palm(base):
    """Small stylised palm tree on the lower-left horizon."""
    colour = GOLD_LIGHT
    layer = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    # Trunk: gentle two-segment curve, base at the horizon
    trunk = bezier_points(
        (int(0.208 * C), int(0.720 * C)),
        (int(0.196 * C), int(0.655 * C)),
        (int(0.228 * C), int(0.590 * C)),
        steps=60,
    )
    trunk_pts = [(int(x), int(y)) for x, y in trunk]
    d.line(trunk_pts, fill=rgba(colour, 245), width=int(11 * SS),
           joint="curve")
    for x, y in (trunk_pts[0], trunk_pts[-1]):  # rounded caps
        d.ellipse([x - 5.5 * SS, y - 5.5 * SS,
                   x + 5.5 * SS, y + 5.5 * SS], fill=rgba(colour, 245))

    top = trunk_pts[-1]
    # Six fronds as quadratic curves radiating from the crown
    fronds = [
        ((0.145 * C, 0.612 * C), (0.170 * C, 0.555 * C), (0.215 * C, 0.575 * C)),
        ((0.160 * C, 0.548 * C), (0.195 * C, 0.505 * C), (0.238 * C, 0.540 * C)),
        ((0.208 * C, 0.515 * C), (0.238 * C, 0.488 * C), (0.268 * C, 0.535 * C)),
        ((0.250 * C, 0.530 * C), (0.286 * C, 0.520 * C), (0.305 * C, 0.575 * C)),
        ((0.262 * C, 0.570 * C), (0.310 * C, 0.575 * C), (0.320 * C, 0.625 * C)),
        ((0.180 * C, 0.590 * C), (0.150 * C, 0.640 * C), (0.155 * C, 0.672 * C)),
    ]
    for (cx, cy), (mx, my), (ex, ey) in fronds:
        pts = bezier_points(
            (top[0], top[1]), (int(mx), int(my)),
            (int(ex), int(ey)), steps=40,
        )
        ipts = [(int(x), int(y)) for x, y in pts]
        d.line(ipts, fill=rgba(colour, 235), width=int(8 * SS), joint="curve")
        ex_i, ey_i = ipts[-1]
        d.ellipse([ex_i - 4 * SS, ey_i - 4 * SS,
                   ex_i + 4 * SS, ey_i + 4 * SS], fill=rgba(colour, 235))

    # Dates at the crown
    for dx, dy, r in ((-9, 3, 6), (7, 5, 5.5), (-1, 11, 5)):
        px = top[0] + dx * SS
        py = top[1] + dy * SS
        d.ellipse([px - r * SS, py - r * SS,
                   px + r * SS, py + r * SS], fill=rgba(GOLD, 245))

    base = Image.alpha_composite(base, layer.filter(
        ImageFilter.GaussianBlur(0)))
    return base


def draw_m(base):
    """Bold gold M-shaped road ribbon with a dashed centre line."""
    # Outer legs slightly wider at the base, like a real road perspective.
    points = [
        (int(0.338 * C), int(0.790 * C)),   # bottom-left
        (int(0.352 * C), int(0.486 * C)),   # top-left peak
        (int(0.500 * C), int(0.676 * C)),   # centre valley
        (int(0.648 * C), int(0.486 * C)),   # top-right peak
        (int(0.662 * C), int(0.790 * C)),   # bottom-right
    ]
    road_w = int(84 * SS)
    outline_w = road_w + int(16 * SS)

    outer = stroke_mask(points, outline_w)
    inner = stroke_mask(points, road_w)

    # Warm glow around the ribbon
    glow = tinted(outer, GOLD, alpha=80, blur=26 * SS)
    base = Image.alpha_composite(base, glow)

    # Drop shadow (offset down-right)
    shadow = tinted(offset_mask(outer, 0, int(14 * SS)), (0, 0, 0),
                    alpha=120, blur=14 * SS)
    base = Image.alpha_composite(base, shadow)

    # Dark gold edge
    edge = tinted(outer, GOLD_DARKEST)
    base = Image.alpha_composite(base, edge)

    # Gold gradient fill
    grad = vertical_gradient(
        C, int(0.450 * C), int(0.820 * C),
        [(0.00, GOLD_LIGHT), (0.35, GOLD), (0.72, (205, 143, 53)),
         (1.00, (170, 108, 30))],
    ).convert("RGBA")
    fill_layer = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    fill_layer.paste(grad, (0, 0), inner)
    base = Image.alpha_composite(base, fill_layer)

    # Thin inner highlight along the top-left edge of the strokes
    highlight = stroke_mask(points, int(10 * SS))
    highlight = offset_mask(highlight, int(-1.0 * SS), int(-2.0 * SS))
    highlight = highlight.point(lambda v: int(v * 55 / 255))
    base = Image.alpha_composite(base, tinted(highlight, (255, 244, 214)))
    # (tinted above already uses the reduced mask; keep it very subtle)

    # Dashed centre line, follows the same polyline
    dashes = dashed_polyline(
        [(x, y) for x, y in points],
        width=10 * SS, on=26 * SS, off=24 * SS, color=(8, 17, 31),
        radius=0.6 * SS,
    )
    base = Image.alpha_composite(base, dashes)
    return base


def add_vignette(base):
    """Subtle warm rim light + cool corner darkening for premium depth."""
    overlay = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    d.ellipse(ellipse_box(RING_RADIUS + 18 * SS), outline=rgba(GOLD, 26),
              width=int(10 * SS))
    overlay = overlay.filter(ImageFilter.GaussianBlur(22 * SS))
    return Image.alpha_composite(base, overlay)


# ---------------------------------------------------------------------------
# Compose masters
# ---------------------------------------------------------------------------
def build_artwork():
    """Draw the reusable mark once on transparency (same for all icons)."""
    art = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    art = draw_rings(art)
    art = draw_sun(art)
    art = draw_horizon(art)
    art = draw_palm(art)
    art = draw_m(art)
    art = add_vignette(art)
    return art


def build_master(shape, artwork):
    base = make_background(shape)
    base = Image.alpha_composite(base, artwork)
    return base.resize((S, S), Image.LANCZOS)


# ---------------------------------------------------------------------------
# Android launcher icons
# ---------------------------------------------------------------------------
MIPMAPS = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}


def write_launcher_icons(square_master, circle_master):
    generated = []
    for folder, size in MIPMAPS.items():
        out_dir = RES / folder
        out_dir.mkdir(parents=True, exist_ok=True)

        square = square_master.resize((size, size), Image.LANCZOS)
        square.save(out_dir / "ic_launcher.png", "PNG", optimize=True)
        generated.append(out_dir / "ic_launcher.png")

        round_icon = circle_master.resize((size, size), Image.LANCZOS)
        round_icon.save(out_dir / "ic_launcher_round.png", "PNG",
                        optimize=True)
        generated.append(out_dir / "ic_launcher_round.png")
    return generated


def write_logo_mark(circle_master):
    out_dir = RES / "drawable-nodpi"
    out_dir.mkdir(parents=True, exist_ok=True)
    path = out_dir / "logo_mark.png"
    circle_master.resize((512, 512), Image.LANCZOS).save(
        path, "PNG", optimize=True)
    return path


# ---------------------------------------------------------------------------
# KMZ placemark icons (48x48, transparent)
# ---------------------------------------------------------------------------
def kmz_canvas(scale=8):
    size = 48 * scale
    return Image.new("RGBA", (size, size), (0, 0, 0, 0)), scale


def rounded_line(draw, pts, fill, width):
    draw.line(pts, fill=fill, width=width, joint="curve")
    r = width / 2
    for x, y in (pts[0], pts[-1]):
        draw.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def build_st_major(scale=8):
    """Gold/teal diamond station marker with a small centre dot."""
    img, k = kmz_canvas(scale)
    d = ImageDraw.Draw(img)

    def p(x, y):
        return (x * k, y * k)

    # Soft shadow under the diamond
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse(
        [10 * k, 42 * k, 38 * k, 47 * k], fill=(0, 0, 0, 90))
    img = Image.alpha_composite(img, shadow.filter(
        ImageFilter.GaussianBlur(1.4 * k)))
    d = ImageDraw.Draw(img)

    # Gold diamond with a light upper-left facet
    diamond = [p(24, 3), p(45, 24), p(24, 45), p(3, 24)]
    d.polygon(diamond, fill=rgba(GOLD, 255))
    d.line([p(24, 3), p(3, 24), p(24, 45)], fill=rgba(GOLD_LIGHT, 210),
           width=int(1.6 * k))
    d.line(diamond + [diamond[0]], fill=rgba(GOLD_DARKEST, 255),
           width=int(1.8 * k), joint="curve")

    # Navy inset diamond
    inset = [p(24, 8.5), p(39.5, 24), p(24, 39.5), p(8.5, 24)]
    d.polygon(inset, fill=rgba((8, 17, 31), 255))
    d.line(inset + [inset[0]], fill=rgba(GOLD, 190),
           width=int(1.1 * k), joint="curve")

    # Teal station disc + white dot
    d.ellipse([17 * k, 17 * k, 31 * k, 31 * k], fill=rgba(TEAL, 255))
    d.ellipse([17 * k, 17 * k, 31 * k, 31 * k],
              outline=rgba(TEAL_LIGHT, 235), width=int(1.2 * k))
    d.ellipse([21.8 * k, 21.8 * k, 26.2 * k, 26.2 * k],
              fill=rgba(WHITE, 255))
    return img.resize((48, 48), Image.LANCZOS)


def build_round_status(kind, scale=8):
    """Shared circular badge for pass / fail / pending markers."""
    img, k = kmz_canvas(scale)
    d = ImageDraw.Draw(img)

    def p(x, y):
        return (x * k, y * k)

    fills = {
        "pass": (GREEN, GREEN_DARK),
        "fail": (RED, RED_DARK),
        "pending": (AMBER, AMBER_DARK),
    }
    fill, ring = fills[kind]

    # Subtle dark halo keeps the icon readable on light satellite imagery
    d.ellipse([2 * k, 2 * k, 46 * k, 46 * k], fill=rgba((0, 0, 0), 70))
    d.ellipse([3 * k, 3 * k, 45 * k, 45 * k], fill=rgba(fill, 255))
    d.ellipse([3 * k, 3 * k, 45 * k, 45 * k],
              outline=rgba(ring, 255), width=int(1.4 * k))

    # Glossy top highlight
    gloss = Image.new("RGBA", img.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(gloss)
    gd.ellipse([8 * k, 5.5 * k, 40 * k, 28 * k], fill=rgba(WHITE, 34))
    img = Image.alpha_composite(img, gloss.filter(
        ImageFilter.GaussianBlur(1.2 * k)))
    d = ImageDraw.Draw(img)

    stroke = int(4.6 * k)
    if kind == "pass":
        # White check
        rounded_line(d, [p(14, 24.5), p(21, 31.5), p(34.5, 16.5)],
                     rgba(WHITE, 255), stroke)
    elif kind == "fail":
        # White X
        rounded_line(d, [p(15, 15), p(33, 33)], rgba(WHITE, 255), stroke)
        rounded_line(d, [p(33, 15), p(15, 33)], rgba(WHITE, 255), stroke)
    else:
        # White hourglass
        d.polygon([p(14.5, 14), p(33.5, 14), p(24, 25)],
                  fill=rgba(WHITE, 255))
        d.polygon([p(24, 23), p(33.5, 34), p(14.5, 34)],
                  fill=rgba(WHITE, 255))
        # Thin amber split in the middle keeps the glass shape legible
        d.line([p(20.5, 24), p(27.5, 24)], fill=rgba(fill, 255),
               width=int(1.4 * k))
        d.line([p(14.5, 14), p(33.5, 14)], fill=rgba(WHITE, 255),
               width=int(1.6 * k))
        d.line([p(14.5, 34), p(33.5, 34)], fill=rgba(WHITE, 255),
               width=int(1.6 * k))
    return img.resize((48, 48), Image.LANCZOS)


def write_kmz_icons():
    KMZ_ICONS.mkdir(parents=True, exist_ok=True)
    builders = {
        "st_major.png": build_st_major(),
        "test_pass.png": build_round_status("pass"),
        "test_fail.png": build_round_status("fail"),
        "test_pending.png": build_round_status("pending"),
    }
    generated = []
    for name, image in builders.items():
        path = KMZ_ICONS / name
        image.save(path, "PNG", optimize=True)
        generated.append(path)
    return generated


# ---------------------------------------------------------------------------
# Verification + main
# ---------------------------------------------------------------------------
EXPECTED_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}


def verify(paths):
    errors = []
    for path in paths:
        if not path.exists():
            errors.append(f"missing: {path}")
            continue
        with Image.open(path) as img:
            img.load()
            if img.size[0] != img.size[1]:
                errors.append(f"not square: {path} {img.size}")
            if img.mode != "RGBA":
                errors.append(f"unexpected mode: {path} {img.mode}")

    for folder, size in EXPECTED_SIZES.items():
        for name in ("ic_launcher.png", "ic_launcher_round.png"):
            path = RES / folder / name
            if not path.exists():
                errors.append(f"missing: {path}")
                continue
            with Image.open(path) as img:
                if img.size != (size, size):
                    errors.append(
                        f"wrong size: {path} {img.size} != {(size, size)}")

    with Image.open(RES / "drawable-nodpi" / "logo_mark.png") as img:
        if img.size != (512, 512):
            errors.append(f"wrong logo size: {img.size}")

    for name in ("st_major.png", "test_pass.png", "test_fail.png",
                 "test_pending.png"):
        path = KMZ_ICONS / name
        if path.exists():
            with Image.open(path) as img:
                if img.size != (48, 48):
                    errors.append(f"wrong kmz size: {path} {img.size}")
                if img.mode != "RGBA":
                    errors.append(f"kmz not RGBA: {path} {img.mode}")

    return errors


def main():
    BUILD.mkdir(parents=True, exist_ok=True)

    print("Drawing 1024x1024 masters (4x supersampled)...")
    artwork = build_artwork()
    square_master = build_master("square", artwork)
    circle_master = build_master("circle", artwork)

    # Keep the masters around so future tweaks can be previewed quickly.
    square_master.save(BUILD / "logo_master_square.png", "PNG",
                       optimize=True)
    circle_master.save(BUILD / "logo_master_circle.png", "PNG",
                       optimize=True)

    print("Writing launcher icons...")
    launcher_files = write_launcher_icons(square_master, circle_master)
    logo = write_logo_mark(circle_master)

    print("Writing KMZ placemark icons...")
    kmz_files = write_kmz_icons()

    files = launcher_files + [logo] + kmz_files
    errors = verify(files)

    print("\nGenerated files")
    print("-" * 66)
    for path in sorted(files):
        with Image.open(path) as img:
            rel = path.relative_to(ROOT)
            print(f"{str(rel):58s} {img.size[0]:4d}x{img.size[1]:<4d} {img.mode}")
    print("-" * 66)
    print(f"Total: {len(files)} files")

    if errors:
        print("\nVerification FAILED:")
        for err in errors:
            print("  -", err)
        raise SystemExit(1)

    print("Verification OK: all sizes, modes and square dimensions match.")


if __name__ == "__main__":
    main()
