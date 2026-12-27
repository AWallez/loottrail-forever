"""Builds Data/Crafts.lua: the ways to get an item that are not a loot, a
vendor or a quest of the Classic data.

  python -I tools/build_crafts.py --db <classicdb.sqlite> --foreverdb <the installed ForeverDB folder>

From forever-db (GPL-3.0): what the professions make, the quests that reward
Forever's own items, what comes before a quest and whom it is for. From
classic-db (GPL-3.0): disenchanting, what the classes conjure, what using an
item makes, the fishing pools, the quests' letters. Nothing of the Season of Discovery. Only Data/Crafts.lua is written.
"""
import argparse, collections, glob, os, re, sqlite3

ITEM_FROM = 244000                   # Forever's own items start there (as in BuildForever.cs)
CLASSIC_TO = 24300                   # Classic's stop there; between the two: the Season of Discovery
FAMILY = {3: "MAGE", 5: "WARLOCK"}   # the classes that conjure items
NOT_REAL = re.compile(r"^OLD|UNUSED|^Test |TEST|Deprecated|\[PH\]|QAEnchant|Monster - ", re.I)
FOREIGN = re.compile(r"[\u0400-\u04ff\u3000-\u9fff\uac00-\ud7af]")  # a title known in another language alone


def ours(item):
    return item < CLASSIC_TO or item >= ITEM_FROM


def forever(folder):
    """The rows of forever-db's tables, as text: { table: { key: "{...}" } }."""
    tables, name = {}, None
    for f in ["ForeverDB.lua"] + ["ForeverDB_%d.lua" % i for i in range(2, 7)]:
        with open(os.path.join(folder, f), encoding="utf-8", errors="replace") as h:
            for line in h:
                m = re.match(r"D\.(\w+) = D\.\w+ or", line)
                if m:
                    name = m.group(1)
                    tables.setdefault(name, {})
                    continue
                m = re.match(r'(?:t\[("?)([^\]"]+)\1\])=(.*)$', line)
                if m and name:
                    tables[name][m.group(2)] = m.group(3).strip()
    return tables


def values(text):
    """A row of forever-db, read: { place (from 1): number, text or such a table }."""
    at = 0

    def value():
        nonlocal at
        if text[at] != "{":
            m = re.compile(r'"((?:[^"\\]|\\.)*)"|[^,}]+').match(text, at)
            at = m.end()
            if m.group(1) is not None:
                return m.group(1)
            t = m.group(0)
            return None if t == "nil" else int(t) if re.fullmatch(r"-?\d+", t) else t
        at += 1
        out, i = {}, 1
        while text[at] != "}":
            if text[at] == ",":
                at += 1
                continue
            m = re.compile(r'\["?([^"\]]+)"?\]=|([A-Za-z_]\w*)=').match(text, at)
            if m:
                at = m.end()
                out[m.group(1) or m.group(2)] = value()
            else:
                out[i] = value()
                i += 1
        at += 1
        return out
    return value()


def nums(s):
    return [int(x) for x in re.findall(r"\d+", s or "")]


def name_of(row):
    m = re.match(r'\{"((?:[^"\\]|\\.)*)"', row or "")
    return m and m.group(1) or None


def section(text, name):
    """The part of a data file that fills ns.data.<name>."""
    a = text.find("ns.data.%s =" % name)
    if a < 0:
        return ""
    b = text.find("\nns.data.", a + 8)
    return text[a:b if b > 0 else None]


def put_block(text, name):
    """The rows of put("<name>", {...}) and append("<name>", ...) in Data/Forever.lua."""
    out = ""
    for m in re.finditer(r'(?:put|append)\("%s", \{\n(.*?)\n\}' % name, text, re.S):
        out += m.group(1) + "\n"
    return out


def ids(text):
    return set(int(x) for x in re.findall(r"\[(\d+)\]\s*=", text))


