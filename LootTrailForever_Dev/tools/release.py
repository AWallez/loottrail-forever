r"""Publishes a version: what the GitHub workflows call (.github/workflows).

    python -I release.py due 7                  is the last data update 7 days old? (yes, no)
    python -I release.py news                   are new features waiting to go out? (yes, no)
    python -I release.py next                   the version to publish
    python -I release.py state                  what update.py ended with: rien, essai, pret, bloque
    python -I release.py why                    what stopped it
    python -I release.py stamp 2.0.1            writes it in the .toc
    python -I release.py notes 2.0.1 <file>     what it brings: the new features, the data update (from
                                                update.py's resultat.json) or both; also put on top of
                                                CHANGELOG.md
    python -I release.py send <zip> <notes> [--dry]
                                                to CurseForge, with the key in CF_API_KEY

New features wait with their changelog in NOUVEAUTES.md, at the root: written
like a part of CHANGELOG.md, from its "## 2.1.0" on. It goes once published.
With the number of the last version, it takes that one's place.
Code that would go out without it stops everything (next).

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
RESULT = os.path.join(WORK, "resultat.json")
LOG = os.path.normpath(os.path.join(HERE, "..", "..", "CHANGELOG.md"))
NEWS = os.path.normpath(os.path.join(HERE, "..", "..", "NOUVEAUTES.md"))
DATA_COMMIT = "Donnees : version"  # how the workflow's commits of a data update begin
PROJECT = 1818697  # curseforge.com/wow/addons/loottrail-forever
SITE = "https://wow.curseforge.com/api/"
FOREVER = 88568  # CurseForge's number for the versions of WoW Forever
MONTHS = ("janvier février mars avril mai juin juillet août septembre octobre novembre décembre".split(),
          "January February March April May June July August September October November December".split())


def git(*args):
    return subprocess.run(["git", "-C", HERE, *args], check=True, stdout=subprocess.PIPE, text=True).stdout


def last():
    tags = re.findall(r"^v(\d+)\.(\d+)\.(\d+)$", git("tag"), re.M)
    if not tags:
        sys.exit("no version yet: tag the first one by hand")
    return max(tuple(map(int, x)) for x in tags)


def due(days):
    made = git("log", "-1", "--format=%ct", "--grep=^" + DATA_COMMIT).strip()
    age = datetime.datetime.now().timestamp() - int(made or 0)
    return age > (float(days) - 0.25) * 86400  # (a run may start a little early)


def news():
    """The new features: their version, the English lines, the French ones. None: nothing waits."""
    if not os.path.exists(NEWS):
        return None
    with open(NEWS, encoding="utf-8") as f:
        m = re.fullmatch(r"## (\d+)\.(\d+)\.(\d+)\n+### English\n+(.+?)\n+### Français\n+(.+?)\s*", f.read(), re.S)
    if not m:
        sys.exit("NOUVEAUTES.md: expected '## 2.1.0', then '### English' and '### Français' with their lines")
    return tuple(map(int, m.group(1, 2, 3))), m[4], m[5]


def following():
    a, b, c = v = last()
    new = news()
    if new:
        if new[0] < v:
            sys.exit("NOUVEAUTES.md says %d.%d.%d, but %d.%d.%d is already out" % (*new[0], *v))
        return "%d.%d.%d" % new[0]
    changed = [f for f in git("diff", "--name-only", "v%d.%d.%d" % v, "HEAD", "--", ":/LootTrailForever_Dev", ":/LootFinderForever_Dev").split("\n")
               if re.search(r"\.(lua|xml)$", f) and not re.search(r"/(Data|tools|dist)/", f)]
    if changed:
        sys.exit("the addon changed since the last version, with no NOUVEAUTES.md to tell the players: " + ", ".join(changed))
    return "%d.%d.%d" % (a, b, c + 1)


def stamp(version):
    with open(TOC, encoding="utf-8", newline="") as f:
        text = f.read()
    text, n = re.subn(r"(?m)^(## Version: )[^\r\n]+", lambda m: m[1] + version + "-dev", text)
    assert n == 1
    with open(TOC, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def outcome():
    with open(RESULT, encoding="utf-8") as f:
        return json.load(f)


def notes(version, result, new):
    if not result:
        return "\n".join(["## " + version, "", "### English", "", new[1], "", "### Français", "", new[2], ""])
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
    if new:
        intro = (new[1] + "\n\n**Data**", new[2] + "\n\n**Données**")
    else:
        intro = ("Data update: the addon itself does not change.\n", "Mise à jour des données : l'addon lui-même ne change pas.\n")
    return "\n".join([
        "## " + version, "", "### English", "",
        intro[0], *(en or ["- Small corrections"]), "",
        "Sources: forever-db (%s) and CMaNGOS classic-db (%s)." % (day(*f[:3], 0), day(y, m, d, 0)), "", "### Français", "",
        intro[1], *(fr or ["- Petites corrections"]), "",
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
    elif what == "news":
        print("yes" if news() else "no")
    elif what == "next":
        print(following())
    elif what == "state":
        print(outcome()["etat"])
    elif what == "why":
        print("\n".join("- " + x for x in outcome().get("raisons", [])))
    elif what == "stamp":
        stamp(args[0])
    elif what == "notes":
        data = os.path.exists(RESULT) and outcome()
        text = notes(args[0], data if data and data["etat"] == "pret" else None, news())
        with open(args[1], "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        with open(LOG, encoding="utf-8", newline="") as f:
            log = f.read()
        head, last_one = log.split("\n## ", 1)
        if last_one.startswith(args[0] + "\n"):  # published again: its first text goes
            last_one = last_one.split("\n## ", 1)[1]
        with open(LOG, "w", encoding="utf-8", newline="") as f:
            f.write(head + "\n" + text + "\n## " + last_one)
        if os.path.exists(NEWS):
            os.remove(NEWS)
        print(text)
    elif what == "send":
        send(args[0], args[1], "--dry" in args)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(*(sys.argv[1:] or ["help"]))
