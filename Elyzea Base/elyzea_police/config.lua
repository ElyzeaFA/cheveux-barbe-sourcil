-- =====================================================================
--  ELYZEA POLICE - configuration
--  Les grades et leurs permissions se gèrent ensuite en jeu : tablette › Direction.
--  Les grades ci-dessous ne servent qu'au tout premier démarrage (table vide).
-- =====================================================================
Config = {}

Config.Job = { name = 'police', label = 'LSPD', type = 'leo' }
-- Agences (elyzea_agences) : plusieurs agences de ce métier, chacune son métier elyzea_core,
-- ses grades, son compte, son téléphone et sa zone d'alerte. Config.Job ci-dessus = première agence.
Config.AgencyKind = 'police'

Config.Keys = {
    menu = 'F6',      -- menu rapide (service, alerte agent, tablette)
    alt  = 'LMENU',   -- ALT maintenu : curseur, clic sur une personne / un véhicule
    acceptAlert = 'G', declineAlert = 'I',
}

Config.Distances = {
    interact = 3.0,   -- menotter, escorter, amende
    vehicle  = 6.0,   -- véhicule pour y placer / en sortir quelqu'un
    alt      = 4.0,   -- portée du curseur ALT sur une personne
}

-- Matricule donné au recrutement (numéro suivant le plus grand déjà donné)
Config.Matricule = { prefix = 'LSPD-', digits = 3 }

-- Recrutement : joueur le plus proche, demande à accepter
Config.Recruit = { distance = 5.0, timeout = 30, cooldown = 8 }

-- ---------------------------------------------------------------------
-- Amendes : prélevées sur la banque, puis le liquide ; sinon l'amende reste due (/amendes)
-- ---------------------------------------------------------------------
-- Agences (plusieurs polices) : casier (amendes vues par les agents), avis de recherche et rapports
-- sont SÉPARÉS par agence (false). true = partagés entre toutes les polices (fichier commun).
Config.SharedRecords = false

Config.Fines = {
    maxAmount = 100000,
    toSociety = true,          -- l'argent va sur le compte de la société « police »
    offenses = {
        { id = 'speed',     label = 'Excès de vitesse',            amount = 250 },
        { id = 'redlight',  label = 'Feu rouge grillé',            amount = 150 },
        { id = 'reckless',  label = 'Conduite dangereuse',         amount = 750 },
        { id = 'nolicense', label = 'Conduite sans permis',        amount = 1000 },
        { id = 'parking',   label = 'Stationnement gênant',        amount = 100 },
        { id = 'insult',    label = 'Outrage à agent',             amount = 500 },
        { id = 'refusal',   label = 'Refus d\'obtempérer',         amount = 1500 },
        { id = 'assault',   label = 'Agression',                   amount = 1500 },
        { id = 'theft',     label = 'Vol',                         amount = 1000 },
        { id = 'carjack',   label = 'Vol de véhicule',             amount = 2500 },
        { id = 'weapon',    label = 'Port d\'arme illégal',        amount = 3000 },
        { id = 'drugs',     label = 'Possession de stupéfiants',   amount = 2000 },
        { id = 'other',     label = 'Autre infraction',            amount = 0 },
    },
}

-- ---------------------------------------------------------------------
-- Alertes agent (F6 › Alerte agent) : GPS automatique chez tous les agents en service
-- ---------------------------------------------------------------------
Config.AgentAlerts = {
    cooldown = 15,              -- secondes entre deux alertes d'un même agent
    levels = {
        low    = { label = 'Faible',  color = '#22c55e', blipColor = 2,  text = 'Renfort ou assistance non urgente demandé' },
        medium = { label = 'Moyenne', color = '#f59e0b', blipColor = 47, text = 'Renfort nécessaire rapidement' },
        high   = { label = 'Urgente', color = '#ef4444', blipColor = 1,  text = 'Intervention immédiate nécessaire' },
    },
    -- Si l'auteur quitte le serveur : 'close' (clôture immédiate) ou 'keep' (reste active, clôturée après keepMinutes)
    onAuthorLeave = 'keep',
    keepMinutes = 10,
    maxMinutes = 120,           -- clôture automatique d'une alerte oubliée
}

-- ---------------------------------------------------------------------
-- Alertes générales (valider / décliner)
-- ---------------------------------------------------------------------
Config.Alerts = {
    lifetime = 600,             -- secondes avant qu'une alerte non prise en charge disparaisse
    mergeRadius = 60.0,         -- même type, même endroit, moins d'une minute : on regroupe
    types = {
        shots    = { label = 'Coups de feu',         sprite = 110, color = 1,  auto = true,  chance = 70, cooldown = 30 },
        assault  = { label = 'Agression',            sprite = 280, color = 1,  auto = false },
        carjack  = { label = 'Vol de véhicule',      sprite = 229, color = 17, auto = true,  chance = 60, cooldown = 60 },
        robbery  = { label = 'Braquage',             sprite = 156, color = 1,  auto = false },
        distress = { label = 'Appel de détresse',    sprite = 280, color = 3,  auto = false },
        other    = { label = 'Signalement',          sprite = 280, color = 5,  auto = false },
        -- Vente de drogue (elyzea_illegal) : position approximative, zone de recherche de « radius » mètres
        suspect  = { label = 'Activité suspecte',    sprite = 51,  color = 47, auto = false, radius = 150 },
    },
    -- Commande pour appeler la police (tout le monde) : /police <message>
    callCommand = 'police',
    callCooldown = 60,
}

