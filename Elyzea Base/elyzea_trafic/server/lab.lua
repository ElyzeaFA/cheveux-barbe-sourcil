-- =====================================================================
--  ELYZEA TRAFIC · station de mélange et labos (four, presse)
--  Tout est revérifié à la fin : objets, emplacement, métadonnées, durée.
-- =====================================================================
local MX = Recipes.Mixer

-- Retire `count` unités d'un objet (plusieurs emplacements possibles) et renvoie la qualité moyenne
-- (les objets sans qualité comptent pour Recipes.Mixer.defaultQuality). nil si pas assez.
function T.TakeItems(src, name, count)
    if Bridge.GetItemCount(src, name) < count then return nil end
    local left, sum, taken = count, 0, 0
    for _, it in ipairs(Bridge.GetItems(src, name)) do
        if left <= 0 then break end
        local n = math.min(left, it.count)
        if Bridge.RemoveItem(src, name, n, nil, it.slot) then
            local q = it.metadata and tonumber(it.metadata.quality) or MX.defaultQuality
            sum, taken, left = sum + q * n, taken + n, left - n
        end
    end
    if taken < count then return nil end
    return sum / taken
end

-- ---------------------------------------------------------------- mélangeur
-- Objets mélangeables du joueur : bruts et produits finis, emplacement par emplacement
local function mixables(src)
    local out = {}
    for _, pid in ipairs(Recipes.ProductOrder) do
        local p = Recipes.Products[pid]
        for _, name in ipairs({ p.raw, p.item }) do
            for _, it in ipairs(Bridge.GetItems(src, name)) do
                local m = it.metadata or {}
                out[#out + 1] = { slot = it.slot, name = name, count = it.count, product = pid, finished = name == p.item,
                    quality = tonumber(m.quality) or MX.defaultQuality, effects = Mixing.CleanEffects(m.effects),
                    strainName = m.strainName, label = it.label or Bridge.ItemLabel(name) }
            end
        end
    end
    return out
end

local function ingredients(src)
    local out = {}
    for _, id in ipairs(Recipes.IngredientOrder) do
        local ing = Recipes.Ingredients[id]
        out[#out + 1] = { id = id, label = Bridge.ItemLabel(id) or ing.label, effect = ing.effect, quality = ing.quality,
                          mutations = ing.mutations, count = Bridge.GetItemCount(src, id) }
    end
    return out
end

function T.MixerView(src, s)
    return { items = mixables(src), ingredients = ingredients(src), maxBatch = MX.maxBatch, auto = s.data.auto,
             base = MX.baseSeconds, perUnit = MX.secondsPerUnit }
end

T.Callback('mixer:start', function(src, id, slot, ingredient, qty, name)
    local s, why = T.StationNear(src, id, true)
    if not s or s.type ~= 'mixer' then return false, why end
    if not T.CanAct(src) then return false end
    qty = U.int(qty, 1, MX.maxBatch)
    if not qty then return false, 'Quantité invalide.' end
    local it = Bridge.GetSlot(src, tonumber(slot))
    local pid = it and Mixing.ProductOfItem(it.name)
    if not pid then return false, 'Choisis un produit à mélanger.' end
    if it.count < qty then return false, 'Pas assez de produit dans cet emplacement.' end
    if ingredient ~= 'none' then
        if not Recipes.Ingredients[ingredient] then return false end
        if Bridge.GetItemCount(src, ingredient) < qty then return false, ('Il te faut %d × %s.'):format(qty, Bridge.ItemLabel(ingredient)) end
    end
    local clean = Mixing.CleanName(name)
    if not clean then return false, 'Donne un nom à ta variété (3 à 24 caractères).' end
    local m = it.metadata or {}
    local seconds = MX.baseSeconds + MX.secondsPerUnit * qty
    local token = T.StartJob(src, 'mix', { id = s.id, slot = it.slot, name = it.name, qty = qty, ingredient = ingredient, strain = clean,
        quality = m.quality, strainKey = m.strainKey }, seconds)
    return true, { token = token, seconds = seconds }
end)

