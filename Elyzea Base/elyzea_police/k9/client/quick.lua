-- =====================================================================
--  ELYZEA K9 - CLIENT : menu rapide du chien (touche K par défaut, /k9rapide)
--  Gros boutons et touches 1 à 9 : sortir le chien, au pied, reste, monter / descendre
--  du véhicule, renifler le véhicule le plus proche (police), mettre à terre, défendre…
--  Le serveur revérifie chaque ordre (mêmes règles que le menu complet).
-- =====================================================================
local Q = { open = false }

function K9C.CloseQuick()
    if not Q.open then return end
    Q.open = false
    K9C.Focus(false)
    K9C.Send('quick', { show = false })
end

function K9C.OpenQuick()
    if Q.open then return K9C.CloseQuick() end
    if K9C.ui or (K9C.target and K9C.target.active) then return end
    if IsPauseMenuActive() or IsEntityDead(PlayerPedId()) then return end
    local d = K9C.dog
    local data = { keys = K9Config.Keys }
    if d and DoesEntityExist(d.ped) then
        data.dog = { name = d.name, side = d.side, inVeh = d.veh ~= nil, mode = d.mode }
    else
        local r = Ely.callback.await('elyzea_k9:open', false)
        if not r or not r.ok then return K9C.Notify(r and r.error or 'Tu n\'as accès à aucun chien.', 'error') end
        data.kennel = {}
        for _, s in ipairs(r.sides or {}) do
            if s.dog then
                data.kennel[#data.kennel + 1] = { side = s.side, name = s.dog.name, injured = s.dog.injured or 0, duty = s.duty, dutyError = s.dutyError }
            end
        end
        if #data.kennel == 0 then
            return K9C.Notify('Tu n\'as pas encore de chien : va voir le PNJ (centre cynophile pour la police, éleveur pour les groupes).', 'inform')
        end
    end
    Q.open = true
    K9C.Focus(true)
    K9C.Send('quick', { show = true, data = data })
end

-- Véhicule le plus proche pour « Renifler le véhicule » (réseau, à portée)
local function sniffTarget()
    local me = PlayerPedId()
    local mc, best, bd = GetEntityCoords(me), nil, K9Config.Target.vehicleDistance
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local dd = #(GetEntityCoords(veh) - mc)
        if dd <= bd and NetworkGetEntityIsNetworked(veh) and veh ~= GetVehiclePedIsIn(me, false) then best, bd = veh, dd end
    end
    return best
end

local function outOfCar(d)
    if d and d.veh then K9C.UnloadVehicle() Wait(350) end
end

local RUN = {
    spawn = function(side) K9C.SpawnDog(side) end,
    store = function() K9C.StoreDog() end,
    load = function() K9C.LoadVehicle() end,
    unload = function() K9C.UnloadVehicle() end,
    reward = function() K9C.Reward() end,
    menu = function() K9C.OpenMenu() end,
    target = function() outOfCar(K9C.dog) K9C.StartTarget() end,
    sniffv = function()
        local veh = sniffTarget()
        if not veh then return K9C.Notify('Aucun véhicule à portée (approche-toi à moins de ' .. math.floor(K9Config.Target.vehicleDistance) .. ' m).', 'error') end
        outOfCar(K9C.dog)
        K9C.Order('sniffv', VehToNet(veh))
    end,
}
for _, id in ipairs({ 'follow', 'stay', 'sit', 'lie', 'come', 'defend', 'search' }) do
    RUN[id] = function()
        if id ~= 'sit' and id ~= 'lie' then outOfCar(K9C.dog) end
        K9C.Order(id)
    end
end
for _, id in ipairs({ 'takedown', 'attack', 'sniffp', 'intim', 'bark', 'track' }) do
    RUN[id] = function() outOfCar(K9C.dog) K9C.StartTarget(id) end
end

RegisterNUICallback('k9_quick', function(b, cb)
    cb({})
    local a, side = tostring(b.action or ''), b.side
    K9C.CloseQuick()
    local fn = RUN[a]
    if fn then CreateThread(function() fn(side) end) end
end)
RegisterNUICallback('k9_quickClose', function(_, cb) cb({}) K9C.CloseQuick() end)

RegisterCommand('k9rapide', function() CreateThread(K9C.OpenQuick) end, false)
RegisterKeyMapping('k9rapide', 'K9 : menu rapide du chien', 'keyboard', K9Config.Keys.quick or 'K')

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and Q.open then K9C.Focus(false) end end)