-- Statuts opérationnels (F6 › Statut, visibles sur la tablette et la carte)
Config.Statuses = {
    { id = 'available', label = 'Disponible',       color = '#22c55e' },
    { id = 'patrol',    label = 'En patrouille',    color = '#3b82f6' },
    { id = 'busy',      label = 'En intervention',  color = '#f59e0b' },
    { id = 'pause',     label = 'Indisponible',     color = '#94a3b8' },
}

-- Rapports
Config.Reports = {
    types = { 'Interpellation', 'Contrôle routier', 'Intervention', 'Plainte', 'Enquête', 'Incident', 'Autre' },
    maxAttachments = 6,
}

-- Carte de la tablette : positions envoyées toutes les N ms (seulement tablette ouverte sur la carte)
Config.MapRefresh = 3000
-- Fourrière (ALT police sur un véhicule vide) : durée à genoux avant l'enlèvement
Config.Impound = { duration = 8000 }

-- Carte satellite de la tablette (html/img/map.jpg) : coordonnées du jeu aux bords de l'image.
-- Calibrée pour l'image fournie ; supprime l'image pour revenir à la carte tactique dessinée.
Config.MapImage = { file = 'img/map.jpg', minX = -5661.2, maxX = 6694.0, minY = -4058.5, maxY = 8429.3 }

-- Grades du premier démarrage (level : hiérarchie, plus grand = plus haut) :
-- hiérarchie officielle du LSPD Elyzea (cahier des charges §4). Les droits du système
-- informatique (dossiers, Top Secret, personnel) se règlent dans le LSPD (/lspd_admin, réglages : lspd/config.lua).
-- Serveur déjà installé avec d'autres grades : /lspd_admin › Grades › « Installer la hiérarchie officielle ».
-- salary : $ par heure de service, versés par la direction (tablette › Finance), modifiable en jeu
local BASE = { 'duty', 'alt', 'cuff', 'escort', 'vehicle', 'veh_inspect', 'alerts_receive', 'alert_agent', 'tablet', 'search', 'wanted_view', 'reports_view' }
local function P_(extra) local t = {} for _, k in ipairs(BASE) do t[#t + 1] = k end for _, k in ipairs(extra or {}) do t[#t + 1] = k end return t end
local OFF = { 'fine', 'impound', 'veh_cachettes', 'reports_write', 'map', 'agents_view' }
local function J(a, b) local t = {} for _, k in ipairs(a) do t[#t + 1] = k end for _, k in ipairs(b) do t[#t + 1] = k end return t end
local SGT = J(OFF, { 'k9', 'alert_close', 'wanted_manage', 'reports_manage' })
local LT = J(SGT, { 'direction', 'recruit', 'employees_view', 'history_view' })
local CPT = J(LT, { 'promote', 'demote' })
local CMD = J(CPT, { 'fire', 'employees_edit', 'grades_manage', 'finance' })
Config.DefaultGrades = {
    { name = 'Recrue',                         level = 1,  salary = 300, default = true, perms = P_() },
    { name = 'Officier stagiaire',             level = 2,  salary = 380, perms = P_({ 'reports_write', 'map' }) },
    { name = 'Officier I',                     level = 3,  salary = 450, perms = P_(OFF) },
    { name = 'Officier II',                    level = 4,  salary = 500, perms = P_(OFF) },
    { name = 'Officier III',                   level = 5,  salary = 550, perms = P_(OFF) },
    { name = 'Officier supérieur',             level = 6,  salary = 600, perms = P_(J(OFF, { 'k9' })) },
    { name = 'Sergent',                        level = 7,  salary = 680, perms = P_(SGT) },
    { name = 'Sergent-chef',                   level = 8,  salary = 750, perms = P_(SGT) },
    { name = 'Lieutenant',                     level = 9,  salary = 850, perms = P_(LT) },
    { name = 'Capitaine',                      level = 10, salary = 1000, perms = P_(CPT) },
    { name = 'Commandant',                     level = 11, salary = 1200, perms = P_(CMD) },
    { name = 'Directeur adjoint de la police', level = 12, salary = 1350, perms = P_(J(CMD, { 'perms_manage' })) },
    { name = 'Chef adjoint de la police',      level = 13, salary = 1450, perms = 'all' },
    { name = 'Chef de la police',              level = 14, salary = 1600, perms = 'all' },
}
