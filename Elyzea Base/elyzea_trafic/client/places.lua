-- =====================================================================
--  ELYZEA TRAFIC · lieux : propriétés, commerces de blanchiment,
--  fournisseurs (blips, points d'interaction, panneaux)
-- =====================================================================
local blips = {}
local supplierPeds = {}
local current = nil

local function blip(key, coords, sprite, colour, label, scale)
    if blips[key] and DoesBlipExist(blips[key]) then RemoveBlip(blips[key]) end
    local b = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(b, sprite)
    SetBlipColour(b, colour)
    SetBlipScale(b, scale or 0.75)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(b)
    blips[key] = b
end
local function unblip(key)
    if blips[key] and DoesBlipExist(blips[key]) then RemoveBlip(blips[key]) end
    blips[key] = nil
end

-- ---------------------------------------------------------------- panneaux
local function openProperty(id)
    local info, why = TC.Call('property:info', id)
    if type(info) ~= 'table' then return Bridge.Notify(why or 'Impossible.', 'error') end
    current = id
    TraficUI.Open('property', info)
end
local function openBusiness(id)
    local info, why = TC.Call('biz:info', id)
    if type(info) ~= 'table' then return Bridge.Notify(why or 'Impossible.', 'error') end
    current = id
    TraficUI.Open('business', info)
end

TraficUI.On('property', function(action, a)
    local id = current
    local ok, res
    if action == 'buy' then ok, res = TC.Call('property:buy', id)
    elseif action == 'sell' then ok, res = TC.Call('property:sell', id)
    elseif action == 'cash' then ok, res = TC.Call('property:cash', id, a.mode, a.amount)
    elseif action == 'hire' then ok, res = TC.Call('property:hire', id, a.type)
    elseif action == 'fire' then ok, res = TC.Call('property:fire', id, a.emp)
    else return { ok = false } end
    if type(res) == 'string' then Bridge.Notify(res, ok and 'success' or 'error') end
    local info = TC.Call('property:info', id)
    return { ok = ok == true, info = type(info) == 'table' and info or nil }
end)

TraficUI.On('business', function(action, a)
    local id = current
    local ok, res
    if action == 'buy' then ok, res = TC.Call('biz:buy', id)
    elseif action == 'deposit' then ok, res = TC.Call('biz:deposit', id, a.amount)
    elseif action == 'collect' then ok, res = TC.Call('biz:collect', id)
    else return { ok = false } end
    if type(res) == 'string' then Bridge.Notify(res, ok and 'success' or 'error') end
    local info = TC.Call('biz:info', id)
    return { ok = ok == true, info = type(info) == 'table' and info or nil }
end)

-- ---------------------------------------------------------------- points d'interaction et blips
TC.OnPlaces = function()
    for _, def in ipairs(Config.Properties) do
        local st = W.properties[def.id] or {}
        if st.mine then blip('p_' .. def.id, def.coords, 492, 2, def.label)
        elseif not st.owned then blip('p_' .. def.id, def.coords, 492, 4, 'À vendre : ' .. def.label, 0.6)
        else unblip('p_' .. def.id) end
    end
    for _, def in ipairs(Config.Laundering.businesses) do
        local st = W.businesses[def.id] or {}
        if st.mine then blip('b_' .. def.id, def.coords, 500, 2, def.label)
        elseif not st.owned then blip('b_' .. def.id, def.coords, 500, 4, 'À vendre : ' .. def.label, 0.6)
        else unblip('b_' .. def.id) end
    end
end

CreateThread(function()
    Wait(2000)
    for _, def in ipairs(Config.Properties) do
        Bridge.AddTargetZone('trafic_prop_' .. def.id, def.coords, 1.6, {
            { name = 'prop', label = '🏚️ ' .. def.label, icon = '🏚️', onSelect = function() openProperty(def.id) end },
        }, '🏚️ ' .. def.label)
    end
    for _, def in ipairs(Config.Laundering.businesses) do
        Bridge.AddTargetZone('trafic_biz_' .. def.id, def.coords, 1.6, {
            { name = 'biz', label = '🏪 ' .. def.label, icon = '🏪', onSelect = function() openBusiness(def.id) end },
        }, '🏪 ' .. def.label)
    end
    for _, sp in ipairs(Config.Suppliers) do
        blip('s_' .. sp.id, sp.coords, 52, 5, sp.label, 0.6)
    end
end)

-- Fournisseurs : PNJ affichés à proximité
CreateThread(function()
    while true do
        Wait(1500)
        local pos = GetEntityCoords(PlayerPedId())
        for _, sp in ipairs(Config.Suppliers) do
            local near = #(pos - sp.coords) < Config.Interact.streamRadius
            local ped = supplierPeds[sp.id]
            if near and not ped then
                local hash = TC.LoadModel(sp.model)
                if hash then
                    ped = CreatePed(4, hash, sp.coords.x, sp.coords.y, sp.coords.z - 1.0, sp.heading or 0.0, false, true)
                    SetEntityAsMissionEntity(ped, true, true)
                    SetBlockingOfNonTemporaryEvents(ped, true)
                    SetEntityInvincible(ped, true)
                    FreezeEntityPosition(ped, true)
                    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
                    SetModelAsNoLongerNeeded(hash)
                    supplierPeds[sp.id] = ped
                    Bridge.AddTargetEntity(ped, {
                        { name = 'shop', label = '🛒 ' .. sp.label, icon = '🛒', onSelect = function() TC.Do('supplier:open', sp.id) end },
                    }, '🛒 ' .. sp.label)
                end
            elseif not near and ped then
                Bridge.RemoveTargetEntity(ped)
                DeleteEntity(ped)
                supplierPeds[sp.id] = nil
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, ped in pairs(supplierPeds) do if DoesEntityExist(ped) then DeleteEntity(ped) end end
    for k in pairs(blips) do unblip(k) end
end)
