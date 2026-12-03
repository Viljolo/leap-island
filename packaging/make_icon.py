#!/usr/bin/env python3
"""Draw an Leap Island app icon into an iconset directory. No third-party libraries."""

from __future__ import annotations

import struct
import sys
import zlib
from pathlib import Path

SIZES = {
    "icon_16x16.png": 16,
    "icon_16x16@2x.png": 32,
    "icon_32x32.png": 32,
    "icon_32x32@2x.png": 64,
    "icon_128x128.png": 128,
    "icon_128x128@2x.png": 256,
    "icon_256x256.png": 256,
    "icon_256x256@2x.png": 512,
    "icon_512x512.png": 512,
    "icon_512x512@2x.png": 1024,
}


def clamp(value: float) -> float:
    if value < 0:
        return 0.0
    if value > 1:
        return 1.0
    return value


def smooth(edge0: float, edge1: float, value: float) -> float:
    if edge0 == edge1:
        return 1.0 if value < edge0 else 0.0
    span = clamp((value - edge0) / (edge1 - edge0))
    return span * span * (3 - 2 * span)


def mix(dst: tuple[int, int, int, int], src: tuple[int, int, int, int], coverage: float) -> tuple[int, int, int, int]:
    amount = src[3] / 255 * coverage
    return tuple(int(src[i] * amount + dst[i] * (1 - amount)) for i in range(3)) + (255,)


def capsule_sdf(px: float, py: float, x0: float, x1: float, cy: float, radius: float) -> float:
    cx = min(max(px, x0), x1)
    dx = px - cx
    dy = py - cy
    return (dx * dx + dy * dy) ** 0.5 - radius


def circle_sdf(px: float, py: float, cx: float, cy: float, radius: float) -> float:
    dx = px - cx
    dy = py - cy
    return (dx * dx + dy * dy) ** 0.5 - radius


def render(size: int) -> bytes:
    scale = 1.0 / size
    capsule_radius = 0.105 if size >= 64 else max(0.105, 2.4 / size)
    dot_radius = 0.034 if size >= 64 else max(0.034, 1.7 / size)
    raw = bytearray()
    for y in range(size):
        raw.append(0)
        py = (y + 0.5) / size
        shade = 22 + int(10 * (1 - py))
        for x in range(size):
            px = (x + 0.5) / size
            color = (shade, shade, shade + 2, 255)
            pill = smooth(scale, -scale, capsule_sdf(px, py, 0.22, 0.78, 0.52, capsule_radius))
            color = mix(color, (244, 241, 234, 255), pill)
            green = smooth(scale, -scale, circle_sdf(px, py, 0.36, 0.52, dot_radius))
            color = mix(color, (72, 214, 138, 255), green)
            amber = smooth(scale, -scale, circle_sdf(px, py, 0.64, 0.52, dot_radius))
            color = mix(color, (255, 186, 72, 255), amber)
            raw.extend(color)
    return write_png(size, size, bytes(raw))


def write_png(width: int, height: int, raw: bytes) -> bytes:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: make_icon.py AppIcon.iconset")
    destination = Path(sys.argv[1])
    destination.mkdir(parents=True, exist_ok=True)
    for name, size in SIZES.items():
        (destination / name).write_bytes(render(size))


if __name__ == "__main__":
    main()
