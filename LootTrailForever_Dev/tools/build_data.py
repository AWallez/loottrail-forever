r"""Loot, names, vendors and quests, from ClassicDB.

Usage: python build_data.py <new classic-db sqlite> --before <what the one the data comes from gave>
                            --revision "<revision> <date>" [--data ../Data] [--keep <file>] [--write]

Brings Data/Creatures.lua, References.lua, Containers.lua, Objects.lua,
Names.lua, Sources.lua and Meta.lua from one ClassicDB to the next. The lists
of both databases are worked out the same way, and only what differs between
the two changes in the files: they also hold chances checked by hand or taken
elsewhere (Q...X, V, U: Core.lua), choices of what to leave out, and Forever's
own names, which no database gives back. A chance so corrected is never
overwritten: it is reported.

--before: that database, or what --keep wrote of it (state/classicdb.json).

Without --write nothing changes. With only one database (no --before), says how
the files differ from what it gives.

A loot is "id:quality:pct[:extras];...;Rref:pct:k[:C]" (Core.lua says how it
is read). A group of loot gives one of its items: those without a chance of
their own share what the others leave. An item for the Horde or the Alliance
alone makes a second list, in the "...Horde" table, where it differs."""
import argparse
import datetime
import json
import os
import re
import sqlite3
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = ("Creatures", "References", "Containers", "Objects", "Names", "Sources")
SIDES = ("A", "H")


def sig(v, n):
    s = "%.*g" % (n, v)
    if "e" in s:
        s = ("%.12f" % float(s)).rstrip("0").rstrip(".")
    return s


