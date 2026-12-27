"""The dungeons (Data/Dungeons.lua): their bosses and their wings.

- bosses: named below (common knowledge of the game), found by name in
  classic-db; those a script summons (not spawned in the database) are added
  to their dungeon. In Forever's own dungeons, where no list exists: the
  creatures that alone drop several rare or epic pieces, from forever-db.
- wings: Scarlet Monastery, Dire Maul, Stratholme, Blackrock Spire and
  Maraudon are one map each for the game. Every spawn goes to the wing of the
  nearest known point (bosses, ways in), step by step from spawn to spawn, so
  a wing follows its corridors. Doors: where each way out puts you
  (classic-db's areatrigger_teleport).
- rooms: the names the game shows inside, in English and in French (the
  client's own WMOAreaTable; forever-db's recorded rooms for the bosses in
  them).

Usage:
    python -I tools/build_dungeons.py --db <classicdb.sqlite> --foreverdb <AddOns/ForeverDB> --data Data
"""
import argparse
import glob
import heapq
import os
import re
import sqlite3
import sys
from collections import defaultdict

# instance map -> its bosses, by name ("name@id" when the name is shared)
BOSSES = {
    33: "Rethilgore|Razorclaw the Butcher|Baron Silverlaine|Commander Springvale|Odo the Blindwatcher|"
        "Fenrus the Devourer|Wolf Master Nandos|Archmage Arugal",
    34: "Targorr the Dread|Kam Deepfury|Hamhock|Dextren Ward|Bazil Thredd",
    36: "Rhahk'Zor|Sneed|Sneed's Shredder|Gilnid|Mr. Smite|Captain Greenskin|Edwin VanCleef|Cookie",
    43: "Lady Anacondra|Lord Cobrahn|Kresh|Lord Pythas|Skum|Lord Serpentis|Verdan the Everliving|Mutanus the Devourer",
    47: "Roogug|Aggem Thorncurse|Death Speaker Jargba|Overlord Ramtusk|Agathelos the Raging|Charlga Razorflank",
    48: "Ghamoo-ra|Lady Sarevess|Gelihast|Lorgus Jett|Baron Aquanis|Twilight Lord Kelris|Old Serra'kis|Aku'mai",
    70: "Revelosh|Baelog|Olaf|Eric \"The Swift\"|Ironaya|Obsidian Sentinel|Ancient Stone Keeper|Galgann Firehammer|"
        "Grimlok|Archaedas",
    90: "Grubbis|Viscous Fallout|Electrocutioner 6000|Crowd Pummeler 9-60|Mekgineer Thermaplugg",
    109: "Atal'alarion|Dreamscythe|Weaver|Jammal'an the Prophet|Ogom the Wretched|Morphaz|Hazzas|Shade of Eranikus|"
         "Avatar of Hakkar|Gasher|Loro|Hukku|Zolo|Mijan|Zul'Lor",
    129: "Tuten'kash|Mordresh Fire Eye|Glutton|Amnennar the Coldbringer|Plaguemaw the Rotting",
    189: "Interrogator Vishas|Bloodmage Thalnos|Houndmaster Loksey|Arcanist Doan|Herod|High Inquisitor Fairbanks|"
         "Scarlet Commander Mograine|High Inquisitor Whitemane",
    209: "Antu'sul|Theka the Martyr|Witch Doctor Zum'rah|Nekrum Gutchewer|Shadowpriest Sezz'ziz|Hydromancer Velratha|"
         "Gahz'rilla|Chief Ukorz Sandscalp|Ruuzlu",
    229: "Highlord Omokk|Shadow Hunter Vosh'gajin|War Master Voone|Mother Smolderweb|Urok Doomhowl|"
         "Quartermaster Zigris|Halycon|Gizrul the Slavener|Overlord Wyrmthalak|Mor Grayhoof|Pyroguard Emberseer|"
         "Solakar Flamewreath|Goraluk Anvilcrack|Warchief Rend Blackhand|Gyth|The Beast|General Drakkisath|"
         "Lord Valthalak",
    230: "High Interrogator Gerstahn|Lord Roccor|Houndmaster Grebmar|Gorosh the Dervish|Grizzle|Eviscerator|"
         "Ok'thor the Breaker|Anub'shiah|Hedrum the Creeper|Pyromancer Loregrain|Lord Incendius|Warder Stilgiss|Verek|"
         "Fineous Darkvire|Bael'Gar|General Angerforge|Golem Lord Argelmach|Hurley Blackbreath|Phalanx|"
         "Ribbly Screwspigot|Plugger Spazzring|Ambassador Flamelash|Anger'rel|Seeth'rel|Dope'rel|Gloom'rel|Vile'rel|"
         "Hate'rel|Doom'rel|Magmus|Princess Moira Bronzebeard|Emperor Dagran Thaurissan|Watchman Doomgrip",
    289: "Kirtonos the Herald|Jandice Barov|Rattlegore|Marduk Blackpool|Vectus|Ras Frostwhisper|Instructor Malicia|"
         "Doctor Theolen Krastinov|Lorekeeper Polkelt|The Ravenian|Lord Alexei Barov|Lady Illucia Barov|"
         "Darkmaster Gandling|Blood Steward of Kirtonos|Death Knight Darkreaver|Kormok",
    329: "The Unforgiven|Timmy the Cruel|Malor the Zealous|Cannon Master Willey|Crimson Hammersmith|"
         "Archivist Galford|Grand Crusader Dathrohan|Balnazzar|Fras Siabi|Hearthsinger Forresten|Postmaster Malown|"
         "Jarien|Sothos|Magistrate Barthilas|Nerub'enkan|Baroness Anastari|Maleki the Pallid|Ramstein the Gorger|"
         "Baron Rivendare|Black Guard Swordsmith",
    349: "Noxxion|Razorlash|Lord Vyletongue|Celebras the Cursed|Landslide|Tinkerer Gizlock|Rotgrip|Princess Theradras",
    389: "Oggleflint|Taragaman the Hungerer|Jergosh the Invoker|Bazzalan",
    429: "Pusillin|Zevrim Thornhoof|Hydrospawn|Lethtendris|Pimgib|Alzzin the Wildshaper|Isalien|Tendris Warpwood|"
         "Magister Kalendris|Illyanna Ravenoak|Tsu'zee|Immol'thar|Lord Hel'nurath|Prince Tortheldrin|Guard Mol'dar|"
         "Stomper Kreeg|Guard Fengus|Guard Slip'kik|Captain Kromcrush|Cho'Rush the Observer|King Gordok",
    249: "Onyxia",
    309: "High Priestess Jeklik|High Priest Venoxis|High Priestess Mar'li|Bloodlord Mandokir|Ohgan|Gri'lek|Hazza'rah|"
         "Renataki|Wushoolay|Gahz'ranka|High Priest Thekal|High Priestess Arlokk|Jin'do the Hexxer|Hakkar",
    409: "Lucifron|Magmadar|Gehennas|Garr|Baron Geddon|Shazzrah|Golemagg the Incinerator|Sulfuron Harbinger|"
         "Majordomo Executus|Ragnaros",
    469: "Razorgore the Untamed|Vaelastrasz the Corrupt|Broodlord Lashlayer|Firemaw|Ebonroc|Flamegor|Chromaggus|"
         "Nefarian",
    509: "Kurinnaxx|General Rajaxx|Moam|Buru the Gorger|Ayamiss the Hunter|Ossirian the Unscarred",
    531: "The Prophet Skeram|Lord Kri|Princess Yauj|Vem|Battleguard Sartura|Fankriss the Unyielding|Viscidus|"
         "Princess Huhuran|Emperor Vek'lor|Emperor Vek'nilash|Ouro|C'Thun",
    533: "Patchwerk|Grobbulus|Gluth|Thaddius|Anub'Rekhan|Grand Widow Faerlina|Maexxna|Instructor Razuvious|"
         "Gothik the Harvester|Highlord Mograine|Thane Korth'azz|Lady Blaumeux|Sir Zeliek|Noth the Plaguebringer|"
         "Heigan the Unclean|Loatheb|Sapphiron|Kel'Thuzad",
    30: "Vanndar Stormpike|Drek'Thar|Captain Balinda Stonehearth|Captain Galvangar",
}

