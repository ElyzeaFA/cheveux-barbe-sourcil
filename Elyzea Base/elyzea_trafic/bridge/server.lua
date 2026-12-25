-- =====================================================================
--  ELYZEA TRAFIC · BRIDGE SERVEUR
--  SEUL fichier serveur qui parle à la base du serveur. Pour une autre base,
--  remplace le corps de ces fonctions (garde les noms et les retours).
--
--  Branché ici sur : elyzea_core (joueurs, argent, notifications),
--  elyzea_inventory (objets, métadonnées, coffres, boutiques),
--  elyzea_police (policiers en service, alertes), elyzea_ems (dépistage).
-- =====================================================================
Bridge = {}

local core = exports.elyzea_core
local inv = exports.elyzea_inventory

-- Argent sale : objet d'inventaire (type 'item') ou compte du joueur (type 'account')
Bridge.DirtyMoney = { type = 'item', item = 'black_money', account = 'black_money' }

local function started(res) return GetResourceState(res) == 'started' end

-- Identifiant unique et permanent du personnage (stocké en base : owner_identifier)
-- @return string|nil
function Bridge.GetIdentifier(source)
    local ok, cid = pcall(function() return core:GetCitizenId(source) end)
    return ok and cid or nil
end

-- Nom RP du personnage (affichage)
function Bridge.GetName(source)
    local ok, n = pcall(function() return core:GetCharName(source) end)
    return (ok and n) or GetPlayerName(source) or ('#' .. tostring(source))
end

-- Source d'un joueur connecté depuis son identifiant (nil s'il est hors ligne)
function Bridge.GetSourceByIdentifier(identifier)
    local ok, src = pcall(function() return core:GetSourceByCitizenId(identifier) end)
    return ok and src or nil
end

-- Joueur chargé (personnage choisi)
function Bridge.IsLoaded(source) return Bridge.GetIdentifier(source) ~= nil end

-- ---------------------------------------------------------------- argent
-- account : 'cash' | 'bank' | 'dirty'
-- @return number
function Bridge.GetMoney(source, account)
    if account == 'dirty' then
        if Bridge.DirtyMoney.type == 'item' then return Bridge.GetItemCount(source, Bridge.DirtyMoney.item) end
        account = Bridge.DirtyMoney.account
    end
    local ok, n = pcall(function() return core:GetMoney(source, account) end)
    return ok and tonumber(n) or 0
end

