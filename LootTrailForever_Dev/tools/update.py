r"""Met à jour les données de l'addon depuis ClassicDB et forever-db.

    python -I update.py            tout faire
    python -I update.py --essai    montrer ce qui changerait, sans rien écrire
    python -I update.py --tout     refaire même si rien n'est nouveau
    python -I update.py --accepter écrire même si quelque chose paraît anormal

GitHub la lance tout seul (.github/workflows). Rien du jeu n'est demandé : ce
que les outils prennent dans ses fichiers est dans client/ (client_tables.py).

1. Prend sur GitHub la dernière base de cmangos/classic-db (version « sqlite »,
   38 Mo, empreinte contrôlée), la dernière version de forever-db, les tables
   d'AllTheThings pour Forever (prix en monnaies, réputations demandées), et
   les chances de Wowhead que publie Questie (pour vérifier, jamais copiées).
   Ces fichiers restent dans reprise/sources, hors du dépôt.
2. Refait les fichiers dans une copie du dossier Data (les outils build_*.py).
3. Compare avec les fichiers actuels : le détail est dans
   reprise/sources/derniere-mise-a-jour.txt, l'essentiel dans resultat.json.
4. Écrit dans Data et dans state/, sauf si des données disparaissent ou si
   trop de chances changent d'un coup (code de sortie 3).

Restent à part les cartes et les noms traduits des coffres (Maps.lua,
ObjectLocales.lua) : ils viennent des fichiers du jeu et ne changent qu'avec lui."""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.normpath(os.path.join(HERE, "..", "Data"))
STATE = os.path.join(HERE, "state", "sources.json")  # the versions the data was made from
BASE = os.path.join(HERE, "state", "classicdb.json")  # what that ClassicDB gave (build_data.py)
WORK = os.path.normpath(os.environ.get("LOOTTRAIL_WORK") or os.path.join(HERE, "..", "..", "reprise", "sources"))
CLASSIC = "https://api.github.com/repos/cmangos/classic-db/"
FOREVER = "https://github.com/foreverfraddons/forever-db.git"
QUESTIE = "https://github.com/Questie/QuestieDB"
WOWHEAD = "support/Forever/DropTables/classicItemDrops.lua"
THINGS = "ATTWoWAddon/AllTheThings"
TABLES = "db/Camelot/Categories"  # Camelot: Forever's name in the game's files
WORLD = os.path.join(WORK, "classicdb-sqlite", "classic-world.sqlite")
NOW, NEXT = (os.path.join(WORK, "classicdb%s.sqlite" % s) for s in ("", ".nouveau"))
TRY = os.path.join(WORK, "essai", "Data")
REPORT = os.path.join(WORK, "derniere-mise-a-jour.txt")
RESULT = os.path.join(WORK, "resultat.json")
# What may go or jump without asking, as a part of a table. forever-db grows by
# what players record: from one version to the next some of it goes too (three
# days: up to 2.5 % of a table, 1.5 % of the chances; a week: 6 % and 4 %).
LOSS, LOSS_FOREVER, JUMP = 0.02, 0.08, 0.04
FROM_FOREVER = {"Forever", "Nodes", "Crafts", "Prices"}
POINTS = {"npcSpawns", "objectSpawns", "npcPatrols"}
# drawn anew; chances put right; names nobody else gives: fewer is no loss
FREE = {"patrols", "fixed", "put partNames"}


def get(url):
    headers = {"User-Agent": "classic-db-update"}
    if url.startswith("https://api.github.com/") and os.environ.get("GITHUB_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GITHUB_TOKEN"]
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60)


def git(*args):
    return subprocess.run(["git", *args], check=True, stdout=subprocess.PIPE, text=True).stdout


def published():
    """The database online: its file, its fingerprint, the revision it was made from."""
    release = json.load(get(CLASSIC + "releases/tags/sqlite"))
    commit = json.load(get(CLASSIC + "commits/sqlite"))
    asset = next(a for a in release["assets"] if re.fullmatch(r"classic-world-[\w.-]+\.zip", a["name"]))
    return {"name": asset["name"], "url": asset["browser_download_url"], "size": asset["size"],
            "digest": asset["digest"].split(":")[1],
            "revision": "%s %s" % (commit["sha"], commit["commit"]["committer"]["date"][:10])}


