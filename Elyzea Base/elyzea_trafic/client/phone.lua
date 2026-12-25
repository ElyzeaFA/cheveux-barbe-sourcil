-- =====================================================================
--  ELYZEA TRAFIC · téléphone jetable (client)
--  Objet « burner_phone » (Utiliser) ou /burner. Le serveur vérifie l'objet.
-- =====================================================================
local phoneOpen = false

local function openPhone()
    if TraficUI.IsOpen() then return end
    local ok, data = TC.Call('phone:open')
    if not ok then return Bridge.Notify(type(data) == 'string' and data or 'Téléphone indisponible.', 'error') end
    phoneOpen = true
    for _, o in ipairs(data.orders or {}) do
        if o.status == 'accepted' and TC.TrackDelivery then TC.TrackDelivery(o) end
    end
    TraficUI.Open('phone', data)
    -- petite animation de téléphone
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) and TC.LoadDict('cellphone@') then TaskPlayAnim(ped, 'cellphone@', 'cellphone_text_read_base', 3.0, 3.0, -1, 49, 0, false, false, false) end
    CreateThread(function()
        while TraficUI.Current() == 'phone' do Wait(300) end
        phoneOpen = false
        StopAnimTask(PlayerPedId(), 'cellphone@', 'cellphone_text_read_base', 1.0)
    end)
end
TC.OpenPhone = openPhone

RegisterNetEvent('trafic:openPhone', function() openPhone() end)
RegisterCommand(Config.Phone.command, function() openPhone() end, false)
if Config.Phone.key and Config.Phone.key ~= '' then
    RegisterKeyMapping(Config.Phone.command, 'Téléphone jetable (trafic)', 'keyboard', Config.Phone.key)
end

-- ---------------------------------------------------------------- notifications entrantes
RegisterNetEvent('trafic:phoneMessage', function(msg)
    if TraficUI.Current() == 'phone' then
        TraficUI.Push('phoneMessage', msg)
    elseif msg.from ~= 'me' then
        PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
        local who = msg.client and (msg.client .. ' : ') or ''
        Bridge.Notify(('📱 %s%s'):format(who, msg.text), 'inform')
    end
end)

RegisterNetEvent('trafic:phoneOrder', function(id, order)
    if TraficUI.Current() == 'phone' then TraficUI.Push('phoneOrder', { id = id, order = order }) end
    if not order and TC.StopDelivery then TC.StopDelivery(id) end
end)

-- ---------------------------------------------------------------- prospection : échantillon à un passant
local function nearestPed()
    local me = PlayerPedId()
    local pos = GetEntityCoords(me)
    local best, bestD
    local handle, ped = FindFirstPed()
    local ok = true
    repeat
        if ped ~= me and DoesEntityExist(ped) and not IsPedAPlayer(ped) and not IsPedDeadOrDying(ped, true) and not IsPedInAnyVehicle(ped, false)
            and IsPedHuman(ped) then
            local d = #(GetEntityCoords(ped) - pos)
            if d < 3.0 and (not bestD or d < bestD) then best, bestD = ped, d end
        end
        ok, ped = FindNextPed(handle)
    until not ok
    EndFindPed(handle)
    return best
end

local function giveSample(slot)
    local ped = nearestPed()
    if not ped then return Bridge.Notify('Approche-toi d\'un passant (moins de 3 m).', 'error') end
    local me = PlayerPedId()
    TaskTurnPedToFaceEntity(me, ped, 800)
    ClearPedTasks(ped)
    TaskTurnPedToFaceEntity(ped, me, 800)
    Wait(800)
    if TC.LoadDict('mp_common') then
        TaskPlayAnim(me, 'mp_common', 'givetake1_a', 4.0, 4.0, 2000, 49, 0, false, false, false)
        TaskPlayAnim(ped, 'mp_common', 'givetake1_b', 4.0, 4.0, 2000, 49, 0, false, false, false)
    end
    Wait(2000)
    local ok, res = TC.Call('phone:sample', slot)
    if not ok then return Bridge.Notify(type(res) == 'string' and res or 'Impossible.', 'error') end
    if res.won then
        Bridge.Notify(('🤝 %s prend ton numéro : nouveau client ! (%d %% de chances)'):format(res.name, res.chance), 'success')
    else
        Bridge.Notify(('Le passant n\'est pas intéressé (%d %% de chances).'):format(res.chance), 'inform')
    end
    TaskWanderStandard(ped, 10.0, 10)
end

-- ---------------------------------------------------------------- actions de l'interface
TraficUI.On('phone', function(action, a)
    if action == 'refresh' then
        local ok, data = TC.Call('phone:open')
        return { ok = ok == true, data = ok and data or nil }
    elseif action == 'accept' then
        local ok, res = TC.Call('phone:accept', a.id)
        if not ok then return { ok = false, msg = res } end
        if TC.TrackDelivery then TC.TrackDelivery(res) end
        return { ok = true, order = res }
    elseif action == 'refuse' then
        local ok, res = TC.Call('phone:refuse', a.id)
        return { ok = ok == true, msg = res }
    elseif action == 'counter' then
        local ok, res = TC.Call('phone:counter', a.id, a.price)
        if not ok then return { ok = false, msg = res } end
        if res.accepted and TC.TrackDelivery then TC.TrackDelivery(res.order) end
        return { ok = true, accepted = res.accepted, order = res.order }
    elseif action == 'setPrice' then
        local ok, res = TC.Call('phone:setPrice', a.key, a.price)
        return { ok = ok == true, price = ok and res or nil, msg = not ok and res or nil }
    elseif action == 'rename' then
        local ok, res = TC.Call('phone:rename', a.key, a.name)
        return { ok = ok == true, name = ok and res or nil, msg = not ok and res or nil }
    elseif action == 'gps' then
        if TC.FocusDelivery then TC.FocusDelivery(a.id) end
        return { ok = true }
    elseif action == 'sample' then
        TraficUI.Close()
        CreateThread(function() giveSample(a.slot) end)
        return { ok = true }
    end
    return { ok = false }
end)
