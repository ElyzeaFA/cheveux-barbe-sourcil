# elyzea_trafic

Trafic de drogue complet : propriétés, culture, labos, station de mélange (variétés avec effets),
téléphone jetable (commandes, négociation, livraisons), dealers PNJ, employés, blanchiment, chaleur et police.

**Remplace l'ancien système** : `elyzea_drogues` et `elyzea_labs` (retirés du dépôt), la vente de drogue
d'`elyzea_illegal` (F5) et la culture de cannabis d'`elyzea_dynasty` (désactivée dans sa config).
Si les anciens dossiers sont encore sur le serveur, la ressource les arrête au démarrage et le signale en console.
Leurs tables (`drogues_*`, `labs_*`) ne sont pas supprimées.

## Installation

1. Copier le dossier `elyzea_trafic` dans les ressources.
2. `server.cfg` : `ensure elyzea_trafic` **après** `elyzea_core`, `elyzea_inventory`, `admin_menu`, `elyzea_police` et `elyzea_ems`
   (la ligne est déjà dans le `server.cfg` du dépôt). Retirer `ensure elyzea_drogues` et `ensure elyzea_labs`.
3. Base de données : rien à faire, les tables sont créées au démarrage (sinon importer `sql/install.sql`).
4. Objets : déjà ajoutés dans `elyzea_inventory/shared/items.lua` (bloc « Trafic »).
5. Staff : permission admin_menu `trafic_manage` (donnée au SuperAdmin ; le Fondateur a tout) ou ACE `elyzea.trafic.admin`.
6. Vérifier en jeu les positions de `config/config.lua` (propriétés, commerces, coins de deal, points de livraison,
   fournisseurs) avec `/trafic_pos`, qui affiche la position et l'orientation dans la console F8.

## Boucle de jeu

1. **Acheter une propriété** (motel, caravane, grange, entrepôt) : point d'interaction à l'entrée, payée en banque.
2. **Fournisseurs** : jardinerie (graines, pots, lampes, engrais, eau) et quincaillerie (mélangeur, four, presse,
   étagère, produits de labo, ingrédients).
