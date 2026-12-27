"""Draws the light behind a line on two (Media/Round.tga: white, its corners
round, cut in nine by UI.lua's ns.SetBand) and
the points of the maps (Media/Dot.tga, Square.tga, Diamond.tga): white,
tinted in game (Pins.lua), with a dark edge that keeps them readable on
parchment as on snow. 64 x 64, 32 bits, smoothed by sampling each pixel 64
times.

    python tools/make_dots.py
"""
import os
import struct

SIZE, SUB = 64, 8
C = SIZE / 2
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Media")


def dot(x, y):
    return 30 - (x * x + y * y) ** 0.5


def square(x, y):  # rounded corners
    r = 7
    dx, dy = abs(x) - (26 - r), abs(y) - (26 - r)
    out = (max(dx, 0) ** 2 + max(dy, 0) ** 2) ** 0.5 + min(max(dx, dy), 0)
    return r - out


def diamond(x, y):
    return (31 - abs(x) - abs(y)) * 0.7071


# how far inside the edge the dark line stops, then the white begins
EDGE = 7.0


def draw(name, inside):
    rows = []
    for py in range(SIZE):
        row = bytearray()
        for px in range(SIZE):
            cover = white = 0
            for sy in range(SUB):
                for sx in range(SUB):
                    d = inside(px + (sx + 0.5) / SUB - C, py + (sy + 0.5) / SUB - C)
                    if d > 0:
                        cover += 1
                        if d > EDGE:
                            white += 1
            n = SUB * SUB
            v = round(255 * white / cover) if cover else 0
            row += bytes((v, v, v, round(255 * cover / n)))
        rows.append(bytes(row))
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(head + b"".join(rows))  # top row first (0x28), as PortraitRing.tga


def draw_round(size, r):
    rows = []
    for py in range(size):
        row = bytearray()
        for px in range(size):
            cover = 0
            for sy in range(SUB):
                for sx in range(SUB):
                    x, y = px + (sx + 0.5) / SUB, py + (sy + 0.5) / SUB
                    dx, dy = max(r - x, x - size + r, 0), max(r - y, y - size + r, 0)
                    cover += dx * dx + dy * dy <= r * r
            row += bytes((255, 255, 255, round(255 * cover / (SUB * SUB))))
        rows.append(bytes(row))
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 0x28)
    with open(os.path.join(OUT, "Round.tga"), "wb") as f:
        f.write(head + b"".join(rows))


draw_round(32, 6)  # its corners: 6 of the game's units
draw("Dot.tga", dot)
draw("Square.tga", square)
draw("Diamond.tga", diamond)