-- Mélange réel (joueur ou employé) : renvoie les métadonnées du résultat
function T.MixResult(pid, baseMeta, ingredient, strainName)
    local base = { product = pid, effects = Mixing.CleanEffects(baseMeta and baseMeta.effects), quality = tonumber(baseMeta and baseMeta.quality) or MX.defaultQuality }
    local prev = Mixing.Preview(base, ingredient ~= 'none' and ingredient or nil)
    return Mixing.BuildMeta(pid, strainName, prev.effects, prev.quality), prev.mutations
end

T.Callback('mixer:finish', function(src, token)
    local j, why = T.FinishJob(src, 'mix', token)
    if not j then return false, why end
    local s, why2 = T.StationNear(src, j.id, true)
    if not s then return false, why2 end
    -- l'emplacement doit contenir le même lot qu'au début
    local it = Bridge.GetSlot(src, j.slot)
    local m = it and it.metadata or {}
    if not it or it.name ~= j.name or it.count < j.qty or m.quality ~= j.quality or m.strainKey ~= j.strainKey then
        return false, 'Le produit a changé de place : recommence.'
    end
    if j.ingredient ~= 'none' and Bridge.GetItemCount(src, j.ingredient) < j.qty then return false, 'Il te manque l\'ingrédient.' end
    local pid = Mixing.ProductOfItem(j.name)
    local meta, mutations = T.MixResult(pid, m, j.ingredient, j.strain)
    local out = Recipes.Products[pid].item
    if not Bridge.RemoveItem(src, j.name, j.qty, nil, j.slot) then return false end
    if j.ingredient ~= 'none' and not Bridge.RemoveItem(src, j.ingredient, j.qty) then
        Bridge.AddItem(src, j.name, j.qty, it.metadata)
        return false
    end
    if not Bridge.AddItem(src, out, j.qty, meta) then
        Bridge.AddItem(src, j.name, j.qty, it.metadata)
        if j.ingredient ~= 'none' then Bridge.AddItem(src, j.ingredient, j.qty) end
        return false, 'Plus de place dans ton inventaire.'
    end
    local me = T.Id(src)
    local disc = T.Discover(me, meta)
    if s.property > 0 then T.AddPropertyHeat(s.property, 0.3) end
    return true, { meta = meta, mutations = mutations, price = T.PriceOf(me, meta.strainKey, meta.baseValue), known = disc ~= nil }
end)

-- Recette automatique du mélangeur (utilisée par le manutentionnaire)
T.Callback('mixer:auto', function(src, id, ingredient, name, product)
    local s, why = T.StationNear(src, id, true)
    if not s or s.type ~= 'mixer' then return false, why end
    if ingredient == nil or ingredient == false then
        s.data.auto = nil
        T.TouchStation(s)
        return true, 'Recette automatique retirée.'
    end
    if ingredient ~= 'none' and not Recipes.Ingredients[ingredient] then return false end
    if not Recipes.Products[product] then return false end
    local clean = Mixing.CleanName(name)
    if not clean then return false, 'Donne un nom (3 à 24 caractères).' end
    s.data.auto = { ingredient = ingredient, name = clean, product = product }
    T.TouchStation(s)
    return true, 'Recette automatique enregistrée.'
end)

