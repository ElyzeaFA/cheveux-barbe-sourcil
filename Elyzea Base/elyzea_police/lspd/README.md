# LSPD Elyzea : système informatique, administratif et opérationnel (dans `elyzea_police`)

Réalisation du cahier des charges « LSPD Elyzea v2.0 ». Il fait **partie de la ressource `elyzea_police`** (même métier) :

| Où | Contenu |
|---|---|
| `elyzea_police/lspd/config.lua` | réglages du système informatique (`LspdConfig`, séparés de `Config` de la police) |
| `elyzea_police/lspd/server/`, `lspd/client/`, `lspd/shared/`, `lspd/data/` | code du LSPD |
| `elyzea_police/html/lspd/` | interface de l'ordinateur, du terrain et de `/lspd_admin` (chargée dans un cadre de la page de la police par `html/frames_bridge.js`) |
| `elyzea_police/server/lspd.lua` | pont police ↔ LSPD (agents, grades, amendes) |
| `elyzea_police/lspd/sql`, `lspd/docs`, `lspd/tests` | installation manuelle, dossiers GMU d'origine, tests |

Ce qu'il utilise :

| Besoin du cahier des charges | Ressource existante utilisée |
|---|---|
| Framework, personnages, métier LSPD | `elyzea_core` |
| Agents, grades, matricules, recrutement | `elyzea_police` (reste la référence ; pont dans `server/lspd.lua`) |
| Téléphone de service | `elyzea_jobphone` (messages automatiques « Administration LSPD », photos dans les messages) |
| Inventaire (insigne, carte, carnet, crayon, éthylotest) | `elyzea_inventory` (objets ajoutés dans `shared/items.lua`) |
| Base de données | `@elyzea_core/lib/MySQL.lua` |
| Photos | `screencapture` (fournit `screenshot-basic`) |
| Alcoolémie réelle | laboratoire `elyzea_ems` (export `GetAlcohol`) |
| Menu admin | `admin_menu` (permission `lspd_admin`) |
| Dispatch | alertes et unités d'`elyzea_police` |
| K-9 | dossier `k9/` de la même ressource (centre cynophile : formation « Maître-chien (K-9) » exigée, application « Unité cynophile » du PC) |
| PC posés avec l'éditeur | props au rôle `police_pc` (« PC Police » dans l'éditeur) repris comme ordinateurs |

## Installation
1. Rien à ajouter dans `server.cfg` : il démarre avec `ensure elyzea_police`. **Si tu avais l'ancienne ressource `elyzea_lspd`, supprime son dossier et sa ligne `ensure elyzea_lspd`** (sinon le système tournerait deux fois). Les données (`lspd_*`) sont gardées. `ensure screencapture` doit être actif (photos).
2. Les tables (`lspd_*`) se créent au démarrage (`sql/install.sql` pour une installation manuelle).
3. Staff : permission **« LSPD : système informatique »** (`lspd_admin`) dans l'éditeur de grades d'admin_menu (donnée au SuperAdmin au premier démarrage), ou ACE `add_ace group.admin elyzea.lspd.admin allow`.
4. `/lspd_admin` :
   - **Grades** › « Installer la hiérarchie officielle » (Recrue → Chef de la police, 14 grades) sur un serveur qui a encore les anciens grades. Les agents sont reclassés selon leur rang, une sauvegarde est faite avant. Un serveur neuf démarre directement avec la hiérarchie officielle (`elyzea_police/config.lua`).
   - **Ordinateurs** › « Ordinateur à ma position » devant chaque poste (accueil, bureau CID, salle de commandement…).
   - **Agents et comptes** › affecter chaque agent à sa section (PD, CID, GMU, NU, VU, SWAT, IAD, FSU), nommer les responsables.
5. Donner les objets `carnet_pv`, `crayon`, `ethylotest` aux agents de terrain (armurerie, boutique ou staff).

## Le poste informatique (un vrai PC)
- **Démarrage** : écran BIOS puis logo LSPD-OS (seulement si le poste était éteint depuis plus de 2 minutes ; un clic ou une touche passe l'animation).
- **Écran de connexion** : horloge, date, carte de connexion (identifiant + code personnel). Session verrouillée : même écran, code seul.
- **Bureau** : fond LSPD, icônes (double-clic), **fenêtre** d'application (déplacer par la barre de titre, double-clic ou ▢ pour agrandir,
  ─ pour réduire dans la barre des tâches, ✕ pour fermer), **barre des tâches** (bouton Démarrer, application ouverte, réseau MDT, poste,
  🔔 notifications, horloge), **menu Démarrer** (session et grades de section, recherche, toutes les applications, Verrouiller, Se déconnecter, Quitter le poste).
