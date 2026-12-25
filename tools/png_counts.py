#!/usr/bin/env python3
"""Count tier-coloured armor HUD pixels in a `ctl screenshot` PNG (stdlib only).

The region is the left, lower part of the frame: the mod's ten armor icons
start at `guiWidth/2 - 91`, while the hearts above them are red and the food
row on the right is golden. An orange-dominant pixel is the jar's second
tier `#FF5500` after sprite tinting; the unmodded game draws no such pixel.
"""
from __future__ import annotations

import json
import struct
import sys
import zlib


def read_png(path: str) -> tuple[int, int, bytearray]:
    raw = open(path, "rb").read()
    if raw[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{path}: not a PNG")
    pos, idat, width, height, depth, colour, interlace = 8, bytearray(), 0, 0, 0, 0, 0
    while pos < len(raw):
        (n,) = struct.unpack(">I", raw[pos:pos + 4])
        kind = raw[pos + 4:pos + 8]
        body = raw[pos + 8:pos + 8 + n]
        pos += 12 + n
        if kind == b"IHDR":
            width, height, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat.extend(body)
        elif kind == b"IEND":
            break
    if depth != 8 or colour not in (2, 6) or interlace:
        raise ValueError(f"unsupported PNG depth={depth} colour={colour} interlace={interlace}")
    channels = 3 if colour == 2 else 4
    data = zlib.decompress(idat)
    stride = width * channels
    out = bytearray(stride * height)
    prev = bytearray(stride)
    at = 0
    for y in range(height):
        filt = data[at]
        at += 1
        row = bytearray(data[at:at + stride])
        at += stride
        for i in range(stride):
            a = row[i - channels] if i >= channels else 0
            b = prev[i]
            c = prev[i - channels] if i >= channels else 0
            if filt == 1:
                row[i] = (row[i] + a) & 0xFF
            elif filt == 2:
                row[i] = (row[i] + b) & 0xFF
            elif filt == 3:
                row[i] = (row[i] + ((a + b) >> 1)) & 0xFF
            elif filt == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pred = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                row[i] = (row[i] + pred) & 0xFF
            elif filt != 0:
                raise ValueError(f"bad PNG filter {filt}")
        out[y * stride:(y + 1) * stride] = row
        prev = row
    return width, height, out


def is_orange_tint(r: int, g: int, b: int) -> bool:
    """The #FF5500 tier tint over the grey armour sprite (dark orange ~80,16,0).

    The green channel must be clearly above blue and well below red, which
    excludes the red hearts drawn above the armour row.
    """
    return r > 50 and g > 8 and g < r * 0.75 and b < g * 0.6


def is_green_tint(r: int, g: int, b: int) -> bool:
    """The #00FF00 tier tint over the same sprite (dark green ~16,80,0).

    Red and blue must both be far below green: that keeps foliage behind the
    HUD (a grey-mixed green) out while the pure tint survives anti-aliasing.
    """
    return g > 40 and r < g * 0.35 and b < g * 0.35


def count(path: str) -> dict:
    width, height, pix = read_png(path)
    channels = 3 if len(pix) == width * height * 3 else 4
    x0, x1 = 0, int(width * 0.50)
    y0, y1 = int(height * 0.60), int(height * 0.97)
    orange = 0
    green = 0
    orange_points: list[tuple[int, int]] = []
    for y in range(y0, y1):
        row = y * width * channels
        for x in range(x0, x1):
            i = row + x * channels
            r, g, b = pix[i], pix[i + 1], pix[i + 2]
            a = pix[i + 3] if channels == 4 else 255
            if a < 64:
                continue
            if is_orange_tint(r, g, b):
                orange += 1
                orange_points.append((x, y))
            elif is_green_tint(r, g, b):
                green += 1
    # The five NONE slots at armour 30 are drawn as `armor_empty` sprites when
    # showEmptyArmorIcons is on. Their on-screen position depends on the game's
    # GUI scale, so anchor them to the five coloured icons the `orange` pass
    # already found: immediately to their right, on the same rows. The sprite
    # renders as dark *neutral* pixels (31,31,31 / 0,0,0); the world behind it
    # is blue-tinted (b - g >= 7) and is excluded. Baseline ~9 px, flags on
    # ~999 px, so the differential cannot pass vacuously.
    empty = 0
    empty_region = [0, 0, 0, 0]
    if orange_points:
        ax0 = max(x for x, _ in orange_points) + 1
        ax1 = min(width, ax0 + 130)
        ay0 = min(y for _, y in orange_points)
        ay1 = max(y for _, y in orange_points) + 1
        empty_region = [ax0, ay0, ax1, ay1]
        for y in range(ay0, ay1):
            row = y * width * channels
            for x in range(ax0, ax1):
                i = row + x * channels
                r, g, b = pix[i], pix[i + 1], pix[i + 2]
                a = pix[i + 3] if channels == 4 else 255
                if a >= 64 and abs(r - g) <= 3 and abs(g - b) <= 3 and r <= 35:
                    empty += 1
    return {
        "width": width,
        "height": height,
        "region": [x0, y0, x1, y1],
        "orange": orange,
        "green": green,
        "empty_region": empty_region,
        "empty": empty,
    }


def selftest() -> int:
    """The two tint predicates on representative pixels (exit 0 = pass)."""
    cases = [
        ("orange icon", is_orange_tint(80, 16, 0), True),
        ("green icon", is_green_tint(16, 80, 0), True),
        ("orange is not green", is_green_tint(80, 16, 0), False),
        ("green is not orange", is_orange_tint(16, 80, 0), False),
        ("red heart", is_orange_tint(200, 20, 20), False),
        ("red heart not green", is_green_tint(200, 20, 20), False),
        ("foliage not green", is_green_tint(60, 120, 40), False),
        ("sky not green", is_green_tint(50, 80, 200), False),
        ("grey sprite", is_orange_tint(100, 100, 100), False),
        ("dark neutral", is_green_tint(31, 31, 31), False),
    ]
    bad = 0
    for label, got, want in cases:
        if got != want:
            print(f"FAIL {label}: got {got}, want {want}")
            bad += 1
        else:
            print(f"ok   {label}")
    print(f"selftest: {len(cases) - bad}/{len(cases)}")
    return 1 if bad else 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["--selftest"]:
        sys.exit(selftest())
    print(json.dumps(count(sys.argv[1])))
