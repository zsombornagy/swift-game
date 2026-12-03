#!/usr/bin/env python3
"""Draws the icon of the iPhone app, which has to be a PNG: a lantern at dusk, one character per pixel, in the game's palette."""
import math, pathlib, re, struct, zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "iOS/App/Assets.xcassets/AppIcon.appiconset/icon.png"
SIZE, SCALE = 32, 32  # 1024 pixels, as Apple wants it

# The left half. The right one is its mirror image, apart from the flame.
LANTERN = """
.............KKK
............KttT
...........KtKKK
...........KBK..
...........KBK..
............KKKK
...........KBttT
.........KKBBttt
........KBBBBBtt
.......KbbBBBBBB
.......KKKKKKKKK
........KBKyyyyy
........KBKyyyyy
........KBKyyyyy
........KBKyyyyy
........KBKyyyyy
........KBKyyyyy
........KBKyyyyy
........KBKyyyyy
........KBKyyyyy
.......KKKKKKKKK
.......KBttttttt
.......KbbBBBBBB
........KKKKKKKK
""".split()
FLAME = """
....y.....
....yy....
...yyYy...
...yYYy...
..yyYYYy..
..yYWWYy..
..yYWWYy..
..yYWWYy..
...yYYy...
""".split()

source = (ROOT / "Sources/EmberwickCore/Render/Palette.swift").read_text()
COLORS = {k: tuple(bytes.fromhex(v)) for k, v in re.findall(r'\("(.)", 0x([0-9A-Fa-f]{6})\)', source)}
# From the light to the edge, in even rings.
GLOW = [(0x6C, 0x3A, 0x40), (0x50, 0x2C, 0x40), (0x3A, 0x22, 0x3A), (0x29, 0x1B, 0x30), (0x1E, 0x16, 0x28)]

rows = [r + r[::-1] for r in LANTERN]
top = (SIZE - len(rows)) // 2
picture = []
for y in range(SIZE):
    line = []
    for x in range(SIZE):
        away = math.hypot(x - 15.5, y - (top + 15))
        c = GLOW[min(len(GLOW) - 1, int(max(0, away - 10.5) / 2.7))]
        mark = rows[y - top][x] if 0 <= y - top < len(rows) else "."
        fx, fy = x - 11, y - top - 11
        if mark == "y":
            # The glass is brightest around the flame.
            mark = "o" if math.hypot(x - 15.5, (y - top - 16) * 0.9) > 4.9 else "O"
            if 0 <= fy < len(FLAME) and 0 <= fx < 10 and FLAME[fy][fx] != ".": mark = FLAME[fy][fx]
        if mark != ".": c = COLORS[mark]
        line.append(c)
    picture.append(line)

raw = b"".join((b"\0" + b"".join(bytes(c) * SCALE for c in line)) * SCALE for line in picture)
chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE * SCALE, SIZE * SCALE, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
