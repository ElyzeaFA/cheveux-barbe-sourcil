-- =====================================================================
--  ELYZEA TRAFIC · effets des produits consommés
--  Les effets et la qualité viennent du serveur (métadonnées de l'objet).
--  Durée = durée de base × (0,5 + qualité / 100).
--  « Lumineux » et « Grosse tête » se voient aussi chez les autres joueurs.
-- =====================================================================
local active = {}            -- [effet] = fin (GetGameTimer)
local glowColor = { 120, 255, 160 }
local savedFace = nil
local manager = false

local USE_ANIM = {
    weed = { dict = 'amb@world_human_aa_smoke@male@idle_a', clip = 'idle_c', ms = 5000 },
    meth = { dict = 'switch@trevor@trev_smoking_meth', clip = 'trev_smoking_meth_loop', ms = 5000 },
    coke = { dict = 'move_p_m_two_idles@generic', clip = 'fidget_sniff_fingers', ms = 3500 },
}

local function syncState()
    local st = {}
    if active.glow then st.glow = glowColor end
    if active.big_head then st.big = true end
    LocalPlayer.state:set('traficFx', next(st) and st or nil, true)
end

-- ---------------------------------------------------------------- départ / fin de chaque effet
local FX = {}
FX.speed = {
    start = function() SetRunSprintMultiplierForPlayer(PlayerId(), 1.35) SetSwimMultiplierForPlayer(PlayerId(), 1.3) end,
    stop = function() SetRunSprintMultiplierForPlayer(PlayerId(), 1.0) SetSwimMultiplierForPlayer(PlayerId(), 1.0) end,
}
FX.low_gravity = {
    start = function() SetGravityLevel(1) end,
    stop = function() SetGravityLevel(0) end,
}
FX.glow = {
    start = function()
        CreateThread(function()
            while active.glow do
                Wait(0)
                local c = GetEntityCoords(PlayerPedId())
                DrawLightWithRange(c.x, c.y, c.z + 0.3, glowColor[1], glowColor[2], glowColor[3], 4.0, 6.0)
            end
        end)
    end,
    stop = function() end,
}
FX.healing = { start = function() end, stop = function() end }
FX.paranoia = {
    start = function() AnimpostfxPlay('DrugsMichaelAliensFightIn', 0, true) end,
    stop = function() AnimpostfxStop('DrugsMichaelAliensFightIn') AnimpostfxPlay('DrugsMichaelAliensFightOut', 1500, false) end,
}
FX.drunk = {
    start = function()
        local ped = PlayerPedId()
        SetTimecycleModifier('Drunk')
        SetTimecycleModifierStrength(0.6)
        ShakeGameplayCam('DRUNK_SHAKE', 0.8)
        RequestAnimSet('move_m@drunk@verydrunk')
        local t = GetGameTimer() + 2000
        while not HasAnimSetLoaded('move_m@drunk@verydrunk') and GetGameTimer() < t do Wait(10) end
        SetPedMovementClipset(ped, 'move_m@drunk@verydrunk', 0.5)
        SetPedIsDrunk(ped, true)
    end,
    stop = function()
        local ped = PlayerPedId()
        ClearTimecycleModifier()
        StopGameplayCamShaking(true)
        ResetPedMovementClipset(ped, 0.5)
        SetPedIsDrunk(ped, false)
    end,
}
-- GTA n'a pas de fonction pour agrandir une tête : visage caricatural (traits poussés au maximum),
-- remis à l'identique à la fin. Seulement sur les personnages personnalisables (freemode).
FX.big_head = {
    start = function()
        local ped = PlayerPedId()
        if not GetPedFaceFeature then return end
        local model = GetEntityModel(ped)
        if model ~= joaat('mp_m_freemode_01') and model ~= joaat('mp_f_freemode_01') then return end
        savedFace = {}
        for i = 0, 19 do savedFace[i] = GetPedFaceFeature(ped, i) end
        local push = { [0] = 1.0, [1] = 1.0, [7] = 1.0, [8] = 1.0, [9] = 1.0, [13] = 1.0, [14] = 1.0, [15] = 1.0, [18] = 1.0, [19] = 1.0 }
        for i, v in pairs(push) do SetPedFaceFeature(ped, i, v) end
    end,
    stop = function()
        if not savedFace then return end
        local ped = PlayerPedId()
        for i, v in pairs(savedFace) do SetPedFaceFeature(ped, i, v + 0.0) end
        savedFace = nil
    end,
}

local function stopAll()
    for e in pairs(active) do
        active[e] = nil
        pcall(FX[e].stop)
    end
    syncState()
end

-- Boucle de gestion (2 fois par seconde, seulement pendant un effet)
local function runManager()
    if manager then return end
    manager = true
    CreateThread(function()
        local nextHeal, nextScare = 0, 0
        while next(active) do
            Wait(500)
            local now = GetGameTimer()
            local ped = PlayerPedId()
            if IsEntityDead(ped) then stopAll() break end
            for e, untilT in pairs(active) do
                if now >= untilT then
                    active[e] = nil
                    pcall(FX[e].stop)
                    syncState()
                end
            end
            if active.healing and now >= nextHeal then
                nextHeal = now + 2000
                local hp, max = GetEntityHealth(ped), GetEntityMaxHealth(ped)
                if hp < max then SetEntityHealth(ped, math.min(max, hp + 4)) end
            end
            if active.paranoia and now >= nextScare then
                nextScare = now + math.random(5000, 11000)
                ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', 0.12)
                PlaySoundFrontend(-1, 'Beep_Red', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', true)
            end
            if active.low_gravity then SetGravityLevel(1) end
        end
        manager = false
    end)
end

RegisterNetEvent('trafic:consume', function(pid, effects, quality)
    local ped = PlayerPedId()
    local a = USE_ANIM[pid]
    if a and not IsPedInAnyVehicle(ped, false) and TC.LoadDict(a.dict) then
        TaskPlayAnim(ped, a.dict, a.clip, 3.0, 3.0, a.ms, 49, 0, false, false, false)
        Wait(a.ms)
        ClearPedSecondaryTask(ped)
    end
    local p = Recipes.Products[pid]
    if p and p.color then glowColor = p.color end
    local mult = 0.5 + (tonumber(quality) or 50) / 100
    local now = GetGameTimer()
    local labels = {}
    for _, e in ipairs(Mixing.CleanEffects(effects)) do
        local d = Recipes.Effects[e]
        local untilT = now + math.floor(d.duration * mult * 1000)
        local was = active[e]
        active[e] = math.max(was or 0, untilT)
        if not was then pcall(FX[e].start) end
        labels[#labels + 1] = d.icon .. ' ' .. d.label
    end
    syncState()
    runManager()
    Bridge.Notify(#labels > 0 and ('Effets : %s'):format(table.concat(labels, ', ')) or 'Aucun effet particulier…', 'inform')
end)

-- ---------------------------------------------------------------- effets visibles des autres joueurs
CreateThread(function()
    while true do
        Wait(1000)
        local me = PlayerId()
        local pos = GetEntityCoords(PlayerPedId())
        local glowing = {}
        for _, pid in ipairs(GetActivePlayers()) do
            if pid ~= me then
                local ped = GetPlayerPed(pid)
                local st = Player(GetPlayerServerId(pid)).state.traficFx
                if st and st.glow and #(GetEntityCoords(ped) - pos) < 60.0 then glowing[#glowing + 1] = { ped = ped, c = st.glow } end
            end
        end
        if #glowing > 0 then
            local t = GetGameTimer() + 1000
            while GetGameTimer() < t do
                Wait(0)
                for _, g in ipairs(glowing) do
                    if DoesEntityExist(g.ped) then
                        local c = GetEntityCoords(g.ped)
                        DrawLightWithRange(c.x, c.y, c.z + 0.3, g.c[1] or 120, g.c[2] or 255, g.c[3] or 160, 4.0, 6.0)
                    end
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then stopAll() end
end)