def fingerprint(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def fetch(new):
    folder = os.path.dirname(WORLD)
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, new["name"])
    if not (os.path.exists(path) and fingerprint(path) == new["digest"]):
        print("Téléchargement de %s (%d Mo)..." % (new["name"], new["size"] // 1000000))
        with get(new["url"]) as r, open(path + ".partiel", "wb") as f:
            shutil.copyfileobj(r, f)
        if fingerprint(path + ".partiel") != new["digest"]:
            os.remove(path + ".partiel")
            sys.exit("Le fichier reçu n'a pas la bonne empreinte : rien n'a changé, relance plus tard.")
        os.replace(path + ".partiel", path)
    with zipfile.ZipFile(path) as z:
        inside = [i for i in z.namelist() if i.endswith(".sqlite")]
        if len(inside) != 1:
            sys.exit("Contenu inattendu dans %s : %s" % (new["name"], z.namelist()))
        with z.open(inside[0]) as r, open(WORLD, "wb") as f:
            shutil.copyfileobj(r, f)


def latest_forever():
    """The last version of forever-db: its tags are v<date>.<number>."""
    tags = re.findall(r"refs/tags/v(\d+)\.(\d+)\.(\d+)\.(\d+)$", git("ls-remote", "--tags", FOREVER), re.M)
    return "%s.%s.%s.%s" % max(tags, key=lambda t: tuple(map(int, t)))


def fetch_forever(version):
    """That version, and Questie's file beside it: a folder laid out like the game's AddOns."""
    folder = os.path.join(WORK, "forever-db")
    if not os.path.isdir(os.path.join(folder, ".git")):
        git("clone", "-q", "--filter=blob:none", "--no-checkout", "--depth", "1", "--branch", "v" + version, FOREVER, folder)
        git("-C", folder, "sparse-checkout", "set", "ForeverDB", "ForeverDB_Full", "ForeverDB_Locales")
    else:
        git("-C", folder, "fetch", "-q", "--filter=blob:none", "--depth", "1", "origin", "tag", "v" + version, "--no-tags")
    git("-C", folder, "-c", "advice.detachedHead=false", "-c", "core.autocrlf=false", "checkout", "-q", "-f", "v" + version)
    commit = git("ls-remote", QUESTIE, "HEAD").split()[0]
    path = os.path.join(folder, "QuestieDB", *WOWHEAD.split("/"))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with get("https://raw.githubusercontent.com/Questie/QuestieDB/%s/%s" % (commit, WOWHEAD)) as r, open(path, "wb") as f:
        shutil.copyfileobj(r, f)
    return folder


def fetch_things():
    """AllTheThings' tables for Forever, as they are today: a folder of .lua files."""
    commit = git("ls-remote", "https://github.com/" + THINGS, "HEAD").split()[0]
    folder = os.path.join(WORK, "AllTheThings")
    shutil.rmtree(folder, ignore_errors=True)
    os.makedirs(folder)
    listed = json.load(get("https://api.github.com/repos/%s/contents/%s?ref=%s" % (THINGS, TABLES, commit)))

    def take(name):
        with get("https://raw.githubusercontent.com/%s/%s/%s/%s" % (THINGS, commit, TABLES, name)) as r, \
                open(os.path.join(folder, name), "wb") as f:
            shutil.copyfileobj(r, f)
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(take, [x["name"] for x in listed if re.fullmatch(r"\w+\.lua", x["name"])]))
    return folder


def tool(name, *args):
    start = time.time()
    script = os.path.join(HERE, name)
    if os.path.exists(script + ".ps1"):
        command = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script + ".ps1"]
    else:
        command = [sys.executable, "-B", "-I", "-X", "utf8", script + ".py"]
    r = subprocess.run([*command, *args],
                       capture_output=True, text=True, encoding="utf-8", errors="replace", env=dict(os.environ, LOOTTRAIL_DATA=TRY))
    if r.returncode:
        sys.exit("%s a échoué, rien n'a changé dans l'addon :\n%s%s" % (name, r.stdout[-2000:], r.stderr[-3000:]))
    print("  %-15s %4.1f s" % (name, time.time() - start))
    return "== %s\n%s" % (name, r.stdout)


def tables(folder):
    """(file, table) -> { key: value }; the lines of a list count as keys."""
    out = {}
    for f in sorted(os.listdir(folder)):
        if not f.endswith(".lua"):
            continue
        rows = None
        with open(os.path.join(folder, f), encoding="utf-8") as h:
            for line in h:
                line = line.rstrip("\r\n")
                if m := re.match(r'(?:ns\.data\.|local )(\w+) = \{$|(\w+\("\w+"), \{$', line):  # the second: Forever.lua
                    rows = out[f[:-4], m[1] or m[2].replace('("', " ")[:-1]] = {}
                elif line.startswith("}"):
                    rows = None
                elif rows is not None and line and not line.startswith("--"):
                    several = re.findall(r'\[(\w+)\]=("(?:[^"\\]|\\.)*"|[\w.]+)', line) if line[0] == "[" else ()
                    rows.update(several or {line: line})
    return out


