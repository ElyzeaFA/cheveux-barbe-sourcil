-- =====================================================================
--  ELYZEA TRAFIC · réglages généraux
--  Toutes les coordonnées sont à vérifier en jeu : /trafic_pos affiche ta
--  position et ta direction (à copier ici).
-- =====================================================================
Config = {}

Config.Debug = false

-- Comptes utilisés (noms du bridge : 'cash', 'bank', 'dirty')
Config.Money = {
    sale = 'dirty',          -- paiement des clients PNJ et des dealers
    property = 'bank',       -- achat d'une propriété / d'un commerce de blanchiment
    hire = 'cash',           -- recrutement d'un dealer ou d'un employé
    cashBox = 'cash',        -- caisse des salaires d'une propriété (dépôt / retrait)
    launderOut = 'bank',     -- argent blanchi
}

Config.Interact = {
    distance = 2.2,          -- distance d'interaction (vérifiée par le serveur, + 1 m de marge)
    streamRadius = 70.0,     -- les objets et PNJ apparaissent à moins de X m
    key = 38,                -- E (repli sans ox_target)
}

-- ---------------------------------------------------------------------
--  Placement libre des postes (pot, lampe, mélangeur, four, presse, étagère)
-- ---------------------------------------------------------------------
Config.Placement = {
    requireProperty = true,  -- true : on ne pose un poste QUE dans une propriété qu'on possède
    maxDistance = 8.0,       -- distance max entre le joueur et l'objet posé
    minSpacing = 0.55,       -- écart minimal entre deux postes
    maxOutsideProperty = 6,  -- si requireProperty = false : postes max hors propriété par joueur
}

-- ---------------------------------------------------------------------
--  Propriétés achetables (labos, serres). Les postes se posent dans le rayon.
--  property_type = id ci-dessous.
-- ---------------------------------------------------------------------
Config.Properties = {
    { id = 'motel_pinkcage', label = 'Chambre de motel (Vinewood)',     price = 15000,  coords = vector3(326.6, -210.6, 54.1),  heading = 160.0, radius = 10.0, maxStations = 8,  maxEmployees = 1 },
    { id = 'caravane_sandy', label = 'Caravane (Sandy Shores)',        price = 30000,  coords = vector3(1976.7, 3819.5, 33.4), heading = 120.0, radius = 14.0, maxStations = 14, maxEmployees = 2 },
    { id = 'grange_grapeseed', label = 'Grange (Grapeseed)',           price = 80000,  coords = vector3(2434.0, 4968.5, 46.8), heading = 45.0,  radius = 22.0, maxStations = 30, maxEmployees = 4 },
    { id = 'entrepot_docks', label = 'Entrepôt (port de Los Santos)',  price = 150000, coords = vector3(-125.3, -2535.4, 6.0), heading = 235.0, radius = 26.0, maxStations = 45, maxEmployees = 6 },
}
Config.PropertyResale = 0.5   -- revente : 50 % du prix (seulement sans poste posé)

-- ---------------------------------------------------------------------
--  Culture
-- ---------------------------------------------------------------------
Config.Grow = {
    tickSeconds = 60,        -- calcul de la pousse toutes les X secondes
    waterItem = 'water',     -- objet consommé pour arroser
    waterAmount = 60,        -- % d'eau ajouté par arrosage
    waterDecay = 4,          -- % d'eau perdu par tick
    fertilizerItem = 'fertilizer',
    fertilizerAmount = 100,
    fertilizerDecay = 3,
    fertilizerBoost = 1.25,  -- pousse plus vite avec de l'engrais
    lampBoost = 1.2,         -- et avec une lampe à moins de lampRadius m
    lampRadius = 3.0,
    dryPenalty = true,       -- sans eau, la plante ne pousse plus et perd en qualité
}

-- ---------------------------------------------------------------------
--  Indice de chaleur (heat) : joueur et quartiers
-- ---------------------------------------------------------------------
Config.Heat = {
    max = 100,
    decayPerMinute = 0.6,    -- baisse par minute (joueur et quartiers)
    sale = 2.0,              -- vente / livraison à un client
    delivery = 1.5,
    refusal = 1.0,           -- un client refuse, ou on refuse un client
    dealerSale = 0.4,        -- par vente d'un dealer (sur le quartier)
    lab = 0.8,               -- par fournée de labo (sur la propriété)
    safe = 15,               -- en dessous : aucune alerte police
    chancePerPoint = 0.55,   -- % de chance d'alerte par point au-dessus de « safe »
    maxChance = 60,          -- % maximum
    alertCooldown = 90,      -- secondes min entre deux alertes pour un même joueur / dealer
}

