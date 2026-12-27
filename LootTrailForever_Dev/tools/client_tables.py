r"""What the tools need from the game's own files, kept in client/ so that they
work without the game: the locks, the factions, the areas, and the area under
every square of the two continents (terrain.bin, build_terrain.py).

After a game update, on a computer with the game:

    python -I build_terrain.py "<World of Warcraft>" <folder>
    python -I client_tables.py "<World of Warcraft>" <folder>

The first writes terrain.bin and AreaTable.db2 in <folder>; the second adds the
two other tables and brings client/ up to date from the folder. With the folder
alone, client_tables.py reads what is already in it."""
import array
import json
import os
import shutil
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
CLIENT = os.path.join(HERE, "client")
FILES = {"Lock.db2": 1343608, "FactionTemplate.db2": 1361579}  # WoWDBDefs' manifest


def rows(name):
    with open(os.path.join(CLIENT, name + ".json"), encoding="utf-8") as f:
        return {int(k): v for k, v in json.load(f).items()}


def locks():
    """lock -> what opens it: [(type, index, skill)]."""
    return {k: [tuple(x) for x in v] for k, v in rows("locks").items()}


def factions():
    """faction template -> its faction, its groups, those it helps and fights."""
    names = ("faction", "group", "friend", "enemy", "enemies", "friends")
    return {k: dict(zip(names, v)) for k, v in rows("factions").items()}


def areas():
    """area -> (parent, continent, name)."""
    return rows("areas")


def grid():
    with open(os.path.join(CLIENT, "terrain.bin"), "rb") as f:
        return array.array("I", zlib.decompress(f.read()))


def write(folder):
    from wdc5 import Table

    def arr(value, n, fmt):
        return struct.unpack("<%d%s" % (n, fmt), value.to_bytes(n * struct.calcsize(fmt), "little"))

    def flat(r):
        out = []
        for x in r["vals"]:
            x = x[0] if isinstance(x, tuple) else x
            out.extend(x if isinstance(x, (list, tuple)) else [x])
        return out
    lock = {}
    for r in Table(os.path.join(folder, "Lock.db2")).rows:  # Flags, Index[8], Skill[8], Type[8], Action[8]
        v = [x[0] for x in r["vals"]]
        lock[r["id"]] = [x for x in zip(arr(v[3], 8, "B"), arr(v[1], 8, "i"), arr(v[2], 8, "H")) if x[0]]
    faction = {}
    for r in Table(os.path.join(folder, "FactionTemplate.db2")).rows:
        f = flat(r)
        faction[r["id"]] = [f[0], f[2], f[3], f[4], [x for x in f[5:13] if x], [x for x in f[13:21] if x]]
    table = Table(os.path.join(folder, "AreaTable.db2"))
    area = {r["id"]: [r["vals"][3][0], r["vals"][2][0], table.string(r, 1)] for r in table.rows}
    os.makedirs(CLIENT, exist_ok=True)
    for name, t in (("locks", lock), ("factions", faction), ("areas", area)):
        with open(os.path.join(CLIENT, name + ".json"), "w", encoding="utf-8", newline="\n") as f:
            f.write("{\n" + ",\n".join('"%d":%s' % (k, json.dumps(t[k], ensure_ascii=False, separators=(",", ":"))) for k in t) + "\n}\n")
        print("%-9s %6d" % (name, len(t)))
    shutil.copyfile(os.path.join(folder, "terrain.bin"), os.path.join(CLIENT, "terrain.bin"))


def main(folder, wow=None):
    if wow:
        from casc import Storage
        s = Storage(wow, "wowf")
        for name, fid in FILES.items():
            hits = s.root_lookup(fid=fid)
            if not hits:
                sys.exit("%s not found in the game's files" % name)
            with open(os.path.join(folder, name), "wb") as f:
                f.write(s.read_ckey(hits[0][2]))
    write(folder)


if __name__ == "__main__":
    main(*reversed(sys.argv[1:3]))
