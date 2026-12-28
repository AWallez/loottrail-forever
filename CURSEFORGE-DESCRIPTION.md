# LootTrail Forever

**Where every item in WoW Forever comes from, and where to farm it.**

Hover a creature or a chest to see what it drops. Look up any item to see who gives it, with what chance, and the best places to farm it at your level. Show chests, ore, herbs and creatures on your map, record your own farm routes and share them with your friends.

In English and French. Formerly LootFinder Forever: your settings come along.

**D'où vient chaque objet de WoW Forever, et où le farmer.**

Survolez un monstre ou un coffre pour voir ce qu'il donne. Cherchez un objet pour savoir qui le donne, avec quelle chance, et les meilleurs endroits où le farmer à votre niveau. Affichez les coffres, les minerais, les herbes et les monstres sur votre carte, enregistrez vos propres routes de farm et partagez-les avec vos amis.

En français et en anglais. Anciennement LootFinder Forever : vos réglages sont repris.

![The map of Winterspring: the best places to farm Runecloth, circled and numbered, and a recorded thorium route](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/map.jpg)

---

# English

## See what drops

![The page of a boss, with its loot sorted by chance](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/boss.png)

![The tooltips of a boss, an item and an ore vein](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/tooltips.png)

- Hover a creature, a chest or a bag: its tooltip lists what it gives, sorted by chance, in quality colors. Hold Ctrl to see more.
- Hold Alt over any item to see where to get it.
- Open a creature's page for all of it: its own loot, quest items, pickpocketing, skinning and world drops, each in its section.
- The addon counts your own loot too ("you: 1 of 150") and tells you whether your luck is normal.

## Find any item

- The search box at the top finds an item, a creature, a chest or a place.
- An item's page gathers every way to get it: creatures, chests, bags, pickpocketing, skinning, fishing, vendors, quests and crafting.
- If it comes from a quest, you see what the quest gives, the quests to finish first, in order, and which ones your character has already done, with a button to go to each quest giver.
- Click a source to open its page, or "Go there" to put a marker on the map.

## Know where to farm it

![The page of an item, open on its best farming places](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/where-to-farm.png)

- "Where to farm" gives the best place of each zone for your level: how many creatures there are, how fast they come back, and how many items to expect in one round.
- The places show on the world map, circled and numbered. One click turns one into a route.

## Farm with the map

![The Map tab, with the ore veins to show](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/ore.png)

- Choose what the world map and the minimap show: chests, ore, herbs, fishing pools, cloth, creatures to skin or pickpocket, rares, or your own lists.
- Keep only what you can open, mine, pick or skin with your current skill.
- Pick the shape, color and size of the points. What you just opened turns grey for a while.
- Creatures that patrol have their path drawn.

## Record your farm routes

![A recorded route, with its laps and its stops](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/route.png)

- Start recording and farm as usual: the route notes what you open and kill, and the way you walk.
- Go around several times: your laps merge into one line, with the average time of a lap.
- Follow the marker from point to point, fix a wrong turn, or merge two routes.
- Export a route as text and send it to a friend. It holds neither your name nor your realm.

## Follow what you are after

![The Followed tab: what to go and get, and what to craft](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/followed.png)

- Alt-click an item to follow it. It gets a star in your bags, the places that give it show on the map, and you are warned when it is in a loot window.
- The Followed tab splits them in two: what to go and get, with its best source, and what to craft, with its materials.
- Want to craft something? Follow all its materials at once, with how many of each you need.
- Farm windows stay on screen and count: how many you have, your goal, and what your target can drop. Open as many as you want.
- Make lists to choose what your tooltips, your farm windows and your map show.

## Explore dungeons, zones and rares

- Every dungeon, raid and zone has its page, with its bosses, creatures and chests. Dungeons with several wings have a page for each.
- The Rares tab shows the rare creatures for your level, where to find them, and the ones you have already looted.

## Set it up your way

- Choose the order of the items, what is shown, folded or hidden, your shortcuts, and what disappears during a fight.
- Settings apply when you click Save, without reloading the interface.
- The addon starts in English. For French: Settings > General > Language. Item, creature and place names are in your game's language.

## Works with other addons

None of them is required.

- **forever-db, Questie, AtlasLoot, Dungeon Journal, Polestar and Forever Drop Tables**: LootTrail reads their chances while they are installed. Choose which one to trust for each type of loot, or compare them side by side.
- **Auctionator**: auction house prices in the farm windows.
- **TomTom**: its arrow to the marker.

