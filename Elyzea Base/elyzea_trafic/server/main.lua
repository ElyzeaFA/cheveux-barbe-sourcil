-- =====================================================================
--  ELYZEA TRAFIC · socle serveur
--  État en mémoire (T), base de données, rappels client → serveur,
--  actions chronométrées (anti-triche), données des joueurs.
-- =====================================================================
T = {
    ready = false,
    properties = {},    -- [id] = { id, owner, type, x, y, z, h, heat, employees, cashBox }
    stations = {},      -- [id] = { id, property, owner, type, x, y, z, h, data }
    dealers = {},       -- [id] = { id, owner, model, spot, x, y, z, h, commission, stock, cash, loyalty, active }
    clients = {},       -- [owner] = { [id] = client }
    players = {},       -- [owner] = { heat, products, prices, pendingCash, loaded }
    online = {},        -- [src] = identifier
    jobs = {},          -- [src] = { token, kind, data, started, seconds }
    zoneHeat = {},      -- [zoneId] = heat
    callbacks = {},
    lastCall = {},
}

-- ---------------------------------------------------------------- outils
function T.Log(fmt, ...) if Config.Debug then print(('[elyzea_trafic] ' .. fmt):format(...)) end end
function T.Pos(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end
function T.Near(src, pos, maxD)
    local p = T.Pos(src)
    return p ~= nil and pos ~= nil and U.dist(p, pos) <= (maxD or Config.Interact.distance) + 1.0
end
function T.Id(src)
    local id = T.online[src]
    if id then return id end
    id = Bridge.GetIdentifier(src)
    if id then T.online[src] = id end
    return id
end
-- Joueur en état d'agir (vivant, ni à terre ni menotté)
function T.CanAct(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or GetEntityHealth(ped) <= 0 then return false end
    local st = Player(src).state
    if st.emsDown or st.cuffed then return false end
    return true
end
function T.Notify(src, msg, kind) Bridge.Notify(src, msg, kind) end
function T.Now() return os.time() end

-- ---------------------------------------------------------------- rappels (client → serveur → client)
-- T.Callback('nom', function(src, ...) return ... end)
function T.Callback(name, fn) T.callbacks[name] = fn end
RegisterNetEvent('trafic:cb', function(name, reqId, ...)
    local src = source
    if type(name) ~= 'string' or type(reqId) ~= 'number' then return end
    local fn = T.callbacks[name]
    if not fn then return TriggerClientEvent('trafic:cbr', src, reqId, nil) end
    -- anti-spam : 150 ms entre deux appels du même rappel
    local key = src .. ':' .. name
    local now = GetGameTimer()
    if T.lastCall[key] and now - T.lastCall[key] < 150 then return TriggerClientEvent('trafic:cbr', src, reqId, nil, 'Doucement.') end
    T.lastCall[key] = now
    if not T.ready or not T.Id(src) then return TriggerClientEvent('trafic:cbr', src, reqId, nil, 'Pas encore prêt.') end
    local ok, a, b = pcall(fn, src, ...)
    if not ok then
        print(('^1[elyzea_trafic] erreur dans %s : %s^0'):format(name, tostring(a)))
        return TriggerClientEvent('trafic:cbr', src, reqId, nil, 'Erreur serveur.')
    end
    TriggerClientEvent('trafic:cbr', src, reqId, a, b)
end)

-- ---------------------------------------------------------------- actions chronométrées
-- Le serveur note le début ; la fin n'est acceptée qu'après le temps prévu (moins 15 % de marge).
function T.StartJob(src, kind, data, seconds)
    local token = math.random(100000, 999999)
    T.jobs[src] = { token = token, kind = kind, data = data, started = GetGameTimer(), seconds = seconds }
    return token
end
function T.FinishJob(src, kind, token)
    local j = T.jobs[src]
    if not j or j.kind ~= kind or j.token ~= tonumber(token) then return nil, 'Action expirée.' end
    T.jobs[src] = nil
    if GetGameTimer() - j.started < j.seconds * 850 then return nil, 'Trop rapide.' end
    if GetGameTimer() - j.started > (j.seconds + 120) * 1000 then return nil, 'Action expirée.' end
    return j.data
end
function T.CancelJob(src) T.jobs[src] = nil end
RegisterNetEvent('trafic:cancelJob', function() T.CancelJob(source) end)

-- ---------------------------------------------------------------- données des joueurs (heat, variétés, prix)
function T.PlayerData(owner)
    local p = T.players[owner]
    if p then return p end
    p = { heat = 0, products = {}, prices = {}, pendingCash = 0, dirty = false }
    local row = MySQL.single.await('SELECT * FROM `sched_players` WHERE `identifier` = ?', { owner })
    if row then
        p.heat = tonumber(row.heat) or 0
        local ok1, pr = pcall(json.decode, row.products_json or '{}')
        local ok2, px = pcall(json.decode, row.prices_json or '{}')
        p.products = ok1 and type(pr) == 'table' and pr or {}
        p.prices = ok2 and type(px) == 'table' and px or {}
        p.pendingCash = tonumber(row.pending_cash) or 0
    else
        MySQL.insert.await('INSERT IGNORE INTO `sched_players` (`identifier`) VALUES (?)', { owner })
    end
    T.players[owner] = p
    return p
end
function T.SavePlayer(owner)
    local p = T.players[owner]
    if not p then return end
    p.dirty = false
    MySQL.update('UPDATE `sched_players` SET `heat` = ?, `products_json` = ?, `prices_json` = ?, `pending_cash` = ? WHERE `identifier` = ?',
        { math.floor(p.heat * 10) / 10, json.encode(p.products), json.encode(p.prices), p.pendingCash, owner })
end
function T.TouchPlayer(owner) local p = T.players[owner] if p then p.dirty = true end end

-- Variété découverte (nom donné au mélange, meilleure qualité vue)
function T.Discover(owner, meta)
    local p = T.PlayerData(owner)
    local k = meta.strainKey
    local e = p.products[k]
    if not e then
        e = { key = k, product = meta.product, effects = meta.effects, name = meta.strainName, best = meta.quality, at = os.time() }
        p.products[k] = e
    else
        e.name = meta.strainName
        if meta.quality > (e.best or 0) then e.best = meta.quality end
    end
    T.TouchPlayer(owner)
    return e
end
-- Prix de vente fixé par le joueur pour une variété (sinon la valeur de base)
function T.PriceOf(owner, key, fallback)
    local p = T.PlayerData(owner)
    return tonumber(p.prices[key]) or fallback
end

-- Paiement différé (dead drop payé hors ligne) : versé à la connexion
function T.PayOrDefer(owner, amount, reason)
    local src = Bridge.GetSourceByIdentifier(owner)
    if src and Bridge.AddMoney(src, Config.Money.sale, amount, reason) then return true, src end
    local p = T.PlayerData(owner)
    p.pendingCash = p.pendingCash + amount
    T.SavePlayer(owner)
    return false
end

-- ---------------------------------------------------------------- base de données
local function migrate()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `sched_properties` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        `owner_identifier` VARCHAR(60) NOT NULL,
        `property_type` VARCHAR(40) NOT NULL,
        `coords` VARCHAR(80) NOT NULL DEFAULT '{}',
        `rotation` FLOAT NOT NULL DEFAULT 0,
        `heat_level` FLOAT NOT NULL DEFAULT 0,
        `employees_json` LONGTEXT NULL,
        `cash_box` INT NOT NULL DEFAULT 0,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        UNIQUE KEY `property_type` (`property_type`), KEY `owner` (`owner_identifier`)) DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `sched_stations` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        `property_id` INT NOT NULL DEFAULT 0,
        `owner_identifier` VARCHAR(60) NOT NULL,
        `station_type` VARCHAR(20) NOT NULL,
        `coords` VARCHAR(80) NOT NULL,
        `heading` FLOAT NOT NULL DEFAULT 0,
        `data_json` LONGTEXT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY `property` (`property_id`), KEY `owner` (`owner_identifier`)) DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `sched_dealers` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        `owner_identifier` VARCHAR(60) NOT NULL,
        `npc_model` VARCHAR(60) NOT NULL,
        `coords` VARCHAR(80) NOT NULL,
        `heading` FLOAT NOT NULL DEFAULT 0,
        `commission_rate` FLOAT NOT NULL DEFAULT 0.25,
        `stock_json` LONGTEXT NULL,
        `cash_earned` INT NOT NULL DEFAULT 0,
        `loyalty` FLOAT NOT NULL DEFAULT 0.5,
        `is_active` TINYINT(1) NOT NULL DEFAULT 1,
        `spot` VARCHAR(40) NOT NULL DEFAULT '',
        `group_id` INT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY `owner` (`owner_identifier`)) DEFAULT CHARSET=utf8mb4]])
    -- tables créées par une version précédente : colonne du groupe (dealers de groupe)
    local hasGroup = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?]], { 'sched_dealers', 'group_id' })
    if tonumber(hasGroup) == 0 then MySQL.query.await('ALTER TABLE `sched_dealers` ADD COLUMN `group_id` INT NULL') end
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `sched_clients` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        `owner_identifier` VARCHAR(60) NOT NULL,
        `client_name` VARCHAR(60) NOT NULL,
        `phone_number` VARCHAR(20) NOT NULL,
        `addiction_level` FLOAT NOT NULL DEFAULT 0.1,
        `preferred_effects_json` LONGTEXT NULL,
        `max_budget` INT NOT NULL DEFAULT 200,
        `loyalty` FLOAT NOT NULL DEFAULT 0.3,
        `last_order` INT NOT NULL DEFAULT 0,
        KEY `owner` (`owner_identifier`)) DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `sched_laundering` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        `owner_identifier` VARCHAR(60) NOT NULL,
        `business_id` VARCHAR(40) NOT NULL,
        `pending_amount` INT NOT NULL DEFAULT 0,
        `started_at` DATETIME NULL,
        `finish_at` DATETIME NULL,
        `daily_limit` INT NOT NULL DEFAULT 0,
        `daily_used` INT NOT NULL DEFAULT 0,
        UNIQUE KEY `owner_business` (`owner_identifier`, `business_id`)) DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `sched_players` (
        `identifier` VARCHAR(60) NOT NULL PRIMARY KEY,
        `heat` FLOAT NOT NULL DEFAULT 0,
        `products_json` LONGTEXT NULL,
        `prices_json` LONGTEXT NULL,
        `pending_cash` INT NOT NULL DEFAULT 0) DEFAULT CHARSET=utf8mb4]])
