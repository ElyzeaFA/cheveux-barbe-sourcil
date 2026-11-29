-- Interface du LSPD : page html/lspd/index.html chargée dans un cadre de la page de la police.
-- Les messages lui sont transmis par html/lspd_bridge.js (enveloppe « __lspd »).
function LspdNUI(m) SendNUIMessage({ __lspd = m }) end

-- =====================================================================
--  LSPD ELYZEA - client : ordinateurs (E), interface LSPD-OS, staff
--  (/lspd_admin), pellicule photo (/lspd_photo). Aucune décision ici :
--  le client transmet, le serveur vérifie tout.
-- =====================================================================
LC = { open = nil, admin = false, ui = nil }
local ANIM = { dict = 'anim@heists@prison_heiststation@cop_reactions', clip = 'cop_b_idle' }

function LC.Notify(text, kind) pcall(function() exports.elyzea_core:Notify(text, kind or 'inform', nil, 'LSPD') end) end

local function Focus(on)
    if type(PoliceC) == 'table' and PoliceC.Focus then return PoliceC.Focus('lspd', on == true) end
    SetNuiFocus(on, on)
    SetNuiFocusKeepInput(false)
end
LC.Focus = Focus

local function Anim(on)
    local ped = PlayerPedId()
    if on then
        RequestAnimDict(ANIM.dict)
        local t = GetGameTimer() + 1500
        while not HasAnimDictLoaded(ANIM.dict) and GetGameTimer() < t do Wait(10) end
        if HasAnimDictLoaded(ANIM.dict) then TaskPlayAnim(ped, ANIM.dict, ANIM.clip, 3.0, 3.0, -1, 49, 0, false, false, false) end
    else
        StopAnimTask(ped, ANIM.dict, ANIM.clip, 1.0)
    end
end

local function Street()
    local c = GetEntityCoords(PlayerPedId())
    local s1, s2 = GetStreetNameAtCoord(c.x, c.y, c.z)
    local a, b = GetStreetNameFromHashKey(s1), s2 ~= 0 and GetStreetNameFromHashKey(s2) or nil
    return b and b ~= '' and (a .. ' / ' .. b) or a
end
LC.Street = Street

-- ---------------------------------------------------------------------
-- Ordinateurs
-- ---------------------------------------------------------------------
local function CloseOS(silent)
    if not LC.open and not LC.admin then return end
    if LC.open and not silent then Ely.callback('lspd:req', false, nil, 'close', {}) end
    LC.open, LC.admin = nil, false
    Focus(false)
    Anim(false)
    LspdNUI({ action = 'os', show = false })
end
LC.CloseOS = CloseOS

local function OpenOS(pc)
    if LC.open or LC.ui then return end
    local r = Ely.callback.await('lspd:req', false, 'open', { computer = pc.id })
    if type(r) ~= 'table' or r.error then return LC.Notify(r and r.error or 'L\'ordinateur ne répond pas.', 'error') end
    LC.open = pc
    Focus(true)
    Anim(true)
    LspdNUI({ action = 'os', show = true, screen = r.screen, computer = r.computer, name = r.name, login = r.login })
    -- On quitte le poste : session verrouillée, interface fermée
    CreateThread(function()
        while LC.open == pc do
            local d = #(GetEntityCoords(PlayerPedId()) - vector3(pc.x, pc.y, pc.z))
            if d > (pc.radius or 1.6) + 1.5 or IsEntityDead(PlayerPedId()) then CloseOS() break end
            Wait(500)
        end
    end)
end

CreateThread(function()
    local list, at = {}, -1000
    while true do
        local wait = 600
        if not LC.open and not LC.ui then
            local now = GetGameTimer()
            if now - at > 1000 then list, at = GlobalState.lspdComputers or {}, now end
            local pos = GetEntityCoords(PlayerPedId())
            for _, pc in ipairs(list) do
                local d = #(pos - vector3(pc.x, pc.y, pc.z))
                if d <= (pc.radius or 1.6) then
                    wait = 0
                    BeginTextCommandDisplayHelp('STRING')
                    AddTextComponentSubstringPlayerName(('~INPUT_CONTEXT~ Ordinateur LSPD · %s'):format(pc.name or ''))
                    EndTextCommandDisplayHelp(0, false, false, -1)
                    if IsControlJustReleased(0, LspdConfig.Computers.key or 38) then CreateThread(function() OpenOS(pc) end) end
                    break
                elseif d < 25.0 then wait = 200 end
            end
        end
        Wait(wait)
    end
end)

-- Requêtes de l'interface → serveur (l'ordinateur ouvert est connu du serveur)
RegisterNUICallback('lspd_req', function(body, cb)
    local data = type(body.data) == 'table' and body.data or {}
    if body.action == 'login' and LC.open then data.computer = LC.open.id end
    local r = Ely.callback.await('lspd:req', false, tostring(body.action), data)
    cb(r or { error = 'Pas de réponse du serveur.' })
end)
RegisterNUICallback('lspd_admin', function(body, cb)
    local r = Ely.callback.await('lspd:admin', false, tostring(body.action), type(body.data) == 'table' and body.data or {})
    cb(r or { error = 'Pas de réponse du serveur.' })
end)
RegisterNUICallback('lspd_close', function(_, cb) cb({}) CloseOS() LC.ui = nil end)