# instance map -> its wings: key (Locales.lua, WING_<key>), known points
# (bosses by name, ways in by areatrigger_teleport id), the ways out next to
# their doors (areatrigger_teleport ids, or "continent,x,y"), the bosses to
# add there (summoned by a script, or met in two wings), the rooms (English, then French).
WINGS = {
    189: [
        ("SM_GRAVEYARD", "Interrogator Vishas|Bloodmage Thalnos", [45], [602], "",
         "Chamber of Atonement|Forlorn Cloister|Honor's Tomb",
         "Chambre de l'expiation|Cloître solitaire|Tombe de l'honneur"),
        ("SM_LIBRARY", "Houndmaster Loksey|Arcanist Doan", [614], [608], "",
         "Huntsman's Cloister|Gallery of Treasures|Athenaeum",
         "Cloître du veneur|Galerie des trésors|Athenaeum"),
        ("SM_ARMORY", "Herod", [612], [606], "",
         "Training Grounds|Footman's Armory|Crusader's Armory|Hall of Champions",
         "Terrains d'entraînement|Armurerie des fantassins|Armurerie des Croisés|Hall des Champions"),
        ("SM_CATHEDRAL", "High Inquisitor Fairbanks|Scarlet Commander Mograine|High Inquisitor Whitemane",
         [610], [604], "", "Chapel Gardens|Crusader's Chapel", "Jardins de la chapelle|Chapelle des Croisés"),
    ],
    # one door for both halves: only the rooms tell them apart
    229: [
        ("BRS_LOWER", "Highlord Omokk|Shadow Hunter Vosh'gajin|War Master Voone|Mother Smolderweb|"
         "Quartermaster Zigris|Halycon|Overlord Wyrmthalak|Scarshield Infiltrator|Warosh|Bijou", [], [],
         "Urok Doomhowl|Gizrul the Slavener|Mor Grayhoof",
         "Hordemar City|Mok'Doom|Tazz'Alaor|Skitterweb Tunnels|Chamber of Battle|Halycon's Lair",
         "Cité d'Hordemar|Mok'Doom|Tazz'Alor|Tunnels de Toile-grouillante|Chambre de guerre|Antre d'Halycon"),
        ("BRS_UPPER", "Pyroguard Emberseer|Goraluk Anvilcrack|The Beast|General Drakkisath|Awbee", [], [],
         "Solakar Flamewreath|Warchief Rend Blackhand|Gyth|Lord Valthalak",
         "Hall of Binding|The Rookery|Hall of Blackhand|Blackrock Stadium|The Furnace|Dragonspire Hall|Spire Throne",
         "La colonie|Hall de Blackhand|Stade Rochenoire|La Fournaise|Hall de la Flèche des dragons|Trône du Pic"),
    ],
    329: [
        ("STRAT_MAIN", "The Unforgiven|Malor the Zealous|Cannon Master Willey|Archivist Galford|"
         "Grand Crusader Dathrohan|Stratholme Courier", [2216, 2217], ["0,3352,-3379"],
         "Timmy the Cruel|Crimson Hammersmith|Balnazzar|Fras Siabi|Postmaster Malown|Jarien|Sothos",
         "King's Square|Market Row|Festival Lane|Crusaders' Square|The Scarlet Bastion|The Hall of Lights|The Hoard|"
         "The Crimson Throne|Alonsus Chapel|Main Gate",
         "Place du Roi|Allée du marché|Allée du festival|Place des croisés|Le Bastion écarlate|Le Hall des lumières|"
         "Le Trésor|Le Trône cramoisi|Chapelle d'Alonsus|Porte principale"),
        ("STRAT_SERVICE", "Magistrate Barthilas|Nerub'enkan|Baroness Anastari|Maleki the Pallid|Baron Rivendare",
         [2214], [2221], "Ramstein the Gorger|Black Guard Swordsmith",
         "Elders' Square|The Gauntlet|Slaughter Square|The Slaughter House|Service Entrance",
         "Place des Anciens|Le Défi|Place du massacre|L'Abattoir|Entrée de service"),
    ],
    349: [
        ("MARA_ORANGE", "Noxxion|Razorlash|Spirit of Veng", [3133], [3131], "",
         "Foulspore Cavern", "Caverne Vilespores"),
        # Celebras stands where both ways in meet
        ("MARA_PURPLE", "Lord Vyletongue|Spirit of Maraudos", [3134], [3126], "Celebras the Cursed",
         "The Wicked Grotto|Vyletongue Seat", "La Grotte maudite|Siège de Vylelangue"),
        ("MARA_INNER", "Landslide|Tinkerer Gizlock|Rotgrip|Princess Theradras", [], [], "",
         "Earth Song Falls|Zaetar's Grave", "Chutes de Chanteterre|Tombe de Zaetar"),
    ],
    429: [
        ("DM_EAST", "Pusillin|Zevrim Thornhoof|Hydrospawn|Lethtendris|Alzzin the Wildshaper|Old Ironbark",
         [3183, 3184, 3185], [3194, 3195, 3196, 3197], "Isalien",
         "Warpwood Quarter|The Hidden Reach|The Conservatory|The Shrine of Eldretharr", ""),
        ("DM_WEST", "Tendris Warpwood|Magister Kalendris|Illyanna Ravenoak|Tsu'zee|Immol'thar|Prince Tortheldrin|"
         "Lorekeeper Lydros|Lorekeeper Javon", [3186, 3187], [3190, 3191], "Lord Hel'nurath",
         "Capital Gardens|Court of the Highborne|Prison of Immol'thar|The Athenaeum", "L'Athenaeum"),
        ("DM_NORTH", "Guard Mol'dar|Stomper Kreeg|Guard Fengus|Guard Slip'kik|Captain Kromcrush|King Gordok",
         [3189], [3193], "", "Gordok Commons|Halls of Destruction|Gordok's Seat", ""),
    ],
}
WING_BASE = 100      # wing id = map * WING_BASE + its rank (no map of the game is that high)
STEP_Z = 3           # a storey counts more than a step
NEIGHBOURS = 12
RARE, OWNERS, PIECES = 3, 3, 2     # Forever's bosses: pieces of that quality, shared by so few, that many of them