class Data:
    def __init__(self, path):
        self.con = sqlite3.connect("file:%s?mode=ro" % path.replace("\\", "/"), uri=True)
        q = self.q = lambda sql, *a: self.con.execute(sql, a).fetchall()
        self.quality = dict(q("select entry, Quality from item_template"))
        self.team = self.teams()
        self.refname = dict(q("select entry, name from reference_loot_template_names"))
        self.rows = {t: self.load(t) for t in ("creature", "gameobject", "item", "reference", "pickpocketing",
                                               "skinning", "fishing")}
        self.flat = {}

    def teams(self):
        """The side a condition keeps: 'A', 'H', or None (it asks for something else)."""
        c = {r[0]: r[1:] for r in self.q("select condition_entry, type, value1, value2, value3, value4 from conditions")}

        def side(i, depth=0):
            if i not in c or depth > 5:
                return None
            t, v = c[i][0], c[i][1]
            if t == 6:
                return {67: "H", 469: "A"}.get(v)
            return None
        return {i: side(i) for i in c}

    def load(self, name):
        out = defaultdict(list)
        for r in self.q("select entry, item, ChanceOrQuestChance, groupid, mincountOrRef, maxcount, condition_id "
                        "from %s_loot_template order by entry, groupid, item" % name):
            out[r[0]].append(r[1:])
        return out

    def is_world(self, ref):
        return "World Drop" in self.refname.get(ref, "")

    def chances(self, rows, side):
        """[(item, pct, quest, mincountOrRef, maxcount, condition)] of what this side can get."""
        groups, out = defaultdict(list), []
        for item, chance, group, mn, mx, cond in rows:
            team = self.team.get(cond)
            if team and team != side:
                continue
            r = [item, abs(chance), chance < 0, mn, mx, bool(cond) and not team]
            out.append(r)
            if group:
                groups[group].append(r)
        for g in groups.values():
            free = [r for r in g if r[1] == 0]
            left = max(0.0, 100 - sum(r[1] for r in g))
            for r in free:
                r[1] = left / len(free)
        return out

    def reference(self, ref, side, depth=0):
        """item -> [probability, quest, condition, world, min, max] of one roll of a shared table."""
        key = (ref, side)
        if key in self.flat:
            return self.flat[key]
        out = {}
        for item, pct, quest, mn, mx, cond in self.chances(self.rows["reference"].get(ref, ()), side):
            if mn < 0:
                if depth < 6:
                    for i, (p, q, c, w, a, b) in self.reference(-mn, side, depth + 1).items():
                        self.merge(out, i, pct / 100 * (1 - (1 - p) ** mx), q or quest, c or cond, w, a, b)
            else:
                self.merge(out, item, pct / 100, quest, cond, self.is_world(ref), mn, mx)
        self.flat[key] = out
        return out

    @staticmethod
    def merge(out, item, p, quest, cond, world, mn, mx):
        e = out.get(item)
        if not e:
            out[item] = [1 - (1 - p), quest, cond, world, mn, mx]
        else:
            e[0] = 1 - (1 - e[0]) * (1 - p)
            e[1], e[2], e[3] = e[1] and quest, e[2] and cond, e[3] and world
            e[4], e[5] = min(e[4], mn), max(e[5], mx)

    def items(self, found, digits):
        """The items of a list, likeliest first."""
        out = []
        for item, (p, quest, cond, world, mn, mx) in found.items():
            if item not in self.quality or p <= 0:
                continue
            extra = "Q" * bool(quest) + "C" * bool(cond) + "W" * bool(world)
            if mx > 1:
                extra += "%d" % mx if mn == mx else "%d-%d" % (mn, mx)
            s = "%d:%d:%s" % (item, self.quality[item], sig(p * 100, digits))
            out.append((-p, item, s + (":" + extra if extra else "")))
        return [s for _, _, s in sorted(out)]

    def loot(self, table, entry, side):
        found, links = {}, []
        for item, pct, quest, mn, mx, cond in self.chances(self.rows[table].get(entry, ()), side):
            if mn < 0:
                if pct > 0 and self.reference(-mn, side):
                    links.append((-pct, -mn, mx, cond))
            else:
                self.merge(found, item, pct / 100, quest, cond, False, mn, mx)
        links.sort()
        return ";".join(self.items(found, 3) + ["R%d:%s:%d%s" % (r, sig(-p, 4), k, ":C" if c else "") for p, r, k, c in links])

    def flat_loot(self, table, entry, side):
        """The same, its shared tables written out: no link."""
        found = {}
        for item, pct, quest, mn, mx, cond in self.chances(self.rows[table].get(entry, ()), side):
            if mn < 0:
                for i, (p, q, c, w, a, b) in self.reference(-mn, side).items():
                    self.merge(found, i, pct / 100 * (1 - (1 - p) ** mx), q or quest, c or cond, w, a, b)
            else:
                self.merge(found, item, pct / 100, quest, cond, False, mn, mx)
        return ";".join(self.items(found, 3))

    def both(self, name, make, keys):
        """The list of each key, then the Horde's where it differs."""
        a, h = {}, {}
        for k in keys:
            x, y = make(k, "A"), make(k, "H")
            if x or y:
                a[k] = x
                if x != y:
                    h[k] = y
        return {name: a, name + "Horde": h}

    def build(self):
        q, out = self.q, {}
        lootid = dict(q("select Entry, LootId from creature_template where LootId > 0"))
        out.update(self.both("creatures", lambda k, s: self.loot("creature", k, s), sorted(set(lootid.values()))))
        out["npcLoot"] = {n: l for n, l in lootid.items() if n != l and l in out["creatures"]}
        out["npcInfo"] = {}
        refs = {-r[3] for t in ("creature", "gameobject", "item") for rs in self.rows[t].values() for r in rs if r[3] < 0}
        out.update(self.both("refs", lambda k, s: ";".join(self.items(self.reference(k, s), 4)), sorted(refs)))
        out.update(self.both("containers", lambda k, s: self.loot("item", k, s), sorted(self.rows["item"])))
        chest = dict(q("select entry, data1 from gameobject_template where type = 3 and data1 > 0"))
        out.update(self.both("objects", lambda k, s: self.loot("gameobject", k, s), sorted(set(chest.values()))))
        out["objectLoot"] = {n: l for n, l in chest.items() if l in out["objects"]}
        for t, col, name in (("pickpocketing", "PickpocketLootId", "pickpocket"), ("skinning", "SkinningLootId", "skinning")):
            ids = dict(q("select Entry, %s from creature_template where %s > 0" % (col, col)))
            out[name] = {}
            for k in sorted(set(ids.values())):
                s = self.flat_loot(t, k, "A")
                if s:
                    out[name][k] = s
            out["npc" + name.capitalize()] = {n: l for n, l in ids.items() if l in out[name]}
        out["fishing"] = {k: s for k in sorted(self.rows["fishing"]) for s in [self.flat_loot("fishing", k, "A")] if s}
        self.others(out)
        return out

    def others(self, out):
        """Creatures, names, vendors, quests, money: what the lists above are shown with."""
        q = self.q
        columns = {r[1] for r in q("pragma table_info(creature_template)")}
        model = "ModelId1" if "ModelId1" in columns else "DisplayId1"
        npcs = {r[0]: r[1:] for r in q("select Entry, Name, %s, MinLevel, MaxLevel, Rank, LootId, NpcFlags, MinLootGold, "
                                       "MaxLootGold, VendorTemplateId from creature_template order by Entry" % model)}
        there = {r[0] for r in q("select distinct id from creature")}
        if self.has("creature_spawn_entry"):
            there |= {r[0] for r in q("select distinct entry from creature_spawn_entry where guid in (select guid from creature)")}
            there |= {r[0] for r in q("select distinct e.Entry from spawn_group_entry e join spawn_group g on g.Id = e.Id and g.Type = 0 "
                                      "where e.Id in (select Id from spawn_group_spawn where Guid in (select guid from creature))")}
        info = {i for i, r in npcs.items() if i in there or r[5] > 0}
        out["npcInfo"] = {i: "%d:%d:%d:%d" % npcs[i][1:5] for i in npcs if i in info}
        out["npcKnown"] = ranges(npcs)
        out["creatureNames"] = {i: npcs[i][0] for i in npcs if i in info}
        out["itemNames"] = dict(q("select entry, name from item_template order by entry"))
        out["sellPrices"] = {i: p for i, p in q("select entry, SellPrice from item_template order by entry") if p > 0}
        out["npcGold"] = {i: "%d:%d" % r[7:9] for i, r in npcs.items() if r[8] > 0}
        out["itemMoney"] = {i: "%d:%d" % (a, b) for i, a, b in
                            q("select entry, minMoneyLoot, maxMoneyLoot from item_template order by entry") if b > 0}

        # world drops: the levels of the creatures that roll each table
        rolls = defaultdict(list)
        for n, r in npcs.items():
            for ref, pct, k in re.findall(r"(?:^|;)R(\d+):([\d.]+):(\d+)", out["creatures"].get(r[5], "")):
                if self.is_world(int(ref)) and n in info:
                    rolls[int(ref)].append((r[2], r[3], float(pct), int(k)))
        out["worldRefs"] = {ref: "%d:%d:%d:%s:%s:%d" % (
            min(r[0] for r in v), max(r[1] for r in v), len(v), sig(min(r[2] for r in v), 4), sig(max(r[2] for r in v), 4),
            max(r[3] for r in v)) for ref, v in sorted(rolls.items())}

        # vendors
        sold = defaultdict(dict)
        template = defaultdict(list)
        for e, i, n in q("select entry, item, maxcount from npc_vendor_template"):
            template[e].append((i, n))
        for e, i, n in q("select entry, item, maxcount from npc_vendor"):
            sold[i][e] = n
        for e, r in npcs.items():
            for i, n in template.get(r[9], ()):
                sold[i].setdefault(e, n)
        out["itemVendors"] = {i: ",".join("%d:%d" % (e, n) for e, n in sorted(sold[i].items())) for i in sorted(sold)}
        out["itemPrices"] = {i: "%d:%d" % (p, n) for i, p, n in
                             q("select entry, BuyPrice, BuyCount from item_template order by entry") if i in sold}

        # quests
        givers = defaultdict(set)
        for letter, t in (("N", "creature"), ("O", "gameobject")):
            for i, quest in q("select id, quest from %s_questrelation" % t):
                givers[quest].add((letter, i))
        uses, wants, out["quests"] = defaultdict(set), defaultdict(set), {}
        columns = [r[1] for r in q("pragma table_info(quest_template)")]
        for r in q("select * from quest_template order by entry"):
            r = dict(zip(columns, r))
            e = r["entry"]
            for letter, name, count in (("R", "RewItemId", 4), ("C", "RewChoiceItemId", 6), ("N", "ReqItemId", 4)):
                for k in range(1, count + 1):
                    if r["%s%d" % (name, k)]:
                        uses[r["%s%d" % (name, k)]].add((e, letter))
            if r["SrcItemId"]:
                uses[r["SrcItemId"]].add((e, "S"))
            for name in ("ReqItemId", "ReqSourceId"):
                for k in range(1, 5):
                    if r["%s%d" % (name, k)]:
                        wants[r["%s%d" % (name, k)]].add(e)
            out["quests"][e] = "%d:%d:%s|%s" % (r["QuestLevel"], r["MinLevel"],
                                                ",".join("%s%d" % g for g in sorted(givers[e])), r["Title"])
        out["itemQuests"] = {i: ",".join("%s%d" % (l, e) for e, l in sorted(uses[i])) for i in sorted(uses)}
        out["questItems"] = {i: ",".join(map(str, sorted(wants[i]))) for i in sorted(wants)}
        sells = {e for v in sold.values() for e in v}
        gives = {i for v in givers.values() for l, i in v if l == "N"}
        out["npcRoles"] = {}
        for n, r in npcs.items():
            s = "".join(l for l, yes in (("L", r[5] in out["creatures"]), ("P", n in out["npcPickpocket"]),
                                         ("S", n in out["npcSkinning"]), ("V", n in sells), ("Q", n in gives)) if yes)
            if s and n in info:
                out["npcRoles"][n] = s
        names = dict(q("select entry, name from gameobject_template order by entry"))
        asks = {i for v in givers.values() for l, i in v if l == "O"}
        self.used(out, info)
        out["objectNames"] = {i: names[i] for i in names if i in out["objectLoot"] or i in asks}

    def used(self, out, info):
        """What using an item on a creature or an object makes: a jar filled on an ooze's corpse."""
        q, made = self.q, {}
        for r in q("select Id, Effect1, Effect2, Effect3, EffectItemType1, EffectItemType2, EffectItemType3 from spell_template"):
            items = [r[4 + k] for k in range(3) if r[1 + k] == 24 and r[4 + k]]
            if items:
                made[r[0]] = items
        targets = defaultdict(set)
        for i, kind, entry in q("select entry, type, targetEntry from item_required_target"):
            targets[i].add((kind, entry))
        on = defaultdict(set)
        for i, kind, entry in q("select entry, type, targetEntry from spell_script_target"):
            on[i].add((kind, entry))
        npc, thing, item = defaultdict(set), defaultdict(set), defaultdict(set)
        for r in q("select entry, spellid_1, spellid_2, spellid_3, spellid_4, spellid_5 from item_template"):
            for spell in r[1:]:
                for result in made.get(spell, ()):
                    for kind, entry in targets[r[0]] | on[spell]:
                        # 0 an object, 1 a creature, 2 a dead one
                        (thing if kind == 0 else npc)[entry].add((result, r[0]))
                        item[result].add(("o" if kind == 0 else "n", entry, r[0]))
        out["npcUse"] = {i: ";".join("%d:%d" % t for t in sorted(npc[i])) for i in sorted(npc)}
        out["objectUse"] = {i: ";".join("%d:%d" % t for t in sorted(thing[i])) for i in sorted(thing)}
        out["itemUse"] = {i: ";".join("%s%d:%d" % t for t in sorted(item[i])) for i in sorted(item)}

    def has(self, table):
        return bool(self.q("select 1 from sqlite_master where type = 'table' and name = ?", table))