end

function T.EncodeCoords(x, y, z) return json.encode({ x = math.floor(x * 100) / 100, y = math.floor(y * 100) / 100, z = math.floor(z * 100) / 100 }) end
function T.DecodeCoords(s)
    local ok, c = pcall(json.decode, s or '')
    if ok and type(c) == 'table' and tonumber(c.x) then return tonumber(c.x), tonumber(c.y), tonumber(c.z) end
    return 0.0, 0.0, 0.0
end
local function decode(s, def)
    local ok, v = pcall(json.decode, s or '')
    if ok and type(v) == 'table' then return v end
    return def
end
T.Decode = decode

local function loadAll()
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `sched_properties`') or {}) do
        local x, y, z = T.DecodeCoords(r.coords)
        T.properties[r.id] = { id = r.id, owner = r.owner_identifier, type = r.property_type, x = x, y = y, z = z, h = tonumber(r.rotation) or 0.0,
            heat = tonumber(r.heat_level) or 0, employees = decode(r.employees_json, {}), cashBox = tonumber(r.cash_box) or 0 }
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `sched_stations`') or {}) do
        if Stations.Types[r.station_type] then
            local x, y, z = T.DecodeCoords(r.coords)
            T.stations[r.id] = { id = r.id, property = tonumber(r.property_id) or 0, owner = r.owner_identifier, type = r.station_type,
                x = x, y = y, z = z, h = tonumber(r.heading) or 0.0, data = decode(r.data_json, {}) }
        end
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `sched_dealers`') or {}) do
        local x, y, z = T.DecodeCoords(r.coords)
        T.dealers[r.id] = { id = r.id, owner = r.owner_identifier, model = r.npc_model, spot = r.spot, x = x, y = y, z = z, h = tonumber(r.heading) or 0.0,
            commission = tonumber(r.commission_rate) or Config.Dealers.commission, stock = decode(r.stock_json, {}), cash = tonumber(r.cash_earned) or 0,
            loyalty = tonumber(r.loyalty) or 0.5, active = tonumber(r.is_active) == 1 or r.is_active == true, group = tonumber(r.group_id) }
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `sched_clients`') or {}) do
        T.clients[r.owner_identifier] = T.clients[r.owner_identifier] or {}
        T.clients[r.owner_identifier][r.id] = { id = r.id, owner = r.owner_identifier, name = r.client_name, phone = r.phone_number,
            addiction = tonumber(r.addiction_level) or 0.1, prefs = decode(r.preferred_effects_json, { product = 'weed', effects = {} }),
            budget = tonumber(r.max_budget) or 200, loyalty = tonumber(r.loyalty) or 0.3, lastOrder = tonumber(r.last_order) or 0 }
    end