- **Tout est dedans** :
  - Accueil, base citoyenne, base véhicules, dossiers, preuves, rapports, dispatch (avec les unités en service) ;
  - **MDT Police** : la tablette de la police (rapports, recherchés, carte, agents, direction, finances) s'ouvre par-dessus le PC mis en veille, puis le PC revient tel quel ;
  - **Unité cynophile** (chiens, maîtres-chiens formés, centres) ;
  - **Mes sections** (dossier) et chaque section accessible ;
  - effectifs, formations, pellicule, mon compte, journaux.
- L'ancienne ressource « PC Police / NOIR X » (`noirx_police_laptop_prop`, jamais terminée) est **supprimée** : ses fonctions (unités en service, rapports) sont dans ce PC,
  et les PC posés dans l'éditeur d'admin_menu (Props › PC Police) sont des ordinateurs LSPD. `/lspd_admin` a le même style que l'ordinateur (l'ancienne interface est retirée).
  **Aucun module NOIR X n'est branché sur le PC de la police.**

## Grades de section
- Chaque section a **ses propres grades** (ex. CID : Inspecteur stagiaire, Inspecteur, Inspecteur principal, **Chef du CID**), créés au premier démarrage
  (`LspdConfig.SectionGrades`), modifiables dans `/lspd_admin` › **Grades de section** (nom, rang, accès, responsable).
- Un agent peut avoir **un grade dans plusieurs sections**, en plus de son grade de police et de son affectation principale.
- **Avoir un grade de section = voir cette section sur son ordinateur** (menu Démarrer, dossier « Mes sections »), avec l'accès du grade :
  consultation, compléter / modifier, ou créer. Un grade **responsable** gère la section (comme un chef de section).