def ranges(ids):
    out, start, last = [], None, None
    for i in sorted(ids) + [None]:
        if last is not None and i != last + 1 if i is not None else True:
            if start is not None:
                out.append("%d-%d" % (start, last) if last > start else "%d" % start)
            start = i
        last = i
    return ",".join(out)


def current(folder):
    """name -> { id: value } of the files there, as they are written."""
    out = {}
    for f in FILES:
        with open(os.path.join(folder, f + ".lua"), encoding="utf-8") as h:
            for m in re.finditer(r'^ns\.data\.(\w+) = (?:\{\n(.*?)^\}|"(.*?)")$', h.read(), re.M | re.S):
                if m[3] is not None:
                    out[m[1]] = m[3]
                else:
                    rows = {}
                    for k, s, n in re.findall(r'^\[(\d+)\]=(?:"((?:[^"\\]|\\.)*)"|(\d+)),?$', m[2], re.M):
                        rows[int(k)] = int(n) if n else re.sub(r"\\(.)", r"\1", s)
                    out[m[1]] = rows
    return out


def compare(old, new, show=4):
    bad = 0
    for name in list(old) + [n for n in new if n not in old]:
        a, b = old.get(name), new.get(name)
        if b is None or a is None:
            print("%-16s %s" % (name, "not made" if b is None else "new"))
            continue
        if isinstance(a, str):
            print("%-16s %s" % (name, "same" if a == b else "differs"))
            bad += a != b
            continue
        gone, come = [k for k in a if k not in b], [k for k in b if k not in a]
        diff = [k for k in a if k in b and a[k] != b[k]]
        bad += len(gone) + len(come) + len(diff)
        print("%-16s %6d -> %6d  gone %d %s  new %d %s  changed %d" % (name, len(a), len(b), len(gone), gone[:6], len(come), come[:6], len(diff)))
        for k in diff[:show]:
            x, y = str(a[k]).split(";"), str(b[k]).split(";")
            print("     [%d] - %s\n          + %s%s" % (k, ";".join(i for i in x if i not in y)[:150], ";".join(i for i in y if i not in x)[:150],
                                                     "  (order)" if sorted(x) == sorted(y) else ""))
    return bad


