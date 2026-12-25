-- =====================================================================
--  ELYZEA TRAFIC · indice de chaleur (heat) et alertes police
--  Joueur (sched_players.heat), quartier (mémoire), propriété (sched_properties.heat_level).
-- =====================================================================
local H = Config.Heat
local lastAlert = {}

local function cap(v) return U.clamp(v, 0, H.max) end

function T.AddHeat(owner, amount)
    if not owner then return 0 end
    local p = T.PlayerData(owner)
    p.heat = cap(p.heat + amount)
    T.TouchPlayer(owner)
    return p.heat
end
function T.GetHeat(owner) return owner and T.PlayerData(owner).heat or 0 end

function T.AddZoneHeat(coords, amount)
    local z = U.zoneAt(coords)
    T.zoneHeat[z.id] = cap((T.zoneHeat[z.id] or 0) + amount)
    return T.zoneHeat[z.id], z
end
function T.GetZoneHeat(coords) return T.zoneHeat[U.zoneAt(coords).id] or 0 end

function T.AddPropertyHeat(propId, amount)
    local p = T.properties[propId]
    if not p then return 0 end
    p.heat = cap(p.heat + amount)
    p.heatDirty = true
    return p.heat
end

-- Probabilité d'alerte (%) pour un niveau de chaleur
function T.AlertChance(heat)
    if heat <= H.safe then return 0 end
    return math.min(H.maxChance, (heat - H.safe) * H.chancePerPoint)
end

-- Tire au sort une alerte police. key = qui (joueur, dealer…) pour le délai entre deux alertes.
-- @return boolean alerte envoyée
function T.MaybeAlert(key, coords, heat, msg)
    local now = os.time()
    if lastAlert[key] and now - lastAlert[key] < H.alertCooldown then return false end
    if math.random() * 100 >= T.AlertChance(heat) then return false end
    lastAlert[key] = now
    local risk = heat >= 70 and 3 or (heat >= 40 and 2 or 1)
    Bridge.AlertPolice(coords, msg, risk)
    return true
end

-- Baisse progressive
CreateThread(function()
    while true do
        Wait(60000)
        if T.ready then
            local d = H.decayPerMinute
            for owner, p in pairs(T.players) do
                if p.heat > 0 then p.heat = math.max(0, p.heat - d) p.dirty = true end
            end
            for id, v in pairs(T.zoneHeat) do T.zoneHeat[id] = math.max(0, v - d) end
            for id, p in pairs(T.properties) do
                if p.heat > 0 then
                    p.heat = math.max(0, p.heat - d)
                    p.heatDirty = true
                end
                if p.heatDirty then
                    p.heatDirty = false
                    MySQL.update('UPDATE `sched_properties` SET `heat_level` = ? WHERE `id` = ?', { math.floor(p.heat * 10) / 10, id })
                end
            end
            for k, t in pairs(lastAlert) do if os.time() - t > 3600 then lastAlert[k] = nil end end
        end
    end
end)
