"""Genera los iconos del reloj y del iPhone sin dependencias: python3 watch/tools/icons.py"""
import os
import struct
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
WATCH = os.path.join(HERE, "../entry/src/main/resources/base/media")
PHONE = os.path.join(HERE, "../../ios/App/Assets.xcassets/AppIcon.appiconset")
ARROW = [(0.5, 0.18), (0.74, 0.76), (0.5, 0.62), (0.26, 0.76)]


def inside(x, y):
    hit = False
    for (x1, y1), (x2, y2) in zip(ARROW, ARROW[1:] + ARROW[:1]):
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            hit = not hit
    return hit


def png(size, full=False):
    rows = b""
    for py in range(size):
        rows += b"\0"
        for px in range(size):
            total = [0, 0, 0, 0]
            for s in range(9):
                x, y = (px + (s % 3 + 0.5) / 3) / size, (py + (s // 3 + 0.5) / 3) / size
                if full or (x - 0.5) ** 2 + (y - 0.5) ** 2 <= 0.25:
                    color = (255, 255, 255) if inside(x, y) else (47, 140, 255)
                    total = [total[i] + color[i] for i in range(3)] + [total[3] + 1]
            n = total[3]
            if full:  # la App Store no admite transparencia
                rows += bytes(t // 9 for t in total[:3])
            else:
                rows += bytes([t // n for t in total[:3]] + [n * 255 // 9]) if n else bytes(4)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", size, size, 8, 2 if full else 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def write(folder, name, data):
    with open(os.path.join(folder, name), "wb") as f:
        f.write(data)


# Tamaños que aceptó un Watch Fit 4; con otros la instalación puede fallar con error 40.
write(WATCH, "icon.png", png(104))
write(WATCH, "icon_small.png", png(92))
write(PHONE, "icon.png", png(1024, full=True))
