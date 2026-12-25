-- =====================================================================
--  ELYZEA TRAFIC · postes : objets affichés seulement à proximité,
--  interactions (pot, mélangeur, four, presse, étagère, lampe).
-- =====================================================================
local spawned = {}           -- [id] = { ent, plant, model, plantModel }
local isPolice, policeAt = false, 0

-- Statut police (mis en cache 30 s) : sert seulement à afficher l'option, le serveur revérifie
local function refreshPolice()
    if GetGameTimer() - policeAt < 30000 then return end
    policeAt = GetGameTimer()
    CreateThread(function()
        local ok, r = TC.Call('me:police')
        isPolice = ok == true and r == true
    end)
end
function TC.IsPolice() refreshPolice() return isPolice end

local function despawn(id)
    local s = spawned[id]
    if not s then return end
    if s.ent and DoesEntityExist(s.ent) then Bridge.RemoveTargetEntity(s.ent) DeleteEntity(s.ent) end
    if s.plant and DoesEntityExist(s.plant) then DeleteEntity(s.plant) end
    spawned[id] = nil
end

local function plantModel(st)
    if st.type ~= 'pot' or not st.plant or (st.stage or 0) < 1 then return nil end
    local list = Stations.Types.pot.plants[st.plant]
    return list and list[math.min(#list, st.stage)] or nil
end

local openStation   -- défini plus bas

local function targetsFor(id, st)
    local def = Stations.Types[st.type]
    local opts = {}
    if st.type == 'shelf' then
        opts[#opts + 1] = { name = 'open', label = 'Ouvrir l\'étagère', icon = '🗄️', canInteract = function() return st.mine end,
            onSelect = function() TC.Do('shelf:open', id) end }
        opts[#opts + 1] = { name = 'pickup', label = 'Ramasser l\'étagère', icon = '✋', canInteract = function() return st.mine end,
            onSelect = function() TC.Do('station:pickup', id) end }
    elseif st.type == 'lamp' then
        opts[#opts + 1] = { name = 'pickup', label = 'Ramasser la lampe', icon = '✋', canInteract = function() return st.mine end,
            onSelect = function() TC.Do('station:pickup', id) end }
    else
        opts[#opts + 1] = { name = 'open', label = ('%s %s'):format(def.icon, def.label), icon = def.icon, canInteract = function() return st.mine end,
            onSelect = function() openStation(id) end }
    end
    opts[#opts + 1] = { name = 'dismantle', label = '🚔 Démanteler (police)', icon = '🚔', canInteract = function() return not st.mine and TC.IsPolice() end,
        onSelect = function()
            if Bridge.ProgressBar(6000, 'Démontage…', TC.Anims.work) then TC.Do('station:dismantle', id) end
        end }
    return opts
end

local function spawn(id, st)
    local def = Stations.Types[st.type]
    if not def then return end
    local hash = TC.LoadModel(def.model)
    if not hash then return end
    local ent = CreateObjectNoOffset(hash, st.x, st.y, st.z, false, false, false)
    SetEntityHeading(ent, st.h or 0.0)
    FreezeEntityPosition(ent, true)
    SetEntityInvincible(ent, true)
    SetModelAsNoLongerNeeded(hash)
    local rec = { ent = ent, model = def.model }
    local pm = plantModel(st)
    if pm then
        local ph = TC.LoadModel(pm)
        if ph then
            rec.plant = CreateObjectNoOffset(ph, st.x, st.y, st.z + (Stations.Types.pot.plantOffset or 0.0), false, false, false)
            SetEntityHeading(rec.plant, st.h or 0.0)
            FreezeEntityPosition(rec.plant, true)
            SetEntityCollision(rec.plant, false, false)
            SetModelAsNoLongerNeeded(ph)
        end
        rec.plantModel = pm
    end
    spawned[id] = rec
    Bridge.AddTargetEntity(ent, targetsFor(id, st), def.icon .. ' ' .. def.label)
end

-- ---------------------------------------------------------------- synchronisation
TC.OnStations = function(map)
    for id in pairs(spawned) do despawn(id) end
    W.stations = map
end
TC.OnStation = function(id, st)
    local old = W.stations[id]
    W.stations[id] = st
    if not st then return despawn(id) end
    local s = spawned[id]
    if s and (plantModel(st) ~= s.plantModel or not old or old.mine ~= st.mine) then despawn(id) end
end

-- Apparition / disparition selon la distance (toutes les secondes)
CreateThread(function()
    while true do
        Wait(1000)
        local pos = GetEntityCoords(PlayerPedId())
        local r = Config.Interact.streamRadius
        for id, st in pairs(W.stations) do
            local near = math.abs(pos.x - st.x) < r and math.abs(pos.y - st.y) < r and #(pos - vector3(st.x, st.y, st.z)) < r
            if near and not spawned[id] then spawn(id, st)
            elseif not near and spawned[id] then despawn(id) end
        end
        for id in pairs(spawned) do if not W.stations[id] then despawn(id) end end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(spawned) do despawn(id) end
end)

-- ---------------------------------------------------------------- panneau du poste
local currentId = nil

-- Définitions pour l'aperçu du mélange dans l'interface (le serveur recalcule tout)
local function defs()
    local products = {}
    for id, p in pairs(Recipes.Products) do products[id] = { label = p.label, basePrice = p.basePrice } end
    local ings = {}
    for id, ing in pairs(Recipes.Ingredients) do ings[id] = { label = ing.label, effect = ing.effect, quality = ing.quality, mutations = ing.mutations } end
    return { effects = Recipes.Effects, effectOrder = Recipes.EffectOrder, tiers = Recipes.QualityTiers, products = products, ingredients = ings,
             ingredientOrder = Recipes.IngredientOrder, bonus = Recipes.EffectBonus, max = Recipes.MaxEffects }
end
local function withDefs(info)
    if type(info) == 'table' and info.type == 'mixer' then info.defs = defs() end
    return info
end

openStation = function(id)
    local ok, info = TC.Call('station:info', id)
    if not ok and type(info) == 'string' then return Bridge.Notify(info, 'error') end
    if type(ok) ~= 'table' then return end
    currentId = id
    TraficUI.Open('station', withDefs(ok))
end

local function refresh()
    local info = TC.Call('station:info', currentId)
    if type(info) == 'table' then withDefs(info) TraficUI.Update('station', info) end
    return info
end

-- Fournée de labo : étapes + mini-jeux, puis fin vérifiée par le serveur
local function runLab(id, rid)
    local ok, res = TC.Call('lab:start', id, rid)
    if not ok then return Bridge.Notify(type(res) == 'string' and res or 'Impossible.', 'error') end
    local st = W.stations[id]
    if st then TC.Face(st.x, st.y, st.z) end
    local scores = {}
    for i, step in ipairs(res.steps) do
        if not Bridge.ProgressBar(step.seconds * 1000, ('%s (%d/%d)'):format(step.label, i, #res.steps), TC.Anims[step.anim or 'work']) then
            TriggerServerEvent('trafic:labAbort', id)
            ClearPedTasks(PlayerPedId())
            return Bridge.Notify('Fournée abandonnée.', 'error')
        end
        if step.minigame then scores[#scores + 1] = TraficUI.Minigame(step.label, 1.0 + i * 0.15) end
    end
    ClearPedTasks(PlayerPedId())
    TC.Do('lab:finish', res.token, scores)
end

local function runMix(id, a)
    local ok, res = TC.Call('mixer:start', id, a.slot, a.ingredient, a.qty, a.name)
    if not ok then return Bridge.Notify(type(res) == 'string' and res or 'Impossible.', 'error') end
    local st = W.stations[id]
    if st then TC.Face(st.x, st.y, st.z) end
    if not Bridge.ProgressBar(res.seconds * 1000, 'Mélange en cours…', TC.Anims.mix) then
        TriggerServerEvent('trafic:cancelJob')
        ClearPedTasks(PlayerPedId())
        return Bridge.Notify('Mélange annulé.', 'error')
    end
    ClearPedTasks(PlayerPedId())
    local done, out = TC.Call('mixer:finish', res.token)
    if not done then return Bridge.Notify(type(out) == 'string' and out or 'Impossible.', 'error') end
    local m = out.meta
    local muts = ''
    if out.mutations and #out.mutations > 0 then
        local parts = {}
        for _, mu in ipairs(out.mutations) do parts[#parts + 1] = Recipes.Effects[mu.from].label .. ' → ' .. Recipes.Effects[mu.to].label end
        muts = ' Mutation : ' .. table.concat(parts, ', ') .. '.'
    end
    Bridge.Notify(('🧪 %d × %s · %s · %s · %d $ l\'unité.%s'):format(a.qty, m.strainName, m.tier .. ' ' .. m.quality .. ' %', Mixing.EffectsText(m.effects), m.baseValue, muts), 'success')
end

local function runHarvest(id)
    local ok, token = TC.Call('pot:harvestStart', id)
    if not ok then return Bridge.Notify(type(token) == 'string' and token or 'Impossible.', 'error') end
    local st = W.stations[id]
    if st then TC.Face(st.x, st.y, st.z) end
    if not Bridge.ProgressBar(5000, 'Récolte…', TC.Anims.plant) then
        TriggerServerEvent('trafic:cancelJob')
        ClearPedTasks(PlayerPedId())
        return
    end
    ClearPedTasks(PlayerPedId())
    TC.Do('pot:harvestFinish', token)
end

TraficUI.On('station', function(action, a)
    local id = currentId
    if not id then return { ok = false } end
    if action == 'plant' or action == 'water' or action == 'fert' then
        local ok, res = TC.Call(action == 'plant' and 'pot:plant' or (action == 'water' and 'pot:water' or 'pot:fert'), id, a.seed)
        if type(res) == 'string' then Bridge.Notify(res, ok and 'success' or 'error') end
        if ok then
            CreateThread(function()
                local st = W.stations[id]
                if st then TC.Face(st.x, st.y, st.z) end
                Bridge.ProgressBar(2500, action == 'plant' and 'Plantation…' or (action == 'water' and 'Arrosage…' or 'Engrais…'), TC.Anims.plant)
                ClearPedTasks(PlayerPedId())
            end)
        end
        local info = refresh()
        return { ok = ok == true, info = info }
    elseif action == 'harvest' then
        TraficUI.Close()
        CreateThread(function() runHarvest(id) end)
    elseif action == 'uproot' or action == 'pickup' then
        TraficUI.Close()
        TC.Do(action == 'uproot' and 'pot:uproot' or 'station:pickup', id)
    elseif action == 'mix' then
        TraficUI.Close()
        CreateThread(function() runMix(id, a) end)
    elseif action == 'auto' then
        local ok, res = TC.Call('mixer:auto', id, a.ingredient, a.name, a.product)
        if type(res) == 'string' then Bridge.Notify(res, ok and 'success' or 'error') end
        return { ok = ok == true, info = refresh() }
    elseif action == 'lab' then
        TraficUI.Close()
        CreateThread(function() runLab(id, a.recipe) end)
    end
    return { ok = true }
end)