LOOT = {"creatures", "creaturesHorde", "refs", "refsHorde", "containers", "containersHorde", "objects", "objectsHorde",
        "pickpocket", "skinning", "fishing"}
LISTS = {"itemVendors": ",", "itemQuests": ",", "questItems": ",", "npcUse": ";", "objectUse": ";", "itemUse": ";"}
CORRECTED = re.compile(r"^\d+:\d:[\d.]+:[QCW]*[XVUTF]")


def part_id(name, part):
    if name in LOOT:
        return part.split(":")[0]
    return part.split(":")[0] if name == "itemVendors" else part


def merged(name, key, now, old, new, notes):
    """`now`, with what changed from `old` to `new`; what was corrected by hand stays and is noted."""
    if now == old:
        return new
    cut = ";" if name in LOOT else LISTS.get(name)
    if not cut:
        notes.append("%s[%s]: kept as it was (%s), ClassicDB went from %s to %s" % (name, key, now, old, new))
        return now
    split = lambda v: {part_id(name, p): p for p in (v or "").split(cut) if p}
    n, o, w = split(now), split(old), split(new)
    for i in list(o) + [i for i in w if i not in o]:
        if o.get(i) == w.get(i):
            continue
        if i in n and CORRECTED.match(n[i]) and name in LOOT:
            notes.append("%s[%s]: %s kept, corrected by hand (ClassicDB went from %s to %s)" % (name, key, n[i], o.get(i), w.get(i)))
        elif i in w:
            n[i] = w[i]
        else:
            n.pop(i, None)
    if name in LOOT:
        def order(p):
            f = p.split(":")
            return (1, -float(f[1]), int(f[0][1:])) if p[0] == "R" else (0, -float(f[2]), int(f[0]))
        return cut.join(sorted(n.values(), key=order))
    first = {i: k for k, i in enumerate(w)}
    return cut.join(sorted(n.values(), key=lambda p: (first.get(part_id(name, p), 1e9), p)))


