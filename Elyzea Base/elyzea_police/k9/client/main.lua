-- Interface du K9 : page html/k9/index.html chargée dans un cadre de la page de la police
-- (messages transmis par html/frames_bridge.js, enveloppe « __k9 »).
function K9NUI(m) SendNUIMessage({ __k9 = m }) end

-- =====================================================================
--  ELYZEA K9 - CLIENT : état, menu (NUI), touches, outils
-- =====================================================================
K9C = {
    dog = nil,          -- chien sorti : { side, id, ped, netId, name, effects, mode, task, ... }
    menu = nil,         -- données du menu ouvert
    side = nil,         -- côté affiché dans le menu
    ui = false,
}

function K9C.Notify(msg, kind) Ely.notify({ title = 'K9', description = msg, type = kind or 'inform' }) end
RegisterNetEvent('elyzea_k9:client:notify', function(msg, kind) K9C.Notify(msg, kind) end)

function K9C.LoadModel(model, timeout)
    local hash = type(model) == 'string' and joaat(model) or model
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then return nil end
    RequestModel(hash)
    local t = GetGameTimer() + (timeout or 8000)
    while not HasModelLoaded(hash) do
        if GetGameTimer() > t then return nil end
        Wait(0)
    end
    return hash
end
function K9C.LoadDict(dict)
    if not DoesAnimDictExist(dict) then return false end
    RequestAnimDict(dict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(0) end
    return HasAnimDictLoaded(dict)
end
function K9C.Ground(x, y, z)
    for _, dz in ipairs({ 1.5, 5.0, 25.0 }) do
        local ok, gz = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, z + dz, false)
        if ok and gz and math.abs(gz - z) < dz + 2.0 then return gz end
    end
end
-- Les modèles « addon » absents du jeu sont grisés dans le menu
function K9C.ModelAvailable(model) local h = joaat(model) return IsModelInCdimage(h) and IsModelValid(h) end

-- ---------------------------------------------------------------------
--  Menu
-- ---------------------------------------------------------------------
local function send(action, data) K9NUI({ action = action, data = data }) end
K9C.Send = send

-- Curseur : passe par le gestionnaire de la police (même page), jamais repris par un autre écran
function K9C.Focus(on)
    if type(PoliceC) == 'table' and PoliceC.Focus then return PoliceC.Focus('k9', on == true) end
    SetNuiFocus(on, on)
end

-- prefer : côté affiché d'abord ('police' | 'gang'), ex. depuis le PNJ du centre cynophile
function K9C.OpenMenu(prefer)
    if K9C.ui then return end
    if K9C.target and K9C.target.active then return end
    if K9C.CloseQuick then K9C.CloseQuick() end
    local r = Ely.callback.await('elyzea_k9:open', false)
    if not r or not r.ok then return K9C.Notify(r and r.error or 'Menu indisponible.', 'error') end
    for _, b in ipairs(r.breeds) do b.available = K9C.ModelAvailable(b.model) end
    r.active = K9C.dog and { side = K9C.dog.side, mode = K9C.dog.mode } or nil
    r.keys = K9Config.Keys
    r.prefer = prefer
    r.only = prefer   -- ouvert depuis un PNJ : un seul côté (police OU groupe)
    K9C.menu = r
    K9C.ui = true
    K9C.Focus(true)
    send('open', r)
end
function K9C.CloseMenu()
    if not K9C.ui then return end
    K9C.ui = false
    K9C.Focus(false)
    send('close')
    if K9C.StopPreview then K9C.StopPreview() end
end
RegisterNUICallback('k9_close', function(_, cb) cb({}) K9C.CloseMenu() end)

RegisterCommand('k9', function() K9C.OpenMenu() end, false)
RegisterKeyMapping('k9', 'K9 : menu du chien', 'keyboard', K9Config.Keys.menu)
RegisterCommand('k9cible', function() if K9C.StartTarget then K9C.StartTarget() end end, false)
RegisterKeyMapping('k9cible', 'K9 : mode ciblage (molette, E, Échap)', 'keyboard', K9Config.Keys.target)

-- Actions du menu
RegisterNUICallback('k9_create', function(d, cb)
    local ok, res = Ely.callback.await('elyzea_k9:create', false, d.side, d.breed, d.specialty, d.name)
    if K9C.StopPreview then K9C.StopPreview() end
    cb({ ok = ok, error = not ok and res or nil, dog = ok and res or nil })
end)
RegisterNUICallback('k9_rename', function(d, cb)
    local ok, res = Ely.callback.await('elyzea_k9:rename', false, d.side, d.name)
    if ok and K9C.dog and K9C.dog.side == d.side then K9C.dog.name = res.name end
    cb({ ok = ok, error = not ok and res or nil, dog = ok and res or nil })
end)
RegisterNUICallback('k9_upgrade', function(d, cb)
    local ok, res = Ely.callback.await('elyzea_k9:upgrade', false, d.side, d.skill)
    if ok then PlaySoundFrontend(-1, 'MEDAL_UP', 'HUD_MINI_GAME_SOUNDSET', true) end
    cb({ ok = ok, error = not ok and res or nil, dog = ok and res or nil })
end)
RegisterNUICallback('k9_spawn', function(d, cb)
    cb({})
    K9C.CloseMenu()
    CreateThread(function() K9C.SpawnDog(d.side) end)
end)
RegisterNUICallback('k9_store', function(_, cb)
    cb({})
    K9C.CloseMenu()
    CreateThread(function() K9C.StoreDog() end)
end)
RegisterNUICallback('k9_order', function(d, cb)
    cb({})
    K9C.CloseMenu()
    local o = K9.Order(d.order)
    if not o then return end
    CreateThread(function()
        if o.target == 'none' then K9C.Order(o.id) else K9C.StartTarget(o.id) end
    end)
end)
RegisterNUICallback('k9_reward', function(_, cb) cb({}) K9C.CloseMenu() CreateThread(function() K9C.Reward() end) end)
RegisterNUICallback('k9_exercise', function(d, cb)
    cb({})
    K9C.CloseMenu()
    CreateThread(function() K9C.StartExercise(d.id) end)
end)
RegisterNUICallback('k9_preview', function(d, cb) cb({}) if K9C.Preview then K9C.Preview(d.model) end end)
RegisterNUICallback('k9_previewRotate', function(d, cb) cb({}) if K9C.PreviewRotate then K9C.PreviewRotate(tonumber(d.deg) or 30) end end)
RegisterNUICallback('k9_previewStop', function(_, cb) cb({}) if K9C.StopPreview then K9C.StopPreview() end end)

-- Mises à jour du chien (expérience, niveau) pendant que le menu est ouvert
RegisterNetEvent('elyzea_k9:client:dogUpdate', function(dog)
    if K9C.dog and dog and dog.id == K9C.dog.id then K9C.dog.name = dog.name end
    if K9C.ui then send('dog', dog) end
end)
RegisterNetEvent('elyzea_k9:client:levelUp', function()
    PlaySoundFrontend(-1, 'RANK_UP', 'HUD_AWARDS', true)
end)

-- ---------------------------------------------------------------------
--  Petit affichage d'aide (exercices, pistage)
-- ---------------------------------------------------------------------
function K9C.Hud(data) send('hud', data) end
function K9C.HudHide() send('hud', { show = false }) end
