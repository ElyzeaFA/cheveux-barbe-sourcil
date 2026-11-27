-- =====================================================================
--  LSPD ELYZEA - Système informatique, administratif et opérationnel
--  Configuration de DÉPART. Presque tout se règle ensuite en jeu :
--  /lspd_admin (staff) › grades, sections, permissions, ordinateurs, contenus.
--  Les valeurs ci-dessous ne servent qu'au premier démarrage (tables vides)
--  ou comme valeurs par défaut quand un réglage n'a jamais été modifié.
-- =====================================================================
LspdConfig = {}

-- Agences concernées (métiers elyzea_core gérés par elyzea_police). Le LSPD = 'police'.
LspdConfig.Jobs = { 'police' }

-- Identifiant informatique : préfixe + numéro à 4 chiffres (ex. LSPD-0472)
LspdConfig.Login = { prefix = 'LSPD-', digits = 4 }

-- Sécurité des comptes
LspdConfig.Security = {
    codeLength = 6,            -- longueur du code temporaire généré (chiffres)
    codeMin = 4, codeMax = 12, -- code choisi par l'agent (lettres et chiffres)
    maxAttempts = 5,           -- tentatives avant blocage
    lockMinutes = 5,           -- durée du blocage
    idleLockMinutes = 5,       -- écran verrouillé après N minutes sans action
    idleLogoutMinutes = 20,    -- déconnexion automatique après N minutes sans action
    rate = 15,                 -- requêtes / seconde maximum par joueur
}