def changes(now, old, new):
    """name -> { id: value, or None when it goes }, and what a person should look at."""
    out, notes = {}, []
    for name in now:
        if name not in new:
            notes.append("%s: not worked out by this tool" % name)
            continue
        o, w, n = old[name], new[name], now[name]
        if isinstance(n, str):
            if o != w:
                out[name] = w
            continue
        todo = {}
        for k in sorted(set(o) | set(w)):
            if o.get(k) == w.get(k):
                continue
            if k not in n and k in o:
                notes.append("%s[%s]: left out before, still is (ClassicDB: %s)" % (name, k, w.get(k)))
                continue
            v = merged(name, k, n.get(k), o.get(k), w.get(k), notes) if k in n else w[k]
            if v is None and name in ("npcInfo", "creatureNames"):
                continue  # it is not in the world any more: its page still has a name
            if v != n.get(k):
                todo[k] = v
        if todo:
            out[name] = todo
    return out, notes


def lua(v):
    return str(v) if isinstance(v, int) else '"%s"' % v.replace("\\", "\\\\").replace('"', '\\"')


def patch(text, todo):
    """The file with these values: its other lines stay as they are, byte for byte."""
    nl = "\r\n" if "\r\n" in text else "\n"
    for name, rows in todo.items():
        if isinstance(rows, str):
            text = re.sub(r'(?m)^(ns\.data\.%s = )".*?"' % name, lambda m: m[1] + lua(rows), text)
            continue
        head = "ns.data.%s = {%s" % (name, nl)
        a = text.index(head) + len(head)
        b = text.index("}" + nl, a) if text[a] != "}" else a
        while text[b - len(nl):b] != nl:
            b = text.index("}" + nl, b + 1)
        lines = {int(re.match(r"\[(\d+)\]", l)[1]): l for l in text[a:b].split(nl) if l}
        order = list(lines)
        for k, v in rows.items():
            if v is None:
                lines.pop(k, None)
            else:
                lines[k] = "[%d]=%s," % (k, lua(v))
        keys = sorted(lines) if order == sorted(order) else [k for k in order if k in lines] + [k for k in lines if k not in order]
        text = text[:a] + "".join(lines[k] + nl for k in keys) + text[b:]
    return text


