r"""Publishes a version: what the GitHub workflows call (.github/workflows).

    python -I release.py due 3                  is the last version 3 days old? (yes, no)
    python -I release.py next                   the version after the last one
    python -I release.py state                  what update.py ended with: rien, essai, pret, bloque
    python -I release.py why                    what stopped it
    python -I release.py stamp 2.0.1            writes it in the .toc
    python -I release.py notes 2.0.1 <file>     what a data update brings, from update.py's resultat.json;
                                                also put on top of CHANGELOG.md
    python -I release.py send <zip> <notes> [--dry]
                                                to CurseForge, with the key in CF_API_KEY

A version is a tag, v2.0.1. --dry asks CurseForge for the game's versions and
sends nothing."""
import datetime
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
TOC = os.path.normpath(os.path.join(HERE, "..", "LootTrailForever_Dev.toc"))
WORK = os.path.normpath(os.environ.get("LOOTTRAIL_WORK") or os.path.join(HERE, "..", "..", "reprise", "sources"))
LOG = os.path.normpath(os.path.join(HERE, "..", "..", "CHANGELOG.md"))
PROJECT = 1818697  # curseforge.com/wow/addons/loottrail-forever
SITE = "https://wow.curseforge.com/api/"
FOREVER = 88568  # CurseForge's number for the versions of WoW Forever
MONTHS = ("janvier février mars avril mai juin juillet août septembre octobre novembre décembre".split(),
          "January February March April May June July August September October November December".split())


def git(*args):
    return subprocess.run(["git", "-C", HERE, *args], check=True, stdout=subprocess.PIPE, text=True).stdout


def last():
    """The last version and when its tag was made."""
    tags = re.findall(r"^v(\d+)\.(\d+)\.(\d+) (\d+)$", git("tag", "--format=%(refname:short) %(creatordate:unix)"), re.M)
    if not tags:
        sys.exit("no version yet: tag the first one by hand")
    *v, t = max(tuple(map(int, x)) for x in tags)
    return v, t


def due(days):
    age = datetime.datetime.now().timestamp() - last()[1]
    return age > (float(days) - 0.25) * 86400  # (a run may start a little early)