-- Staff : permission admin_menu (onglet grades d'admin_menu) ou ACE
LspdConfig.Admin = { perm = 'lspd_admin', ace = 'elyzea.lspd.admin', command = 'lspd_admin' }

-- Ordinateurs : rayon par défaut, touche, et prise en compte des PC posés avec
-- l'éditeur d'admin_menu (props au rôle « police_pc », « PC Police » dans l'éditeur)
LspdConfig.Computers = { defaultRadius = 1.6, useEditorProps = true, key = 38 --[[E]] }

-- ---------------------------------------------------------------------
-- Hiérarchie officielle (cahier des charges §4). « tier » = rôle officiel qui
-- donne les capacités par défaut. Les grades réels sont ceux d'elyzea_police
-- (police_grades) : chaque grade est rattaché à un tier par son nom, sinon par
-- son rang. Bouton « Installer la hiérarchie officielle » dans /lspd_admin.
-- ---------------------------------------------------------------------
LspdConfig.Tiers = {
    { key = 'recrue',       name = 'Recrue',                     level = 1 },
    { key = 'stagiaire',    name = 'Officier stagiaire',         level = 2 },
    { key = 'officier1',    name = 'Officier I',                 level = 3 },
    { key = 'officier2',    name = 'Officier II',                level = 4 },
    { key = 'officier3',    name = 'Officier III',               level = 5 },
    { key = 'officier_sup', name = 'Officier supérieur',         level = 6 },
    { key = 'sergent',      name = 'Sergent',                    level = 7 },
    { key = 'sergent_chef', name = 'Sergent-chef',               level = 8 },
    { key = 'lieutenant',   name = 'Lieutenant',                 level = 9 },
    { key = 'capitaine',    name = 'Capitaine',                  level = 10 },
    { key = 'commandant',   name = 'Commandant',                 level = 11 },
    { key = 'dir_adjoint',  name = 'Directeur adjoint de la police', level = 12 },
    { key = 'chef_adjoint', name = 'Chef adjoint de la police',  level = 13 },
    { key = 'chef',         name = 'Chef de la police',          level = 14 },
}

-- Capacités de grade (cases cochables par grade dans /lspd_admin › Grades)
LspdConfig.Caps = {
    { key = 'complete',     label = 'Compléter les dossiers existants (ajout d\'informations)' },
    { key = 'create',       label = 'Créer des dossiers dans son périmètre' },
    { key = 'ts_create',    label = 'Créer des dossiers Top Secret' },
    { key = 'secret_all',   label = 'Consulter tous les dossiers Secret' },
    { key = 'ts_all',       label = 'Consulter tous les dossiers Top Secret' },
    { key = 'global',       label = 'Direction : accès à toutes les sections et tous les dossiers' },
    { key = 'staff_view',   label = 'Consulter les fiches des agents (sa section ; toutes avec « Direction »)' },
    { key = 'promote',      label = 'Promouvoir (grades inférieurs au sien)' },
    { key = 'demote',       label = 'Rétrograder (grades inférieurs au sien)' },
    { key = 'assign',       label = 'Modifier l\'affectation et la fonction d\'un agent' },
    { key = 'suspend',      label = 'Suspendre / réactiver l\'accès informatique d\'un agent' },
    { key = 'reset_code',   label = 'Réinitialiser le code personnel d\'un agent' },
    { key = 'badge',        label = 'Générer la carte professionnelle et l\'insigne' },
    { key = 'grants',       label = 'Attribuer des autorisations individuelles' },
    { key = 'audit',        label = 'Consulter les journaux d\'accès sensibles' },
    { key = 'sections_assign', label = 'Attribuer des sections (grades de section) aux agents de grade inférieur' },
}

local OFF = { 'complete', 'create' }
local function With(base, extra) local t = {} for _, k in ipairs(base) do t[#t + 1] = k end for _, k in ipairs(extra) do t[#t + 1] = k end return t end
local SGT = With(OFF, { 'staff_view' })
local LT = With(SGT, { 'ts_create', 'badge' })
local CPT = With(LT, { 'promote', 'demote', 'assign', 'suspend', 'reset_code' })
local CMD = With(CPT, { 'secret_all', 'ts_all', 'grants', 'audit' })
local DIR = With(CMD, { 'global' })
LspdConfig.TierCaps = {
    recrue = {}, stagiaire = { 'complete' },
    officier1 = OFF, officier2 = OFF, officier3 = OFF, officier_sup = OFF,
    sergent = SGT, sergent_chef = SGT, lieutenant = LT, capitaine = CPT, commandant = CMD,
    dir_adjoint = DIR, chef_adjoint = DIR, chef = DIR,
}

-- ---------------------------------------------------------------------
-- Sections (§9) : couleur, description, outils communs par défaut
-- tools : niveau maximum (0 aucun, 1 consultation, 2 modification, 3 gestion)
-- des outils communs pour les membres de la section (plafonné par le grade).
-- ---------------------------------------------------------------------
local ALL = { citizens = 3, vehicles = 3, evidence = 3, reports = 3, dispatch = 2, training = 1 }
local function Tools(over) local t = {} for k, v in pairs(ALL) do t[k] = v end for k, v in pairs(over or {}) do t[k] = v end return t end
LspdConfig.Sections = {
    { key = 'PD',   label = 'Patrouille et intervention', color = '#3b82f6', icon = '🚓', tools = Tools({ dispatch = 3 }),
      description = 'Patrouilles, interventions quotidiennes, contrôles routiers, arrestations, procès-verbaux, contrôles d\'alcoolémie.' },
    { key = 'CID',  label = 'Division des enquêtes criminelles', color = '#a78bfa', icon = '🕵️', tools = Tools(),
      description = 'Enquêtes criminelles, dossiers judiciaires, suspects, victimes, témoins, chronologies.' },
    { key = 'GMU',  label = 'Unité de lutte contre les gangs', color = '#ef4444', icon = '🗺️', tools = Tools(),
      description = 'Surveillance des organisations criminelles, réseaux, membres, territoires, alliances et conflits.' },
    { key = 'NU',   label = 'Unité des stupéfiants', color = '#22c55e', icon = '🧪', tools = Tools(),
      description = 'Trafic de stupéfiants, saisies, identification des substances, réseaux de distribution.' },
    { key = 'VU',   label = 'Unité des mœurs', color = '#ec4899', icon = '🎭', tools = Tools(),
      description = 'Établissements, proxénétisme, traite des êtres humains, travail sous couverture, témoignages.' },
    { key = 'SWAT', label = 'Unité d\'intervention spécialisée', color = '#f59e0b', icon = '🛡️', tools = Tools({ dispatch = 3 }),
      description = 'Interventions à haut risque, prises d\'otages, sauvetages, opérations tactiques.' },
    { key = 'IAD',  label = 'Affaires internes', color = '#94a3b8', icon = '⚖️', tools = Tools({ evidence = 2 }),
      description = 'Contrôle interne, enquêtes administratives, dossiers disciplinaires, auditions.' },
    { key = 'FSU',  label = 'Police scientifique', color = '#06b6d4', icon = '🔬', tools = Tools(),
      description = 'Gestion des preuves, analyses scientifiques, scellés, chaîne de conservation, expertises.' },
}

-- Outils communs (rubriques) : libellés
LspdConfig.Tools = {
    { key = 'citizens', label = 'Base citoyenne' },
    { key = 'vehicles', label = 'Base véhicules' },
    { key = 'evidence', label = 'Gestion des preuves' },
    { key = 'reports',  label = 'Rapports' },
    { key = 'dispatch', label = 'Dispatch' },
    { key = 'training', label = 'Formation et certifications' },
}

-- Catégories de dossiers par section (modifiables : /lspd_admin › Contenus)
LspdConfig.Categories = {
    PD = { 'Intervention', 'Contrôle routier', 'Arrestation', 'Plainte' },
    CID = { 'Homicide', 'Agression', 'Vol', 'Enlèvement', 'Fraude', 'Autre' },
    GMU = { 'Organisation', 'Réseau', 'Règlement de comptes', 'Surveillance' },
    NU = { 'Trafic', 'Saisie', 'Réseau de distribution', 'Fournisseur' },
    VU = { 'Établissement', 'Proxénétisme', 'Traite', 'Sous couverture' },
    SWAT = { 'Opération', 'Prise d\'otages', 'Sauvetage' },
    IAD = { 'Enquête administrative', 'Plainte contre agent', 'Contrôle des procédures', 'Discipline' },
    FSU = { 'Expertise', 'Analyse', 'Scène de crime' },
}

LspdConfig.Classifications = {
    { key = 'confidentiel', label = 'Confidentiel', color = '#3b82f6' },
    { key = 'secret',       label = 'Secret',       color = '#f59e0b' },
    { key = 'top_secret',   label = 'Top Secret',   color = '#ef4444' },
}

-- Rôles des personnes dans un dossier, types d'entrées
LspdConfig.PersonRoles = { suspect = 'Suspect', victime = 'Victime', temoin = 'Témoin', informateur = 'Informateur', autre = 'Autre' }
LspdConfig.EntryKinds = { note = 'Note', note_conf = 'Note confidentielle', temoignage = 'Témoignage', audition = 'Audition',
    evenement = 'Événement', analyse = 'Analyse', saisie = 'Saisie', sanction = 'Sanction', decision = 'Décision' }

LspdConfig.ReportKinds = {
    intervention = 'Rapport d\'intervention', enquete = 'Rapport d\'enquête', arrestation = 'Rapport d\'arrestation',
    scientifique = 'Rapport scientifique', interne = 'Rapport interne', debriefing = 'Débriefing',
}

-- Preuves : étapes de la chaîne de conservation (§11), dans l'ordre
LspdConfig.EvidenceSteps = {
    { key = 'decouverte',  label = 'Découverte' },
    { key = 'photo',       label = 'Photographie' },
    { key = 'enregistrement', label = 'Enregistrement' },
    { key = 'collecte',    label = 'Collecte' },
    { key = 'scelle',      label = 'Mise sous scellé' },
    { key = 'transfert',   label = 'Transfert' },
    { key = 'analyse',     label = 'Analyse' },
    { key = 'resultat',    label = 'Résultat' },
    { key = 'consultation', label = 'Consultation' },
    { key = 'archive',     label = 'Archivage' },
}
LspdConfig.EvidenceTypes = { 'Arme', 'Douille', 'Empreinte', 'ADN', 'Sang', 'Fibre', 'Stupéfiant', 'Document', 'Téléphone', 'Photo / vidéo', 'Objet', 'Autre' }
LspdConfig.SealPrefix = 'SC-'

-- Analyses scientifiques (FSU / NU) : mini-jeu associé
LspdConfig.Analyses = {
    { key = 'empreinte_rec', label = 'Reconstitution d\'empreinte', game = 'puzzle' },
    { key = 'empreinte_cmp', label = 'Comparaison d\'empreintes',  game = 'match' },
    { key = 'adn',           label = 'Analyse ADN',                game = 'sequence' },
    { key = 'echantillon',   label = 'Comparaison d\'échantillons', game = 'match' },
    { key = 'sang',          label = 'Analyse sanguine',           game = 'sequence' },
    { key = 'fibre',         label = 'Comparaison de fibres',      game = 'match' },
    { key = 'balistique',    label = 'Balistique',                 game = 'match' },
    { key = 'substance',     label = 'Identification de substance (tests chimiques)', game = 'reagent' },
}

-- Substances (NU) : réactions colorées des réactifs (jeu de rôle, simulé)
LspdConfig.Reagents = { 'Marquis', 'Mecke', 'Simon', 'Scott', 'Ehrlich' }
LspdConfig.Substances = {
    { key = 'cocaine',   label = 'Cocaïne',       colors = { '#cbd5e1', '#cbd5e1', '#cbd5e1', '#2563eb', '#cbd5e1' } },
    { key = 'heroine',   label = 'Héroïne',       colors = { '#7e22ce', '#15803d', '#cbd5e1', '#cbd5e1', '#cbd5e1' } },
    { key = 'mdma',      label = 'MDMA',          colors = { '#111827', '#1e3a8a', '#1d4ed8', '#cbd5e1', '#cbd5e1' } },
    { key = 'meth',      label = 'Méthamphétamine', colors = { '#ea580c', '#cbd5e1', '#1e40af', '#cbd5e1', '#cbd5e1' } },
    { key = 'lsd',       label = 'LSD',           colors = { '#cbd5e1', '#cbd5e1', '#cbd5e1', '#cbd5e1', '#7c3aed' } },
    { key = 'cannabis',  label = 'Cannabis',      colors = { '#cbd5e1', '#cbd5e1', '#cbd5e1', '#cbd5e1', '#cbd5e1' } },
}
-- Objets d'inventaire reconnus comme substances (saisie → échantillon)
LspdConfig.SubstanceItems = { cokebaggy = 'cocaine', coke_brick = 'cocaine', heroin = 'heroine', meth = 'meth', xtcbaggy = 'mdma',
    weed_brick = 'cannabis', joint = 'cannabis', weed = 'cannabis', lsd = 'lsd' }

-- Mini-jeux (paramètres modifiables dans /lspd_admin › Contenus)
LspdConfig.Minigames = {
    chrono = { maxSeconds = 180, minEvents = 3, xp = 30 },
    alcotest = { holdMs = 4000, tolerance = 0.12, xp = 5 },
    analysis = { seconds = 90, xp = 25 },
    tactical = { xp = 20 },
}

-- Alcootest : seuils (g/L de sang ; affichage en mg/L d'air expiré = g/L / 2)
LspdConfig.Alcohol = { legal = 0.5, offence = 0.8 }

-- Expérience (§12) : points par action, seuils de niveau. N'accorde JAMAIS de grade.
LspdConfig.XP = {
    actions = { report = 10, case_create = 15, case_close = 40, evidence = 8, analysis = 25, pv = 5, alcotest = 5, minigame = 15, training = 50, operation = 30 },
    levels = { 0, 100, 250, 500, 900, 1400, 2000, 3000 },
    -- Éligibilité à une promotion (indicative) : XP générale et ancienneté minimum (jours) par tier visé
    eligibility = { stagiaire = { xp = 50, days = 2 }, officier1 = { xp = 150, days = 7 }, officier2 = { xp = 400, days = 14 }, officier3 = { xp = 800, days = 30 },
        officier_sup = { xp = 1300, days = 45 }, sergent = { xp = 1800, days = 60 } },
}

-- Formations (catalogue de départ)
LspdConfig.Trainings = {
    { key = 'initiale', label = 'Formation initiale', mandatory = true, validityDays = 0 },
    { key = 'conduite', label = 'Conduite d\'intervention', mandatory = false, validityDays = 180 },
    { key = 'tir',      label = 'Qualification au tir', mandatory = true, validityDays = 90 },
    { key = 'procedure', label = 'Procédure pénale', mandatory = true, validityDays = 0 },
    { key = 'swat',     label = 'Certification SWAT', mandatory = false, validityDays = 180 },
    { key = 'fsu',      label = 'Habilitation police scientifique', mandatory = false, validityDays = 365 },
    { key = 'k9',       label = 'Maître-chien (K-9)', mandatory = false, validityDays = 365 },
}

-- Registres par section (formulaires modifiables, champs ajoutables)
-- type : text | textarea | number | select (options) | date
LspdConfig.Registries = {
    { key = 'etablissements', section = 'VU', label = 'Registre des établissements', fields = {
        { key = 'nom', label = 'Nom', type = 'text', required = true }, { key = 'adresse', label = 'Adresse', type = 'text' },
        { key = 'type', label = 'Type', type = 'select', options = { 'Club', 'Bar', 'Salon', 'Hôtel', 'Autre' } },
        { key = 'gerant', label = 'Gérant', type = 'text' }, { key = 'risque', label = 'Niveau de surveillance', type = 'select', options = { 'Faible', 'Moyen', 'Élevé' } },
        { key = 'notes', label = 'Observations', type = 'textarea' } } },
    { key = 'saisies', section = 'NU', label = 'Registre des saisies', fields = {
        { key = 'substance', label = 'Substance', type = 'text', required = true }, { key = 'quantite', label = 'Quantité', type = 'text' },
        { key = 'lieu', label = 'Lieu', type = 'text' }, { key = 'suspects', label = 'Suspects associés', type = 'text' },
        { key = 'scelle', label = 'N° de scellé', type = 'text' }, { key = 'notes', label = 'Observations', type = 'textarea' } } },
    { key = 'inventaire', section = 'SWAT', label = 'Inventaire tactique', fields = {
        { key = 'materiel', label = 'Matériel', type = 'text', required = true }, { key = 'quantite', label = 'Quantité', type = 'number' },
        { key = 'etat', label = 'État', type = 'select', options = { 'Opérationnel', 'En réparation', 'Hors service' } },
        { key = 'notes', label = 'Notes', type = 'textarea' } } },
    { key = 'sanctions', section = 'IAD', label = 'Registre des sanctions', fields = {
        { key = 'agent', label = 'Agent (matricule)', type = 'text', required = true },
        { key = 'sanction', label = 'Sanction', type = 'select', options = { 'Avertissement', 'Blâme', 'Mise à pied', 'Rétrogradation', 'Révocation' } },
        { key = 'motif', label = 'Motif', type = 'textarea' }, { key = 'date', label = 'Date', type = 'date' } } },
}

-- Opérations (SWAT, VU sous couverture, toute section)
LspdConfig.OperationKinds = { 'Intervention à haut risque', 'Prise d\'otages', 'Sauvetage', 'Opération tactique', 'Sous couverture', 'Surveillance', 'Appui' }

-- Exercices tactiques (SWAT) : scénarios de décision (modifiables)
LspdConfig.TacticalScenarios = {
    { q = 'Un suspect armé se retranche dans un appartement avec un otage. Première action ?',
      a = { 'Entrée immédiate en force', 'Périmètre, négociation, préparation de l\'assaut', 'Attendre sans bouclage' }, good = 2 },
    { q = 'Une porte est piégée. L\'équipe doit entrer.', a = { 'Brèche par une autre ouverture', 'Ouvrir à la main', 'Tirer dans la serrure' }, good = 1 },
    { q = 'Un tireur est repéré sur un toit pendant l\'évacuation.', a = { 'Continuer l\'évacuation à découvert', 'Mettre à couvert, informer, tireur de précision', 'Riposter au jugé' }, good = 2 },
    { q = 'Un otage court vers l\'équipe pendant l\'assaut.', a = { 'Le maîtriser et le contrôler avant extraction', 'Le laisser passer sans contrôle', 'Ouvrir le feu' }, good = 1 },
}

-- Objets d'inventaire (déclarés dans elyzea_inventory/shared/items.lua)
LspdConfig.Items = {
    badge = 'lspd_badge', card = 'lspd_card',
    carnet = 'carnet_pv', crayon = 'crayon', alcotest = 'ethylotest',
}
LspdConfig.ShowDistance = 3.0
LspdConfig.AutoReplaceBadges = true   -- grade / section changé : anciens objets retirés de l'inventaire et nouveaux donnés (si en ligne)

-- Photos (pellicule) : capture d'écran via screencapture / screenshot-basic
LspdConfig.Photos = { command = 'lspd_photo', maxPerAgent = 60, quality = 0.7, width = 960 }

-- Carte de Los Santos (image satellite d'elyzea_police, mêmes bornes que LspdConfig.MapImage)
LspdConfig.Map = { image = 'https://cfx-nui-elyzea_police/html/img/map.jpg', minX = -5661.2, maxX = 6694.0, minY = -4058.5, maxY = 8429.3 }

-- Messages automatiques (téléphone de service). %s remplacés dans l'ordre indiqué.
LspdConfig.Messages = {
    sender = 'Administration LSPD',
    welcome = 'Nouveau compte informatique\nBienvenue au sein du Los Santos Police Department.\nVotre compte informatique a été créé.\nIdentifiant : %s\nCode personnel : %s\nConservez ces informations confidentielles. Vous pouvez accéder à votre session depuis n\'importe quel ordinateur du LSPD. Changez votre code à la première connexion.',
    reset = 'Votre code personnel a été réinitialisé par %s.\nIdentifiant : %s\nNouveau code : %s\nChangez-le à la prochaine connexion.',
    grade = 'Modification du personnel : votre grade passe de %s à %s (%s). Motif : %s',
    section = 'Modification du personnel : nouvelle affectation %s, fonction : %s.',
    share = 'Dossier partagé : %s vous donne accès au dossier %s « %s » (%s).',
    assign = 'Dispatch : vous êtes affecté(e) à l\'intervention « %s » par %s.',
    suspend = 'Votre accès informatique LSPD est %s.',
}

-- ---------------------------------------------------------------------
-- Grades de section : chaque section a ses propres grades, attribuables aux agents
-- (en plus de leur grade de police). Un agent peut avoir un grade dans plusieurs sections.
-- Avoir un grade de section donne accès à cette section :
--   access 1 = consultation · 2 = compléter / modifier · 3 = créer et gérer ses dossiers
--   head = responsable de la section (gestion complète, attribue les grades de sa section
--   inférieurs au sien). Créés au premier démarrage, modifiables dans /lspd_admin › Sections.
-- ---------------------------------------------------------------------
LspdConfig.SectionGrades = {
    PD   = { { 'Patrouilleur', 2 }, { 'Chef de patrouille', 3 }, { 'Superviseur de patrouille', 3, true } },
    CID  = { { 'Inspecteur stagiaire', 2 }, { 'Inspecteur', 3 }, { 'Inspecteur principal', 3 }, { 'Chef du CID', 3, true } },
    GMU  = { { 'Analyste', 2 }, { 'Enquêteur GMU', 3 }, { 'Chef du GMU', 3, true } },
    NU   = { { 'Enquêteur stupéfiants', 3 }, { 'Enquêteur principal', 3 }, { 'Chef des stupéfiants', 3, true } },
    VU   = { { 'Enquêteur des mœurs', 3 }, { 'Agent sous couverture', 3 }, { 'Chef des mœurs', 3, true } },
    SWAT = { { 'Opérateur', 2 }, { 'Chef d\'équipe', 3 }, { 'Commandant SWAT', 3, true } },
    IAD  = { { 'Enquêteur IAD', 3 }, { 'Enquêteur principal IAD', 3 }, { 'Chef des affaires internes', 3, true } },
    FSU  = { { 'Technicien de scène de crime', 2 }, { 'Expert scientifique', 3 }, { 'Chef de la police scientifique', 3, true } },
    _default = { { 'Membre', 2 }, { 'Membre confirmé', 3 }, { 'Responsable', 3, true } },
}
