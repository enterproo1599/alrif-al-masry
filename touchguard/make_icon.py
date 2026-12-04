#!/usr/bin/env python3
import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
SIZES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}


def chunk(typ, data):
    c = struct.pack(">I", len(data)) + typ + data
    c += struct.pack(">I", zlib.crc32(typ + data) & 0xFFFFFFFF)
    return c


def make_png(path, size):
    cx = cy = (size - 1) / 2.0
    radius = size * 0.46
    ring_width = max(1.0, size * 0.018)
    rows = []
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            d = math.hypot(x - cx, y - cy)
            r = g = b = a = 0
            if d <= radius:
                r, g, b, a = 21, 101, 192, 255
                for factor in (0.45, 0.68, 0.88):
                    rr = radius * factor
                    if abs(d - rr) <= ring_width:
                        r = g = b = 255
                        break
            row += bytes((r, g, b, a))
        rows.append(bytes(row))
    raw = b"".join(rows)
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


for density, size in SIZES.items():
    make_png(
        os.path.join(ROOT, "res", "mipmap-" + density, "ic_launcher.png"),
        size,
    )
print("icons written")