end

-- Fonctions appelées une fois la base chargée (modules)
T.OnReady = {}
CreateThread(function()
    MySQL.ready.await()
    local ok, err = pcall(migrate)
    if not ok then print(('^1[elyzea_trafic] base de données : %s^0'):format(tostring(err))) return end
    loadAll()
    -- objets indispensables
    local missing = {}
    for _, it in ipairs({ 'weed_raw', 'meth_raw', 'coke_raw', 'weed_product', 'meth_product', 'coke_product', 'burner_phone', 'trafic_mixer',
                          'trafic_oven', 'trafic_press', 'trafic_shelf', 'coca_seed', 'trafic_acid', 'energy_drink', 'gasoline' }) do
        if not Bridge.ItemExists(it) then missing[#missing + 1] = it end
    end
    if #missing > 0 then print(('^3[elyzea_trafic] objets absents de l\'inventaire : %s (voir README)^0'):format(table.concat(missing, ', '))) end
    T.ready = true
    for _, fn in ipairs(T.OnReady) do
        local okf, e = pcall(fn)
        if not okf then print(('^1[elyzea_trafic] démarrage : %s^0'):format(tostring(e))) end
    end
    print(('[elyzea_trafic] prêt : %d propriété(s), %d poste(s), %d dealer(s).'):format(U.count(T.properties), U.count(T.stations), U.count(T.dealers)))
    TriggerClientEvent('trafic:resync', -1)
end)

-- Sauvegarde régulière des joueurs modifiés
CreateThread(function()
    while true do
        Wait(60000)
        for owner, p in pairs(T.players) do if p.dirty then T.SavePlayer(owner) end end
    end
end)

-- ---------------------------------------------------------------- connexion / déconnexion
-- Le client demande tout à son chargement (et après un redémarrage de la ressource)
RegisterNetEvent('trafic:hello', function()
    local src = source
    if not T.ready then return end
    local id = Bridge.GetIdentifier(src)
    if not id then return end
    T.online[src] = id
    local p = T.PlayerData(id)
    if p.pendingCash > 0 and Bridge.AddMoney(src, Config.Money.sale, p.pendingCash, 'Trafic : paiements en attente') then
        T.Notify(src, ('📦 Paiements reçus pendant ton absence : %d $.'):format(p.pendingCash), 'success')
        p.pendingCash = 0
        T.SavePlayer(id)
    end
    if T.SendWorld then T.SendWorld(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local id = T.online[src]
    T.online[src] = nil
    T.jobs[src] = nil
    for k in pairs(T.lastCall) do if k:sub(1, #tostring(src) + 1) == src .. ':' then T.lastCall[k] = nil end end
    if T.OnDrop then T.OnDrop(src, id) end
    if id and T.players[id] and T.players[id].dirty then T.SavePlayer(id) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for owner, p in pairs(T.players) do if p.dirty then T.SavePlayer(owner) end end
    if T.SaveAllStations then T.SaveAllStations() end
end)

-- Statut police (affichage des options côté client ; chaque action revérifie)
T.Callback('me:police', function(src) return Bridge.HasPoliceAccess(src) end)