def object_names(folder, wanted):
    """What the objects are called in each language: ForeverDB_Locales, beside ForeverDB."""
    out = {}
    for f in sorted(glob.glob(os.path.join(folder, "ForeverDB_Locales*.lua"))):
        text = open(f, encoding="utf-8").read()
        for m in re.finditer(r'local t = D\.loc\["(\w+)"\]\["obj"\]\n(.*?)\nend\)', text, re.S):
            if m.group(1) != "enUS":
                for i, name in re.findall(r'(?m)^t\[(\d+)\]="((?:[^"\\]|\\.)*)"$', m.group(2)):
                    if int(i) in wanted:
                        out.setdefault(m.group(1), {})[int(i)] = name
    return out


def lua(s):
    return '"' + s + '"'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True)
    ap.add_argument("--foreverdb", required=True)
    ap.add_argument("--data", default="Data")
    a = ap.parse_args()
    F = forever(a.foreverdb)
    toc = open(os.path.join(a.foreverdb, "ForeverDB.toc"), encoding="utf-8").read()
    assert re.search(r"^## Author: Fatedfr", toc, re.M), "not forever-db by Fatedfr"
    version = re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)
    db = sqlite3.connect(a.db)
    read = lambda f: open(os.path.join(a.data, f), encoding="utf-8").read()
    names_f, sources_f, forever_f = read("Names.lua"), read("Sources.lua"), read("Forever.lua")
    named = ids(section(names_f, "itemNames")) | ids(put_block(forever_f, "itemNames"))
    people = ids(section(names_f, "creatureNames")) | ids(put_block(forever_f, "creatureNames"))
    quests = ids(section(sources_f, "quests")) | ids(put_block(forever_f, "quests"))
    rewarded = ids(section(sources_f, "itemQuests")) | ids(put_block(forever_f, "itemQuests"))
    itemname = lambda i: name_of(F["item"].get(str(i)))

    # -- what the professions make: "skill:level:spell:item*n,...:recipe,...:T:made at once" ---
    rank = dict(db.execute("select entry, RequiredSkillRank from item_template where class = 9"))
    crafts, news = collections.defaultdict(list), {}
    # how many a spell makes at once, at the least: two bars of bronze, 200 shots
    many = {(s, i): p + 1 for s, i, p in db.execute(
        "select Id, EffectItemType1, EffectBasePoints1 from spell_template where Effect1 = 24") if p > 0}
    for spell, row in F["recipe"].items():
        f = lambda k: (re.search(r"[{,]%s=(\d+)" % k, row) or [None, None])[1]
        item, skill = f("m"), f("s")
        if not item or not skill or not ours(int(item)):
            continue
        item = int(item)
        re_ = re.search(r"re=\{(.*?)\}", row)
        parts = [(int(i), int(n)) for i, n in re.findall(r"\[(\d+)\]=(\d+)", re_.group(1) if re_ else "")]
        recipes = nums((re.search(r"[{,]i=\{([\d,]*)\}", row) or [0, ""])[1])
        # a Classic item made otherwise in the Season of Discovery: not here
        taught = ",t={" in row
        if item < ITEM_FROM and (any(not ours(i) for i, _ in parts)
                                 or (recipes and not taught and all(not ours(i) for i in recipes))):
            continue
        recipes = [i for i in recipes if ours(i) and not NOT_REAL.search(itemname(i) or "")]
        level, yellow = int(f("l") or 0), int(f("y") or 0)
        if level <= 1 and yellow > 60:  # not known there: the recipe's own
            level = max([rank.get(i, 0) for i in recipes] or [0])
        crafts[item].append((level or 9999, "%s:%d:%s:%s:%s:%s%s" % (skill, level, spell,
            ",".join("%d*%d" % p for p in parts), ",".join(map(str, recipes)), "T" if taught else "",
            ":%d" % many[(int(spell), item)] if (int(spell), item) in many else "")))
        if item not in named and itemname(item):
            news[item] = itemname(item)

    # -- the quests that reward Forever's own items --------------------------------------------
    gone = set(F.get("qgone", {})) | set(F.get("qnoclient", {}))
    item_quests, new_quests, new_people = collections.defaultdict(list), {}, {}
    for key, row in F["rew"].items():
        item = int(key)
        if item < ITEM_FROM or item in rewarded or not itemname(item):
            continue
        for q in nums(row):
            flags = F["qflag"].get(str(q), "")
            info = re.match(r'\{"((?:[^"\\]|\\.)*)",(-?\d+),(-?\d+)', F["quest"].get(str(q), ""))
            if str(q) in gone or "u" in flags:
                continue
            if q not in quests:
                if not info:
                    continue
                givers = []
                for k, n in re.findall(r'"([co])(\d+)"', F["qg"].get(str(q), "")):
                    givers.append(("N" if k == "c" else "O") + n)
                    if k == "c" and int(n) not in people and name_of(F["npc"].get(n)):
                        new_people[int(n)] = name_of(F["npc"][n])
                if not givers:
                    continue
                title = info.group(1)
                if FOREIGN.search(title):
                    title = "Quest %d" % q  # only known there in another language: the game has it in the player's
                new_quests[q] = "%s:%d:%s|%s" % (info.group(2), max(0, int(info.group(3))), ",".join(givers), title)
            item_quests[item].append("R%d" % q)
        if item in item_quests and item not in named:
            news[item] = itemname(item)
    # the letters that come after a quest (classic-db)
    for item, q in db.execute("""select distinct m.item, q.entry from mail_loot_template m
            join quest_template q on q.RewMailTemplateId = m.entry"""):
        if item in named and item not in rewarded and q in quests:
            item_quests[item].append("R%d" % q)

    # -- what comes before a quest, whom it is for ---------------------------------------------
    # forever-db's row of a quest: 2 its classes (a mask), 3 one of these done, 4 all of these done, 5 those that
    # shut each other out, 17 the one that must be under way
    qx = {int(q): values(row) for q, row in F["qx"].items()}
    letters = lambda q: F["qflag"].get(str(q), "")
    real = lambda q: str(q) in F["quest"] and str(q) not in F.get("qgone", {}) and "u" not in letters(q)
    of = lambda q, k: [x for x in (qx.get(q, {}).get(k) or {}).values() if real(x)]
    before, whom = {}, {}
    todo, seen = sorted(quests | set(new_quests)), quests | set(new_quests)
    while todo:
        q = todo.pop()
        # with both, the group alone: the other one goes round in a loop (95427), or says nothing more (95183)
        clauses = [[p] + of(p, 5) for p in of(q, 4)] or [of(q, 3)]
        parent = qx.get(q, {}).get(17)
        if parent and real(parent):
            clauses.append(["~%d" % parent])
        clauses = [list(dict.fromkeys(p for p in c if p != q)) for c in clauses]
        clauses = [c for c in clauses if c]
        if clauses:
            before[q] = ",".join("|".join(map(str, c)) for c in clauses)
        side = "A" if "A" in letters(q) else "H" if "H" in letters(q) else ""
        kinds = (qx.get(q, {}).get(2) or 0) & 1503  # Classic's nine classes
        whom[q] = side + (str(kinds) if kinds and kinds != 1503 else "")
        for p in nums(before.get(q)):
            if p in seen:
                continue
            seen.add(p)
            todo.append(p)
            # a step that no item names: its title, its level and who gives it
            title, level, least = (values(F["quest"][str(p)]).get(k) for k in (1, 2, 3))
            givers = []
            for k, n in re.findall(r'"([co])(\d+)"', F["qg"].get(str(p), "")):
                givers.append(("N" if k == "c" else "O") + n)
                if k == "c" and int(n) not in people and name_of(F["npc"].get(n)):
                    new_people[int(n)] = name_of(F["npc"][n])
            if not title or FOREIGN.search(title):
                title = "Quest %d" % p
            new_quests[p] = "%d:%d:%s|%s" % (level or -1, max(0, least or 0), ",".join(givers), title)
    whom = {q: w for q, w in whom.items() if w}
    # who takes them back, when not the one who gives them
    givers_of = {int(q): g for q, g in re.findall(r'\[(\d+)\]="-?\d+:\d+:([^|"]*)\|', section(sources_f, "quests")
                                                 + put_block(forever_f, "quests"))}
    givers_of.update({q: r.split(":", 2)[2].split("|")[0] for q, r in new_quests.items()})
    ends = {}
    for q in seen:
        who = [("N" if k == "c" else "O") + n for k, n in re.findall(r'"([co])(\d+)"', F["qe"].get(str(q), ""))]
        if who and set(who) != set(givers_of.get(q, "").split(",")):
            ends[q] = ",".join(who)
            for n in (w[1:] for w in who if w[0] == "N"):
                if int(n) not in people and name_of(F["npc"].get(n)):
                    new_people[int(n)] = name_of(F["npc"][n])
    # nobody gives them: the item that starts them (a letter, a map)
    starts, by_item = {}, collections.defaultdict(list)
    for i, r in F["start"].items():
        for q in nums(r):
            by_item[q].append(int(i))
    for q in seen:
        if q in givers_of and not givers_of[q]:
            for i in sorted(by_item[q]):
                if itemname(i) and not FOREIGN.search(itemname(i)):
                    starts[q] = str(i)
                    if i not in named:
                        news[i] = itemname(i)
                    break
    # what they give: items to choose from, sure ones, those nobody says which way,
    # copper, experience, reputation; how many of each item: Classic's data
    counts = collections.defaultdict(dict)
    pairs = ["RewChoiceItem%s%d" % (w, i) for i in range(1, 7) for w in ("Id", "Count")] \
        + ["RewItem%s%d" % (w, i) for i in range(1, 5) for w in ("Id", "Count")]
    for r in db.execute("select entry, %s from quest_template" % ", ".join(pairs)):
        for item, n in zip(r[1::2], r[2::2]):
            if item and n > 1:
                counts[r[0]][item] = n
    also, said, mailed = (collections.defaultdict(set) for _ in range(3))
    rewards = {}
    # what our items' pages say comes from a quest; a letter brings some of it
    letters = {q for (q,) in db.execute("select entry from quest_template where RewMailTemplateId > 0")}
    for text in (section(sources_f, "itemQuests"), put_block(forever_f, "itemQuests")):
        for i, l in re.findall(r'\[(\d+)\]\s*=\s*"([^"]*)"', text):
            for q in re.findall(r"[RC](\d+)", l):
                (mailed if int(q) in letters else said)[int(q)].add(int(i))
    for i, l in item_quests.items():
        for q in re.findall(r"[RC](\d+)", ",".join(l)):
            (mailed if int(q) in letters else said)[int(q)].add(int(i))
    factions = {n.strip('"'): int(f) for f, n in F["rfac"].items()}
    for i, r in F["rew"].items():
        for q in nums(r):
            also[q].add(int(i))
    for q in sorted(set(seen) | set(said) | set(mailed)):
        w = values(F["qrw"].get(str(q), "")) if str(q) in F["qrw"] else {}
        lists = [list((w.get(k) or {}).values()) for k in (3, 4)]
        lists[1] += [i for i in sorted(mailed[q]) if i not in lists[0] and i not in lists[1]]
        lists.append([i for i in sorted(also[q] | said[q]) if i not in lists[0] and i not in lists[1]
                      and (i in said[q] or itemname(i) and not FOREIGN.search(itemname(i)))])
        items = [",".join(str(i) + ("*%d" % counts[q][i] if i in counts[q] else "") for i in l) for l in lists]
        rep = {}
        for f, n in (values(F["qrep"][str(q)]) if str(q) in F["qrep"] else {}).items():
            f = int(f) if str(f).isdigit() else factions.get(f)  # some by name, often the same one twice
            if f and isinstance(n, int) and n:
                rep.setdefault(f, n)
        rep = ",".join("%d=%d" % kv for kv in sorted(rep.items()))
        row = "|".join(items + [str(max(0, w.get(1) or 0)), str(w.get(2) or 0), rep])
        if row != "|||0|0|":
            rewards[q] = row
    # the objects that give them or take them back: their names
    objects = ids(section(names_f, "objectNames")) | ids(put_block(forever_f, "objectNames"))
    new_objects = {}
    for n in {int(n) for s in list(givers_of.values()) + list(ends.values()) for n in re.findall(r"O(\d+)", s)} - objects:
        if name_of(F["obj"].get(str(n))):
            new_objects[n] = name_of(F["obj"][str(n)])
    abroad = object_names(os.path.join(os.path.dirname(os.path.abspath(a.foreverdb)), "ForeverDB_Locales"), new_objects)
    # where they are, for those Classic's data and the other files do not place
    data = {f: read(f) for f in ("Spawns.lua", "Places.lua", "Forever.lua", "Nodes.lua", "Maps.lua")}
    placed = lambda name: set().union(*(ids(section(t, name)) | ids(put_block(t, name)) for t in data.values()))
    area_of = {int(ui): int(area) for area, ui in re.findall(r"\[(\d+)\]=(\d+)", section(data["Maps.lua"], "zoneUiMap"))}
    spots, places = {"N": {}, "O": {}}, {"N": {}, "O": {}}
    known = {"N": placed("npcSpawns") | placed("npcSpots"), "O": placed("objectSpawns") | placed("objectSpots")}
    inside = {k: placed(n) for k, n in (("N", "npcPlaces"), ("O", "objectPlaces"))}
    for k, n in {(p[0], int(p[1:])) for s in list(givers_of.values()) + list(ends.values()) for p in re.findall(r"[NO]\d+", s)}:
        if n in known[k] or n in inside[k]:
            continue
        where, tokens = [], []
        for ui, xy in re.findall(r"\[(\d+)\]=\{([\d,]*)\}", F["spm"].get(("c" if k == "N" else "o") + str(n), "")):
            v = nums(xy)
            pts = ["%d,%d" % (x, y) for x, y in zip(v[::2], v[1::2]) if x <= 1000 and y <= 1000][:8]
            if pts:
                where.append(ui + ":" + ";".join(pts))
                tokens.append("A%d" % area_of[int(ui)] if int(ui) in area_of else "U" + ui)
        if where:
            spots[k][n] = "|".join(where)
            places[k][n] = ",".join(tokens[:3]) + ("+%d" % (len(tokens) - 3) if len(tokens) > 3 else "")
    # a loop is a mistake of the source: the clause that closes it goes
    loops, state = [], {}

    def walk(q):
        state[q] = 1
        kept = []
        for clause in before.get(q, "").split(","):
            if any(state.get(p) == 1 for p in nums(clause)):
                loops.append((q, clause))
                continue
            for p in nums(clause):
                if p not in state:
                    walk(p)
            kept.append(clause)
        if q in before:
            before[q] = ",".join(kept)
        state[q] = 2
    for q in sorted(before):
        if q not in state:
            walk(q)
    before = {q: c for q, c in before.items() if c}

    # -- the other ways: "<letter>..." -----------------------------------------------------------
    ways = collections.defaultdict(list)
    # disenchanting: "D<quality>:<weapon 2, armour 4>:<item level from>:<to>:<chance from>:<to>"; by
    # item level, what most items of that level give (a few odd ones are left out)
    share = collections.defaultdict(list)
    for entry, item, chance, group in db.execute(
            "select entry, item, ChanceOrQuestChance, groupid from disenchant_loot_template"):
        share[entry].append((item, chance, group))
    votes = collections.defaultdict(collections.Counter)
    for entry, cls, quality, level in db.execute(
            "select DisenchantID, class, Quality, ItemLevel from item_template where DisenchantID > 0 and class in (2, 4)"):
        votes[(quality, cls, level)][entry] += 1
    spans = {}
    for (quality, cls, level), v in votes.items():
        rows = share.get(v.most_common(1)[0][0], [])
        rest = 100 - sum(c for _, c, _ in rows if c > 0)
        zero = sum(1 for _, c, _ in rows if c == 0) or 1
        for item, chance, _ in rows:
            p = chance if chance > 0 else rest / zero
            if p > 0:
                k = (item, quality, cls)
                x = spans.get(k, (level, level, p, p))
                spans[k] = (min(x[0], level), max(x[1], level), min(x[2], p), max(x[3], p))
    for (item, quality, cls), x in sorted(spans.items(), key=lambda s: (s[0][1], -s[1][3], s[0])):
        ways[item].append("D%d:%d:%d:%d:%g:%g" % (quality, cls, x[0], x[1], round(x[2], 1), round(x[3], 1)))
    # conjured by a class: "S<class>"; made by using an item: "I<item>"
    tools = collections.defaultdict(set)
    for i in range(1, 6):
        for item, spell in db.execute("select entry, spellid_%d from item_template where spellid_%d > 0 and spelltrigger_%d = 0"
                                      % (i, i, i)):
            tools[spell].add(item)
    names = dict(db.execute("select entry, name from item_template"))
    used = ids(section(sources_f, "itemUse"))
    for i in (1, 2, 3):
        for spell, item, family in db.execute("select Id, EffectItemType%d, SpellFamilyName from spell_template "
                                              "where Effect%d = 24 and EffectItemType%d > 0" % (i, i, i)):
            if item in crafts or item not in named or NOT_REAL.search(names.get(item, "")):
                continue
            if family in FAMILY and not tools.get(spell):
                w = "S" + FAMILY[family]
                if w not in ways[item]:
                    ways[item].append(w)
            for tool in sorted(tools.get(spell, ())):
                w = "I%d" % tool
                if tool != item and item not in used and tool in named and not NOT_REAL.search(names.get(tool, "")) \
                        and w not in ways[item]:
                    ways[item].append(w)
    # the fishing pools, by the item they are for: "P<map>,<map>..."
    pools = collections.defaultdict(set)
    for obj, loot in db.execute("select entry, data1 from gameobject_template where type = 25 and data1 > 0"):
        node = F["gnode"].get(str(obj), "")
        maps = set(int(x) for x in re.findall(r"\[(\d+)\]=", (re.search(r"z=\{(.*?)\}", node) or [0, ""])[1]))
        if not maps:
            continue
        for item, chance in db.execute("select item, ChanceOrQuestChance from gameobject_loot_template where entry = ? "
                                       "and mincountOrRef > 0", (loot,)):
            pools[item] |= maps
    for item, maps in pools.items():
        if item in named and item not in crafts:
            ways[item].append("P" + ",".join(map(str, sorted(maps))))

    # names for what a recipe asks for that nothing else names: read by id, never searched
    parts = {}
    for rows in crafts.values():
        for _, r in rows:
            f = r.split(":")
            for i in nums(re.sub(r"\*\d+", "", f[3])) + nums(f[4]):
                if i not in named and i not in news and itemname(i):
                    parts[i] = itemname(i)

    def table(name, rows):
        if not rows:
            return ""
        return 'put("%s", {\n%s\n})\n' % (name, ",\n".join("[%d]=%s" % (k, lua(rows[k])) for k in sorted(rows)) + ",")
    out = """-- Generated by tools/build_crafts.py, do not edit.
-- The ways to get an item that are not a loot: made by a profession,
-- disenchanted, conjured, made by using another item, fished in a pool; the
-- quests that reward Forever's own items; what comes before a quest.
-- Professions and Forever's quests: forever-db %s by Fatedfr (GPL-3.0,
-- https://github.com/foreverfraddons/forever-db), changed: filtered and put in
-- this addon's format. The rest: CMaNGOS classic-db (GPL-3.0). See CREDITS.md.
local _, ns = ...
local d = ns.data

local function put(name, rows)
    d[name] = d[name] or {}
    local t = d[name]
    for k, v in pairs(rows) do
        if t[k] == nil then t[k] = v end
    end
end

-- item -> "skill line:level (0: not known):spell:reagent*count,...:recipe,...:T (taught by a trainer):how many at once (none: one);..."
""" % version
    out += table("crafts", {k: ";".join(r for _, r in sorted(v)) for k, v in crafts.items()})
    out += "-- item -> D<quality>:<class>:<item levels>:<chances> disenchanted, S<class> conjured,\n" \
           "-- I<item> made by using it, P<map>,... fished in a pool there; \";\" between them\n"
    out += table("itemWays", {k: ";".join(v) for k, v in ways.items() if v})
    out += table("itemQuests", {k: ",".join(v) for k, v in item_quests.items()})
    out += table("quests", new_quests)
    out += "-- quest -> what comes before it: all of \"a,b\", one of \"a|b\", \"~a\": under way\n"
    out += table("questBefore", before)
    out += "-- quest -> who takes it back (N a creature, O an object), when not who gives it\n"
    out += table("questEnds", ends)
    out += "-- quest -> the item that starts it, when nobody gives it\n"
    out += table("questItems", starts)
    out += "-- quest -> what it gives: items to choose from|sure ones|others|copper|experience|faction=reputation\n"
    out += table("questRewards", rewards)
    out += "-- quest -> whom it is for: A Alliance, H Horde, then a mask of classes\n"
    out += table("questFor", whom)
    out += table("creatureNames", new_people)
    out += table("objectNames", new_objects)
    out += "-- where they are: as in Data/Forever.lua\n"
    for k, what in (("N", "npc"), ("O", "object")):
        out += table(what + "Spots", spots[k]) + table(what + "Places", places[k])
    if abroad:
        out += "-- in the other languages\nfor locale, names in pairs({\n"
        for loc in sorted(abroad):
            rows = ['[%d]="%s",' % (i, n) for i, n in sorted(abroad[loc].items()) if n != new_objects[i]]
            out += "%s = { %s },\n" % (loc, " ".join(rows))
        out += "}) do\n    local t = d.objectLocales and d.objectLocales[locale]\n" \
               "    if t then for id, name in pairs(names) do t[id] = t[id] or name end end\nend\n"
    givers = sorted({int(n) for r in new_quests.values() for n in re.findall(r"N(\d+)", r.split("|")[0])})
    if givers:
        out += "-- they give quests, whatever else they do\nfor _, npc in ipairs({ %s }) do\n" % ", ".join(map(str, givers))
        out += "    local roles = d.npcRoles[npc] or \"\"\n"
        out += "    if not roles:find(\"Q\", 1, true) then d.npcRoles[npc] = roles .. \"Q\" end\nend\n"
    out += table("itemNames", news)
    out += table("partNames", parts)
    with open(os.path.join(a.data, "Crafts.lua"), "w", encoding="utf-8", newline="\n") as h:
        h.write(out)
    print("crafts", len(crafts), "ways", len([1 for v in ways.values() if v]), "item quests", len(item_quests), "quests",
          len(new_quests), "with some before", len(before), "loops cut", loops, "for some only", len(whom), "taken back by another", len(ends), "started by an item", len(starts), "with a reward", len(rewards), "people", len(new_people), "placed", len(spots["N"]), len(spots["O"]), "objects", len(new_objects), {k: len(v) for k, v in abroad.items()}, "names", len(news), "part names", len(parts), "bytes", len(out))


main()
