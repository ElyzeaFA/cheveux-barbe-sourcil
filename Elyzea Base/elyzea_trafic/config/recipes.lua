-- =====================================================================
--  ELYZEA TRAFIC · produits, qualité, effets, ingrédients du mélangeur,
--  recettes des labos (four, presse) et graines.
--  Tout est recalculé par le serveur : le client ne sert qu'à l'aperçu.
-- =====================================================================
Recipes = {}

-- Produits : objet brut (sortie de récolte / labo) → objet fini (sortie du mélangeur, avec métadonnées)
Recipes.Products = {
    weed = { label = 'Weed',     raw = 'weed_raw', item = 'weed_product', basePrice = 35, color = { 80, 255, 120 },  substance = 'thc' },
    meth = { label = 'Méth',     raw = 'meth_raw', item = 'meth_product', basePrice = 70, color = { 120, 200, 255 }, substance = 'amphetamines' },
    coke = { label = 'Cocaïne',  raw = 'coke_raw', item = 'coke_product', basePrice = 95, color = { 255, 255, 255 }, substance = 'cocaine' },
}
Recipes.ProductOrder = { 'weed', 'meth', 'coke' }

-- Paliers de qualité (min = qualité minimale en %)
Recipes.QualityTiers = {
    { min = 1,  label = 'Basse',    mult = 0.6 },
    { min = 40, label = 'Standard', mult = 1.0 },
    { min = 70, label = 'Haute',    mult = 1.4 },
    { min = 90, label = 'Pure',     mult = 1.9 },
}

-- Valeur : prix_base × multiplicateur_qualité × (1 + nb_effets × effectBonus)
Recipes.EffectBonus = 0.25
Recipes.MaxEffects = 6

-- Effets (durée de base en secondes, × 0,5 à 1,5 selon la qualité)
Recipes.Effects = {
    speed       = { label = 'Vitesse',         icon = '⚡', duration = 90,  color = '#ffd23f' },
    low_gravity = { label = 'Apesanteur',      icon = '🪐', duration = 60,  color = '#9b8cff' },
    glow        = { label = 'Lumineux',        icon = '✨', duration = 120, color = '#7dffb3' },
    healing     = { label = 'Soin',            icon = '❤️', duration = 45,  color = '#ff6b8b' },
    paranoia    = { label = 'Paranoïa',        icon = '👁️', duration = 60,  color = '#ff9f43' },
    drunk       = { label = 'Ivresse',         icon = '🥴', duration = 75,  color = '#c48bff' },
    big_head    = { label = 'Grosse tête',     icon = '🤯', duration = 90,  color = '#4dd2ff' },
}
Recipes.EffectOrder = { 'speed', 'low_gravity', 'glow', 'healing', 'paranoia', 'drunk', 'big_head' }

-- Ingrédients du quotidien : chaque ingrédient
--   · transforme d'abord certains effets déjà présents (mutations, dans l'ordre) ;
--   · puis ajoute son propre effet (s'il n'y est pas déjà et s'il reste de la place) ;
--   · et change un peu la qualité (quality, en points).
Recipes.Ingredients = {
    cola         = { label = 'Soda',             effect = 'glow',        quality = 0,  mutations = { { 'speed', 'low_gravity' } } },
    energy_drink = { label = 'Boisson énergisante', effect = 'speed',    quality = -2, mutations = { { 'drunk', 'healing' }, { 'big_head', 'glow' } } },
    gasoline     = { label = 'Essence',          effect = 'paranoia',    quality = -8, mutations = { { 'healing', 'big_head' }, { 'glow', 'drunk' } } },
    painkiller   = { label = 'Antidouleur',      effect = 'healing',     quality = 4,  mutations = { { 'paranoia', 'drunk' } } },
    donut        = { label = 'Donut',            effect = 'big_head',    quality = 0,  mutations = { { 'speed', 'glow' } } },
    iodine       = { label = 'Iode',             effect = 'low_gravity', quality = -3, mutations = { { 'big_head', 'paranoia' }, { 'drunk', 'speed' } } },
    mouthwash    = { label = 'Bain de bouche',   effect = 'drunk',       quality = 2,  mutations = { { 'low_gravity', 'glow' } } },
    battery      = { label = 'Pile',             effect = 'speed',       quality = -5, mutations = { { 'glow', 'big_head' }, { 'healing', 'paranoia' } } },
}
Recipes.IngredientOrder = { 'cola', 'energy_drink', 'gasoline', 'painkiller', 'donut', 'iodine', 'mouthwash', 'battery' }

Recipes.Mixer = {
    maxBatch = 10,           -- unités mélangées d'un coup (1 brut + 1 ingrédient par unité)
    secondsPerUnit = 1.2,    -- durée : base + X s par unité
    baseSeconds = 4,
    defaultQuality = 50,     -- qualité d'un brut sans métadonnée
}

-- Graines (pot) : objet récolté et quantité (× qualité)
Recipes.Seeds = {
    weed_seed = { label = 'Weed',  growMinutes = 40, harvest = 'weed_raw', yield = { 6, 10 }, plant = 'weed' },
    coca_seed = { label = 'Coca',  growMinutes = 55, harvest = 'coca_leaf', yield = { 8, 12 }, plant = 'coca' },
}

-- Recettes des labos. steps : étapes jouées l'une après l'autre (barre de progression),
-- minigame = true : mini-jeu de précision (0 à 100 %) qui fait monter ou baisser la qualité.
-- quality = qualité de base ; skill = points ajoutés par un mini-jeu parfait (moyenne des mini-jeux).
Recipes.Lab = {
    meth_cook = {
        station = 'oven', label = 'Cuisson de méth', icon = '⚗️',
        inputs = { { 'meth_chemicals', 2 }, { 'trafic_acid', 1 } },
        output = { 'meth_raw', 5 }, quality = 35, skill = 60,
        steps = {
            { label = 'Verser les produits chimiques', seconds = 4, anim = 'pour' },
            { label = 'Régler la température',          seconds = 3, minigame = true, anim = 'work' },
            { label = 'Ajouter l\'acide goutte à goutte', seconds = 3, minigame = true, anim = 'pour' },
            { label = 'Laisser cristalliser',           seconds = 6, anim = 'idle' },
            { label = 'Casser les cristaux',            seconds = 4, anim = 'work' },
        },
    },
    coke_press = {
        station = 'press', label = 'Presse de cocaïne', icon = '❄️',
        inputs = { { 'coca_leaf', 4 }, { 'gasoline', 1 } },
        output = { 'coke_raw', 4 }, quality = 40, skill = 55,
        steps = {
            { label = 'Tremper les feuilles',  seconds = 4, anim = 'work' },
            { label = 'Doser l\'essence',      seconds = 3, minigame = true, anim = 'pour' },
            { label = 'Filtrer la pâte',       seconds = 5, anim = 'work' },
            { label = 'Presser le bloc',       seconds = 3, minigame = true, anim = 'work' },
        },
    },
    weed_cure = {
        station = 'press', label = 'Affiner de la weed (qualité +)', icon = '🌿',
        inputs = { { 'weed_raw', 5 } }, keepInputQuality = true,
        output = { 'weed_raw', 4 }, quality = 0, skill = 25,
        steps = {
            { label = 'Manucurer les têtes', seconds = 4, minigame = true, anim = 'work' },
            { label = 'Sécher',              seconds = 5, anim = 'idle' },
        },
    },
}
Recipes.LabOrder = { 'meth_cook', 'coke_press', 'weed_cure' }
