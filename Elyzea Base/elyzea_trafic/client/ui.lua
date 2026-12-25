-- =====================================================================
--  ELYZEA TRAFIC · interface (NUI) : ouverture des vues, focus, actions,
--  menu de choix, mini-jeu de précision.
-- =====================================================================
TraficUI = {}
local current = nil          -- vue ouverte ('phone', 'panel', 'choice', 'minigame')
local handlers = {}          -- [vue] = function(action, args) -> réponse
local choiceCb = nil
local gamePromise = nil
local inputPromise = nil

function TraficUI.IsOpen() return current ~= nil end
function TraficUI.Current() return current end

function TraficUI.Open(view, data)
    current = view
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', view = view, data = data })
end
function TraficUI.Update(view, data)
    if current ~= view then return end
    SendNUIMessage({ action = 'update', view = view, data = data })
end
function TraficUI.Push(kind, data) SendNUIMessage({ action = kind, data = data }) end
function TraficUI.Close()
    if not current then return end
    current = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

-- Actions envoyées par l'interface : TraficUI.On('phone', function(action, args) ... return réponse end)
function TraficUI.On(view, fn) handlers[view] = fn end

RegisterNUICallback('action', function(body, cb)
    local fn = handlers[body and body.view or '']
    if not fn then return cb({ ok = false }) end
    local ok, res = pcall(fn, body.action, body.args or {})
    if not ok then print(('^1[elyzea_trafic] interface : %s^0'):format(tostring(res))) return cb({ ok = false }) end
    cb(res or { ok = true })
end)

RegisterNUICallback('close', function(_, cb)
    local was = current
    current = nil
    SetNuiFocus(false, false)
    if was == 'choice' and choiceCb then local f = choiceCb choiceCb = nil f(nil) end
    if was == 'minigame' and gamePromise then local p = gamePromise gamePromise = nil p:resolve(0) end
    if was == 'input' and inputPromise then local p = inputPromise inputPromise = nil p:resolve(nil) end
    cb('ok')
end)

-- ---------------------------------------------------------------- menu de choix (repli sans ox_target)
function TraficUI.Choice(title, choices, cb)
    choiceCb = cb
    TraficUI.Open('choice', { title = title, choices = choices })
end
RegisterNUICallback('choice', function(body, cb)
    cb('ok')
    local f = choiceCb
    choiceCb = nil
    current = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if f then CreateThread(function() f(body and body.id) end) end
end)

-- ---------------------------------------------------------------- mini-jeu de précision
-- Arrêter le curseur dans la zone verte. Renvoie un score de 0 à 1 (bloquant).
function TraficUI.Minigame(label, difficulty)
    gamePromise = promise.new()
    local p = gamePromise
    current = 'minigame'
    SetNuiFocus(true, false)
    SendNUIMessage({ action = 'open', view = 'minigame', data = { label = label, difficulty = difficulty or 1.0 } })
    SetTimeout(20000, function() if gamePromise == p then gamePromise = nil current = nil SetNuiFocus(false, false) SendNUIMessage({ action = 'close' }) p:resolve(0) end end)
    local score = Citizen.Await(p)
    return U.clamp(tonumber(score) or 0, 0, 1)
end
RegisterNUICallback('minigame', function(body, cb)
    cb('ok')
    local p = gamePromise
    gamePromise = nil
    current = nil
    SetNuiFocus(false, false)
    if p then p:resolve(tonumber(body and body.score) or 0) end
end)

-- Saisie de texte (nom de variété, montant)
function TraficUI.Input(title, placeholder, default, kind)
    inputPromise = promise.new()
    local p = inputPromise
    current = 'input'
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', view = 'input', data = { title = title, placeholder = placeholder, value = default, kind = kind } })
    local v = Citizen.Await(p)
    return v
end
RegisterNUICallback('input', function(body, cb)
    cb('ok')
    local p = inputPromise
    inputPromise = nil
    current = nil
    SetNuiFocus(false, false)
    if p then p:resolve(body and body.value or nil) end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and current then SetNuiFocus(false, false) end
end)
