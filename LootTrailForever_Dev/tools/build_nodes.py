"""What the maps show besides Classic's chests, veins and herbs
(LootTrailForever/Data/Nodes.lua):
- Forever's own veins, herbs and chests: what they hold, where they are;
- the fishing pools, with the level of the waters they are in;
- how long a chest, a vein, an herb or a pool takes to come back.

From forever-db (GPL v3, the ForeverDB addon): the objects, the places its
players recorded (points of a zone's map, in thousandths) and what they hold.
An object of its list that nobody saw in Forever is left out: some come from
other versions of the game. From CMaNGOS classic-db (GPL v3): the pools'
contents, the times. The level of each zone's waters is the servers' own
table (skill_fishing_base_level: CMaNGOS, AzerothCore).

    python -I tools/build_nodes.py --db classicdb.sqlite --forever <AddOns/ForeverDB>

After build_spawns.py, build_locks.py and build_forever.ps1, whose files it reads.
"""
import argparse
import collections
import glob
import os
import re
import sqlite3
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from build_spawns import CONTINENTS, MERGE_OBJECTS, Places, forever_spawns, points_of, tenth  # noqa: E402

DATA = os.environ.get("LOOTTRAIL_DATA") or os.path.join(HERE, "..", "Data")
OWN = 500000     # Forever's own objects are numbered from there up
BOBBER = 35591
CHEST = re.compile(r"chest|footlocker|lockbox|strongbox|coffer|cache|crate|\bbox|toolbox|stash|trunk", re.I)
POOL = 25        # gameobject_template.type of a fishing pool
QUEST = 12       # item class
# the level under which nothing bites, by zone; under it: any level will do
WATERS = {8: 130, 10: 55, 11: 55, 15: 130, 16: 205, 28: 205, 33: 130, 36: 130, 41: 330, 44: 55, 45: 130, 46: 330,
          47: 205, 139: 330, 267: 55, 297: 205, 331: 55, 357: 205, 361: 205, 400: 130, 405: 130, 406: 55, 440: 205,
          490: 205, 493: 205, 618: 330, 1377: 330}


def read_tables(folder, wanted):
    """forever-db's tables: name -> { key: the line's text }."""
    out, table = {n: {} for n in wanted}, None
    for path in sorted(glob.glob(os.path.join(folder, "ForeverDB*.lua"))):
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                m = re.match(r"D\.(\w+) = D\.\w+ or", line)
                if m:
                    table = m.group(1)
                elif table in out and (m := re.match(r'\w+\[(?:"(\w+)"|(\d+))\]=(.*)', line)):
                    out[table][m.group(1) or int(m.group(2))] = m.group(3).strip()
    return out


def quoted(text):
    m = re.match(r'\{?"((?:[^"\\]|\\.)*)"', text or "")
    return m.group(1).replace('\\"', '"').replace("\\'", "'").replace("\\\\", "\\") if m else None


def lua_text(s):
    return '"%s"' % s.replace("\\", "\\\\").replace('"', '\\"')


def lua_ids(name, text):
    """The keys of a table of a data file: ns.data.<name> = {, or put("<name>", {."""
    out = {}
    for m in re.finditer(r'(?:ns\.data\.%s = |put\("%s", )\{\n(.*?)\n\}' % (name, name), text, re.S):
        for k, v in re.findall(r'^\[(\d+)\]=(.*),$', m.group(1), re.M):
            out[int(k)] = v.strip('"')
    return out


