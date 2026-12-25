-- =====================================================================
--  ELYZEA TRAFIC · livraisons : GPS, PNJ client ou point de dépôt,
--  animation d'échange. Le serveur vérifie la position et les objets.
-- =====================================================================
local tracked = {}       -- [orderId] = { order, blip, ped, prop, zone }

local function cleanup(id, keepPed)
    local t = tracked[id]
    if not t then return end
    if t.blip and DoesBlipExist(t.blip) then RemoveBlip(t.blip) end
    if t.zone then Bridge.RemoveTargetZone(t.zone) end
    if t.prop and DoesEntityExist(t.prop) then DeleteEntity(t.prop) end
    if t.ped and DoesEntityExist(t.ped) then
        Bridge.RemoveTargetEntity(t.ped)
        if keepPed then
            local ped = t.ped
            TaskWanderStandard(ped, 10.0, 10)
            SetTimeout(15000, function() if DoesEntityExist(ped) then DeleteEntity(ped) end end)
        else
            DeleteEntity(t.ped)
        end
    end
    tracked[id] = nil
end
TC.StopDelivery = function(id) cleanup(id, false) end

local function groundZ(x, y, z)
    local ok, gz = GetGroundZFor_3dCoord(x, y, z + 5.0, false)
    if ok and math.abs(gz - z) < 8.0 then return gz end
    return z
end

local function deliver(id)
    local t = tracked[id]
    if not t then return end
    local o, sp = t.order, t.order.spot
    local me = PlayerPedId()
    if t.ped and DoesEntityExist(t.ped) then
        TaskTurnPedToFaceEntity(me, t.ped, 700)
        Wait(700)
        if TC.LoadDict('mp_common') then
            TaskPlayAnim(me, 'mp_common', 'givetake1_a', 4.0, 4.0, 2000, 49, 0, false, false, false)
            TaskPlayAnim(t.ped, 'mp_common', 'givetake1_b', 4.0, 4.0, 2000, 49, 0, false, false, false)
        end
        Wait(2000)
    else
        if not Bridge.ProgressBar(3500, 'Dépôt du colis…', TC.Anims.pickup) then return end
    end
    ClearPedSecondaryTask(me)
    local ok, res = TC.Call('phone:deliver', id)
    if not ok then return Bridge.Notify(type(res) == 'string' and res or 'Impossible.', 'error') end
    if res.drop then
        Bridge.Notify(('📦 Colis déposé : %d $ à recevoir dans un instant.'):format(res.amount), 'success')
    else
        PlaySoundFrontend(-1, 'PURCHASE', 'HUD_LIQUOR_STORE_SOUNDSET', true)
        Bridge.Notify(('💵 Livraison faite : %d $.'):format(res.amount), 'success')
    end
    cleanup(id, true)
end

local function spawnClient(t)
    local sp = t.order.spot
    local hash = TC.LoadModel(sp.model or 'a_m_y_stbla_02')
    if not hash then return end
    local z = groundZ(sp.x, sp.y, sp.z)
    local ped = CreatePed(4, hash, sp.x, sp.y, z, sp.h or 0.0, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdollFromPlayerImpact(ped, false)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    SetModelAsNoLongerNeeded(hash)
    t.ped = ped
    Bridge.AddTargetEntity(ped, {
        { name = 'deliver', label = ('Remettre %d × %s'):format(t.order.qty, t.order.strainName), icon = '🤝', onSelect = function() deliver(t.order.id) end },
    }, '📦 ' .. t.order.client)
end

local function spawnDrop(t)
    local sp = t.order.spot
    local z = groundZ(sp.x, sp.y, sp.z)
    local hash = TC.LoadModel('prop_drug_package')
    if hash then
        t.prop = CreateObjectNoOffset(hash, sp.x, sp.y, z, false, false, false)
        PlaceObjectOnGroundProperly(t.prop)
        FreezeEntityPosition(t.prop, true)
        SetEntityAlpha(t.prop, 120, false)
        SetModelAsNoLongerNeeded(hash)
    end
    t.zone = 'trafic_drop_' .. t.order.id
    Bridge.AddTargetZone(t.zone, vector3(sp.x, sp.y, z), 2.0, {
        { name = 'drop', label = ('Déposer %d × %s'):format(t.order.qty, t.order.strainName), icon = '📦', onSelect = function() deliver(t.order.id) end },
    }, '📦 Point de dépôt')
end

function TC.TrackDelivery(o)
    if not o or not o.spot then return end
    if tracked[o.id] then tracked[o.id].order = o return end
    local sp = o.spot
    local blip = AddBlipForCoord(sp.x, sp.y, sp.z)
    SetBlipSprite(blip, sp.kind == 'drop' and 501 or 514)
    SetBlipColour(blip, 1)
    SetBlipScale(blip, 0.9)
    SetBlipRoute(blip, true)
    SetBlipRouteColour(blip, 1)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(sp.kind == 'drop' and 'Point de dépôt' or ('RDV : ' .. o.client))
    EndTextCommandSetBlipName(blip)
    tracked[o.id] = { order = o, blip = blip }
    Bridge.Notify(sp.kind == 'drop' and '📍 Point de dépôt ajouté au GPS.' or ('📍 Rendez-vous avec %s ajouté au GPS.'):format(o.client), 'inform')
end

function TC.FocusDelivery(id)
    local t = tracked[tonumber(id)]
    if t and t.order.spot then SetNewWaypoint(t.order.spot.x, t.order.spot.y) end
end

-- PNJ / colis seulement à moins de 90 m ; fin de délai = nettoyage
CreateThread(function()
    while true do
        Wait(1000)
        local pos = GetEntityCoords(PlayerPedId())
        local now = GetCloudTimeAsInt()
        for id, t in pairs(tracked) do
            local sp = t.order.spot
            if t.order.deadline and now > t.order.deadline + 30 then
                cleanup(id, false)
            else
                local d = #(pos - vector3(sp.x, sp.y, sp.z))
                if d < 90.0 and not t.ped and not t.zone then
                    if sp.kind == 'drop' then spawnDrop(t) else spawnClient(t) end
                elseif d > 140.0 and (t.ped or t.zone) then
                    if t.ped and DoesEntityExist(t.ped) then Bridge.RemoveTargetEntity(t.ped) DeleteEntity(t.ped) end
                    if t.zone then Bridge.RemoveTargetZone(t.zone) end
                    if t.prop and DoesEntityExist(t.prop) then DeleteEntity(t.prop) end
                    t.ped, t.zone, t.prop = nil, nil, nil
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(tracked) do cleanup(id, false) end
end)
