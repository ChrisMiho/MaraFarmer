"""Generates media/trash.tga, the panel's trash-can button.

A white silhouette on transparency, 32 x 32, uncompressed 32-bit TGA (what the
game loads). The panel tints it, so it is drawn in white only. Shapes are
sampled 4 x 4 per pixel for soft edges. Run from the repo root:

    python scripts/make_icons.py
"""

import struct
from pathlib import Path

SIZE, SS = 32, 4


def inside(x, y):
    """Whether point (x, y), in pixels from the top-left, is part of the can."""
    # Handle on the lid: a small bar.
    if 12.5 <= x <= 19.5 and 4 <= y <= 7:
        return True
    # Lid: a wide bar.
    if 5 <= x <= 27 and 7 <= y <= 10.5:
        return True
    # Body: narrows towards the bottom, with three slits cut out.
    if 12 <= y <= 28:
        t = (y - 12) / 16
        left, right = 7 + 1.5 * t, 25 - 1.5 * t
        if left <= x <= right:
            for slit in (12.5, 16, 19.5):
                if slit - 0.9 <= x <= slit + 0.9 and 14.5 <= y <= 25.5:
                    return False
            return True
    return False


def main():
    pixels = bytearray()
    # TGA rows run bottom to top unless the descriptor says otherwise; set top-left.
    for py in range(SIZE):
        for px in range(SIZE):
            hits = sum(
                inside(px + (sx + 0.5) / SS, py + (sy + 0.5) / SS)
                for sx in range(SS)
                for sy in range(SS)
            )
            alpha = round(255 * hits / (SS * SS))
            pixels += bytes((255, 255, 255, alpha))  # BGRA
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    out = Path(__file__).resolve().parent.parent / "media" / "trash.tga"
    out.write_bytes(header + bytes(pixels))
    print("wrote", out)


if __name__ == "__main__":
    main()
