-- =====================================================================
--  LSPD ELYZEA - client terrain : carnet de PV, éthylotest (mini-jeu),
--  insigne et carte professionnelle (regarder / présenter).
-- =====================================================================
local function Field(op, d) return Ely.callback.await('lspd:field', false, op, d or {}) or { error = 'Pas de réponse du serveur.' } end

local function Overlay(name, payload)
    LC.ui = name
    LC.Focus(true)
    payload = payload or {}
    payload.action = 'overlay'
    payload.name = name
    SendNUIMessage(payload)
end

local function Scenario(name, on)
    local ped = PlayerPedId()
    if on then TaskStartScenarioInPlace(ped, name, 0, true) else ClearPedTasks(ped) end
end

-- Carnet de PV (objet carnet_pv + crayon)
RegisterNetEvent('elyzea_lspd:client:pv', function()
    if LC.open or LC.ui then return end
    local r = Field('pvOpen')
    if r.error then return LC.Notify(r.error, 'error') end
    r.place = LC.Street()
    Scenario('CODE_HUMAN_MEDIC_TIME_OF_DEATH', true)
    Overlay('pv', { data = r })
end)

RegisterNUICallback('field', function(body, cb)
    local op = tostring(body.op)
    local d = type(body.data) == 'table' and body.data or {}
    if op == 'pv' or op == 'alcoEnd' then d.place = LC.Street() end
    local r = Field(op, d)
    if op == 'pv' and r.ok then Scenario(nil, false) end
    cb(r)
end)

RegisterNUICallback('overlayClosed', function(body, cb)
    cb({})
    if body.name == 'pv' or body.name == 'alco' then Scenario(nil, false) end
    LC.ui = nil
    if not LC.open and not LC.admin then LC.Focus(false) end
end)

-- Éthylotest
RegisterNetEvent('elyzea_lspd:client:alcotest', function()
    if LC.open or LC.ui then return end
    local r = Field('alcoStart')
    if r.error then return LC.Notify(r.error, 'error') end
    Overlay('alco', { data = r })
end)

-- Personne contrôlée : elle souffle dans l'appareil
RegisterNetEvent('elyzea_lspd:client:alcoTarget', function(ms)
    LC.Notify('Un agent vous fait souffler dans un éthylotest.', 'inform')
    local ped = PlayerPedId()
    RequestAnimDict('mp_player_intdrink')
    local t = GetGameTimer() + 1000
    while not HasAnimDictLoaded('mp_player_intdrink') and GetGameTimer() < t do Wait(10) end
    if HasAnimDictLoaded('mp_player_intdrink') then TaskPlayAnim(ped, 'mp_player_intdrink', 'loop_bottle', 3.0, 3.0, math.min(tonumber(ms) or 4000, 8000), 49, 0, false, false, false) end
end)

-- Insigne / carte : regarder, présenter, ou carte présentée par quelqu'un
RegisterNetEvent('elyzea_lspd:client:card', function(p, from)
    if type(p) ~= 'table' then return end
    if LC.open then return end
    LC.ui = 'card'
    if from == nil then LC.Focus(true) end
    SendNUIMessage({ action = 'overlay', name = 'card', data = p, shown = from ~= nil })
    if from ~= nil then
        -- Carte présentée : affichage sans prendre la souris, disparaît seule
        SetTimeout(8000, function() if LC.ui == 'card' then SendNUIMessage({ action = 'overlayHide', name = 'card' }) LC.ui = nil end end)
    end
end)
