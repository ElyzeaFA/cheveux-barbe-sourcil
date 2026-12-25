-- =====================================================================
--  ELYZEA TRAFIC · postes posables (objet d'inventaire → prop placé)
-- =====================================================================
Stations = {}

Stations.Types = {
    pot = {
        label = 'Pot de culture', icon = '🪴', item = 'plant_pot', model = 'bkr_prop_weed_bucket_open_01a',
        -- props de la plante selon le stade (1 à 4) ; décalage vertical par rapport au pot
        plants = {
            weed = { 'bkr_prop_weed_01_small_01b', 'bkr_prop_weed_01_small_01c', 'bkr_prop_weed_med_01a', 'bkr_prop_weed_lrg_01b' },
            coca = { 'bkr_prop_weed_01_small_01b', 'bkr_prop_weed_01_small_01c', 'h4_prop_bush_cocaplant_01', 'h4_prop_bush_cocaplant_01' },
        },
        plantOffset = 0.05,
    },
    lamp   = { label = 'Lampe UV',          icon = '💡', item = 'grow_lamp',    model = 'prop_worklight_03b' },
    mixer  = { label = 'Station de mélange', icon = '🧪', item = 'trafic_mixer', model = 'bkr_prop_weed_table_01a' },
    oven   = { label = 'Four de labo',       icon = '🔥', item = 'trafic_oven',  model = 'bkr_prop_meth_table01a' },
    press  = { label = 'Presse',             icon = '🗜️', item = 'trafic_press', model = 'bkr_prop_coke_press_01aa' },
    shelf  = { label = 'Étagère de stockage', icon = '🗄️', item = 'trafic_shelf', model = 'prop_tool_box_04', slots = 40, weight = 150000 },
}
Stations.Order = { 'pot', 'lamp', 'mixer', 'oven', 'press', 'shelf' }