def common(times, part=0.6):
    """[(lo, hi, how many)] -> the commonest time, else the shortest and the longest."""
    total = sum(n for _, _, n in times)
    lo, hi, n = max(times, key=lambda t: t[2])
    if n / total < part:
        lo, hi = min(t[0] for t in times), max(t[1] for t in times)
    return str(lo) if lo == hi else '"%d:%d"' % (lo, hi)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--db", required=True)
    ap.add_argument("--forever", required=True, help="the ForeverDB addon's directory")
    args = ap.parse_args()
    q = sqlite3.connect(args.db).execute

    def data(name):
        return open(os.path.join(DATA, name), encoding="utf-8").read()
    ours = lua_ids("objectSpawns", data("Spawns.lua"))
    forever = data("Forever.lua")
    known_loot, known_names = lua_ids("objects", forever), lua_ids("objectNames", forever)
    english = lua_ids("objectNames", data("Names.lua"))
    kinds = lua_ids("objectKinds", data("ObjectKinds.lua"))
    area_of = {int(ui): a for a, ui in lua_ids("zoneUiMap", data("Maps.lua")).items()}
    T = read_tables(args.forever, ("obj", "item", "spm", "odrop", "gnode", "treasure", "seen", "seenr"))
    names = {i: quoted(v) for i, v in T["obj"].items()}
    seen = {int(k[1:]) for t in ("seen", "seenr") for k in T[t] if isinstance(k, str) and k[0] == "o"}

    def quality(item):
        m = re.match(r'\{"(?:[^"\\]|\\.)*",(\d+)', T["item"].get(item, ""))
        return int(m.group(1)) if m else 1
    drops = collections.defaultdict(dict)     # object -> { item: chance }
    for item, text in T["odrop"].items():
        v = [int(x) for x in re.findall(r"\d+", text)]
        for o, p in zip(v[::2], v[1::2]):
            drops[o][item] = p / 100
    quest = {i for i, in q("select entry from item_template where class = ?", (QUEST,))}

    out = collections.defaultdict(dict)

    # ---- Forever's own
    def spots(i):
        s = "|".join("%s:%s" % (ui, ";".join("%s,%s" % p for p in zip(v[::2], v[1::2])))
                     for ui, v in ((ui, pts.split(",")) for ui, pts in
                                   re.findall(r"\[(\d+)\]=\{([\d,]+)\}", T["spm"].get("o%d" % i, ""))))
        return s
    same = collections.defaultdict(list)      # an English name -> Classic's objects
    for i, n in english.items():
        same[n].append(i)
    for key in sorted(k for k in T["spm"] if k[0] == "o"):
        i = int(key[1:])
        if i in ours or i == BOBBER or not (i in seen or i >= OWN) or not names.get(i):
            continue
        node = T["gnode"].get(i)
        kind = node and re.search(r'k="(\w)"', node).group(1)
        if kind == "f" or not (node or drops.get(i) or i in known_loot):
            continue
        where = spots(i)
        if not where:
            continue
        out["objectSpots"][i] = where
        if kind:
            out["objectKinds"][i] = '"%s"' % kind
            need = re.search(r"sk=(\d+)", node)
            twins = [t for t in same.get(names[i], ()) if kinds.get(t) == kind]
            out["objectLocks"][i] = '"g%s"' % need.group(1) if need else '"?"'
            if twins:
                out["twins"][i] = twins[0]
        if i not in known_names:
            out["objectNames"][i] = lua_text(names[i])
        if i not in known_loot:
            loot = dict(drops.get(i, {}))
            if node:
                for n, item in enumerate(int(x) for x in re.search(r"i=\{([\d,]+)\}", node).group(1).split(",")):
                    loot.setdefault(item, 0 if n or loot else 100)
            out["objectLoot"][i] = str(i)
            out["objects"][i] = '"%s"' % ";".join("%d:%d:%s:F" % (item, quality(item), ("%.3g" % p)) for item, p in
                                                  sorted(loot.items(), key=lambda t: (-t[1], t[0])))
        if not kind:
            items = set(drops.get(i, {})) | {int(x) for x in re.findall(r"(?:^|;)(\d+):", known_loot.get(i, ""))}
            flags = re.findall(r":(\w*)(?:;|$)", known_loot.get(i, ""))
            if (items and items <= quest) or (flags and all("Q" in f for f in flags)):
                out["objectSorts"][i] = '"q"'
            elif CHEST.search(names[i]):
                out["objectSorts"][i] = '"t"'

    # ---- the pools
    more = forever_spawns(args.forever)["o"]
    unnamed = Places(q("SELECT map, position_x, position_y FROM gameobject WHERE id = 0"))
    for i, name, loot in q("select entry, name, data1 from gameobject_template where type = ? order by entry", (POOL,)).fetchall():
        pts = q("select map, position_x, position_y from gameobject where id = ?", (i,)).fetchall()
        pts += [unnamed.exact(*p) for p in more.get(i, ())]
        where = points_of(pts, MERGE_OBJECTS, tenth)
        rows = q("select item, abs(ChanceOrQuestChance), groupid from gameobject_loot_template where entry = ? and mincountOrRef > 0", (loot,)).fetchall()
        items = []
        for item, p, g in rows:            # 0: an equal part of what its group leaves
            if p == 0 and g:
                p = (100 - sum(r[1] for r in rows if r[2] == g)) / sum(1 for r in rows if r[2] == g and r[1] == 0)
            items.append((item, p))
        if not where or not items:
            continue
        out["objectSpawns"][i] = '"%s"' % where
        out["objectKinds"][i] = '"f"'
        out["objectNames"][i] = lua_text(name)
        out["pools"][i] = '"%s"' % ";".join("%d:%d:%.3g" % (item, quality(item), p) for item, p in sorted(items, key=lambda t: -t[1]))
        zones = [int(ui) for ui, _ in re.findall(r"\[(\d+)\]=(\d+)", (re.search(r"z=\{(.*?)\}", T["gnode"].get(i, "")) or [""])[0])]
        levels = sorted({WATERS.get(area_of.get(ui), 1) for ui in zones})
        out["objectLocks"][i] = '"?"' if not levels else '"f%d"' % levels[0] if len(levels) == 1 else '"f%d-%d"' % (levels[0], levels[-1])

    # ---- how long they take to come back
    times = collections.defaultdict(collections.Counter)
    for i, lo, hi in q("select id, spawntimesecsmin, spawntimesecsmax from gameobject where id > 0 and map in (0, 1)"):
        times[i][lo, hi] += 1
    slots = {}
    for m, x, y, lo, hi in q("select map, position_x, position_y, spawntimesecsmin, spawntimesecsmax from gameobject where id = 0"):
        slots[m, x, y] = lo, hi
    for i in set(ours) | set(out["objectSpawns"]):
        for p in more.get(i, ()):
            at = slots.get(unnamed.exact(*p))
            if at and p[0] in CONTINENTS:
                times[i][at] += 1
    for i in sorted(set(ours) | set(out["objectSpawns"])):
        t = [(lo, hi, n) for (lo, hi), n in times[i].items() if hi >= 60]
        if t:
            out["objectRespawns"][i] = common(t)

    def table(name, note, packed=False):
        rows = ["[%d]=%s," % (i, v if v[0] in '"0123456789' and name != "objectSpots" else '"%s"' % v) for i, v in sorted(out[name].items())]
        if packed:
            lines, line = [], ""
            for r in rows:
                if len(line) + len(r) > 110:
                    lines.append(line)
                    line = ""
                line += r
            rows = lines + [line]
        return "%sput(\"%s\", {\n%s\n})\n" % ("".join("-- %s\n" % l for l in note), name, "\n".join(rows))

    version = re.search(r"## Version: (\S+)", open(os.path.join(args.forever, "ForeverDB.toc"), encoding="utf-8").read())
    with open(os.path.join(DATA, "Nodes.lua"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("""-- Generated by tools/build_nodes.py, do not edit.
-- Forever's own veins, herbs and chests, the fishing pools, and how long all
-- of them take to come back. From forever-db%s (GPL v3,
-- https://github.com/foreverfraddons/forever-db) and CMaNGOS classic-db (GPL v3).
local _, ns = ...
local d = ns.data

local function put(name, rows)
    d[name] = d[name] or {}
    local t = d[name]
    for k, v in pairs(rows) do
        if t[k] == nil then t[k] = v end
    end
end

""" % (version and " " + version.group(1) or ""))
        fh.write(table("objectKinds", ['"h" an herb, "m" a vein, "f" a fishing pool']))
        fh.write(table("objectNames", []))
        fh.write(table("objectLoot", []))
        fh.write(table("objects", []))
        fh.write(table("pools", ["what a pool gives"]))
        fh.write(table("objectLocks", ['as Data/Locks.lua; "f55-130": the fishing level of its waters, from the easiest to the hardest']))
        fh.write(table("objectSorts", []))
        fh.write(table("objectSpawns", ["the pools: as Data/Spawns.lua"]))
        fh.write(table("objectSpots", ['Forever\'s own: "ui map:x,y;x,y|ui map:..." in thousandths of the zone\'s map']))
        fh.write(table("objectRespawns", ["object -> seconds, or \"shortest:longest\" (Classic's times)"], True))
        fh.write("""-- named as Classic's own: its name in the other languages
for id, twin in pairs({
%s
}) do
    for _, names in pairs(d.objectLocales or {}) do names[id] = names[id] or names[twin] end
end
""" % "\n".join("[%d]=%d," % t for t in sorted(out["twins"].items())))
    print({k: len(v) for k, v in out.items()}, os.path.getsize(os.path.join(DATA, "Nodes.lua")) // 1024, "KB")
    print("chests:", [names[i] for i in out["objectSpots"] if i not in out["objectKinds"]][:400])


if __name__ == "__main__":
    main()