def built(path):
    """What a database gives, from the database itself or from what was kept of it."""
    if not path.endswith(".json"):
        return Data(path).build()
    with open(path, encoding="utf-8") as h:
        return {n: t if isinstance(t, str) else {int(k): v for k, v in t.items()} for n, t in json.load(h).items()}


def keep(path, tables):
    """One value a line: git then stores what changes, not the whole file."""
    with open(path, "w", encoding="utf-8", newline="\n") as h:
        json.dump(tables, h, ensure_ascii=False, indent=0, separators=(",", ":"))


def update(folder, before, after, revision, write, kept=None):
    """Every file of the data -> its new text, what changes, what to look at."""
    now, old, new = current(folder), built(before), built(after)
    if kept:
        keep(kept, new)
    todo, notes = changes(now, old, new)
    for f in FILES + ("Meta",):
        path = os.path.join(folder, f + ".lua")
        with open(path, encoding="utf-8", newline="") as h:
            text = h.read()
        mine = {n: r for n, r in todo.items() if re.search(r"(?m)^ns\.data\.%s = " % n, text)}
        made = patch(text, mine)
        made = re.sub(r"(?m)^(-- Drop chances computed from .*?, revision ).*?\.(\r?)$", lambda m: m[1] + revision + "." + m[2], made)
        if f == "Meta":
            made = re.sub(r'(ns\.data\.revision = )".*?"', lambda m: m[1] + lua(revision), made)
            made = re.sub(r'(ns\.data\.built = )".*?"', lambda m: m[1] + lua(datetime.date.today().isoformat()), made)
        if write and made != text:
            with open(path, "w", encoding="utf-8", newline="") as h:
                h.write(made)
    return now, todo, notes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("db")
    ap.add_argument("--before")
    ap.add_argument("--revision", default="")
    ap.add_argument("--data", default=os.path.join(HERE, "..", "Data"))
    ap.add_argument("--keep")
    ap.add_argument("--write", action="store_true")
    a = ap.parse_args()
    if not a.before:
        compare(current(a.data), Data(a.db).build())
        return
    if a.write and not a.revision:
        ap.error("--write needs --revision")
    now, todo, notes = update(a.data, a.before, a.db, a.revision, a.write, a.keep)
    print("Loot, names, vendors and quests: %d values change%s" % (
        sum(1 if isinstance(r, str) else len(r) for r in todo.values()), "" if a.write else " (nothing written)"))
    for name, rows in todo.items():
        for k, v in ([("", rows)] if isinstance(rows, str) else rows.items()):
            print("  %s[%s]\n    - %s\n    + %s" % (name, k, str(now[name] if k == "" else now[name].get(k))[:400], str(v)[:400]))
    if notes:
        print("To look at:\n  " + "\n  ".join(notes))


if __name__ == "__main__":
    main()