-- ---------------------------------------------------------------- labos (four, presse)
local function recipesFor(stationType)
    local out = {}
    for _, rid in ipairs(Recipes.LabOrder) do
        local r = Recipes.Lab[rid]
        if r and r.station == stationType then out[#out + 1] = rid end
    end
    return out
end
T.RecipesFor = recipesFor

local function minigames(r)
    local n = 0
    for _, st in ipairs(r.steps) do if st.minigame then n = n + 1 end end
    return n
end

function T.LabView(src, s)
    local list = {}
    for _, rid in ipairs(recipesFor(s.type)) do
        local r = Recipes.Lab[rid]
        local inputs, ok = {}, true
        for _, e in ipairs(r.inputs) do
            local have = Bridge.GetItemCount(src, e[1])
            if have < e[2] then ok = false end
            inputs[#inputs + 1] = { item = e[1], label = Bridge.ItemLabel(e[1]), need = e[2], have = have }
        end
        local secs = 0
        for _, st in ipairs(r.steps) do secs = secs + st.seconds end
        list[#list + 1] = { id = rid, label = r.label, icon = r.icon, inputs = inputs, can = ok, seconds = secs, minigames = minigames(r),
                            output = { label = Bridge.ItemLabel(r.output[1]), count = r.output[2] } }
    end
    local busy = s.data.busyUntil and s.data.busyUntil > os.time()
    return { recipes = list, busy = busy and true or false }
end

T.Callback('lab:start', function(src, id, rid)
    local s, why = T.StationNear(src, id, true)
    if not s or (s.type ~= 'oven' and s.type ~= 'press') then return false, why end
    local r = Recipes.Lab[rid]
    if not r or r.station ~= s.type then return false end
    if not T.CanAct(src) then return false end
    if s.data.busyUntil and s.data.busyUntil > os.time() then return false, 'Le poste est déjà utilisé.' end
    for _, e in ipairs(r.inputs) do
        if Bridge.GetItemCount(src, e[1]) < e[2] then return false, ('Il te faut %d × %s.'):format(e[2], Bridge.ItemLabel(e[1])) end
    end
    local secs = 0
    for _, st in ipairs(r.steps) do secs = secs + st.seconds end
    s.data.busyUntil = os.time() + secs + 60
    T.BroadcastStation(s)
    local token = T.StartJob(src, 'lab', { id = s.id, rid = rid }, secs)
    return true, { token = token, steps = r.steps, label = r.label }
end)

-- Qualité d'une fournée : base (+ qualité moyenne des entrées) + moyenne des mini-jeux × skill
function T.LabQuality(r, avgScore, inputQuality)
    local q = r.quality + avgScore * r.skill
    if r.keepInputQuality then q = q + (inputQuality or MX.defaultQuality) end
    return U.clamp(U.round(q), 1, 100)
end

T.Callback('lab:finish', function(src, token, scores)
    local j, why = T.FinishJob(src, 'lab', token)
    local s = j and T.stations[j.id]
    if s then s.data.busyUntil = nil T.BroadcastStation(s) end
    if not j then
        -- action expirée : on libère quand même le poste en cours d'utilisation par ce joueur
        return false, why
    end
    if not T.Near(src, s, Config.Interact.distance + 2.0) then return false, 'Tu t\'es éloigné du poste.' end
    local r = Recipes.Lab[j.rid]
    -- scores des mini-jeux : nombres de 0 à 1 (manquants = 0)
    local n, sum = minigames(r), 0
    scores = type(scores) == 'table' and scores or {}
    for i = 1, n do sum = sum + U.clamp(tonumber(scores[i]) or 0, 0, 1) end
    local avg = n > 0 and sum / n or 0.5
    for _, e in ipairs(r.inputs) do
        if Bridge.GetItemCount(src, e[1]) < e[2] then return false, ('Il te manque %s.'):format(Bridge.ItemLabel(e[1])) end
    end
    local outName, outCount = r.output[1], r.output[2]
    if not Bridge.CanCarry(src, { { outName, outCount } }) then return false, 'Fais de la place dans ton inventaire.' end
    local inputQ
    for i, e in ipairs(r.inputs) do
        local q = T.TakeItems(src, e[1], e[2])
        if i == 1 then inputQ = q end
    end
    local quality = T.LabQuality(r, avg, inputQ)
    local meta = Mixing.ProductOfItem(outName) and { quality = quality, label = ('%s (qualité %d %%)'):format(Bridge.ItemLabel(outName), quality) } or nil
    if not Bridge.AddItem(src, outName, outCount, meta) then
        return false, 'Plus de place : la fournée est perdue.'
    end
    if s.property > 0 then T.AddPropertyHeat(s.property, Config.Heat.lab) end
    T.AddHeat(T.Id(src), Config.Heat.lab * 0.5)
    return true, ('%d × %s · qualité %d %% (%s).'):format(outCount, Bridge.ItemLabel(outName), quality, Mixing.Tier(quality).label)
end)

RegisterNetEvent('trafic:labAbort', function(id)
    local src = source
    local j = T.jobs[src]
    if j and j.kind == 'lab' then
        local s = T.stations[j.data.id]
        if s then s.data.busyUntil = nil T.BroadcastStation(s) end
        T.jobs[src] = nil
    end
end)