def stamp(version):
    with open(TOC, encoding="utf-8", newline="") as f:
        text = f.read()
    text, n = re.subn(r"(?m)^(## Version: )[^\r\n]+", lambda m: m[1] + version + "-dev", text)
    assert n == 1
    with open(TOC, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def outcome():
    with open(os.path.join(WORK, "resultat.json"), encoding="utf-8") as f:
        return json.load(f)


def notes(version, result):
    n = result["nouveautes"]
    y, m, d = map(int, result["classicdb"].split("-"))
    f = list(map(int, result["forever"].split(".")))

    def lines(words, one):
        out = []
        for key in ("creatures", "names", "items", "quests", "loot", "rewards", "places"):
            if n[key]:
                out.append("- " + (one if n[key] == 1 else words)[key].format(n[key]))
        return out
    en = lines({"creatures": "{} new creatures", "names": "Names found for {} creatures", "items": "{} new items", "quests": "{} new quests",
                "loot": "Loot or drop chances updated on {} creatures and objects",
                "rewards": "Rewards updated on {} quests", "places": "Places updated for {} creatures and objects"},
               {"creatures": "1 new creature", "names": "Name found for 1 creature", "items": "1 new item", "quests": "1 new quest",
                "loot": "Loot or drop chances updated on 1 creature or object",
                "rewards": "Rewards updated on 1 quest", "places": "Places updated for 1 creature or object"})
    fr = lines({"creatures": "{} nouveaux monstres ou PNJ", "names": "Noms trouvés pour {} monstres ou PNJ", "items": "{} nouveaux objets", "quests": "{} nouvelles quêtes",
                "loot": "Butin ou chances mis à jour pour {} monstres et coffres",
                "rewards": "Récompenses mises à jour pour {} quêtes", "places": "Emplacements mis à jour pour {} monstres et coffres"},
               {"creatures": "1 nouveau monstre ou PNJ", "names": "Nom trouvé pour 1 monstre ou PNJ", "items": "1 nouvel objet", "quests": "1 nouvelle quête",
                "loot": "Butin ou chances mis à jour pour 1 monstre ou coffre",
                "rewards": "Récompenses mises à jour pour 1 quête", "places": "Emplacements mis à jour pour 1 monstre ou coffre"})
    day = lambda y, m, d, k: "%d %s" % (d, MONTHS[0][m - 1]) if k else "%s %d" % (MONTHS[1][m - 1], d)
    return "\n".join([
        "## " + version, "", "### English", "",
        "Data update: the addon itself does not change.", "", *(en or ["- Small corrections"]), "",
        "Sources: forever-db (%s) and CMaNGOS classic-db (%s)." % (day(*f[:3], 0), day(y, m, d, 0)), "", "### Français", "",
        "Mise à jour des données : l'addon lui-même ne change pas.", "", *(fr or ["- Petites corrections"]), "",
        "Sources : forever-db (%s) et CMaNGOS classic-db (%s)." % (day(*f[:3], 1), day(y, m, d, 1)), ""])


def call(path, data=None, kind=None):
    key = os.environ.get("CF_API_KEY")
    if not key:
        sys.exit("CF_API_KEY is empty: add the secret to the repository (Settings, Secrets and variables, Actions)")
    headers = {"X-Api-Token": key, "User-Agent": "loottrail-release"}
    if kind:
        headers["Content-Type"] = kind
    try:
        with urllib.request.urlopen(urllib.request.Request(SITE + path, data=data, headers=headers), timeout=120) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        sys.exit("CurseForge says no (%d): %s" % (e.code, e.read()[:500].decode("utf-8", "replace")))


def send(path, changelog, dry):
    with open(TOC, encoding="utf-8") as f:
        toc = f.read()
    n = int(re.search(r"(?m)^## Interface: (\d+)", toc)[1])
    game = "%d.%d.%d" % (n // 10000, n // 100 % 100, n % 100)
    ids = [v["id"] for v in call("game/wow/versions") if v["gameVersionTypeID"] == FOREVER and v["name"] == game]
    if len(ids) != 1:
        sys.exit("CurseForge has no version %s of WoW Forever" % game)
    version = re.search(r"-(\d+\.\d+\.\d+)\.zip$", path)[1]
    with open(changelog, encoding="utf-8") as f:
        meta = {"displayName": "LootTrail Forever " + version, "gameVersions": ids, "releaseType": "release",
                "changelog": f.read(), "changelogType": "markdown"}
    if dry:
        print("Dry run: %s would go to CurseForge for WoW Forever %s (%d)" % (meta["displayName"], game, ids[0]))
        return
    edge = uuid.uuid4().hex
    with open(path, "rb") as f:
        body = b"".join((
            ("--%s\r\nContent-Disposition: form-data; name=\"metadata\"\r\n\r\n%s\r\n" % (edge, json.dumps(meta))).encode(),
            ("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%s\"\r\nContent-Type: application/zip\r\n\r\n"
             % (edge, os.path.basename(path))).encode(), f.read(), ("\r\n--%s--\r\n" % edge).encode()))
    r = call("projects/%d/upload-file" % PROJECT, body, "multipart/form-data; boundary=" + edge)
    print("Sent: %s, file %s" % (meta["displayName"], r["id"]))


def main(what, *args):
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")  # (read by bash)
    if what == "due":
        print("yes" if due(args[0]) else "no")
    elif what == "next":
        a, b, c = last()[0]
        print("%d.%d.%d" % (a, b, c + 1))
    elif what == "state":
        print(outcome()["etat"])
    elif what == "why":
        print("\n".join("- " + x for x in outcome().get("raisons", [])))
    elif what == "stamp":
        stamp(args[0])
    elif what == "notes":
        text = notes(args[0], outcome())
        with open(args[1], "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        with open(LOG, encoding="utf-8", newline="") as f:
            log = f.read()
        head, last_one = log.split("\n## ", 1)
        with open(LOG, "w", encoding="utf-8", newline="") as f:
            f.write(head + "\n" + text + "\n## " + last_one)
        print(text)
    elif what == "send":
        send(args[0], args[1], "--dry" in args)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(*(sys.argv[1:] or ["help"]))
