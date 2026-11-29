-- =====================================================================
--  ELYZEA K9 - CLIENT : centre cynophile (PNJ policier)
--  Les PNJ n'existent que près du joueur (GlobalState.k9Trainers, posés par le staff : /k9_pnj).
--  E à côté : un agent formé choisit son chien (le serveur revérifie formation et distance).
-- =====================================================================
local T = K9Config.Trainer
local peds = {}          -- [id] = ped

local function Spawn(t)
    local model = joaat(T.model)
    if not IsModelInCdimage(model) then return nil end
    RequestModel(model)
    local until_ = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < until_ do Wait(50) end
    if not HasModelLoaded(model) then return nil end
    local ped = CreatePed(4, model, t.x, t.y, t.z, t.h or 0.0, false, true)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return nil end
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    if T.scenario and T.scenario ~= '' then TaskStartScenarioInPlace(ped, T.scenario, 0, true) end
    return ped
end
local function Remove(id)
    local ped = peds[id]
    if ped and DoesEntityExist(ped) then DeleteEntity(ped) end
    peds[id] = nil
end

local function Help(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local busy = false
local function Interact(side)
    if busy then return end
    busy = true
    local r = Ely.callback.await('elyzea_k9:trainer', false, side or 'police')
    busy = false
    if not r or not r.ok then return K9C.Notify(r and r.error or 'Centre cynophile indisponible.', 'error') end
    K9C.OpenMenu(r.side or side)
end
-- PNJ posé avec l'éditeur de map d'admin_menu (rôle « Chiens K9 ») : E → choisir son chien
RegisterNetEvent('elyzea_k9:client:trainerNpc', function(_, side)
    CreateThread(function() Interact(side == 'gang' and 'gang' or 'police') end)
end)

CreateThread(function()
    if not T.enabled then return end
    while true do
        local list = GlobalState.k9Trainers or {}
        local pos = GetEntityCoords(PlayerPedId())
        local seen, near = {}, nil
        for _, t in ipairs(list) do
            seen[t.id] = true
            local d = #(pos - vector3(t.x, t.y, t.z))
            if d <= (T.spawnDistance or 80.0) then
                if not peds[t.id] or not DoesEntityExist(peds[t.id]) then peds[t.id] = Spawn(t) end
            elseif peds[t.id] then Remove(t.id) end
            if d <= (T.distance or 2.2) + 1.0 and (not near or d < near.d) then near = { t = t, d = d } end
        end
        for id in pairs(peds) do if not seen[id] then Remove(id) end end
        if near and not K9C.ui then
            -- Boucle rapide tant qu'on est à côté (aide à l'écran + touche E)
            local stop = GetGameTimer() + 1000
            while GetGameTimer() < stop do
                Help(('~INPUT_CONTEXT~ %s : choisir mon chien'):format(near.t.name or T.defaultName))
                if IsControlJustReleased(0, 38) then Interact('police') break end
                Wait(0)
            end
        else
            Wait(near and 500 or 1000)
        end
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for id in pairs(peds) do Remove(id) end
end)