## Commands

| Command | Effect |
| --- | --- |
| `/loottrail` | the window |
| `/loottrail show` | the loot of what you hover or target |
| `/loottrail search <text>` | find an item, a creature or a chest |
| `/loottrail follow <item>` | follow an item, or stop |
| `/loottrail farm` | show or hide the farm windows |
| `/loottrail route` | record a route, or end the recording |
| `/loottrail options` | the settings |
| `/loottrail error` | the last error, to report it |

Found a problem? Type `/loottrail error` and paste what it shows in the comments, with what you were doing.

## Where the numbers come from

Classic's chances, places and respawn times come from [CMaNGOS classic-db](https://github.com/cmangos/classic-db) (GPL-3.0). Forever's own creatures, items, quests, dungeons and places come from [forever-db](https://github.com/foreverfraddons/forever-db) by Fatedfr (GPL-3.0), which gathers several sources, including Forever Drop Tables (CC BY-SA 4.0).

WoW Forever may have changed some chances and respawn times: take them as a guide. A greyed chance rests on fewer than 20 loots, and a grey `?` means it is not known for sure. Some points may be missing from the map, or slightly off.

The full credits are in CREDITS.md, in the addon's folder. LootTrail Forever is released under the GPL v3.

World of Warcraft content and materials are trademarks and copyrights of Blizzard Entertainment. This addon is not affiliated with Blizzard or with any of the projects it uses or reads.

---

# Français

## Voir ce qui tombe

![La page d'un boss, avec son butin trié par chance](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/fr/boss.png)

![Les infobulles d'un boss, d'un objet et d'un filon](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/fr/tooltips.png)

- Survolez un monstre, un coffre ou un sac : son infobulle liste ce qu'il donne, trié par chance, dans la couleur de sa qualité. Maintenez Ctrl pour en voir plus.
- Maintenez Alt sur n'importe quel objet pour savoir où l'obtenir.
- Ouvrez la page d'un monstre pour tout voir : son butin propre, les objets de quête, le vol à la tire, le dépeçage et le butin mondial, chacun dans sa section.
- L'addon compte aussi votre propre butin (« vous : 1 sur 150 ») et vous dit si votre chance est normale.

## Trouver un objet

- Le champ de recherche, en haut, trouve un objet, un monstre, un coffre ou un lieu.
- La page d'un objet réunit toutes les façons de l'obtenir : monstres, coffres, sacs, vol à la tire, dépeçage, pêche, marchands, quêtes et fabrication.
- S'il vient d'une quête, vous voyez ce qu'elle donne, les quêtes à finir avant, dans l'ordre, et celles que votre personnage a déjà faites, avec un bouton pour aller voir chaque PNJ.
- Cliquez sur une source pour ouvrir sa page, ou sur « Y aller » pour poser un repère sur la carte.

## Savoir où le farmer

![La page d'un objet, ouverte sur ses meilleurs endroits où farmer](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/fr/where-to-farm.png)

- « Où farmer » donne le meilleur endroit de chaque zone pour votre niveau : combien de monstres s'y trouvent, en combien de temps ils reviennent, et combien d'objets espérer par passage.
- Les endroits s'affichent sur la carte du monde, entourés et numérotés. Un clic en fait une route.

## Farmer avec la carte

![La carte de Berceau-de-l'Hiver : les meilleurs endroits où farmer l'étoffe runique, entourés et numérotés, et une route de thorium enregistrée](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/fr/map.jpg)

![L'onglet Carte, avec les filons à afficher](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/fr/ore.png)

- Choisissez ce que montrent la carte du monde et la minicarte : coffres, minerais, herbes, bancs de poissons, tissus, monstres à dépecer ou à voler, rares, ou vos propres listes.
- Gardez seulement ce que vous pouvez ouvrir, miner, cueillir ou dépecer avec votre niveau actuel.
- Choisissez la forme, la couleur et la taille des points. Ce que vous venez d'ouvrir devient gris un moment.
- Le trajet des monstres qui patrouillent est tracé.

## Enregistrer vos routes de farm

![Une route enregistrée, avec ses boucles et ses points](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/fr/route.png)

- Lancez l'enregistrement et farmez comme d'habitude : la route note ce que vous ouvrez et tuez, et le chemin que vous suivez.
- Faites plusieurs tours : vos boucles se fondent en une seule ligne, avec la durée moyenne d'un tour.
- Suivez le repère de point en point, corrigez un détour, ou fusionnez deux routes.
- Exportez une route en texte et envoyez-la à un ami. Elle ne contient ni votre nom ni votre royaume.

## Suivre ce que vous cherchez

![L'onglet Suivis : ce qu'il faut aller chercher, et ce qu'il faut fabriquer](https://raw.githubusercontent.com/AWallez/loottrail-forever/main/images/fr/followed.png)

- Alt-clic sur un objet pour le suivre. Il a une étoile dans vos sacs, les endroits qui le donnent s'affichent sur la carte, et vous êtes prévenu quand il est dans une fenêtre de butin.
- L'onglet Suivis les range en deux groupes : à aller chercher, avec la meilleure source, et à fabriquer, avec les matériaux.
- Vous voulez fabriquer un objet ? Suivez d'un coup tous ses matériaux, avec la quantité de chacun.
- Les fenêtres de farm restent à l'écran et comptent : combien vous en avez, votre objectif, et ce que votre cible peut donner. Ouvrez-en autant que vous voulez.
- Créez des listes pour choisir ce que montrent vos infobulles, vos fenêtres de farm et votre carte.

## Explorer les donjons, les zones et les rares

- Chaque donjon, raid et zone a sa page, avec ses boss, ses monstres et ses coffres. Les donjons à plusieurs ailes ont une page par aile.
- L'onglet Rares montre les monstres rares pour votre niveau, où les trouver, et ceux que vous avez déjà fouillés.

## Le régler à votre façon

- Choisissez l'ordre des objets, ce qui est affiché, replié ou masqué, vos raccourcis, et ce qui disparaît pendant un combat.
- Les réglages s'appliquent quand vous cliquez sur Enregistrer, sans recharger l'interface.
- L'addon est en anglais au premier lancement. Pour le français : Settings > General > Language. Les noms des objets, des monstres et des lieux sont dans la langue de votre jeu.

## Fonctionne avec d'autres addons

Aucun n'est obligatoire.

- **forever-db, Questie, AtlasLoot, Dungeon Journal, Polestar et Forever Drop Tables** : LootTrail lit leurs taux quand ils sont installés. Choisissez à laquelle de ces bases vous fier pour chaque type de butin, ou comparez-les côte à côte.
- **Auctionator** : les prix de l'hôtel des ventes dans les fenêtres de farm.
- **TomTom** : sa flèche vers le repère.

## Commandes

| Commande | Effet |
| --- | --- |
| `/loottrail` | la fenêtre |
| `/loottrail voir` | le butin de ce que vous survolez ou ciblez |
| `/loottrail cherche <texte>` | chercher un objet, un monstre ou un coffre |
| `/loottrail suivre <objet>` | suivre un objet, ou ne plus le suivre |
| `/loottrail farm` | afficher ou cacher les fenêtres de farm |
| `/loottrail route` | enregistrer une route, ou finir l'enregistrement |
| `/loottrail options` | les paramètres |
| `/loottrail erreur` | la dernière erreur, pour la signaler |

Un souci ? Tapez `/loottrail erreur` et collez ce qu'il affiche dans les commentaires, avec ce que vous faisiez.

## D'où viennent les chiffres

Les taux, les emplacements et les temps de réapparition de Classic viennent de [CMaNGOS classic-db](https://github.com/cmangos/classic-db) (GPL-3.0). Les monstres, objets, quêtes, donjons et emplacements propres à Forever viennent de [forever-db](https://github.com/foreverfraddons/forever-db) de Fatedfr (GPL-3.0), qui réunit plusieurs sources, dont Forever Drop Tables (CC BY-SA 4.0).

WoW Forever a pu changer certains taux et temps de réapparition : prenez-les comme un repère. Un taux grisé repose sur moins de 20 butins, et un `?` gris indique qu'il n'est pas sûr. Il peut manquer des points sur la carte, ou certains peuvent être légèrement décalés.

Les crédits complets sont dans CREDITS.md, dans le dossier de l'addon. LootTrail Forever est distribué sous licence GPL v3.

World of Warcraft et son contenu sont des marques et des œuvres protégées de Blizzard Entertainment. Cet addon n'a aucun lien avec Blizzard ni avec les projets qu'il utilise ou lit.
