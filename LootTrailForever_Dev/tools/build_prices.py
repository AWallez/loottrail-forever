"""Data/Prices.lua: what a vendor asks besides money, and Forever's own prices.

    python build_prices.py --db classicdb.sqlite --forever <ForeverDB> --att <AllTheThings> --data <Data>

- itemCosts: currencies and items to hand over, from AllTheThings' tables for
  WoW Forever (MIT). By vendor when they do not all ask the same.
- itemNeeds: the standing a faction asks. The item's own (the client's item
  table, through forever-db), what the vendor asks for it (AllTheThings, then
  classic-db's conditions) and what the vendor asks for everything (mounts).
- itemPrices: the client's price where Classic's is not Forever's, and that of
  items players saw sold for money (forever-db).

After build_forever.ps1: it reads who sells what in Sources.lua and Forever.lua.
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
from build_nodes import lua_text, quoted, read_tables  # noqa: E402

TOKEN = re.compile(r'"(?:[^"\\]|\\.)*"|\[\[.*?\]\]|--[^\n]*|[A-Za-z_][\w.]*|-?\d+(?:\.\d+)?|\S', re.S)
KEPT = ("cost", "minReputation", "itemID")
# reputation points -> the game's standing: 5 friendly, 6 honored, 7 revered, 8 exalted
STANDINGS = ((42000, 8), (21000, 7), (9000, 6), (3000, 5))
NEUTRAL = 4  # who asks no more than that asks nothing
# both sides know these, but only one serves each: the battlegrounds' factions
SIDES = {729: "h", 510: "h", 889: "h", 730: "a", 509: "a", 890: "a"}
AT_LEAST = {"itemCosts": 400, "itemNeeds": 500}  # fewer: AllTheThings changed its files, not its data


def standing(points):
    return next((s for least, s in STANDINGS if points >= least), NEUTRAL)


def calls(text):
    """AllTheThings' files are calls in calls, n(vendor,{g={i(item,{cost=...})}}):
    each one with a price or a standing, as (calls around it, its name, its numbers, what it says)."""
    toks, stack, brace, i = TOKEN.findall(text), [], 0, 0
    while i < len(toks):
        t = toks[i]
        top = stack[-1] if stack else None
        if t == "(":
            stack.append((toks[i - 1] if i else "", [], brace, {}))
        elif t == ")" and stack:
            stack.pop()
            if top[3]:
                yield stack, top[0], top[1], top[3]
        elif t == "{":
            brace += 1
        elif t == "}":
            brace -= 1
        elif top and brace == top[2] and re.fullmatch(r"-?\d+", t):
            top[1].append(int(t))
        elif top and brace == top[2] + 1 and t in KEPT and toks[i + 1:i + 2] == ["="]:
            i += 2
            start, depth = i, 0
            while True:
                depth += (toks[i] == "{") - (toks[i] == "}")
                if depth <= 0:
                    break
                i += 1
            top[3][t] = "".join(toks[start:i + 1])
        i += 1


def read_att(folder):
    """costs, needs: item -> { vendor (0: any) -> ... }; vendors: vendor -> (faction, standing, race it spares)."""
    costs, needs, vendors = collections.defaultdict(dict), collections.defaultdict(dict), {}
    files = sorted(glob.glob(os.path.join(folder, "*.lua")))
    if not files:
        sys.exit("aucun fichier d'AllTheThings dans %s" % folder)
    for path in files:
        with open(path, encoding="utf-8") as f:
            text = f.read()
        spared = {int(npc): int(race) for race, npc in re.findall(
            r"RaceIndex==(\d+) then\s+t\.minReputation=nil end\s+return t end\)\(\s*n\((\d+)", text)}
        for around, name, numbers, says in calls(text):
            rep = re.fullmatch(r"\{(\d+),(-?\d+)\}", says.get("minReputation", ""))
            rep = rep and (int(rep[1]), standing(int(rep[2])))
            if name == "n" and rep and numbers and numbers[0] > 0:
                vendors[numbers[0]] = (*rep, spared.get(numbers[0]))
                continue
            item = says.get("itemID") or (name == "s" and len(numbers) > 1 and numbers[1]) or (name == "i" and numbers and numbers[0])
            if not item:
                continue
            item = int(item)
            vendor = next((n[0] for f, n, *_ in reversed(around) if f == "n" and n and n[0] > 0), 0)
            parts = re.findall(r'\{"([cig])",(\d+)(?:,(\d+))?\}', says.get("cost", ""))
            if any(k != "g" for k, *_ in parts):  # (money alone: the client's price is better)
                costs[item][vendor] = "+".join("g%s" % a if k == "g" else "%s%s*%s" % (k, a, b or 1) for k, a, b in parts)
            if rep and rep[1] > NEUTRAL:
                needs[item][vendor] = rep
    return costs, needs, vendors


def read_classic(db, side_of, faction_side):
    """What classic-db's conditions ask at a vendor: (item, vendor) -> (faction, standing)."""
    q = sqlite3.connect(db).execute
    conditions = {r[0]: r[1:] for r in q("select condition_entry, type, value1, value2 from conditions")}

    def asked(entry, vendor):
        kind, a, b = conditions.get(entry, (0, 0, 0))
        if kind == 5:
            return [(a, b + 1)]
        both = [r for e in (a, b) for r in asked(e, vendor)] if kind in (-1, -2) else []
        # "this side's faction or the other's": the vendor's own side
        mine = [r for r in both if side_of.get(vendor) == faction_side.get(r[0])]
        return mine or both[:1]
    out = {}
    for sql in ("select entry, item, condition_id from npc_vendor where condition_id > 0",
                "select c.entry, v.item, v.condition_id from npc_vendor_template v "
                "join creature_template c on c.VendorTemplateId = v.entry where v.condition_id > 0"):
        for vendor, item, entry in q(sql):
            for rep in asked(entry, vendor)[:1]:
                out[item, vendor] = rep
    return out