3. **Poser les postes** dans sa propriété (clic droit › Utiliser sur l'objet) : prévisualisation fantôme,
   molette = rotation (Maj = rapide), clic gauche / Entrée = valider, clic droit / Retour = annuler.
4. **Culture** : planter, arroser, mettre de l'engrais. Le plant change d'aspect à chaque stade.
   La qualité dépend de l'entretien (eau et engrais tenus hauts) et une lampe UV à moins de 3 m accélère la pousse.
5. **Labos** : four (méth), presse (cocaïne, affinage de la weed). Étapes avec barre de progression et
   mini-jeux de précision : arrêter le curseur dans la zone verte (Espace, E ou clic). La qualité va de 0 à 100 %.
6. **Mélangeur** : produit brut ou fini + ingrédient du quotidien → produit fini avec métadonnées :
   - `strainName` : nom choisi par le joueur (3 à 24 caractères) ;
   - `effects` : l'ingrédient transforme d'abord certains effets déjà présents (mutations), puis ajoute le sien ;
   - `quality` et palier (`Basse` < 40 ≤ `Standard` < 70 ≤ `Haute` < 90 ≤ `Pure`) ;
   - `baseValue = prix_base × multiplicateur_qualité × (1 + nb_effets × 0,25)`.
   L'interface affiche le résultat avant de mélanger ; le serveur recalcule tout.
7. **Consommation** : clic droit › Utiliser sur un produit fini. Effets : vitesse, apesanteur, lumineux, soin,
   paranoïa, ivresse, grosse tête (durée selon la qualité). La prise est enregistrée pour le dépistage EMS.
8. **Téléphone jetable** (objet `burner_phone`, ou `/burner` avec l'objet sur soi) :
   - **Messages** : commandes des clients (« T'as 3 g de … ? Je pose 420 $. ») à accepter, refuser ou contre-proposer
     (une fois). La chance d'acceptation dépend de la fidélité, de l'addiction et de l'écart de prix.
     Une commande acceptée donne un point GPS : remise en main propre à un PNJ (animation d'échange) ou dead drop
     (paiement quand le colis est récupéré). Paiement en argent sale. Prospection : échantillon gratuit à un passant.
   - **Produits** : variétés découvertes, valeur, prix de vente (maximum 3 × la valeur), renommer.
   - **Équipe** : propriétés, employés, dealers (stock, argent à récupérer, commission), blanchiment, clients.
9. **Dealers** : recrutés à un coin de deal (liquide). On leur confie des produits finis ; ils vendent seuls
   toutes les 5 minutes environ (selon la demande et les prix de la zone, à tes prix) et gardent leur commission.
   - **Dealers de groupe** (`elyzea_illegal`) : un membre dont le grade a la permission « Dealers du groupe »
     (`trafic_dealers`, catégorie Trafic dans la tablette) recrute pour son groupe (maximum `groups.maxPerGroup`).
     Tous les membres qui ont cette permission le réapprovisionnent, récupèrent l'argent, le mettent en pause et
     reçoivent ses messages. Le chef a toutes les permissions. Sans la permission, on recrute un dealer personnel.
   - **Dépouiller un dealer** : un joueur armé (arme vérifiée par le serveur) menace le PNJ pendant 12 s.
     Le recruteur et les membres du groupe qui ont la permission sont prévenus dès le début (point rouge sur la carte,
     message). Selon la fidélité du dealer : il cède 30 à 60 % de son stock (variété et qualité gardées) et de son
     argent, il s'enfuit en lâchant 10 à 25 % de l'argent, ou il refuse. Le braqueur prend de la chaleur et une alerte
     police est possible. Impossible sur ses propres dealers, ceux de son groupe ou en service de police ; délai par
     dealer (30 min) et par braqueur (10 min). Tout se règle dans `Config.Dealers.robbery`.
10. **Employés** : botaniste (arrose, engrais, récolte, replante), chimiste (cuissons), manutentionnaire
    (mélangeur, avec une recette automatique). Ils se servent sur les étagères et sont payés depuis la caisse
    des salaires de la propriété ; caisse vide ou rien sur les étagères = ils ne travaillent pas.
11. **Blanchiment** : laverie, garage, fast-food achetables. On dépose de l'argent sale (plafond par jour),
    on récupère de l'argent propre en banque après un temps réel (minuterie en base, garde le compte même après un
    redémarrage), moins une commission.
12. **Chaleur** : chaque vente, livraison, refus et cuisson fait monter la chaleur du joueur, du quartier et de la
    propriété. Au-delà d'un seuil, chaque action peut déclencher une alerte `elyzea_police`, plus précise si la chaleur
    est haute. La chaleur redescend avec le temps. Les policiers en service peuvent démanteler les postes
    (le contenu des étagères est saisi) et arrêter les dealers.

## Arborescence

```
elyzea_trafic/
├── fxmanifest.lua
├── README.md
├── bridge/
│   ├── server.lua        ← SEUL fichier serveur lié à la base du serveur
│   └── client.lua        ← SEUL fichier client lié à la base (notifs, barre, ciblage ox_target ou [E])
├── config/
│   ├── config.lua        ← lieux, prix, chaleur, clients, dealers, employés, blanchiment, fournisseurs
│   ├── recipes.lua       ← produits, paliers, effets, ingrédients et mutations, graines, recettes des labos
│   └── stations.lua      ← postes posables (objet, modèle, stades des plantes)
├── shared/utils.lua
├── modules/
│   ├── mixing.lua        ← calculs du mélange (partagés client / serveur)
│   └── phone.lua         ← clients, commandes, négociation, livraisons, prospection (serveur)
├── server/
│   ├── main.lua          ← état, base, rappels client → serveur, actions chronométrées
│   ├── heat.lua · properties.lua · stations.lua · lab.lua · consume.lua
│   ├── dealers.lua · employees.lua · laundering.lua · admin.lua
│   └── old_resources.lua ← arrête elyzea_drogues / elyzea_labs s'ils sont encore là
├── client/
│   ├── main.lua · ui.lua · placement.lua · stations.lua · effects.lua
│   └── phone.lua · delivery.lua · dealers.lua · places.lua
├── html/                 ← interface NUI (HTML/CSS/JS sans framework)
│   ├── index.html · style.css · app.js
├── sql/install.sql
└── tests/                ← tests hors jeu (non chargés par FiveM)
    ├── sim.py · sim_env.lua   ← serveur simulé (Lua 5.4 + SQLite) : python3 tests/sim.py
    └── ui.cjs                 ← interface dans Chromium : node tests/ui.cjs
```

## Sécurité

- Tout est vérifié par le serveur : objets, emplacements et métadonnées, argent, distances, durées (une action
  terminée trop tôt est annulée), recettes, prix (le client n'envoie jamais un montant de vente).
- Rappels limités (150 ms entre deux appels du même rappel par joueur).
- Le score des mini-jeux vient du client (c'est un jeu d'adresse) : il ne change que la qualité, dans les bornes
  de la recette.

## Performances

Aucune boucle `Wait(0)` permanente. Les objets et PNJ ne sont créés qu'à moins de 70 m
(`Config.Interact.streamRadius`) et vérifiés chaque seconde ; la boucle d'affichage de l'invite [E] ne tourne
à chaque image que lorsqu'un point d'interaction est à portée.

## Commandes staff

| Commande | Effet |
|---|---|
| `/trafic_info` | résumé : propriétés, postes, dealers, clients PNJ |
| `/trafic_heat <id> <0-100>` | fixer la chaleur d'un joueur |
| `/trafic_clients <id> <nombre>` | donner des clients PNJ à un joueur |
| `/trafic_tick` | lancer tout de suite une pousse, une vente des dealers et un passage des employés |
| `/trafic_pos` | afficher sa position et son orientation (console F8), pour la config |

## Brancher une autre base : fonctions de `bridge/`

Toutes les fonctions sont documentées dans les fichiers. Garder les noms et les retours.

**`bridge/server.lua`**

| Fonction | À relier à |
|---|---|
| `Bridge.GetIdentifier(source)` | identifiant permanent du personnage (stocké en base) |
| `Bridge.GetName(source)` · `Bridge.GetSourceByIdentifier(id)` | nom RP · joueur connecté depuis l'identifiant |
| `Bridge.GetMoney / AddMoney / RemoveMoney(source, account, amount)` | comptes `'cash'`, `'bank'`, `'dirty'` (`Bridge.DirtyMoney` : objet ou compte) |
| `Bridge.GetItemCount(source, item, metadata)` | nombre d'un objet (métadonnées facultatives, correspondance partielle) |
| `Bridge.GetItems(source, item)` · `Bridge.GetSlot(source, slot)` | emplacements `{ slot, count, metadata, label }` |
| `Bridge.AddItem(source, item, count, metadata)` · `Bridge.RemoveItem(source, item, count, metadata, slot)` | objets avec métadonnées |
| `Bridge.CanCarry(source, list)` · `Bridge.ItemExists` · `Bridge.ItemLabel` | place disponible, définitions |
| `Bridge.RegisterUsableItem(item, cb)` | objet utilisable (cb renvoie true pour consommer 1) |
| `Bridge.RegisterStash / RegisterStashAccess / OpenStash / GetStashItems / StashAddItem / StashRemoveItem / StashCanCarry` | coffres des étagères |
| `Bridge.RegisterShop / OpenShop` | boutiques des fournisseurs |
| `Bridge.Notify(source, msg, type)` | notification |
| `Bridge.HasPoliceAccess(source)` · `Bridge.CountPolice()` | policier en service |
| `Bridge.AlertPolice(coords, msg, riskLevel)` | alerte police (1 approximative … 3 précise) |
| `Bridge.RecordConsumption(source, substance)` | dépistage (facultatif) |
| `Bridge.IsAdmin(source)` | staff |
| `Bridge.GetGroup(source)` · `Bridge.HasGroupPermission(source, perm)` | groupe illégal `{ id, label }` · permission de grade (dealers de groupe) |
| `Bridge.GetGroupLabel(id)` · `Bridge.GetGroupOnline(id)` | nom du groupe · joueurs connectés du groupe |
| `Bridge.IsArmed(source)` | arme en main (dépouiller un dealer) |

**`bridge/client.lua`**

| Fonction | À relier à |
|---|---|
| `Bridge.Notify(msg, type)` | notification |
| `Bridge.ProgressBar(duration, label, anim)` | barre de progression (true si terminée) |
| `Bridge.ShowHelp(text)` · `Bridge.HideHelp()` | invite à l'écran |
| `Bridge.AddTargetEntity / RemoveTargetEntity / AddTargetZone / RemoveTargetZone` | ox_target s'il est démarré, sinon [E] natif |
| `Bridge.IsLoggedIn()` · `Bridge.OnPlayerLoaded(cb)` | personnage chargé |
