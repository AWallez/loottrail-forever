"""The area under every square of the two continents, from the game's own
terrain: what build_places.py puts a spawn in. Read from the game's files,
kept out of the addon (reprise/sources/client).

    python -I build_terrain.py <wow dir> <out dir>

terrain.bin: zlib of two grids (map 0, then map 1) of 1024 x 1024 area ids
(uint32), a square being 33.3 yards: row from the north, column from the west.
AreaTable.db2: the areas' parents and names.
"""
import array
import os
import struct
import sys
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from casc import Storage  # noqa: E402

PRODUCT = "wowf"
WDT = {0: 775971, 1: 782779}
AREA_TABLE = 1353545
SIDE = 64 * 16


def chunks(d, pos=0, end=None):
    end = len(d) if end is None else end
    while pos + 8 <= end:
        size = struct.unpack_from("<I", d, pos + 4)[0]
        yield d[pos:pos + 4][::-1], pos + 8, size
        pos += 8 + size


def main(wow, out):
    s = Storage(wow, PRODUCT)
    wdts = {m: s.read_ckey(s.root_lookup(fid=f)[0][2]) for m, f in WDT.items()}
    wanted = {}
    for m, d in wdts.items():
        for name, at, _ in chunks(d):
            if name == b"MAID":
                for k in range(4096):
                    f = struct.unpack_from("<I", d, at + 32 * k)[0]
                    if f:
                        wanted[f] = (m, k % 64, k // 64)
    # one pass over the root, instead of one a file
    keys, find = {}, set(wanted) | {AREA_TABLE}
    d = s.root
    hsize, version = struct.unpack_from("<II", d, 4)
    total, named = struct.unpack_from("<II", d, 12)
    pos = hsize
    while pos < len(d):
        if version >= 2:
            n, _, f1, f2 = struct.unpack_from("<IIII", d, pos)
            flags = f1 | f2 | (d[pos + 16] << 17)
            pos += 17
        else:
            n, flags, _ = struct.unpack_from("<III", d, pos)
            pos += 12
        deltas = struct.unpack_from("<%di" % n, d, pos)
        pos += 4 * n
        at, cur = pos, 0
        for k in range(n):
            f = cur + deltas[k]
            cur = f + 1
            if f in find:
                keys.setdefault(f, []).append(d[at + 16 * k:at + 16 * k + 16])
        pos += 16 * n + (0 if named != total and flags & 0x10000000 else 8 * n)

    def read(f):
        """A file, in the language installed; None when none is."""
        for key in keys.get(f, ()):
            try:
                return s.read_ckey(key)
            except KeyError:
                pass

    names = read(AREA_TABLE)
    if not names:
        sys.exit("no AreaTable in the game's files")
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "AreaTable.db2"), "wb") as fh:
        fh.write(names)
    grids = {m: array.array("I", bytes(4 * SIDE * SIDE)) for m in WDT}
    missing, t = 0, time.time()
    for i, (f, (m, tx, ty)) in enumerate(sorted(wanted.items())):
        a = read(f)
        if not a:
            missing += 1
            continue
        g = grids[m]
        for name, at, _ in chunks(a):
            if name == b"MCNK":
                ix, iy = struct.unpack_from("<II", a, at + 4)
                g[(ty * 16 + iy) * SIDE + tx * 16 + ix] = struct.unpack_from("<I", a, at + 0x34)[0]
        if i % 200 == 199:
            print("%d of %d, %d s" % (i + 1, len(wanted), time.time() - t), flush=True)
    with open(os.path.join(out, "terrain.bin"), "wb") as fh:
        fh.write(zlib.compress(b"".join(grids[m].tobytes() for m in sorted(grids)), 6))
    print("terrain: game %s, %d pieces, %d missing, %d areas" % (
        s.version, len(wanted), missing, len({v for g in grids.values() for v in g})))


if __name__ == "__main__":
    main(*sys.argv[1:3])
