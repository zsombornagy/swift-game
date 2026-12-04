"""Turns the .bmp files of one folder into .png files in another. Needs nothing but Python."""
import struct, sys, zlib
from pathlib import Path


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def convert(bmp):
    start, = struct.unpack_from("<I", bmp, 10)
    width, height, _, bits = struct.unpack_from("<iiHH", bmp, 18)
    size = bits // 8
    stride = (width * size + 3) // 4 * 4
    rows = []
    for y in range(abs(height)):
        at = start + (height - 1 - y if height > 0 else y) * stride
        line = bmp[at:at + width * size]
        row = bytearray(width * 3)
        row[0::3], row[1::3], row[2::3] = line[2::size], line[1::size], line[0::size]
        rows.append(bytes(row))

    def png(depth, color, extra, lines):
        head = struct.pack(">IIBBBBB", width, abs(height), depth, color, 0, 0, 0)
        return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + extra + chunk(b"IDAT", zlib.compress(b"".join(lines), 9)) + chunk(b"IEND", b"")

    # Pixel art with few colors is smallest as numbers of colors, and the rest as differences between neighbors.
    plain = [b"\0" + r for r in rows]
    up, before = [], bytes(width * 3)
    left = [b"\1" + bytes((r[i] - (r[i - 3] if i > 2 else 0)) & 255 for i in range(len(r))) for r in rows]
    for r in rows:
        up.append(b"\2" + bytes((a - b) & 255 for a, b in zip(r, before)))
        before = r
    # For each row, whichever has the smallest differences.
    mixed = [min(a, b, key=lambda line: sum(min(v, 256 - v) for v in line[1:])) for a, b in zip(left, up)]
    out = [png(8, 2, b"", lines) for lines in (plain, mixed)]
    colors = sorted({r[i:i + 3] for r in rows for i in range(0, len(r), 3)})
    if len(colors) <= 256:
        number = {c: k for k, c in enumerate(colors)}
        out.append(png(8, 3, chunk(b"PLTE", b"".join(colors)), [b"\0" + bytes(number[r[i:i + 3]] for i in range(0, len(r), 3)) for r in rows]))
    return min(out, key=len)


source, target = Path(sys.argv[1]), Path(sys.argv[2])
target.mkdir(parents=True, exist_ok=True)
for f in sorted(source.glob("*.bmp")):
    png = convert(f.read_bytes())
    (target / (f.stem + ".png")).write_bytes(png)
    print(f"{target / f.stem}.png: {len(png) // 1024} KB")
