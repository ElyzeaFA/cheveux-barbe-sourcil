-- =====================================================================
--  ELYZEA TRAFIC · postes posés : placement, culture (pots), étagères,
--  ramassage, démantèlement par la police, sauvegarde.
-- =====================================================================
local G = Config.Grow
local dirtyStations = {}

function T.TouchStation(s) dirtyStations[s.id] = true end
local function saveStation(s)
    MySQL.update('UPDATE `sched_stations` SET `data_json` = ? WHERE `id` = ?', { json.encode(s.data or {}), s.id })
end
function T.SaveAllStations()
    for id in pairs(dirtyStations) do
        local s = T.stations[id]
        if s then saveStation(s) end
    end
    dirtyStations = {}
end
CreateThread(function()
    while true do
        Wait(30000)
        local list = dirtyStations
        dirtyStations = {}
        for id in pairs(list) do
            local s = T.stations[id]
            if s then saveStation(s) end
        end
    end
end)

function T.ShelfStash(s) return 'trafic_shelf_' .. s.id end
local function registerShelf(s)
    local def = Stations.Types.shelf
    Bridge.RegisterStash(T.ShelfStash(s), 'Étagère · ' .. (s.data.label or ('n°' .. s.id)), def.slots, def.weight)
end

-- Seul le propriétaire ouvre une étagère (revérifié par l'inventaire à chaque ouverture)
table.insert(T.OnReady, function()
    for _, s in pairs(T.stations) do if s.type == 'shelf' then registerShelf(s) end end
    Bridge.RegisterStashAccess('trafic_shelf_', function(src, stashId)
        local id = tonumber(tostring(stashId):match('trafic_shelf_(%d+)'))
        local s = id and T.stations[id]
        return s ~= nil and s.owner == T.Id(src) and T.Near(src, s, 4.0)
    end)
end)

-- Poste à portée du joueur (et à lui si mine = true)
function T.StationNear(src, id, mine)
    local s = T.stations[tonumber(id) or -1]
    if not s then return nil, 'Ce poste n\'existe plus.' end
    if not T.Near(src, s, Config.Interact.distance + 1.0) then return nil, 'Trop loin.' end
    if mine and s.owner ~= T.Id(src) then return nil, 'Ce n\'est pas à toi.' end
    return s
end

-- ---------------------------------------------------------------- placement
-- Utiliser l'objet d'un poste lance le mode placement chez le joueur
table.insert(T.OnReady, function()
    for _, ty in ipairs(Stations.Order) do
        local def = Stations.Types[ty]
        Bridge.RegisterUsableItem(def.item, function(src)
            local me = T.Id(src)
            if not me or not T.CanAct(src) then return false end
            if Config.Placement.requireProperty and not T.OwnedPropertyAt(me, T.Pos(src)) then
                T.Notify(src, 'Pose-le dans une de tes propriétés (labo, serre…).', 'error')
                return false
            end
            TriggerClientEvent('trafic:startPlacement', src, ty)
            return false   -- l'objet n'est retiré qu'une fois le poste posé
        end)
    end
end)

local function spacingOk(x, y, z)
    for _, s in pairs(T.stations) do
        if math.abs(s.z - z) < 2.0 and U.dist2d(s, { x = x, y = y }) < Config.Placement.minSpacing then return false end
    end
    return true
end

T.Callback('station:place', function(src, ty, x, y, z, h)
    local def = Stations.Types[ty]
    x, y, z, h = tonumber(x), tonumber(y), tonumber(z), tonumber(h) or 0.0
    if not def or not x or not y or not z then return false end
    local me = T.Id(src)
    if not T.CanAct(src) then return false end
    local pos = vector3(x, y, z)
    if not T.Near(src, pos, Config.Placement.maxDistance) then return false, 'Trop loin.' end
    if Bridge.GetItemCount(src, def.item) < 1 then return false, ('Il te faut : %s.'):format(Bridge.ItemLabel(def.item)) end
    local prop, pdef = T.OwnedPropertyAt(me, pos)
    if Config.Placement.requireProperty and not prop then return false, 'Pose-le dans une de tes propriétés.' end
    if prop then
        if T.StationsIn(prop.id) >= (pdef.maxStations or 10) then return false, ('Maximum %d postes dans cette propriété.'):format(pdef.maxStations) end
    else
        local n = 0
        for _, s in pairs(T.stations) do if s.owner == me and s.property == 0 then n = n + 1 end end
        if n >= Config.Placement.maxOutsideProperty then return false, 'Tu as déjà trop de postes hors propriété.' end
    end
    if not spacingOk(x, y, z) then return false, 'Trop près d\'un autre poste.' end
    if not Bridge.RemoveItem(src, def.item, 1) then return false end
    local data = {}
    if ty == 'pot' then data = { stage = 0, growth = 0, water = 0, fert = 0, careSum = 0, careN = 0 } end
    local id = MySQL.insert.await('INSERT INTO `sched_stations` (`property_id`, `owner_identifier`, `station_type`, `coords`, `heading`, `data_json`) VALUES (?, ?, ?, ?, ?, ?)',
        { prop and prop.id or 0, me, ty, T.EncodeCoords(x, y, z), h % 360.0, json.encode(data) })
    if not id then Bridge.AddItem(src, def.item, 1) return false, 'Impossible (base de données).' end
    local s = { id = id, property = prop and prop.id or 0, owner = me, type = ty, x = x, y = y, z = z, h = h % 360.0, data = data }
    T.stations[id] = s
    if ty == 'shelf' then registerShelf(s) end
    T.BroadcastStation(s)
    return true, def.label .. ' posé.'
end)

-- ---------------------------------------------------------------- informations (panneau)
local function lampNear(s)
    for _, l in pairs(T.stations) do
        if l.type == 'lamp' and U.dist(l, s) <= G.lampRadius then return true end
    end
    return false
end

local function seedsOf(src)
    local out = {}
    for item, sd in pairs(Recipes.Seeds) do
        local n = Bridge.GetItemCount(src, item)
        if n > 0 then out[#out + 1] = { item = item, label = sd.label, count = n } end
    end
    return out
end

function T.PotView(s)
    local d = s.data
    return { plant = d.plant, seed = d.seed, stage = d.stage or 0, growth = math.floor(d.growth or 0), water = math.floor(d.water or 0),
             fert = math.floor(d.fert or 0), quality = d.plant and math.floor(d.quality or 50) or nil, lamp = lampNear(s),
             ready = d.plant ~= nil and (d.growth or 0) >= 100 }
end

T.Callback('station:info', function(src, id)
    local s = T.stations[tonumber(id) or -1]
    if not s or not T.Near(src, s, Config.Interact.distance + 1.0) then return nil, 'Trop loin.' end
    local me = T.Id(src)
    local def = Stations.Types[s.type]
    local out = { id = s.id, type = s.type, label = def.label, icon = def.icon, mine = s.owner == me,
                  police = Config.Police.canDismantle and Bridge.HasPoliceAccess(src) }
    if not out.mine then return out end
    if s.type == 'pot' then
        out.pot = T.PotView(s)
        out.seeds = seedsOf(src)
        out.has = { water = Bridge.GetItemCount(src, G.waterItem), fert = Bridge.GetItemCount(src, G.fertilizerItem) }
        out.labels = { water = Bridge.ItemLabel(G.waterItem), fert = Bridge.ItemLabel(G.fertilizerItem) }
    elseif s.type == 'mixer' then
        out.mixer = T.MixerView and T.MixerView(src, s) or {}
    elseif s.type == 'oven' or s.type == 'press' then
        out.lab = T.LabView and T.LabView(src, s) or {}
    end
    return out
end)

-- ---------------------------------------------------------------- culture
T.Callback('pot:plant', function(src, id, seed)
    local s, why = T.StationNear(src, id, true)
    if not s then return false, why end
    if s.type ~= 'pot' or s.data.plant then return false, 'Ce pot est déjà planté.' end
    local sd = Recipes.Seeds[seed]
    if not sd then return false end
    if not Bridge.RemoveItem(src, seed, 1) then return false, 'Il te faut une graine.' end
    s.data = { plant = sd.plant, seed = seed, stage = 1, growth = 0, water = s.data.water or 0, fert = s.data.fert or 0, careSum = 0, careN = 0,
               quality = 50, planted = os.time() }
    T.TouchStation(s)
    T.BroadcastStation(s)
    return true, ('%s plantée. Arrose-la pour qu\'elle pousse.'):format(sd.label)
end)

T.Callback('pot:water', function(src, id)
    local s, why = T.StationNear(src, id, true)
    if not s then return false, why end
    if s.type ~= 'pot' then return false end
    if (s.data.water or 0) >= 95 then return false, 'Le pot est déjà bien arrosé.' end
    if not Bridge.RemoveItem(src, G.waterItem, 1) then return false, ('Il te faut : %s.'):format(Bridge.ItemLabel(G.waterItem)) end
    s.data.water = math.min(100, (s.data.water or 0) + G.waterAmount)
    T.TouchStation(s)
    return true, T.PotView(s)
end)

T.Callback('pot:fert', function(src, id)
    local s, why = T.StationNear(src, id, true)
    if not s then return false, why end
    if s.type ~= 'pot' then return false end
    if (s.data.fert or 0) >= 90 then return false, 'Il y a déjà assez d\'engrais.' end
    if not Bridge.RemoveItem(src, G.fertilizerItem, 1) then return false, ('Il te faut : %s.'):format(Bridge.ItemLabel(G.fertilizerItem)) end
    s.data.fert = math.min(100, (s.data.fert or 0) + G.fertilizerAmount)
    T.TouchStation(s)
    return true, T.PotView(s)
end)

-- Récolte : quantité et qualité calculées par le serveur
function T.HarvestResult(s)
    local d = s.data
    local sd = Recipes.Seeds[d.seed]
    if not sd then return nil end
    local q = U.clamp(math.floor(d.quality or 50), 1, 100)
    local n = math.max(1, math.floor(math.random(sd.yield[1], sd.yield[2]) * (0.7 + q / 200)))
    local meta = nil
    if Mixing.ProductOfItem(sd.harvest) then meta = { quality = q, label = ('%s (qualité %d %%)'):format(Bridge.ItemLabel(sd.harvest), q) } end
    return sd.harvest, n, meta
end
function T.ResetPot(s)
    s.data = { stage = 0, growth = 0, water = math.floor((s.data.water or 0) * 0.5), fert = s.data.fert or 0, careSum = 0, careN = 0 }
    T.TouchStation(s)
    T.BroadcastStation(s)
end

T.Callback('pot:harvestStart', function(src, id)
    local s, why = T.StationNear(src, id, true)
    if not s then return false, why end
    if s.type ~= 'pot' or not s.data.plant or (s.data.growth or 0) < 100 then return false, 'Pas encore prête.' end
    return true, T.StartJob(src, 'harvest', { id = s.id }, 5)
end)
T.Callback('pot:harvestFinish', function(src, token)
    local data, why = T.FinishJob(src, 'harvest', token)
    if not data then return false, why end
    local s, why2 = T.StationNear(src, data.id, true)
    if not s then return false, why2 end
    if not s.data.plant or (s.data.growth or 0) < 100 then return false end
    local item, n, meta = T.HarvestResult(s)
    if not item then return false end
    if not Bridge.CanCarry(src, { { item, n, meta } }) then return false, 'Tu ne peux pas porter la récolte.' end
    if not Bridge.AddItem(src, item, n, meta) then return false end
    local q = meta and meta.quality or math.floor(s.data.quality or 50)
    T.ResetPot(s)
    if s.property > 0 then T.AddPropertyHeat(s.property, 0.5) end
    return true, ('Récolte : %d × %s (qualité %d %%).'):format(n, Bridge.ItemLabel(item), q)
end)

T.Callback('pot:uproot', function(src, id)
    local s, why = T.StationNear(src, id, true)
    if not s then return false, why end
    if s.type ~= 'pot' or not s.data.plant then return false end
    T.ResetPot(s)
    return true, 'Plante arrachée.'
end)

-- Pousse (tous les pots, même propriétaire déconnecté)
function T.GrowTick()
    local tickMin = G.tickSeconds / 60
    for _, s in pairs(T.stations) do
        local d = s.data
        if s.type == 'pot' and d.plant and (d.growth or 0) < 100 then
            local sd = Recipes.Seeds[d.seed]
            if sd then
                local lamp = lampNear(s)
                local watered = (d.water or 0) > 0
                local care = 0
                if watered then
                    local rate = 100 / sd.growMinutes * tickMin
                    if (d.fert or 0) > 0 then rate = rate * G.fertilizerBoost end
                    if lamp then rate = rate * G.lampBoost end
                    d.growth = math.min(100, (d.growth or 0) + rate)
                    care = ((d.water or 0) >= 30 and 1.0 or 0.6) + ((d.fert or 0) > 0 and 0.3 or 0) + (lamp and 0.2 or 0)
                elseif not G.dryPenalty then
                    care = 0.6
                end
                d.careSum = (d.careSum or 0) + care
                d.careN = (d.careN or 0) + 1
                d.quality = U.clamp(U.round(30 + 70 * d.careSum / (d.careN * 1.5)), 1, 100)
                d.water = math.max(0, (d.water or 0) - G.waterDecay)
                d.fert = math.max(0, (d.fert or 0) - G.fertilizerDecay)
                local stage = d.growth >= 100 and 4 or math.min(3, 1 + math.floor(d.growth / 34))
                T.TouchStation(s)
                if stage ~= d.stage then
                    d.stage = stage
                    T.BroadcastStation(s)
                end
            end
        end
    end
end
CreateThread(function()
    while true do
        Wait(G.tickSeconds * 1000)
        if T.ready then T.GrowTick() end
    end
end)

-- ---------------------------------------------------------------- étagère
T.Callback('shelf:open', function(src, id)
    local s, why = T.StationNear(src, id, true)
    if not s then return false, why end
    if s.type ~= 'shelf' then return false end
    registerShelf(s)
    return Bridge.OpenStash(src, T.ShelfStash(s))
end)

-- ---------------------------------------------------------------- ramasser / démanteler
local function isEmpty(s)
    if s.type == 'pot' then return not s.data.plant, 'Récolte ou arrache la plante d\'abord.' end
    if s.type == 'shelf' then return #Bridge.GetStashItems(T.ShelfStash(s)) == 0, 'Vide l\'étagère d\'abord.' end
    if (s.type == 'oven' or s.type == 'press') and s.data.busyUntil and s.data.busyUntil > os.time() then return false, 'Le poste est en cours d\'utilisation.' end
    return true
end

local function deleteStation(s)
    MySQL.query('DELETE FROM `sched_stations` WHERE `id` = ?', { s.id })
    T.stations[s.id] = nil
    dirtyStations[s.id] = nil
    T.BroadcastStation(s, true)
end
T.DeleteStation = deleteStation

T.Callback('station:pickup', function(src, id)
    local s, why = T.StationNear(src, id, true)
    if not s then return false, why end
    local empty, msg = isEmpty(s)
    if not empty then return false, msg end
    local def = Stations.Types[s.type]
    if not Bridge.CanCarry(src, { { def.item, 1 } }) then return false, 'Tu ne peux pas le porter.' end
    deleteStation(s)
    Bridge.AddItem(src, def.item, 1)
    return true, def.label .. ' ramassé.'
end)

-- Police en service : démonte le poste (rien n'est rendu ; le contenu d'une étagère est saisi)
T.Callback('station:dismantle', function(src, id)
    if not Config.Police.canDismantle or not Bridge.HasPoliceAccess(src) then return false end
    local s = T.stations[tonumber(id) or -1]
    if not s or not T.Near(src, s, 3.0) then return false, 'Trop loin.' end
    local seized = 0
    if s.type == 'shelf' then
        for _, it in ipairs(Bridge.GetStashItems(T.ShelfStash(s))) do
            if Bridge.StashRemoveItem(T.ShelfStash(s), it.name, it.count, nil, it.slot) then seized = seized + it.count end
        end
    end
    deleteStation(s)
    T.AddHeat(s.owner, 10)
    local ownerSrc = Bridge.GetSourceByIdentifier(s.owner)
    if ownerSrc then T.Notify(ownerSrc, ('🚨 La police a démantelé un de tes postes (%s).'):format(Stations.Types[s.type].label), 'error') end
    return true, seized > 0 and ('Poste démonté, %d objet(s) saisi(s).'):format(seized) or 'Poste démonté.'
end)