- **Attribution, tout sur l'ordinateur** › application **« Gestion des sections »** :
  - le **Commissaire** (le plus haut grade de police de l'agence, ex. Chef de la police ou Commissaire) : choisit un agent, coche **une ou plusieurs
    sections** avec le grade voulu dans chacune, enregistre en une fois ; il gère aussi les **grades de chaque section** (créer, renommer, supprimer) ;
  - onglet **« Qui peut attribuer »** (Commissaire seulement) : il choisit, grade de police par grade, qui peut attribuer des sections
    (capacité `sections_assign`) ; ces grades attribuent des sections aux agents de **grade de police inférieur** au leur ;
  - la direction (capacité « accès global ») a toujours ce droit ;
  - **le responsable d'une section** attribue, depuis la page de la section, les grades de sa section **inférieurs au sien**.
  Jamais sur soi-même. Chaque changement est historisé (carrière, journal), l'agent est prévenu et son ordinateur se met à jour tout de suite.
- Le staff peut aussi tout faire dans `/lspd_admin` › Grades de section (même apparence que l'ordinateur).

## Fonctionnement
- **Comptes** : à l'entrée au LSPD, compte créé et identifiants (`LSPD-0472` + code temporaire) envoyés sur le téléphone de service. Changement de code obligatoire à la première connexion. Seule une empreinte SHA-256 salée est gardée. Un personnage ne peut ouvrir que son propre compte. Blocage 5 min après 5 erreurs, verrouillage après 5 min d'inactivité, déconnexion après 20 min, tout journalisé. Réinitialisation par un supérieur habilité (nouveau code sur le téléphone).
- **Ordinateurs** : points d'accès à la base centrale (nom, rayon, sections, grade minimum, service obligatoire, actif). La session suit l'agent, pas le poste ; quitter le poste verrouille la session.
- **Droits** = grade (rôle officiel + capacités cochables) × section × autorisations individuelles (temporaires ou non, retrait possible, journalisées). Vérifiés côté serveur à **chaque** requête (`shared/rules.lua`).
  - Recrue : consultation de sa section. Stagiaire : complète. Officier I+ : crée dans son périmètre.
  - Top Secret : création à partir de Lieutenant ; Lieutenant / Capitaine voient leurs dossiers et ceux partagés ; Commandant+ voit tout ; direction : accès global.
  - Secret : créateur, partages, Commandant+. Dossiers IAD sensibles : habilitation `iad_sensitive`.
  - Un dossier inaccessible n'est ni listé ni ouvrable (même message que « introuvable »).
- **Partage individuel** (y compris entre sections) : consultation / ajout / modification / gestion des personnes ; notification sur le téléphone.
- **Personnel** : fiche (identité, photo, grade, section, fonction, carrière, formations, distinctions, discipline selon droits, XP et éligibilité indicative). Promotion / rétrogradation avec motif et confirmation, toujours sur un grade inférieur au sien, appliquée par elyzea_police et historisée.
- **Insigne et carte professionnelle** : générés depuis la fiche ; présentés à la personne la plus proche avec leur validité vérifiée par le serveur. Changement de grade / section : anciens objets révoqués, retirés et remplacés ; départ : révoqués et retirés.
- **Base citoyenne** (fiche citoyenne, casier judiciaire et dossiers bien distincts, rien d'automatique), **base véhicules** (propriétaire, signalements, contrôles).
- **Preuves** : chaîne de conservation en 10 étapes, sans retour en arrière ni suppression ; analyses FSU / NU avec mini-jeux (comparaison, séquence ADN, reconstitution d'empreinte, réactifs chimiques) ; le résultat garde analyste, date, preuve, limites, fiabilité et dossier.
- **GMU** : les 8 dossiers d'organisations fournis (`docs/gmu_sources/*.pdf`) importés **texte à l'identique** (`data/gmu_seed.lua`) ; membres, alliances / conflits, activités avec source et fiabilité ; carte interactive (zones colorées, zones contestées, points d'intérêt, historique). Hors GMU : accès par autorisation journalisée seulement.
- **Sections** : registres à formulaires modifiables (établissements VU, saisies NU, inventaire tactique SWAT, sanctions IAD), opérations (briefing, équipe, matériel, débriefing), exercice tactique SWAT.
- **Terrain** : carnet de PV (+ crayon) → PV dans le dossier du citoyen et amende due (`/amendes`) ; éthylotest : mini-jeu de souffle, valeur calculée sur l'alcool réellement consommé (laboratoire EMS).
- **Pellicule** : `/lspd_photo [légende]` ; photos jointes aux preuves / dossiers, transmises à un collègue, photo d'identité de l'agent.
- **Dispatch** : alertes et unités d'elyzea_police, attribution d'une intervention (téléphone + GPS).
- **Administration** (`/lspd_admin`) : grades, sections, autorisations, ordinateurs (carte), contenus (infractions, catégories, formulaires, formations, XP, mini-jeux, messages, sécurité…), comptes et sessions, historiques, sauvegardes / restauration de configuration.

## Touches et commandes
| | |
|---|---|
| **E** devant un ordinateur | Ouvrir l'ordinateur LSPD |
| `/lspd_photo [légende]` | Photo dans la pellicule LSPD |
| `/lspd_admin` | Administration (staff) |
| `/k9_pnj [nom]` · `/k9_pnj_retirer` | Poser / retirer un PNJ de centre cynophile (staff) |
| `/lspd_debloquer` | Libère la souris en cas de souci d'interface |
| Utiliser *Insigne* / *Carte professionnelle* / *Carnet de PV* / *Éthylotest* | Depuis l'inventaire |

## Exports serveur
```lua
exports.elyzea_police:IsLoggedIn(src)
exports.elyzea_police:GetAgentContext(citizenid)
exports.elyzea_police:DossierLevel(citizenid, dossierId)       -- 0 à 4
exports.elyzea_police:AddEvidence({ type = 'Douille', place = 'Grove Street' }, { source = citizenidDuTireur })
exports.elyzea_police:NotifyAgent(citizenid, 'texte')
exports.elyzea_police:AddXp(citizenid, 'report', 'CID', 'motif')
exports.elyzea_police:IsBadgeValid(serial)
```

## Tests hors jeu
- `python3 lspd/tests/run_lspd_sim.py <socket MariaDB>` : vrais fichiers serveur sur une vraie base, critères du §17, puis redémarrage (141 vérifications, grades de section et gestion par le Commissaire compris).
- `NODE_PATH=$(npm root -g) node lspd/tests/ui_lspd.cjs` : le PC dans Chromium : démarrage, connexion, bureau, menu Démarrer, fenêtres, applications, gestion des sections, administration (25 vérifications).
- `NODE_PATH=$(npm root -g) node lspd/tests/ui_bridge.cjs` : l'interface LSPD dans la page de la police (cadre, souris, veille pendant le MDT, requêtes `lspd_…`), 13 vérifications.

## Limites connues
- **Non testé sur un serveur FiveM** : code serveur testé hors jeu, interface prévisualisée dans un navigateur ; animations, capture d'écran et objets à vérifier en jeu.
- Le pont police (`SetEmployeeGrade`, `InstallGrades`, `IssueFine`) et `SystemMessage` d'`elyzea_jobphone` sont imités dans les tests (relus contre le vrai code : fonctions et paramètres concordent).
- Transmission de photos par le téléphone : un lien d'image (https) s'affiche en vignette ; les photos de la pellicule se partagent via l'ordinateur (notification sur le téléphone).
- Les zones GMU importées sont des emprises **indicatives** autour du point d'ancrage cité par chaque dossier, à affiner sur la carte.
