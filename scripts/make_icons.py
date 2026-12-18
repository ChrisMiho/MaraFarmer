"""Generates media/trash.tga, the panel's trash-can button.

Drawn to sit beside the game's own header icons (the cog, the note, the
refresh arrows): warm gold shading from light at the top to deep at the
bottom, a dark brown outline, and dark slits in the body. 32 x 32,
uncompressed 32-bit TGA (what the game loads), sampled 4 x 4 per pixel for
soft edges. The colours are baked in; the panel does not tint it. Run from
the repo root:

    python scripts/make_icons.py
"""

import struct
from pathlib import Path

SIZE, SS = 32, 4
OUTLINE = 1.4  # px of dark edge around the can
TOP_GOLD = (255, 222, 96)
LOW_GOLD = (204, 124, 8)
EDGE = (38, 22, 6)


def can(x, y, grow=0.0, slits=True):
    """Whether (x, y), in pixels from the top-left, is on the can; `grow` widens it."""
    g = grow
    if 12.5 - g <= x <= 19.5 + g and 3.5 - g <= y <= 7 + g:  # handle
        return True
    if 5 - g <= x <= 27 + g and 7 - g <= y <= 10.5 + g:  # lid
        return True
    if 12 - g <= y <= 28.5 + g:  # body, narrowing to the bottom
        t = min(max((y - 12) / 16.5, 0), 1)
        left, right = 7 + 1.5 * t - g, 25 - 1.5 * t + g
        if left <= x <= right:
            if slits:
                for slit in (12.3, 16, 19.7):
                    if slit - 0.75 <= x <= slit + 0.75 and 14.5 <= y <= 26:
                        return False
            return True
    return False


def mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def main():
    pixels = bytearray()
    n = SS * SS
    for py in range(SIZE):
        for px in range(SIZE):
            fill = edge = 0
            for sx in range(SS):
                for sy in range(SS):
                    x, y = px + (sx + 0.5) / SS, py + (sy + 0.5) / SS
                    if can(x, y):
                        fill += 1
                    elif can(x, y, OUTLINE, slits=False):
                        edge += 1
            covered = fill + edge
            if covered == 0:
                pixels += bytes((0, 0, 0, 0))
                continue
            # A highlight on the lid and the left of the body, like lit metal.
            t = min(max((py - 3) / 25, 0), 1)
            gold = mix(TOP_GOLD, LOW_GOLD, t)
            if px <= 10 and py >= 12:
                gold = mix(gold, (255, 240, 170), 0.2)
            r, g, b = mix(EDGE, gold, fill / covered)
            pixels += bytes((b, g, r, round(255 * covered / n)))  # BGRA
    # Origin top-left (descriptor bit 5) with 8 alpha bits.
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    out = Path(__file__).resolve().parent.parent / "media" / "trash.tga"
    out.write_bytes(header + bytes(pixels))
    print("wrote", out)


if __name__ == "__main__":
    main()