-- Quartiers : demande des dealers et prix (la chaleur de quartier monte avec les ventes)
Config.Zones = {
    { id = 'sud',       label = 'Sud de Los Santos', center = vector3(100.0, -1850.0, 25.0),  radius = 650.0, demand = 1.3, priceMult = 0.95 },
    { id = 'centre',    label = 'Centre-ville',      center = vector3(150.0, -900.0, 30.0),   radius = 550.0, demand = 1.0, priceMult = 1.10 },
    { id = 'vinewood',  label = 'Vinewood',          center = vector3(300.0, 200.0, 104.0),   radius = 700.0, demand = 0.9, priceMult = 1.30 },
    { id = 'vespucci',  label = 'Vespucci',          center = vector3(-1200.0, -1400.0, 5.0), radius = 700.0, demand = 1.1, priceMult = 1.05 },
    { id = 'sandy',     label = 'Sandy Shores',      center = vector3(1800.0, 3700.0, 34.0),  radius = 900.0, demand = 0.7, priceMult = 0.90 },
    { id = 'paleto',    label = 'Paleto Bay',        center = vector3(-200.0, 6300.0, 31.0),  radius = 650.0, demand = 0.6, priceMult = 0.90 },
}
Config.DefaultZone = { id = 'campagne', label = 'Campagne', demand = 0.5, priceMult = 0.85 }