def compare(old, new):
    """The report, and the tables that lose too much."""
    lines, lost = [], []
    for key in sorted(set(old) | set(new)):
        a, b = old.get(key, {}), new.get(key, {})
        if a == b:
            continue
        name = "%s, %s" % key
        gone, come = [k for k in a if k not in b], [k for k in b if k not in a]
        text = "%-26s %6d -> %6d" % (name, len(a), len(b))
        if key[1] == "patrols":
            text += "  (tracés refaits)"
        else:
            text += "  %d en plus, %d en moins, %d modifiés" % (len(come), len(gone), sum(k in b and a[k] != b[k] for k in a))
            if gone:
                text += "\n%28s en moins : %s" % ("", ", ".join(gone[:20]) + (" ..." if len(gone) > 20 else ""))
        part, least = (LOSS_FOREVER, 12) if key[0] in FROM_FOREVER else (LOSS, 5)
        if key[1] in POINTS:
            x, y = (sum(v.count(";") + 1 for v in t.values()) for t in (a, b))
            text += "\n%28s emplacements : %d -> %d" % ("", x, y)
            if y < x * (1 - part):
                lost.append(name)
        if key[1] not in FREE and len(gone) > max(least, len(a) * part):
            lost.append(name)
        lines.append(text)
    return lines, sorted(set(lost))


def chances(rows):
    """(key, item) -> its chance, for a table of loot."""
    out = {}
    for k, v in rows.items():
        for part in v.strip('"').split(";"):
            if m := re.match(r"(\d+):\d:([\d.]+)", part):
                out[k, m[1]] = float(m[2])
    return out


def jumps(old, new):
    """What changed much: a chance twice as big or small, and by 5 points at least."""
    lines, wrong = [], []
    for key in sorted(set(old) & set(new)):
        if old[key] == new[key]:
            continue
        a, b = chances(old[key]), chances(new[key])
        both = [k for k in a if b.get(k) and a[k]]  # (0: not known)
        big = [k for k in both if abs(a[k] - b[k]) >= 5 and max(a[k], b[k]) >= 2 * min(a[k], b[k])]
        if big:
            name = "%s, %s" % key
            lines.append("%-26s %d chances sur %d changent beaucoup : %s" % (name, len(big), len(both), ", ".join(
                "%s/%s %g -> %g" % (*k, a[k], b[k]) for k in big[:12]) + (" ..." if len(big) > 12 else "")))
            if len(big) > max(20, len(both) * JUMP):
                wrong.append(name)
    return lines, wrong


TOKEN = re.compile(r'''--[^\n]*|\[\[.*?\]\]|"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|[A-Za-z_]\w*|["']''', re.S)


def words(folder):
    """What each file says outside its texts. The data comes from other people's
    bases and runs on the players' computers: nothing but data may come with it."""
    out = {}
    for f in sorted(os.listdir(folder)):
        if f.endswith(".lua"):
            with open(os.path.join(folder, f), encoding="utf-8") as h:
                out[f] = {t for t in TOKEN.findall(h.read()) if not (t.startswith("--") or t.startswith("[[") or len(t) > 1 and t[0] in "\"'")}
    return out


def odd(old, new):
    return ["%s : %s" % (f, " ".join(sorted(w - old.get(f, set()))[:10])) for f, w in new.items() if w - old.get(f, set())]