-- @return boolean
function Bridge.AddMoney(source, account, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return amount == 0 end
    if account == 'dirty' then
        if Bridge.DirtyMoney.type == 'item' then return Bridge.AddItem(source, Bridge.DirtyMoney.item, amount) end
        account = Bridge.DirtyMoney.account
    end
    local ok, r = pcall(function() return core:AddMoney(source, account, amount, reason or 'Trafic') end)
    return ok and r == true
end

-- @return boolean (false si pas assez)
function Bridge.RemoveMoney(source, account, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return amount == 0 end
    if Bridge.GetMoney(source, account) < amount then return false end
    if account == 'dirty' then
        if Bridge.DirtyMoney.type == 'item' then return Bridge.RemoveItem(source, Bridge.DirtyMoney.item, amount) end
        account = Bridge.DirtyMoney.account
    end
    local ok, r = pcall(function() return core:RemoveMoney(source, account, amount, reason or 'Trafic') end)
    return ok and r == true
end

-- ---------------------------------------------------------------- objets
-- metadata (facultatif) : seules les clés données doivent correspondre
function Bridge.GetItemCount(source, itemName, metadata)
    local ok, n = pcall(function() return inv:GetItemCount(source, itemName, metadata) end)
    return ok and tonumber(n) or 0
end

-- Liste des emplacements d'un objet : { { slot, count, metadata, label }, ... }
function Bridge.GetItems(source, itemName, metadata)
    local ok, list = pcall(function() return inv:Search(source, 'slots', itemName, metadata) end)
    return (ok and type(list) == 'table') and list or {}
end

-- Contenu d'un emplacement précis : { name, count, metadata, slot } ou nil
function Bridge.GetSlot(source, slot)
    local ok, it = pcall(function() return inv:GetSlot(source, slot) end)
    return ok and it or nil
end

function Bridge.AddItem(source, itemName, count, metadata)
    local ok, r = pcall(function() return inv:AddItem(source, itemName, count, metadata) end)
    return ok and r == true
end

function Bridge.RemoveItem(source, itemName, count, metadata, slot)
    local ok, r = pcall(function() return inv:RemoveItem(source, itemName, count, metadata, slot) end)
    return ok and r == true
end

-- list = { { name, count, metadata }, ... }
function Bridge.CanCarry(source, list)
    if #list == 0 then return true end
    local ok, r = pcall(function() return inv:CanCarryItems(source, list) end)
    return ok and r == true
end

function Bridge.ItemExists(itemName)
    local ok, d = pcall(function() return inv:Items(itemName) end)
    return ok and d ~= nil
end

function Bridge.ItemLabel(itemName)
    local ok, d = pcall(function() return inv:Items(itemName) end)
    return (ok and d and d.label) or itemName
end

-- Objet utilisable (clic droit › Utiliser). cb(source, item) ; item = { name, slot, count, metadata }
-- cb renvoie true pour consommer 1 unité de cet emplacement.
function Bridge.RegisterUsableItem(itemName, cb)
    pcall(function() inv:RegisterUsableItem(itemName, function(src, item) return cb(src, item) end) end)
end

-- ---------------------------------------------------------------- coffres (étagères) et boutiques
-- weight en grammes. access(source, stashId) -> true/false (vérifié à chaque ouverture)
function Bridge.RegisterStash(stashId, label, slots, weight)
    pcall(function() inv:RegisterStash(stashId, label, slots, weight) end)
end
function Bridge.RegisterStashAccess(prefix, access)
    pcall(function() inv:RegisterStashAccess(prefix, access) end)
end
function Bridge.OpenStash(source, stashId)
    local ok, r = pcall(function() return inv:OpenInventory(source, 'stash', stashId) end)
    return ok and r ~= false
end
-- { { name, count, metadata, slot }, ... }
function Bridge.GetStashItems(stashId)
    local ok, list = pcall(function() return inv:GetStashItems(stashId) end)
    return (ok and type(list) == 'table') and list or {}
end
function Bridge.StashAddItem(stashId, itemName, count, metadata)
    local ok, r = pcall(function() return inv:AddItem(stashId, itemName, count, metadata) end)
    return ok and r == true
end
function Bridge.StashRemoveItem(stashId, itemName, count, metadata, slot)
    local ok, r = pcall(function() return inv:RemoveItem(stashId, itemName, count, metadata, slot) end)
    return ok and r == true
end
function Bridge.StashCanCarry(stashId, itemName, count, metadata)
    local ok, r = pcall(function() return inv:CanCarryItem(stashId, itemName, count, metadata) end)
    return ok and r == true
end
-- Boutique : items = { { name, price }, ... } (payée en liquide par l'inventaire)
function Bridge.RegisterShop(shopId, label, items)
    local list = {}
    for _, e in ipairs(items) do list[#list + 1] = { name = e[1], price = e[2] } end
    pcall(function() inv:RegisterShop(shopId, { name = label, inventory = list }) end)
end
function Bridge.OpenShop(source, shopId)
    local ok, r = pcall(function() return inv:OpenInventory(source, 'shop', shopId) end)
    return ok and r ~= false
end

-- ---------------------------------------------------------------- interface
-- type : 'success' | 'error' | 'inform' | 'warning'
function Bridge.Notify(source, msg, type)
    pcall(function() core:Notify(source, msg, type or 'inform') end)
end

-- ---------------------------------------------------------------- police
-- Policier EN SERVICE
function Bridge.HasPoliceAccess(source)
    if not started('elyzea_police') then return false end
    local ok, r = pcall(function() return exports.elyzea_police:IsPolice(source) end)
    return ok and r == true
end

function Bridge.CountPolice()
    if not started('elyzea_police') then return 0 end
    local ok, n = pcall(function() return exports.elyzea_police:GetOnDutyCount() end)
    return ok and tonumber(n) or 0
end

-- riskLevel : 1 (faible : position très approximative) à 3 (fort : position presque exacte)
function Bridge.AlertPolice(coords, msg, riskLevel)
    if not started('elyzea_police') or not coords then return end
    riskLevel = math.floor(tonumber(riskLevel) or 1)
    local radius = riskLevel >= 3 and 25 or (riskLevel == 2 and 90 or 220)
    local a, d = math.random() * math.pi * 2, radius * (0.3 + math.random() * 0.6)
    local pos = vector3(coords.x + math.cos(a) * d, coords.y + math.sin(a) * d, coords.z)
    pcall(function()
        exports.elyzea_police:SendAlert(Config.Police.alertKind, pos, 'Trafic de stupéfiants', msg, nil, { radius = radius })
    end)
end

-- Dépistage EMS (simulé) : enregistre une prise de substance
function Bridge.RecordConsumption(source, substance)
    if not started('elyzea_ems') then return end
    pcall(function() exports.elyzea_ems:RecordConsumption(source, substance, 1) end)
end

-- ---------------------------------------------------------------- groupes illégaux (elyzea_illegal)
-- Groupe du joueur : { id, label } ou nil
function Bridge.GetGroup(source)
    if not started('elyzea_illegal') then return nil end
    local ok, g = pcall(function() return exports.elyzea_illegal:GetPlayerGroup(source) end)
    if ok and type(g) == 'table' and g.id then return { id = tonumber(g.id) or g.id, label = g.label } end
    return nil
end
-- Permission de grade (le chef du groupe les a toutes)
function Bridge.HasGroupPermission(source, perm)
    if not started('elyzea_illegal') then return false end
    local ok, r = pcall(function() return exports.elyzea_illegal:HasGroupPermission(source, perm) end)
    return ok and r == true
end
function Bridge.GetGroupLabel(groupId)
    if not started('elyzea_illegal') then return nil end
    local ok, g = pcall(function() return exports.elyzea_illegal:GetGroupInfo(groupId) end)
    return ok and type(g) == 'table' and g.label or nil
end
-- Joueurs connectés du groupe : { source, ... }
function Bridge.GetGroupOnline(groupId)
    if not started('elyzea_illegal') then return {} end
    local ok, list = pcall(function() return exports.elyzea_illegal:GetGroupOnline(groupId) end)
    local out = {}
    if ok and type(list) == 'table' then for _, m in ipairs(list) do out[#out + 1] = tonumber(m.src) end end
    return out
end

-- ---------------------------------------------------------------- arme en main
function Bridge.IsArmed(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end
    local w = GetSelectedPedWeapon(ped)
    if not w or w == 0 then return false end
    return (w % 4294967296) ~= (GetHashKey('WEAPON_UNARMED') % 4294967296)
end

-- ---------------------------------------------------------------- staff
-- Permission admin_menu « trafic_manage » ou ACE « elyzea.trafic.admin » (console : toujours)
function Bridge.IsAdmin(source)
    if source == 0 then return true end
    if IsPlayerAceAllowed(source, 'elyzea.trafic.admin') then return true end
    if not started('admin_menu') then return false end
    local ok, r = pcall(function() return exports.admin_menu:HasPermission(source, 'trafic_manage') end)
    return ok and r == true
end