HEADER = """-- Generated by tools/build_dungeons.py, do not edit.
-- Spawns and ways in from CMaNGOS classic-db (GPL v3), %s;
-- the bosses of Forever's own dungeons from forever-db (GPL v3).
local _, ns = ...
ns.data = ns.data or {}
"""


def table_block(text, start):
    i = text.find(start)
    if i < 0:
        sys.exit("no %s" % start)
    return text[i:text.index("\n}", i)]


def rows(block):
    return {int(k): v for k, v in re.findall(r'\[(\d+)\]="((?:[^"\\]|\\.)*)"', block)}


def ids(s):
    return [int(x) for x in s.split(",") if x]


def assign(points, seeds):
    """points: [(x, y, z)]; seeds: [(point index or (x, y, z), wing)] -> each
    point's wing: the seed reached by the shortest walk, one spawn to the next."""
    pts = list(points)
    start = []
    for p, w in seeds:
        if isinstance(p, tuple):
            pts.append(p)
            start.append((len(pts) - 1, w))
        else:
            start.append((p, w))

    def dist(a, b):
        return ((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (STEP_Z * (a[2] - b[2])) ** 2) ** 0.5

    near = []
    for i, p in enumerate(pts):
        near.append(heapq.nsmallest(NEIGHBOURS + 1, ((dist(p, q) ** 2, j) for j, q in enumerate(pts) if j != i)))
    edges = defaultdict(list)
    for i, l in enumerate(near):
        for d, j in l:
            edges[i].append((d, j))
            edges[j].append((d, i))
    best, wing = {}, {}
    heap = [(0, i, w) for i, w in start]
    heapq.heapify(heap)
    while heap:
        d, i, w = heapq.heappop(heap)
        if i in best:
            continue
        best[i], wing[i] = d, w
        for e, j in edges[i]:
            if j not in best:
                heapq.heappush(heap, (d + e, j, w))
    out = []
    for i in range(len(points)):
        if i not in wing: # an island: the nearest seed
            wing[i] = min(start, key=lambda s: dist(pts[i], pts[s[0]]))[1]
        out.append(wing[i])
    return out


def forever_tables(folder, names):
    out = {n: {} for n in names}
    for path in sorted(glob.glob(os.path.join(folder, "ForeverDB*.lua"))):
        cur = None
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                m = re.search(r"local t = D\.(\w+)", line)
                if m:
                    cur = m.group(1) if m.group(1) in out else None
                elif line.startswith("end)()"):
                    cur = None
                elif cur:
                    m = re.match(r"t\[(\d+)\]=\{(.*)\}", line)
                    if m:
                        out[cur][int(m.group(1))] = m.group(2)
    return out


def raid_bosses(fdb, among, guess):
    """In a raid, where every creature can drop epics: those the game files as
    bosses; those it says nothing of, when the loot rule names them (`guess`)
    and nothing poor or uncommon was ever seen on them."""
    rank, plain = {}, set()
    for npc, body in fdb["npc"].items():
        f = re.sub(r'"(?:[^"\\]|\\.)*"', "s", body).split(",")
        if len(f) > 4 and f[4].isdigit():
            rank[npc] = int(f[4])
    low = {i for i, body in fdb["item"].items() if re.match(r'"(?:[^"\\]|\\.)*",[02],', body)}
    for item in low & set(fdb["drop"]):
        plain.update(int(x) for x in re.findall(r"-?\d+", fdb["drop"][item])[0::2])
    return {n for n in among if rank.get(n) == 3 or (n not in rank and n in guess and n not in plain)}


def loot_bosses(fdb, among):
    """The creatures of `among` that drop PIECES pieces or more of rare or
    better quality that hardly anything else drops."""
    quality = {}
    for item, body in fdb["item"].items():
        m = re.match(r'"(?:[^"\\]|\\.)*",(\d+)', body)
        if m:
            quality[item] = int(m.group(1))
    count = defaultdict(int)
    for item, body in fdb["drop"].items():
        if quality.get(item, 0) < RARE:
            continue
        v = [int(x) for x in re.findall(r"-?\d+", body)]
        givers = {n for n, c in zip(v[0::2], v[1::2])}
        if len(givers) <= OWNERS:
            for n in givers:
                count[n] += 1
    return {n for n in among if count[n] >= PIECES}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--db", required=True)
    ap.add_argument("--foreverdb", required=True)
    ap.add_argument("--data", required=True, help="addon Data directory")
    ap.add_argument("-v", action="store_true", help="say who goes where")
    args = ap.parse_args()

    q = sqlite3.connect(args.db).execute
    meta = dict(q("SELECT key, value FROM loottrail_meta"))
    with open(os.path.join(args.data, "Spawns.lua"), encoding="utf-8") as fh:
        spawns = fh.read()
    inst = {k: [e for e in ids(v) if e] for k, v in rows(table_block(spawns, "ns.data.instanceNpcs")).items()}
    inst_obj = {k: ids(v) for k, v in rows(table_block(spawns, "ns.data.instanceObjects")).items()}
    with open(os.path.join(args.data, "Forever.lua"), encoding="utf-8") as fh:
        forever = fh.read()
    new = {k: ids(v) for k, v in rows(table_block(forever, 'append("instanceNpcs"')).items()}
    new_names = rows(table_block(forever, 'put("creatureNames"'))

    names = {}
    by_name = defaultdict(list)
    for e, n, loot in q("SELECT Entry, Name, LootId FROM creature_template"):
        names[e] = n
        by_name[n].append((e, loot))

    def find(map_id, name):
        """A named creature: spawned in that dungeon, else the one with loot."""
        here = [e for e, _ in by_name.get(name, []) if e in inst.get(map_id, ())]
        if here:
            return here[0], True
        l = sorted(by_name.get(name, []), key=lambda r: (r[1] == 0, r[0]))
        return (l[0][0], False) if l else (None, False)

    bosses, added, missing = set(), defaultdict(list), []
    for m, text in BOSSES.items():
        for name in text.split("|"):
            e, spawned = find(m, name)
            if not e:
                missing.append("%d %s" % (m, name))
                continue
            bosses.add(e)
            if not spawned and m in inst:
                added[m].append(e)

    # Forever's own dungeons; the same rule tried on Classic's, to know its worth
    fdb = forever_tables(args.foreverdb, ("item", "drop", "npc"))
    classic = {e for m in BOSSES if m != 30 for e in inst.get(m, [])}
    guess = loot_bosses(fdb, classic)
    print("the loot rule on Classic: %d found, %d of them bosses of the list; %d bosses missed" % (
        len(guess), len(guess & bosses), len((bosses & classic) - guess)))
    if args.v:
        print("  others found:", ", ".join(sorted(names[e] for e in guess - bosses)))
        print("  missed:", ", ".join(sorted(names[e] for e in (bosses & classic) - guess)))
    own = loot_bosses(fdb, {e for l in new.values() for e in l})
    for m, s in rows(table_block(forever, 'put("maps"')).items():
        if s.startswith("2:"):
            there = set(new.get(m, ()))
            own = own - there | raid_bosses(fdb, there, own)
    for m, l in sorted(new.items()):
        print("  Forever %d: %s" % (m, ", ".join(new_names.get(e, str(e)) for e in l if e in own) or "none"))

    # the wings
    spots = dict((r[0], r[1:]) for r in q("SELECT id, target_map, target_position_x, target_position_y, "
                                          "target_position_z FROM areatrigger_teleport"))
    wings = {}
    for m, defs in WINGS.items():
        pts, who = [], []
        for kind, table in (("npc", "creature_all"), ("object", "gameobject_all")):
            for e, x, y, z in q("SELECT id, position_x, position_y, position_z FROM %s "
                                "WHERE map = ?" % table, (m,)):
                pts.append((x, y, z))
                who.append((kind, e))
        seeds = []
        for w, (key, known, ways, _, _, _, _) in enumerate(defs):
            for name in known.split("|"):
                e, spawned = find(m, name)
                if not spawned:
                    sys.exit("%s: no %s spawned" % (key, name))
                seeds += [(i, w) for i, (k, o) in enumerate(who) if k == "npc" and o == e]
            for t in ways:
                seeds.append((spots[t][1:], w))
        got = assign(pts, seeds)
        for w, (key, _, _, doors, summoned, en, fr) in enumerate(defs):
            npcs = {e for (k, e), g in zip(who, got) if g == w and k == "npc" and e in inst[m]}
            objs = {e for (k, e), g in zip(who, got) if g == w and k == "object" and e in inst_obj.get(m, ())}
            for name in filter(None, summoned.split("|")):
                e, _ = find(m, name)
                if e:
                    npcs.add(e)
                else:
                    missing.append("%s %s" % (key, name))
            out = []
            for d in doors:
                if isinstance(d, str):
                    out.append(d)
                else:
                    c, x, y = spots[d][:3]
                    out.append("%d,%d,%d" % (c, round(x), round(y)))
            rooms = [r for r in (en + "|" + fr).split("|") if r]
            wings[m * WING_BASE + w + 1] = (key, out, npcs, objs, list(dict.fromkeys(rooms)))
            if args.v:
                print("%s %d creatures, %d objects: %s" % (key, len(npcs), len(objs),
                      ", ".join(sorted(names[e] + ("*" if e in bosses else "") for e in npcs))))
        lost = [names.get(e, e) for e in added[m] if not any(e in w[2] for i, w in wings.items() if i // WING_BASE == m)]
        if lost:
            sys.exit("%d: summoned, in no wing: %s" % (m, ", ".join(map(str, lost))))

    if missing:
        print("not in classic-db:", "; ".join(missing))

    def join(l):
        return ",".join(str(e) for e in sorted(l))

    path = os.path.join(args.data, "Dungeons.lua")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(HEADER % ("revision " + meta.get("revision", "unknown")))
        fh.write("-- the bosses of the dungeons and raids\n")
        fh.write('ns.data.bosses = "%s"\n' % join(bosses | own))
        fh.write("-- those a script brings, spawned nowhere in the data: instance map -> \"id,id,...\"\n")
        fh.write("ns.data.summoned = {\n" + "".join('[%d]="%s",\n' % (m, join(added[m]))
                                                    for m in sorted(added) if added[m]) + "}\n")
        fh.write("-- wing (map * %d + rank) -> its name (Locales.lua), its doors outside\n" % WING_BASE)
        fh.write("-- (continent, x, y in yards), its creatures, its objects, its rooms\n")
        fh.write("ns.data.wings = {\n")
        for w in sorted(wings):
            key, doors, npcs, objs, rooms = wings[w]
            fh.write('[%d]={map=%d,key="%s",doors="%s",\nnpcs="%s",\nobjects="%s",\nrooms="%s"},\n' % (
                w, w // WING_BASE, key, ";".join(doors), join(npcs), join(objs), "|".join(rooms)))
        fh.write("}\n")
    print("dungeons: %d bosses, %d summoned, %d wings, %d KB" % (
        len(bosses | own), sum(map(len, added.values())), len(wings), os.path.getsize(path) // 1024))


if __name__ == "__main__":
    sys.exit(main())
