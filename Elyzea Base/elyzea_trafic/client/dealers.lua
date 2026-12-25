-- =====================================================================
--  ELYZEA TRAFIC · dealers PNJ (client) : PNJ affichés à proximité,
--  recrutement aux emplacements, panneau de gestion.
-- =====================================================================
local peds = {}          -- [id] = ped
local currentDealer = nil
local busy = {}          -- [id] = true pendant un braquage ou une fuite (le PNJ n'est pas recréé)
local R = Config.Dealers.robbery or {}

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
        { name = 'rob', label = '🔫 Dépouiller le dealer', icon = '🔫',
          canInteract = function()
              if not R.enabled or d.mine or busy[id] or TC.IsPolice() then return false end
              return not R.requireWeapon or IsPedArmed(PlayerPedId(), 7)
          end,
          onSelect = function() TC.RobDealer(id) end },
    }, d.mine and (d.group and '👥 Dealer du groupe' or '💼 Mon dealer') or '🧍 Dealer')
end

-- ---------------------------------------------------------------- dépouiller un dealer
local function restore(id, delay)
    SetTimeout(delay, function() busy[id] = nil despawn(id) end)   -- recréé à sa place par la boucle d'affichage
end

function TC.RobDealer(id)
    local ped = peds[id]
    if not ped or busy[id] then return end
    local ok, res = TC.Call('dealer:robStart', id)
    if not ok then return Bridge.Notify(type(res) == 'string' and res or 'Impossible.', 'error') end
    busy[id] = true
    local me = PlayerPedId()
    FreezeEntityPosition(ped, false)
    ClearPedTasksImmediately(ped)
    TaskHandsUp(ped, res.seconds * 1000 + 2000, me, -1, true)
    TaskTurnPedToFaceEntity(me, ped, 600)
    local done = Bridge.ProgressBar(res.seconds * 1000, 'Tu menaces le dealer…', nil)
    if not done then
        TriggerServerEvent('trafic:robAbort')
        Bridge.Notify('Tu as lâché l\'affaire.', 'inform')
        return restore(id, 1500)
    end
    local ok2, out = TC.Call('dealer:robFinish', res.token)
    if not ok2 or type(out) ~= 'table' then
        Bridge.Notify(type(out) == 'string' and out or 'Raté.', 'error')
        if DoesEntityExist(ped) then TaskSmartFleePed(ped, me, 120.0, 15000, false, false) end
        return restore(id, 20000)
    end
    if out.outcome == 'give' then
        if DoesEntityExist(ped) and TC.LoadDict('mp_common') then
            ClearPedTasks(ped)
            TaskPlayAnim(ped, 'mp_common', 'givetake1_b', 4.0, 4.0, 2000, 49, 0, false, false, false)
            TaskPlayAnim(me, 'mp_common', 'givetake1_a', 4.0, 4.0, 2000, 49, 0, false, false, false)
        end
        local txt = ('💰 Il cède : %d unité(s) et %d $ sale.'):format(out.units, out.cash)
        if out.left > 0 then txt = txt .. (' %d unité(s) laissées : plus de place.'):format(out.left) end
        Bridge.Notify(txt, 'success')
        SetTimeout(2200, function() if DoesEntityExist(ped) then TaskCower(ped, 8000) end end)
        restore(id, 12000)
    elseif out.outcome == 'flee' then
        if DoesEntityExist(ped) then ClearPedTasks(ped) TaskSmartFleePed(ped, me, 150.0, 20000, false, false) end
        Bridge.Notify(out.cash > 0 and ('🏃 Il s\'enfuit en lâchant %d $.'):format(out.cash) or '🏃 Il s\'enfuit les mains vides.', 'inform')
        restore(id, 25000)
    else
        if DoesEntityExist(ped) then
            ClearPedTasks(ped)
            TaskTurnPedToFaceEntity(ped, me, 1000)
            if TC.LoadDict('gestures@m@standing@casual') then
                TaskPlayAnim(ped, 'gestures@m@standing@casual', 'gesture_no_way', 4.0, 4.0, 2500, 48, 0, false, false, false)
            end
        end
        Bridge.Notify('💪 Il refuse et appelle ses gars. Tu repars bredouille.', 'error')
        restore(id, 6000)
    end
end

-- Alerte du propriétaire et de son groupe : point clignotant sur la carte
local robBlips = {}
RegisterNetEvent('trafic:dealerRobbed', function(a)
    if type(a) ~= 'table' then return end
    local b = AddBlipForCoord(a.x + 0.0, a.y + 0.0, a.z + 0.0)
    SetBlipSprite(b, 156)
    SetBlipColour(b, 1)
    SetBlipScale(b, 1.0)
    SetBlipFlashes(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Dealer braqué : ' .. tostring(a.label))
    EndTextCommandSetBlipName(b)
    robBlips[#robBlips + 1] = b
    PlaySoundFrontend(-1, 'Beep_Red', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', true)
    Bridge.Notify(('🔫 Ton dealer de %s se fait braquer ! (point rouge sur la carte)'):format(tostring(a.label)), 'error')
    SetTimeout((tonumber(a.seconds) or 180) * 1000, function() if DoesBlipExist(b) then RemoveBlip(b) end end)
end)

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
            elseif not near and peds[id] and not busy[id] then despawn(id) end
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
    for _, b in ipairs(robBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