def by_vendor(told, sellers):
    """{ vendor: text } as one text: the same for all, or "vendor=text|vendor=text"."""
    told = {v: t for v, t in told.items() if t}
    if not told:
        return None
    if len(set(told.values())) == 1 and set(told) >= set(sellers):
        return next(iter(told.values()))
    return "|".join("%d=%s" % (v, told[v]) for v in sorted(told))


def main():
    ap = argparse.ArgumentParser()
    for o in ("--db", "--forever", "--att", "--data"):
        ap.add_argument(o, required=True)
    a = ap.parse_args()

    def table(name, start):
        with open(os.path.join(a.data, name), encoding="utf-8") as f:
            text = f.read()
        at = text.index(start)
        return {int(k): v for k, v in re.findall(r'\[(\d+)\]="([^"]*)"', text[at:text.index("\n}", at)])}
    sellers = collections.defaultdict(set)
    for t in (table("Sources.lua", "ns.data.itemVendors = {"), table("Forever.lua", 'append("itemVendors", {')):
        for item, v in t.items():
            sellers[item] |= {int(x.split(":")[0]) for x in v.split(",")}
    known = table("Sources.lua", "ns.data.itemPrices = {")
    named = set(table("Names.lua", "ns.data.creatureNames = {")) | set(table("Forever.lua", 'put("creatureNames", {'))
    fdb = read_tables(a.forever, ["item", "vp", "iprice", "nfac", "rfaci", "rfac"])
    costs, needs, strict = read_att(a.att)
    side = {k: v.strip('"').lower() for k, v in fdb["nfac"].items()}
    faction_side = {**{k: re.search(r'"(\w+)"', v)[1] for k, v in fdb["rfaci"].items() if '"' in v}, **SIDES}
    classic = read_classic(a.db, side, faction_side)

    # vendors only AllTheThings knows (the Darkmoon Faire's prizes)
    more = {}
    for item, told in {**costs, **{i: {**needs[i], **costs.get(i, {})} for i in needs}}.items():
        new = {v for v in told if v and v in named and v not in sellers.get(item, ())}
        if new and item in costs:
            more[item] = ",".join("%d:0" % v for v in sorted(new))
            sellers[item] |= new

    own = {}  # the item's own standing: to buy it and to use it
    for item, row in fdb["item"].items():
        m = re.match(r'\{"(?:[^"\\]|\\.)*",(.*)\}', row)
        f = m[1].split(",") if m else ()
        if len(f) > 12 and f[11].isdigit() and int(f[11]) and f[12].isdigit() and int(f[12]) + 1 > NEUTRAL:
            own[item] = (int(f[11]), int(f[12]) + 1)

    out = {"itemCosts": {}, "itemNeeds": {}}
    for item, who in sellers.items():
        told = costs.get(item, {})
        out["itemCosts"][item] = by_vendor({v: told.get(v) or told.get(0) for v in who}, who)
        asked = {}
        for v in who:
            wants = {}  # faction -> (standing, race spared)
            for rep in (own.get(item), needs.get(item, {}).get(v) or needs.get(item, {}).get(0) or classic.get((item, v)), strict.get(v)):
                if rep and rep[1] > NEUTRAL and rep[1] > wants.get(rep[0], (0,))[0]:
                    wants[rep[0]] = (rep[1], rep[2] if len(rep) > 2 else None)
            asked[v] = "+".join("%d*%d" % (f, s) + ("!%d" % r if r else "") for f, (s, r) in sorted(wants.items()))
        out["itemNeeds"][item] = by_vendor(asked, who)
    out = {name: {i: v for i, v in t.items() if v} for name, t in out.items()}

    sides = {v: side[v].upper() for who in sellers.values() for v in who if side.get(v) in ("a", "h")}

    factions = {int(f) for v in out["itemNeeds"].values() for f in re.findall(r"(\d+)\*", v)}
    names = {f: quoted(fdb["rfac"].get(f, "")) for f in factions}

    seen = collections.defaultdict(set)  # item -> the money players saw asked for it
    for row in fdb["vp"].values():
        for item, copper, lot in re.findall(r"\[(\d+)\]=\{(\d+),(\d+)", row):
            seen[int(item)].add((int(copper), int(lot)))
    prices = {}
    for item in sellers:
        client = [int(x) for x in re.findall(r"\d+", fdb["iprice"].get(item, ""))]
        paid = {x for x in seen[item] if x[0]}
        if item in known:
            copper, lot = map(int, known[item].split(":"))
            if len(client) == 3 and client[0] and client[2] == lot and client[0] != copper:
                prices[item] = "%d:%d" % (client[0], lot)
        elif item not in out["itemCosts"] and paid:
            best = max(paid)  # a standing makes it cheaper: the most is the plain price
            prices[item] = "%d:%d" % ((client[0], client[2]) if len(client) == 3 and client[0] >= best[0] and client[2] == best[1] else best)

    for name, least in AT_LEAST.items():
        if len(out[name]) < least:
            sys.exit("%s : %d seulement, au moins %d attendus" % (name, len(out[name]), least))

    def rows(t):
        lines, line = [], ""
        for s in ('[%d]="%s",' % (i, t[i]) for i in sorted(t)):
            if len(line) + len(s) > 110:
                lines.append(line)
                line = ""
            line += s
        return "\n".join(lines + [line])
    with open(os.path.join(a.data, "Prices.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write("-- Generated by tools/build_prices.py, do not edit.\n"
                "-- From AllTheThings (MIT, copyright (c) 2026 AllTheThings WoW Addon), forever-db by\n"
                "-- Fatedfr (GPL v3) and CMaNGOS classic-db (GPL v3).\n"
                "local _, ns = ...\nlocal d = ns.data\n\n"
                "-- item -> what is handed over: c<currency>*<count>, i<item>*<count>, g<copper>, joined by +;\n"
                "-- \"<vendor>=...|<vendor>=...\" when it depends on who sells it\n"
                "d.itemCosts = {\n%s\n}\n\n"
                "-- item -> the standing asked, the same way: <faction>*<standing, 5 friendly to 8 exalted>,\n"
                "-- !<race> for the race it is not asked of\n"
                "d.itemNeeds = {\n%s\n}\n\n"
                "-- those factions' names, when the game does not say them\n"
                "d.factionNames = {\n%s\n}\n\n"
                "-- vendor -> the only side it serves\n"
                "d.vendorSides = {\n%s\n}\n\n"
                "local function put(name, rows)\n    for k, v in pairs(rows) do d[name][k] = v end\nend\n\n"
                "-- Forever's prices in copper, where Classic's differ or were not known\n"
                "put(\"itemPrices\", {\n%s\n})\n\n"
                "-- more vendors, as in Forever.lua\n"
                "local function append(name, rows, sep)\n    local t = d[name]\n"
                "    for k, v in pairs(rows) do t[k] = t[k] and (t[k] .. sep .. v) or v end\nend\n"
                "append(\"itemVendors\", {\n%s\n}, \",\")\n" % (
                    rows(out["itemCosts"]), rows(out["itemNeeds"]),
                    "\n".join("[%d]=%s," % (f, lua_text(names[f])) for f in sorted(names) if names[f]), rows(sides), rows(prices), rows(more)))
    clash = [i for i in own for v, r in needs.get(i, {}).items() if v in sellers.get(i, ()) and r[0] == own[i][0] and r != own[i]]
    print("%d costs, %d standings, %d prices (%d corrected), %d more vendors, %d of one side ; %d standings told twice differently %s" % (
        len(out["itemCosts"]), len(out["itemNeeds"]), len(prices), sum(i in known for i in prices), len(more), len(sides), len(clash), clash[:10]))


if __name__ == "__main__":
    main()
