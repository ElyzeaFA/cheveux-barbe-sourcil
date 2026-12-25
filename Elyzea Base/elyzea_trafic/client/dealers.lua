-- =====================================================================
--  ELYZEA TRAFIC · dealers PNJ (client) : PNJ affichés à proximité,
--  recrutement aux emplacements, panneau de gestion.
-- =====================================================================
local peds = {}          -- [id] = ped
local currentDealer = nil

local function despawn(id)
    local ped = peds[id]
    if ped and DoesEntityExist(ped) then Bridge.RemoveTargetEntity(ped) DeleteEntity(ped) end
    peds[id] = nil
end

local function openDealer(id)
    local info, why = TC.Call('dealer:info', id)
    if type(info) ~= 'table' then return Bridge.Notify(why or 'Impossible.', 'error') end
    currentDealer = id
    TraficUI.Open('dealer', info)
end

local function spawn(id, d)
    local hash = TC.LoadModel(d.model)
    if not hash then return end
    local ped = CreatePed(4, hash, d.x, d.y, d.z - 1.0, d.h or 0.0, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    TaskStartScenarioInPlace(ped, d.active and 'WORLD_HUMAN_DRUG_DEALER' or 'WORLD_HUMAN_STAND_MOBILE', 0, true)
    SetModelAsNoLongerNeeded(hash)
    peds[id] = ped
    Bridge.AddTargetEntity(ped, {
        { name = 'manage', label = '💼 Gérer mon dealer', icon = '💼', canInteract = function() return d.mine end, onSelect = function() openDealer(id) end },
        { name = 'arrest', label = '🚔 Interpeller le dealer', icon = '🚔', canInteract = function() return not d.mine and TC.IsPolice() end,
          onSelect = function()
              if Bridge.ProgressBar(5000, 'Interpellation…', { scenario = 'CODE_HUMAN_MEDIC_TEND_TO_DEAD' }) then TC.Do('dealer:arrest', id) end
              ClearPedTasks(PlayerPedId())
          end },
    }, d.mine and '💼 Mon dealer' or '🧍 Dealer')
end

TC.OnDealers = function(map)
    for id in pairs(peds) do despawn(id) end
    W.dealers = map
end
TC.OnDealer = function(id, d)
    W.dealers[id] = d
    despawn(id)
end

CreateThread(function()
    while true do
        Wait(1000)
        local pos = GetEntityCoords(PlayerPedId())
        local r = Config.Interact.streamRadius
        for id, d in pairs(W.dealers) do
            local near = #(pos - vector3(d.x, d.y, d.z)) < r
            if near and not peds[id] then spawn(id, d)
            elseif not near and peds[id] then despawn(id) end
        end
        for id in pairs(peds) do if not W.dealers[id] then despawn(id) end end
    end
end)

-- Emplacements de recrutement
local function spotTaken(sp)
    for _, d in pairs(W.dealers) do
        if #(vector3(d.x, d.y, d.z) - sp.coords) < 2.0 then return true end
    end
    return false
end

CreateThread(function()
    Wait(2000)
    for _, sp in ipairs(Config.Dealers.spots) do
        Bridge.AddTargetZone('trafic_dealer_spot_' .. sp.id, sp.coords, 2.0, {
            { name = 'hire', label = ('Recruter un dealer ici (%d $)'):format(Config.Dealers.hireCost), icon = '🧍',
              canInteract = function() return not spotTaken(sp) end,
              onSelect = function()
                  local info = TC.Call('dealer:spotInfo', sp.id)
                  if type(info) ~= 'table' then return end
                  TraficUI.Open('hire', info)
                  currentDealer = sp.id
              end },
        }, '🧍 Coin de deal : ' .. sp.label)
    end
end)

TraficUI.On('hire', function(action)
    if action == 'hire' then
        TraficUI.Close()
        TC.Do('dealer:hire', currentDealer)
    end
    return { ok = true }
end)

TraficUI.On('dealer', function(action, a)
    local id = currentDealer
    if action == 'deposit' then
        local ok, res = TC.Call('dealer:deposit', id, a.slot, a.qty)
        if not ok then return { ok = false, msg = res } end
        return { ok = true, info = res }
    elseif action == 'withdraw' then
        local ok, res = TC.Call('dealer:withdraw', id, a.index, a.qty)
        if not ok then return { ok = false, msg = res } end
        return { ok = true, info = res }
    elseif action == 'toggle' then
        local ok, res = TC.Call('dealer:toggle', id)
        return { ok = ok == true, info = ok and res or nil }
    elseif action == 'collect' or action == 'fire' then
        local ok, res = TC.Call('dealer:' .. action, id)
        if type(res) == 'string' then Bridge.Notify(res, ok and 'success' or 'error') end
        if ok and action == 'fire' then TraficUI.Close() return { ok = true } end
        local info = TC.Call('dealer:info', id)
        return { ok = ok == true, info = type(info) == 'table' and info or nil }
    end
    return { ok = false }
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(peds) do despawn(id) end
end)
