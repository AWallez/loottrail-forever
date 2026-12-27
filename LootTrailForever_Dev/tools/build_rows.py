"""Who may be at each spawn, for the other tools: the tables creature_all and
gameobject_all, added to a copy of ClassicDB.

    python -I build_rows.py <classic-world.sqlite, as published> <AddOns/ForeverDB> <the copy> "<commit> <date>"

A spawn of classic-db that may hold one thing or another says nobody
(id = 0). Who may be there is in tables of its own (creature_spawn_entry,
gameobject_spawn_entry) or in those of its group (spawn_group_entry); for the
few that are in neither, in forever-db (GPL v3), which has every place: the
one within a yard. One row for each that may be there.
"""
import os
import shutil
import sqlite3
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from build_spawns import forever_spawns  # noqa: E402

KINDS = (("creature", 0, "c"), ("gameobject", 1, "o"))  # table, spawn_group's Type, forever-db's
NEAR = 1  # yard


def main(source, forever, db, revision):
    shutil.copyfile(source, db)
    more = forever_spawns(forever)
    conn = sqlite3.connect(db)
    q = conn.execute
    kinds = dict(q("SELECT Id, Type FROM spawn_group"))
    of_group = defaultdict(set)
    for g, e in q("SELECT Id, Entry FROM spawn_group_entry"):
        of_group[g].add(e)
    for table, kind, short in KINDS:
        own = defaultdict(set)
        for guid, entry in q("SELECT guid, entry FROM %s_spawn_entry" % table):
            own[guid].add(entry)
        group = defaultdict(set)
        for g, guid in q("SELECT Id, Guid FROM spawn_group_spawn"):
            if kinds.get(g) == kind:
                group[guid] |= of_group[g]
        cells = defaultdict(list)
        for i, pts in more[short].items():
            for m, x, y in pts:
                cells[m, int(x // 4), int(y // 4)].append((x, y, i))

        def there(m, x, y):
            cx, cy = int(x // 4), int(y // 4)
            return {i for a in (-1, 0, 1) for b in (-1, 0, 1) for px, py, i in cells.get((m, cx + a, cy + b), ())
                    if (px - x) ** 2 + (py - y) ** 2 <= NEAR * NEAR}
        rows, told, found, nobody = [], 0, 0, 0
        for guid, i, *at in q("SELECT guid, id, map, position_x, position_y, position_z, "
                              "spawntimesecsmin, spawntimesecsmax FROM " + table):
            who = {i}
            if not i:
                who = (own.get(guid) or group.get(guid) or set()) - {0}
                if who:
                    told += 1
                else:
                    who = there(*at[:3])
                    found, nobody = found + bool(who), nobody + (not who)
            rows += [(guid, e, *at) for e in sorted(who)]
        with conn:
            q("CREATE TABLE %s_all (guid, id, map, position_x, position_y, position_z, "
              "spawntimesecsmin, spawntimesecsmax)" % table)
            conn.executemany("INSERT INTO %s_all VALUES (?, ?, ?, ?, ?, ?, ?, ?)" % table, rows)
        print("%s: %d rows; of the spawns that say nobody, %d told by classic-db, %d by forever-db, %d unknown" % (
            table, len(rows), told, found, nobody))
    with conn:
        q("CREATE TABLE loottrail_meta (key, value)")
        conn.executemany("INSERT INTO loottrail_meta VALUES (?, ?)", (("source", "cmangos/classic-db"), ("revision", revision)))
    conn.close()


if __name__ == "__main__":
    main(*sys.argv[1:5])
