-- =====================================================================
--  ELYZEA TRAFIC · BRIDGE CLIENT
--  SEUL fichier client qui parle à la base du serveur (notifications,
--  barre de progression, aide à l'écran, ciblage). Pour une autre base,
--  remplace le corps de ces fonctions.
--
--  Ciblage : ox_target s'il est démarré ; sinon touche [E] (aide à l'écran
--  + petit menu de choix) ET menu ALT d'elyzea_police (exports AltTarget,
--  AltNearby, AltOptions, AltSelect plus bas).
-- =====================================================================
Bridge = {}

local core = exports.elyzea_core
local function started(res) return GetResourceState(res) == 'started' end

function Bridge.Notify(msg, type)
    local ok = pcall(function() core:Notify(msg, type or 'inform') end)
    if not ok then
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(tostring(msg))
        EndTextCommandThefeedPostTicker(false, false)
    end
end

-- Barre de progression bloquante. anim = { dict, clip, flag } ou { scenario } (facultatif)
-- @return boolean true si terminée, false si annulée
function Bridge.ProgressBar(duration, label, anim)
    local ok, done = pcall(function()
        return core:ProgressBar({ duration = math.floor(duration), label = label, canCancel = true,
            disable = { move = true, car = true, combat = true }, anim = anim })
    end)
    if ok then return done == true end
    -- repli : simple attente
    Wait(math.floor(duration))
    return true
end

function Bridge.ShowHelp(text) pcall(function() core:ShowTextUI(text) end) end
function Bridge.HideHelp() pcall(function() core:HideTextUI() end) end

-- ---------------------------------------------------------------- ciblage
-- options = { { name, label, icon, distance, canInteract = function(entity) -> bool, onSelect = function(entity) }, ... }
local useOx = false
local Targets = { entities = {}, zones = {} }

local function oxOptions(options)
    local out = {}
    for _, o in ipairs(options) do
        out[#out + 1] = { name = o.name, label = o.label, icon = o.oxIcon or 'fa-solid fa-circle', distance = o.distance or Config.Interact.distance,
            canInteract = o.canInteract and function(entity) return o.canInteract(entity) end or nil,
            onSelect = function(data) o.onSelect(data and data.entity) end }
    end
    return out
end

function Bridge.AddTargetEntity(entity, options, title)
    if useOx then
        pcall(function() exports.ox_target:addLocalEntity(entity, oxOptions(options)) end)
        return
    end
    Targets.entities[entity] = { options = options, title = title }
end

function Bridge.RemoveTargetEntity(entity)
    if useOx then pcall(function() exports.ox_target:removeLocalEntity(entity) end) return end
    Targets.entities[entity] = nil
end

function Bridge.AddTargetZone(name, coords, radius, options, title)
    if useOx then
        pcall(function()
            if Targets.zones[name] and Targets.zones[name].oxId then exports.ox_target:removeZone(Targets.zones[name].oxId) end
            local id = exports.ox_target:addSphereZone({ coords = coords, radius = radius, options = oxOptions(options) })
            Targets.zones[name] = { oxId = id }
        end)
        return
    end
    Targets.zones[name] = { coords = coords, radius = radius, options = options, title = title }
end

function Bridge.RemoveTargetZone(name)
    local z = Targets.zones[name]
    if useOx and z and z.oxId then pcall(function() exports.ox_target:removeZone(z.oxId) end) end
    Targets.zones[name] = nil
end

-- Options utilisables d'une cible
local function usable(t, entity)
    local out = {}
    for _, o in ipairs(t.options) do
        local ok, can = true, true
        if o.canInteract then ok, can = pcall(o.canInteract, entity) end
        if ok and can then out[#out + 1] = o end
    end
    return out
end

-- Cible la plus proche (objet ou zone) à portée
local function nearest()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local best, bestD, bestEnt
    for ent, t in pairs(Targets.entities) do
        if DoesEntityExist(ent) then
            local d = #(pos - GetEntityCoords(ent))
            if d <= (t.options[1] and t.options[1].distance or Config.Interact.distance) and (not bestD or d < bestD) then best, bestD, bestEnt = t, d, ent end
        else
            Targets.entities[ent] = nil
        end
    end
    for _, z in pairs(Targets.zones) do
        if z.coords then
            local d = #(pos - z.coords)
            if d <= z.radius and (not bestD or d < bestD) then best, bestD, bestEnt = z, d, nil end
        end
    end
    return best, bestEnt
end

local function run(t, ent, list)
    if #list == 1 then return list[1].onSelect(ent) end
    local choices = {}
    for i, o in ipairs(list) do choices[i] = { id = i, label = o.label, icon = o.icon } end
    TraficUI.Choice(t.title or 'Actions', choices, function(i)
        local o = list[tonumber(i) or 0]
        if o then o.onSelect(ent) end
    end)
end

CreateThread(function()
    Wait(1000)
    useOx = started('ox_target')
    if useOx then return end
    local shown = nil
    while true do
        local sleep = 400
        if not TraficUI.IsOpen() and not IsPedInAnyVehicle(PlayerPedId(), false) then
            local t, ent = nearest()
            local list = t and usable(t, ent) or {}
            if #list > 0 then
                sleep = 0
                local text = ('[E] %s'):format(#list == 1 and list[1].label or (t.title or 'Actions'))
                if shown ~= text then Bridge.ShowHelp(text) shown = text end
                if IsControlJustReleased(0, Config.Interact.key) then
                    Bridge.HideHelp() shown = nil
                    run(t, ent, list)
                    Wait(300)
                end
            elseif shown then
                Bridge.HideHelp() shown = nil
            end
        elseif shown then
            Bridge.HideHelp() shown = nil
        end
        Wait(sleep)
    end
end)

-- ---------------------------------------------------------------- menu ALT (elyzea_police)
exports('AltTarget', function(ent)
    local t = Targets.entities[ent]
    if not t or #usable(t, ent) == 0 then return nil end
    return t.title or 'Trafic'
end)

exports('AltNearby', function()
    local pos = GetEntityCoords(PlayerPedId())
    local best, bestD
    for ent, t in pairs(Targets.entities) do
        if DoesEntityExist(ent) then
            local d = #(pos - GetEntityCoords(ent))
            if d < 2.5 and (not bestD or d < bestD) and #usable(t, ent) > 0 then best, bestD = ent, d end
        end
    end
    if not best then return nil end
    return best, Targets.entities[best].title or 'Trafic'
end)

exports('AltOptions', function(ctx)
    local ent = ctx and ctx.entity
    local t = ent and Targets.entities[ent]
    if not t then return {} end
    local out = {}
    for i, o in ipairs(usable(t, ent)) do out[#out + 1] = { id = o.name or tostring(i), label = o.label, icon = o.altIcon } end
    return out
end)

exports('AltSelect', function(id, ctx)
    local ent = ctx and ctx.entity
    local t = ent and Targets.entities[ent]
    if not t then return end
    for i, o in ipairs(usable(t, ent)) do
        if (o.name or tostring(i)) == id then return o.onSelect(ent) end
    end
end)

-- ---------------------------------------------------------------- personnage
-- Personnage chargé (déjà en jeu au démarrage de la ressource, ou plus tard)
function Bridge.IsLoggedIn()
    local ok, r = pcall(function() return core:IsLoggedIn() end)
    return ok and r == true
end
function Bridge.OnPlayerLoaded(cb)
    RegisterNetEvent('elyzea:client:playerLoaded', function() cb() end)
end