-- Applications du bureau qui s'ouvrent hors de l'ordinateur : MDT (tablette de la police).
-- L'ordinateur se met en veille pendant que le MDT est ouvert, puis revient tel quel.
RegisterNUICallback('lspd_app', function(body, cb)
    cb({})
    -- L'ordinateur n'ouvre plus d'autre interface (la tablette reste dans le menu F6)
    do return end
    if body.app ~= 'mdt' or not LC.open or LC.mdt then return end
    if not (PoliceC and PoliceC.OpenTablet and PoliceC.IsOpen) then return LC.Notify('MDT indisponible.', 'error') end
    if PoliceC.Can and not PoliceC.Can('tablet') then return LC.Notify('Votre grade ne donne pas accès au MDT.', 'error') end
    LC.mdt = true
    LspdNUI({ action = 'suspend', on = true })
    Anim(false)
    PoliceC.OpenTablet()
    CreateThread(function()
        Wait(400)
        while LC.open and PoliceC.IsOpen('tablet') do Wait(200) end
        LC.mdt = false
        if LC.open then
            LspdNUI({ action = 'suspend', on = false })
            Focus(true)
            Anim(true)
        end
    end)
end)
RegisterNUICallback('lspd_closeOverlay', function(_, cb) cb({}) if not LC.open and not LC.admin then Focus(false) end LC.ui = nil end)
RegisterNUICallback('lspd_street', function(_, cb) cb({ street = Street() }) end)

RegisterNetEvent('elyzea_lspd:client:ended', function(reason)
    if LC.open then LspdNUI({ action = 'ended', reason = reason }) end
end)
RegisterNetEvent('elyzea_lspd:client:notif', function(n)
    if LC.open then LspdNUI({ action = 'notif', notif = n }) end
end)
RegisterNetEvent('elyzea_lspd:client:refresh', function() if LC.open then LspdNUI({ action = 'refresh' }) end end)
RegisterNetEvent('elyzea_lspd:client:waypoint', function(x, y, title)
    SetNewWaypoint(x + 0.0, y + 0.0)
    LC.Notify(('Itinéraire : %s'):format(title or 'intervention'), 'inform')
end)

-- Staff : /lspd_admin (le serveur a vérifié la permission ; il revérifie à chaque action)
RegisterNetEvent('elyzea_lspd:client:admin', function()
    if LC.open then CloseOS() end
    LC.admin = true
    Focus(true)
    LspdNUI({ action = 'admin', show = true })
end)

-- ---------------------------------------------------------------------
-- Pellicule : capture d'écran (screencapture / screenshot-basic)
-- ---------------------------------------------------------------------
local pendingShot
RegisterNUICallback('lspd_processed', function(body, cb)
    cb({})
    if pendingShot then pendingShot:resolve(body.data or '') end
end)

local shooting = false
RegisterCommand(LspdConfig.Photos.command, function(_, args)
    if shooting then return end
    local st = LocalPlayer.state.police
    if not st then return LC.Notify('Réservé au LSPD.', 'error') end
    if GetResourceState('screenshot-basic') ~= 'started' and GetResourceState('screencapture') ~= 'started' then
        return LC.Notify('Appareil photo indisponible (screencapture non démarré).', 'error')
    end
    shooting = true
    local caption = table.concat(args or {}, ' ')
    DisplayRadar(false)
    LspdNUI({ action = 'hideAll' })
    Wait(150)
    local p = promise.new()
    local ok = pcall(function()
        exports['screenshot-basic']:requestScreenshot({ encoding = 'jpg', quality = LspdConfig.Photos.quality or 0.7 }, function(uri) p:resolve(uri or '') end)
    end)
    SetTimeout(10000, function() if p.state == 0 then p:resolve('') end end)
    local uri = ok and Citizen.Await(p) or ''
    DisplayRadar(true)
    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
    if uri == '' then shooting = false return LC.Notify('La photo n\'a pas pu être prise.', 'error') end
    -- Réduction dans l'interface (canvas) avant l'envoi
    pendingShot = promise.new()
    LspdNUI({ action = 'process', data = uri, width = LspdConfig.Photos.width or 960, quality = LspdConfig.Photos.quality or 0.7 })
    SetTimeout(5000, function() if pendingShot and pendingShot.state == 0 then pendingShot:resolve('') end end)
    local small = Citizen.Await(pendingShot)
    pendingShot = nil
    if small ~= '' then TriggerLatentServerEvent('elyzea_lspd:server:photo', 250000, small, caption, Street()) end
    shooting = false
end, false)
TriggerEvent('chat:addSuggestion', '/' .. LspdConfig.Photos.command, 'LSPD : prendre une photo (pellicule)', { { name = 'légende', help = 'facultatif' } })

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and (LC.open or LC.admin or LC.ui) then SetNuiFocus(false, false) Anim(false) end
end)
RegisterCommand('lspd_debloquer', function() CloseOS(true) LC.ui = nil Focus(false) SetNuiFocus(false, false) LspdNUI({ action = 'hideAll' }) end, false)
