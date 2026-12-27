<img src="images/icon.png" width="96" align="right" alt="">

# LootTrail Forever

**An addon for WoW Forever: where every item comes from, and where to farm it.**

Hover a creature or a chest to see what it drops. Look up any item to see who gives it, with what chance, and the best places to farm it at your level. Show chests, ore, herbs and creatures on your map, record your own farm routes and share them with your friends.

**[Download it on CurseForge](https://www.curseforge.com/wow/addons/loottrail-forever)** · [Changelog](CHANGELOG.md) · [En français](#en-français)

![The map of Winterspring: the best places to farm Runecloth, circled and numbered, and a recorded thorium route](images/map.jpg)

## What it does

**Know where to farm.** The best place of each zone for your level: how many creatures there are, how fast they come back, and how many items to expect in one round.

![The page of an item, open on its best farming places](images/where-to-farm.png)

**See what drops.** A creature's page holds all of it: its own loot, quest items, pickpocketing, skinning and world drops.

![The page of a boss, with its loot sorted by chance](images/boss.png)

**In the tooltips too.** Hover a creature, a chest or an item.

![The tooltips of a boss, an item and an ore vein](images/tooltips.png)

**Follow what you are after.** What to go and get, with its best source, and what to craft, with its materials. Farm windows count while you play.

![The Followed tab: what to go and get, and what to craft](images/followed.png)

**Choose what your map shows.** Chests, ore, herbs, fishing pools, cloth, creatures to skin or pickpocket, rares, or your own lists.

![The Map tab, with the ore veins to show](images/ore.png)

**Record your farm routes.** Your laps merge into one line. Follow it, fix it, export it as text for a friend.

![A recorded route, with its laps and its stops](images/route.png)

It works on WoW Forever only, in English and French. Every feature is described on [its CurseForge page](https://www.curseforge.com/wow/addons/loottrail-forever).

## Install

Use the CurseForge app, or take the zip from the [releases](../../releases) and unzip it in `World of Warcraft\_forever_\Interface\AddOns`. It holds two folders: the addon, and `LootFinderForever`, which brings your settings over from its former name.

## The data updates itself

Every three days, a [GitHub task](.github/workflows/donnees.yml) takes the latest [forever-db](https://github.com/foreverfraddons/forever-db) and [CMaNGOS classic-db](https://github.com/cmangos/classic-db), rebuilds the addon's data, runs the tests and publishes a new version on CurseForge.

If nothing changed, nothing is published. If too much data disappears, if too many chances jump at once or if a test fails, it stops and waits for me to look.

## Report a problem

Type `/loottrail error` in the game and paste what it shows in an [issue](../../issues), with what you were doing.

## What is in this repository

| Folder | What it holds |
| --- | --- |
| `LootTrailForever_Dev` | the addon; `publish.ps1` makes the zip |
| `LootTrailForever_Dev/tools` | the tools that build its data; `update.py` runs them all |
| `LootFinderForever_Dev` | the small folder that brings the settings over |
| `LootTrailForever_Switch` | turns on either the public or the development copy |
| `banc-de-test` | the tests, without the game: `node banc-de-test/lancer.mjs` |

## Credits and license

LootTrail Forever is released under the [GPL v3](LootTrailForever_Dev/LICENSE). Classic's data comes from CMaNGOS classic-db (GPL-3.0). Forever's own comes from forever-db by Fatedfr (GPL-3.0), which gathers several sources, including Forever Drop Tables (CC BY-SA 4.0). The [full credits](LootTrailForever_Dev/CREDITS.md) name them all.

World of Warcraft content and materials are trademarks and copyrights of Blizzard Entertainment. This addon is not affiliated with Blizzard or with any of the projects it uses or reads.

---

# En français

**Un addon pour WoW Forever : d'où vient chaque objet, et où le farmer.**

Survolez un monstre ou un coffre pour voir ce qu'il donne. Cherchez un objet pour savoir qui le donne, avec quelle chance, et les meilleurs endroits où le farmer à votre niveau. Affichez les coffres, les minerais, les herbes et les monstres sur votre carte, enregistrez vos propres routes de farm et partagez-les avec vos amis.

**[Télécharger sur CurseForge](https://www.curseforge.com/wow/addons/loottrail-forever)** · [Nouveautés](CHANGELOG.md)

## Ce qu'il fait

- **Savoir où farmer.** Le meilleur endroit de chaque zone pour votre niveau : combien de monstres s'y trouvent, en combien de temps ils reviennent, et combien d'objets espérer par passage.
- **Voir ce qui tombe.** La page d'un monstre montre tout : son butin propre, les objets de quête, le vol à la tire, le dépeçage et le butin mondial.
- **Dans les infobulles aussi.** Survolez un monstre, un coffre ou un objet.
- **Suivre ce que vous cherchez.** Ce qu'il faut aller chercher, avec la meilleure source, et ce qu'il faut fabriquer, avec les matériaux. Les fenêtres de farm comptent pendant que vous jouez.
- **Choisir ce que montre votre carte.** Coffres, minerais, herbes, bancs de poissons, tissus, monstres à dépecer ou à voler, rares, ou vos propres listes.
- **Enregistrer vos routes de farm.** Vos boucles se fondent en une seule ligne. Suivez-la, corrigez-la, exportez-la en texte pour un ami.

Il fonctionne uniquement sur WoW Forever, en français et en anglais. Tout est détaillé sur [sa page CurseForge](https://www.curseforge.com/wow/addons/loottrail-forever).

## Installer

Utilisez l'application CurseForge, ou prenez le zip dans les [versions](../../releases) et décompressez-le dans `World of Warcraft\_forever_\Interface\AddOns`. Il contient deux dossiers : l'addon, et `LootFinderForever`, qui reprend vos réglages de son ancien nom.

## Les données se mettent à jour toutes seules

Tous les trois jours, une [tâche GitHub](.github/workflows/donnees.yml) prend les dernières versions de [forever-db](https://github.com/foreverfraddons/forever-db) et de [CMaNGOS classic-db](https://github.com/cmangos/classic-db), refait les données de l'addon, lance les tests et publie une nouvelle version sur CurseForge.

Si rien n'a changé, rien n'est publié. Si trop de données disparaissent, si trop de chances changent d'un coup ou si un test échoue, elle s'arrête et attend que je regarde.

## Signaler un problème

Tapez `/loottrail erreur` en jeu et collez ce qu'il affiche dans une [issue](../../issues), avec ce que vous faisiez.

## Crédits et licence

LootTrail Forever est distribué sous licence [GPL v3](LootTrailForever_Dev/LICENSE). Les données de Classic viennent de CMaNGOS classic-db (GPL-3.0). Celles propres à Forever viennent de forever-db de Fatedfr (GPL-3.0), qui réunit plusieurs sources, dont Forever Drop Tables (CC BY-SA 4.0). Les [crédits complets](LootTrailForever_Dev/CREDITS.md) les citent toutes.

World of Warcraft et son contenu sont des marques et des œuvres protégées de Blizzard Entertainment. Cet addon n'a aucun lien avec Blizzard ni avec les projets qu'il utilise ou lit.