def news(old, new):
    """What a player would like to know, in numbers."""
    def of(tables, names):
        out = {}
        for (_, name), rows in tables.items():
            if name.split(" ")[-1] in names:
                for k, v in rows.items():
                    out.setdefault(k, []).append(v)
        return out

    def added(*names):
        return set(of(new, names)) - set(of(old, names))

    def touched(*names):
        a, b = of(old, names), of(new, names)
        return sum(a.get(k) != b[k] for k in b)
    # a creature is new when nothing spoke of it; one that only gets its name is not
    npcs = ("creatures", "creaturesHorde", "npcRoles", "npcInfo", "npcSpots", "npcPlaces", "npcSpawns", "skinning", "pickpocket", "added")
    known = set(of(old, npcs))
    return {"creatures": len(added(*npcs)), "names": len(added("creatureNames") & known),
            "items": len(added("itemNames")), "quests": len(added("quests")),
            "loot": touched("creatures", "creaturesHorde", "added", "skinning", "pickpocket") + touched("objects", "containers"),
            "rewards": touched("questRewards"),
            "places": touched("npcSpawns", "npcSpots") + touched("objectSpawns", "objectSpots", "objectPlaces")}


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for o in ("--essai", "--tout", "--accepter"):
        ap.add_argument(o, action="store_true")
    ap.add_argument("--addons", help="le dossier AddOns du jeu : prend forever-db et Questie là, sans les télécharger")
    ap.add_argument("--version", help="une version précise de forever-db, au lieu de la dernière")
    a = ap.parse_args()
    os.makedirs(WORK, exist_ok=True)

    def result(state, **more):
        with open(RESULT, "w", encoding="utf-8") as f:
            json.dump({"etat": state, **more}, f, ensure_ascii=False, indent=1)
    if a.addons:
        with open(os.path.join(a.addons, "ForeverDB", "ForeverDB.toc"), encoding="utf-8") as f:
            version = re.search(r"## Version: (\S+)", f.read())[1]
    else:
        version = a.version or latest_forever()
    with open(STATE, encoding="utf-8") as f:
        state = json.load(f)
    new = published()
    print("ClassicDB  : %s%s" % (new["revision"], "" if new["digest"] != state.get("digest") else " (déjà prise)"))
    print("forever-db : %s%s" % (version, "" if version != state.get("forever") else " (déjà prise)"))
    if new["digest"] == state.get("digest") and version == state.get("forever") and not a.tout:
        print("Rien de nouveau, les données sont à jour.")
        return result("rien")
    addons = a.addons or fetch_forever(version)
    forever = os.path.join(addons, "ForeverDB")
    fetch(new)
    things = fetch_things()

    print("Fabrication dans une copie :")
    shutil.rmtree(os.path.dirname(TRY), ignore_errors=True)
    shutil.copytree(DATA, TRY)
    kept = os.path.join(os.path.dirname(TRY), "classicdb.json")
    log = [
        tool("build_rows", WORLD, forever, NEXT, new["revision"]),
        tool("build_data", NEXT, "--before", BASE, "--revision", new["revision"], "--data", TRY, "--keep", kept, "--write"),
        tool("build_spawns", "--db", NEXT, "--forever", forever, "--out", TRY),
        tool("build_kinds", "--db", NEXT, "--out", TRY),
        tool("build_forever", "-AddOns", addons, "-Dev", os.path.dirname(TRY)),
    ]
    # each of these reads the files above and writes its own: three at a time
    with ThreadPoolExecutor(3) as pool:
        log += pool.map(lambda t: tool(*t), (
            ("build_dungeons", "--db", NEXT, "--foreverdb", forever, "--data", TRY),
            ("build_patrols", "--db", NEXT, "--out", TRY),
            ("build_nodes", "--db", NEXT, "--forever", forever),
            ("build_crafts", "--db", NEXT, "--foreverdb", forever, "--data", TRY),
            ("build_places", NEXT, TRY),
            ("build_respawns", NEXT),
            ("build_friends", NEXT),
            ("build_locks", NEXT),
            ("build_prices", "--db", NEXT, "--forever", forever, "--att", things, "--data", TRY),
        ))
    old, made = tables(DATA), tables(TRY)
    lines, lost = compare(old, made)
    moved, wrong = jumps(old, made)
    head = "ClassicDB %s, forever-db %s" % (new["revision"], version)
    with open(REPORT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join([head, ""] + lines + ["", "Chances de butin", ""] + (moved or ["rien de marquant"])
                          + ["", "Ce que disent les outils", ""] + log))
    print("\nCe qui change :\n" + ("\n".join(lines) or "rien") + "\n\nChances de butin :\n" + ("\n".join(moved) or "rien de marquant"))
    print("\nLe détail : %s" % REPORT)
    why = ["trop de données disparaissent dans " + "; ".join(lost)] * bool(lost) + ["trop de chances changent dans " + "; ".join(wrong)] * bool(wrong)
    if strange := odd(words(DATA), words(TRY)):
        why.append("des données contiennent autre chose que des données (%s)" % "; ".join(strange))
    if why and not a.accepter:
        result("bloque", raisons=why, versions=head)
        print("\nARRÊT, rien n'est écrit : %s.\nSi c'est normal, relance avec --accepter." % " ; ".join(why))
        sys.exit(3)
    if a.essai:
        print("\nEssai : rien n'est écrit dans l'addon.")
        return result("essai", versions=head, classicdb=new["revision"][-10:], forever=version, nouveautes=news(old, made))
    changed = []
    for f in sorted(os.listdir(TRY)):
        x, y = os.path.join(TRY, f), os.path.join(DATA, f)
        if not os.path.exists(y) or open(x, "rb").read() != open(y, "rb").read():
            shutil.copyfile(x, y)
            changed.append(f)
    shutil.copyfile(kept, BASE)
    os.replace(NEXT, NOW)
    with open(STATE, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"digest": new["digest"], "revision": new["revision"], "forever": version}, f, indent=1)
        f.write("\n")
    shutil.rmtree(os.path.dirname(TRY), ignore_errors=True)
    result("pret" if old != made else "rien", versions=head, classicdb=new["revision"][-10:], forever=version, fichiers=changed, nouveautes=news(old, made))
    print("\nÉcrit dans l'addon : %s.\nFais un /reload en jeu pour les voir." % (", ".join(changed) or "rien"))


if __name__ == "__main__":
    main()