-- ---------------------------------------------------------------------
--  Téléphone jetable
-- ---------------------------------------------------------------------
Config.Phone = {
    item = 'burner_phone',   -- objet (clic droit › Utiliser)
    command = 'burner',      -- /burner (il faut l'objet sur soi)
    key = '',                -- touche facultative (ex. 'F2'), vide = aucune
    maxMessages = 40,
}

-- ---------------------------------------------------------------------
--  Clients PNJ et commandes
-- ---------------------------------------------------------------------
Config.Clients = {
    starting = 2,            -- clients donnés au premier allumage du téléphone
    max = 25,
    orderTick = 45,          -- secondes entre deux passages de la boucle des commandes
    orderChance = 18,        -- % de base par passage (augmente avec l'addiction)
    cooldownMinutes = { 6, 18 },   -- délai min entre deux commandes d'un client (forte addiction → court)
    orderExpireMinutes = 6,  -- une commande sans réponse disparaît
    deliveryMinutes = 15,    -- délai pour livrer une commande acceptée
    maxPending = 3,          -- commandes en attente / en cours max par joueur
    budget = { 120, 650 },
    sample = { cooldown = 45, baseChance = 30 },   -- prospection : échantillon gratuit à un passant
    counterOnce = true,      -- une seule contre-proposition par commande
    firstNames = { 'Kev', 'Jordy', 'Max', 'Lina', 'Sam', 'Nico', 'Inès', 'Ryan', 'Mia', 'Yanis', 'Chloé', 'Tony', 'Sofia', 'Malik', 'Jade',
                   'Dylan', 'Nora', 'Enzo', 'Sarah', 'Lucas', 'Eva', 'Bilal', 'Léa', 'Hugo', 'Zoé', 'Théo', 'Anaïs', 'Marco', 'Kenza', 'Steve' },
    lastNames = { 'B.', 'D.', 'L.', 'M.', 'R.', 'T.', 'V.', 'K.', 'S.', 'P.', 'G.', 'C.' },
}

-- ---------------------------------------------------------------------
--  Livraisons : rendez-vous avec un PNJ ou point de dépôt (dead drop)
-- ---------------------------------------------------------------------
Config.Delivery = {
    minDistance = 120.0,     -- au moins X m du joueur au moment d'accepter
    maxDistance = 2500.0,
    dropPayDelay = 60,       -- dead drop : paiement X secondes après le dépôt
    npcModels = { 'a_m_y_stbla_02', 'a_m_y_beach_01', 'a_f_y_hipster_02', 'a_m_m_skater_01', 'a_m_y_hippy_01', 'a_f_y_tourist_01', 'g_m_y_ballasout_01' },
    spots = {
        { coords = vector3(-15.8, -1823.6, 25.9),   heading = 140.0, kind = 'npc' },
        { coords = vector3(195.0, -933.0, 30.7),    heading = 240.0, kind = 'npc' },
        { coords = vector3(-1170.0, -1570.0, 4.6),  heading = 300.0, kind = 'npc' },
        { coords = vector3(1090.0, -640.0, 57.0),   heading = 90.0,  kind = 'npc' },
        { coords = vector3(100.0, -1940.0, 20.8),   heading = 45.0,  kind = 'drop' },
        { coords = vector3(-560.0, -1800.0, 22.5),  heading = 0.0,   kind = 'drop' },
        { coords = vector3(470.0, -1490.0, 29.3),   heading = 90.0,  kind = 'npc' },
        { coords = vector3(-1310.0, -390.0, 36.6),  heading = 300.0, kind = 'npc' },
        { coords = vector3(1700.0, 3600.0, 35.4),   heading = 200.0, kind = 'drop' },
        { coords = vector3(1950.0, 3840.0, 32.2),   heading = 30.0,  kind = 'npc' },
        { coords = vector3(-150.0, 6390.0, 31.5),   heading = 45.0,  kind = 'npc' },
        { coords = vector3(-50.0, -1290.0, 29.2),   heading = 270.0, kind = 'drop' },
    },
}

-- ---------------------------------------------------------------------
--  Dealers PNJ : on les recrute à un emplacement, on leur confie du stock,
--  ils vendent tout seuls (même propriétaire déconnecté) et gardent leur commission.
-- ---------------------------------------------------------------------
Config.Dealers = {
    hireCost = 5000,
    maxPerPlayer = 3,
    commission = 0.25,       -- part gardée par le dealer
    intervalMinutes = 5,     -- boucle de ventes
    unitsPerTick = { 1, 4 },
    maxStockLines = 12,      -- lots différents dans le stock d'un dealer
    maxStockUnits = 300,
    models = { 'g_m_y_famca_01', 'g_m_y_ballaeast_01', 'g_m_y_mexgoon_02', 'a_m_y_soucent_02', 'g_m_y_salvagoon_01' },
    -- Dealers de groupe (elyzea_illegal) : un membre dont le grade a la permission ci-dessous recrute pour son groupe ;
    -- tous les membres qui ont cette permission le réapprovisionnent, récupèrent l'argent et sont prévenus.
    -- Les autres recrutent un dealer personnel. Le chef du groupe a toujours la permission.
    groups = {
        enabled = true,
        permission = 'trafic_dealers',   -- permission de grade d'elyzea_illegal (à cocher dans la tablette du groupe)
        maxPerGroup = 4,
    },
    -- Dépouiller un dealer PNJ (joueurs armés, pas ses propres dealers ni ceux de son groupe, pas la police en service)
    robbery = {
        enabled = true,
        seconds = 12,                -- durée de la menace (le propriétaire est prévenu dès le début)
        requireWeapon = true,        -- arme en main (vérifié par le serveur)
        minPolice = 0,               -- policiers en service minimum
        dealerCooldownMinutes = 30,  -- un même dealer ne peut pas être redépouillé avant
        robberCooldownMinutes = 10,  -- délai entre deux braquages pour un même joueur
        share = { 0.30, 0.60 },      -- part du stock et de l'argent prise si le dealer cède
        fleeShare = { 0.10, 0.25 },  -- part de l'argent seulement s'il s'enfuit
        -- chances (0 à 1) selon la fidélité du dealer : base + fidélité × bonus ; le reste = il cède
        flee = { base = 0.10, loyalty = 0.15 },
        resist = { base = 0.05, loyalty = 0.15 },
        heat = 12,                   -- chaleur ajoutée au braqueur
        blipSeconds = 180,           -- point sur la carte du propriétaire et de son groupe
        loyaltyLoss = 0.05,
    },
    spots = {
        { id = 'grove',      label = 'Grove Street',      coords = vector3(114.2, -1960.6, 20.9),  heading = 30.0 },
        { id = 'chamberlain',label = 'Chamberlain Hills', coords = vector3(-180.0, -1630.0, 33.6), heading = 200.0 },
        { id = 'rancho',     label = 'Rancho',            coords = vector3(370.0, -2030.0, 22.0),  heading = 320.0 },
        { id = 'vespucci',   label = 'Canaux de Vespucci',coords = vector3(-1060.0, -1050.0, 2.2), heading = 120.0 },
        { id = 'mirror',     label = 'Mirror Park',       coords = vector3(1140.0, -470.0, 66.5),  heading = 260.0 },
        { id = 'sandy',      label = 'Sandy Shores',      coords = vector3(1900.0, 3720.0, 32.8),  heading = 210.0 },
    },
}

-- ---------------------------------------------------------------------
--  Employés de labo : rattachés à une propriété, payés depuis sa caisse
-- ---------------------------------------------------------------------
Config.Employees = {
    tickMinutes = 3,
    names = { 'Pablo', 'Rico', 'Fred', 'Momo', 'Jessie', 'Walt', 'Gus', 'Skinny', 'Badger', 'Tuco', 'Lily', 'Rosa' },
    types = {
        botaniste = { label = 'Botaniste', icon = '🌿', hireCost = 2500, salary = 120, perTick = 6,
                      desc = 'Arrose, met l\'engrais, récolte et replante les pots de la propriété (eau, engrais, graines pris dans les étagères ; récolte rangée dans une étagère).' },
        chimiste  = { label = 'Chimiste', icon = '⚗️', hireCost = 4000, salary = 200, perTick = 1, skill = 55,
                      desc = 'Lance les fours et les presses avec les produits des étagères et range le résultat dans une étagère.' },
        manutention = { label = 'Manutentionnaire', icon = '📦', hireCost = 2000, salary = 90, perTick = 10,
                      desc = 'Passe les produits bruts des étagères au mélangeur selon la recette automatique réglée sur le mélangeur, et range le résultat.' },
    },
}

-- ---------------------------------------------------------------------
--  Blanchiment : commerces achetables
-- ---------------------------------------------------------------------
Config.Laundering = {
    businesses = {
        { id = 'laverie_mirror',  type = 'laverie',   label = 'Laverie de Mirror Park',  coords = vector3(1136.0, -989.5, 46.1),  price = 120000, dailyLimit = 30000,  minutes = 40, fee = 0.12 },
        { id = 'garage_rockford', type = 'garage',    label = 'Garage de Rockford',      coords = vector3(-1428.0, -451.0, 35.9), price = 200000, dailyLimit = 60000,  minutes = 60, fee = 0.10 },
        { id = 'fastfood_vespucci', type = 'fastfood', label = 'Fast-food de Vespucci',   coords = vector3(-1195.8, -891.3, 13.9), price = 300000, dailyLimit = 100000, minutes = 90, fee = 0.08 },
    },
    minDeposit = 500,
}

-- ---------------------------------------------------------------------
--  Fournisseurs (boutique de l'inventaire) : graines, ingrédients, matériel
-- ---------------------------------------------------------------------
Config.Suppliers = {
    { id = 'trafic_jardin', label = 'Jardinerie (graines et matériel)', coords = vector3(-1170.6, -1148.5, 5.7), heading = 200.0, model = 'a_m_m_farmer_01',
      items = { { 'weed_seed', 40 }, { 'coca_seed', 90 }, { 'plant_pot', 150 }, { 'grow_lamp', 600 }, { 'fertilizer', 45 }, { 'water', 5 },
                { 'trafic_shelf', 400 }, { 'burner_phone', 250 } } },
    { id = 'trafic_quinc', label = 'Quincaillerie (labo et ingrédients)', coords = vector3(45.6, -1749.3, 29.6), heading = 50.0, model = 's_m_m_autoshop_01',
      items = { { 'trafic_mixer', 1500 }, { 'trafic_oven', 4500 }, { 'trafic_press', 3500 }, { 'meth_chemicals', 120 }, { 'trafic_acid', 90 },
                { 'gasoline', 35 }, { 'energy_drink', 12 }, { 'cola', 6 }, { 'painkiller', 25 }, { 'donut', 8 }, { 'iodine', 30 },
                { 'mouthwash', 15 }, { 'battery', 20 } } },
}

-- Police
Config.Police = {
    canDismantle = true,     -- un policier en service peut démanteler un poste / arrêter un dealer
    alertKind = 'suspect',   -- type d'alerte elyzea_police
}
