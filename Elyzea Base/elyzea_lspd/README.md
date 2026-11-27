# elyzea_lspd — LSPD Elyzea : système informatique, administratif et opérationnel

Réalisation du cahier des charges « LSPD Elyzea v2.0 ». Ressource **autonome** branchée sur l'existant, sans rien recréer :

| Besoin du cahier des charges | Ressource existante utilisée |
|---|---|
| Framework, personnages, métier LSPD | `elyzea_core` |
| Agents, grades, matricules, recrutement | `elyzea_police` (reste la référence ; nouveaux exports dans `server/lspd.lua`) |
| Téléphone de service | `elyzea_jobphone` (messages automatiques « Administration LSPD », photos dans les messages) |
| Inventaire (insigne, carte, carnet, crayon, éthylotest) | `elyzea_inventory` (objets ajoutés dans `shared/items.lua`) |
| Base de données | `@elyzea_core/lib/MySQL.lua` |
| Photos | `screencapture` (fournit `screenshot-basic`) |
| Alcoolémie réelle | laboratoire `elyzea_ems` (export `GetAlcohol`) |
| Menu admin | `admin_menu` (permission `lspd_admin`) |
| Dispatch | alertes et unités d'`elyzea_police` |
| K-9 | `elyzea_k9` inchangé |
| PC posés avec l'éditeur | props au rôle `police_pc` (`noirx_police_laptop_prop`) repris comme ordinateurs |

## Installation
1. `server.cfg` : `ensure elyzea_lspd` **après** `elyzea_police`, `elyzea_inventory`, `admin_menu` et `elyzea_jobphone` (déjà ajouté).
2. Les tables (`lspd_*`) se créent au démarrage (`sql/install.sql` pour une installation manuelle).
3. Staff : permission **« LSPD : système informatique »** (`lspd_admin`) dans l'éditeur de grades d'admin_menu (donnée au SuperAdmin au premier démarrage), ou ACE `add_ace group.admin elyzea.lspd.admin allow`.
4. `/lspd_admin` :
   - **Grades** › « Installer la hiérarchie officielle » (Recrue → Chef de la police, 14 grades) sur un serveur qui a encore les anciens grades. Les agents sont reclassés selon leur rang, une sauvegarde est faite avant. Un serveur neuf démarre directement avec la hiérarchie officielle (`elyzea_police/config.lua`).
   - **Ordinateurs** › « Ordinateur à ma position » devant chaque poste (accueil, bureau CID, salle de commandement…).
   - **Agents et comptes** › affecter chaque agent à sa section (PD, CID, GMU, NU, VU, SWAT, IAD, FSU), nommer les responsables.
5. Donner les objets `carnet_pv`, `crayon`, `ethylotest` aux agents de terrain (armurerie, boutique ou staff).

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
| `/lspd_debloquer` | Libère la souris en cas de souci d'interface |
| Utiliser *Insigne* / *Carte professionnelle* / *Carnet de PV* / *Éthylotest* | Depuis l'inventaire |

## Exports serveur
```lua
exports.elyzea_lspd:IsLoggedIn(src)
exports.elyzea_lspd:GetAgentContext(citizenid)
exports.elyzea_lspd:DossierLevel(citizenid, dossierId)       -- 0 à 4
exports.elyzea_lspd:AddEvidence({ type = 'Douille', place = 'Grove Street' }, { source = citizenidDuTireur })
exports.elyzea_lspd:NotifyAgent(citizenid, 'texte')
exports.elyzea_lspd:AddXp(citizenid, 'report', 'CID', 'motif')
exports.elyzea_lspd:IsBadgeValid(serial)
```

## Tests hors jeu
- `python3 tests/run_lspd_sim.py <socket MariaDB>` : vrais fichiers serveur sur une vraie base, critères du §17, puis redémarrage (108 vérifications).
- `NODE_PATH=$(npm root -g) node tests/ui_lspd.cjs` : aperçu de l'interface dans Chromium (8 vérifications, captures dans `tests/shots`).

## Limites connues
- **Non testé sur un serveur FiveM** : code serveur testé hors jeu, interface prévisualisée dans un navigateur ; animations, capture d'écran et objets à vérifier en jeu.
- Les exports ajoutés à `elyzea_police` (`SetEmployeeGrade`, `InstallGrades`, `IssueFine`) et `SystemMessage` d'`elyzea_jobphone` sont imités dans les tests, pas exécutés avec les vrais fichiers.
- Transmission de photos par le téléphone : un lien d'image (https) s'affiche en vignette ; les photos de la pellicule se partagent via l'ordinateur (notification sur le téléphone).
- Les zones GMU importées sont des emprises **indicatives** autour du point d'ancrage cité par chaque dossier, à affiner sur la carte.
