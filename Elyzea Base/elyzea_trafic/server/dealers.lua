-- =====================================================================
--  ELYZEA TRAFIC · dealers PNJ
--  Recrutés à un emplacement, ils vendent seuls le stock confié (boucle
--  serveur), gardent leur commission et mettent l'argent de côté.
-- =====================================================================
local D = Config.Dealers
local GR = D.groups or {}
local R = D.robbery or {}

local function saveDealer(d)
    MySQL.update('UPDATE `sched_dealers` SET `stock_json` = ?, `cash_earned` = ?, `loyalty` = ?, `is_active` = ?, `commission_rate` = ? WHERE `id` = ?',
        { json.encode(d.stock), math.floor(d.cash), math.floor(d.loyalty * 1000) / 1000, d.active and 1 or 0, d.commission, d.id })
end

local function stockUnits(d)
    local n = 0
    for _, e in ipairs(d.stock) do n = n + e.count end
    return n
end

local function spotTaken(spotId)
    for _, d in pairs(T.dealers) do if d.spot == spotId then return d end end
    return nil
end

local function dealerLabel(d)
    local sp = U.dealerSpot(d.spot)
    return sp and sp.label or ('Dealer n°' .. d.id)
end

-- ---------------------------------------------------------------- dealers de groupe
local groupLabels = {}
local function groupLabel(gid)
    if not gid then return nil end
    if groupLabels[gid] == nil then groupLabels[gid] = Bridge.GetGroupLabel(gid) or false end
    return groupLabels[gid] or ('Groupe n°' .. gid)
end
-- Groupe du joueur s'il peut gérer les dealers de son groupe (permission de grade), sinon nil
local function managerGroup(src)
    if not GR.enabled then return nil end
    local g = Bridge.GetGroup(src)
    if not g then return nil end
    if not Bridge.HasGroupPermission(src, GR.permission) then return nil end
    groupLabels[g.id] = g.label or groupLabels[g.id]
    return g
end
-- Le joueur peut-il gérer ce dealer ? (le sien ; ou celui de son groupe s'il a la permission)
function T.CanManageDealer(src, d)
    if not d.group or not GR.enabled then return d.owner == T.Id(src) end
    local g = managerGroup(src)
    return g ~= nil and g.id == d.group
end
-- Même groupe que le dealer (même sans la permission) : on ne dépouille pas les dealers de son groupe
local function sameGroup(src, d)
    if not d.group then return false end
    local g = Bridge.GetGroup(src)
    return g ~= nil and g.id == d.group
end
-- Joueurs à prévenir : le recruteur et, pour un dealer de groupe, les membres connectés qui ont la permission
local function managers(d)
    local ids, srcs = { [d.owner] = true }, {}
    local s = Bridge.GetSourceByIdentifier(d.owner)
    if s then srcs[s] = true end
    if d.group and GR.enabled then
        for _, m in ipairs(Bridge.GetGroupOnline(d.group)) do
            if Bridge.HasGroupPermission(m, GR.permission) then
                srcs[m] = true
                local id = T.Id(m)
                if id then ids[id] = true end
            end
        end
    end
    return ids, srcs
end
local function notifyManagers(d, msg)
    local ids = managers(d)
    for id in pairs(ids) do T.PhoneMessage(id, { from = msg.from, client = msg.client, text = msg.text }) end
end

-- Onglet Équipe du téléphone
function T.MyDealers(owner, src)
    local out = {}
    for _, d in pairs(T.dealers) do
        if (src and T.CanManageDealer(src, d)) or (not src and d.owner == owner) then
            out[#out + 1] = { id = d.id, label = dealerLabel(d), stock = stockUnits(d), lines = #d.stock, cash = math.floor(d.cash),
                              commission = math.floor(d.commission * 100), loyalty = math.floor(d.loyalty * 100), active = d.active,
                              zone = U.zoneAt(d).label, group = groupLabel(d.group) }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- ---------------------------------------------------------------- recrutement
T.Callback('dealer:spotInfo', function(src, spotId)
    local sp = U.dealerSpot(spotId)
    if not sp or not T.Near(src, sp.coords, 5.0) then return nil end
    local owner = T.Id(src)
    local g = managerGroup(src)
    local n = 0
    for _, d in pairs(T.dealers) do
        if (g and d.group == g.id) or (not g and d.owner == owner and not d.group) then n = n + 1 end
    end
    return { label = sp.label, zone = U.zoneAt(sp.coords).label, taken = spotTaken(sp.id) ~= nil, cost = D.hireCost, mine = n,
             max = g and GR.maxPerGroup or D.maxPerPlayer, commission = math.floor(D.commission * 100), group = g and g.label or nil }
end)

T.Callback('dealer:hire', function(src, spotId)
    local sp = U.dealerSpot(spotId)
    if not sp or not T.Near(src, sp.coords, 5.0) then return false, 'Trop loin.' end
    if spotTaken(sp.id) then return false, 'Quelqu\'un tient déjà ce coin.' end
    local owner = T.Id(src)
    local g = managerGroup(src)
    local n = 0
    for _, d in pairs(T.dealers) do
        if (g and d.group == g.id) or (not g and d.owner == owner and not d.group) then n = n + 1 end
    end
    local max = g and GR.maxPerGroup or D.maxPerPlayer
    if n >= max then return false, ('Maximum %d dealers%s.'):format(max, g and ' pour ton groupe' or '') end
    if not Bridge.RemoveMoney(src, Config.Money.hire, D.hireCost, 'Recrutement d\'un dealer') then return false, 'Pas assez d\'argent.' end
    local model = D.models[math.random(#D.models)]
    local c = sp.coords
    -- (pas de nil dans la liste des paramètres : il la couperait) dealer de groupe ou personnel (group_id NULL)
    local params = { owner, model, T.EncodeCoords(c.x, c.y, c.z), sp.heading or 0.0, D.commission, '[]', sp.id }
    local id
    if g then
        params[#params + 1] = g.id
        id = MySQL.insert.await('INSERT INTO `sched_dealers` (`owner_identifier`, `npc_model`, `coords`, `heading`, `commission_rate`, `stock_json`, `cash_earned`, `loyalty`, `is_active`, `spot`, `group_id`) VALUES (?, ?, ?, ?, ?, ?, 0, 0.5, 1, ?, ?)', params)
    else
        id = MySQL.insert.await('INSERT INTO `sched_dealers` (`owner_identifier`, `npc_model`, `coords`, `heading`, `commission_rate`, `stock_json`, `cash_earned`, `loyalty`, `is_active`, `spot`) VALUES (?, ?, ?, ?, ?, ?, 0, 0.5, 1, ?)', params)
    end
    if not id then Bridge.AddMoney(src, Config.Money.hire, D.hireCost) return false, 'Impossible (base de données).' end
    local d = { id = id, owner = owner, model = model, spot = sp.id, x = c.x, y = c.y, z = c.z, h = sp.heading or 0.0, commission = D.commission,
                stock = {}, cash = 0, loyalty = 0.5, active = true, group = g and g.id or nil }
    T.dealers[id] = d
    T.BroadcastDealer(d)
    if g then
        notifyManagers(d, { from = 'system', text = ('👥 Nouveau dealer du groupe à %s (recruté par %s).'):format(sp.label, Bridge.GetName(src) or 'un membre') })
        return true, ('Dealer recruté pour %s à %s. Les membres qui ont la permission « dealers » peuvent le gérer.'):format(g.label or 'ton groupe', sp.label)
    end
    return true, ('Dealer recruté à %s. Confie-lui du stock (E sur lui).'):format(sp.label)
end)

-- ---------------------------------------------------------------- gestion
local function myDealer(src, id)
    local d = T.dealers[tonumber(id) or -1]
    if not d then return nil, 'Dealer introuvable.' end
    if not T.Near(src, d, 4.0) then return nil, 'Trop loin.' end
    if not T.CanManageDealer(src, d) then return nil, d.group and 'Il te faut la permission « dealers » de ton groupe.' or 'Ce n\'est pas ton dealer.' end
    return d
end

local function myProducts(src)
    local out = {}
    for _, pid in ipairs(Recipes.ProductOrder) do
        for _, it in ipairs(Bridge.GetItems(src, Recipes.Products[pid].item)) do
            out[#out + 1] = { slot = it.slot, label = it.label, count = it.count }
        end
    end
    return out
end

local function dealerView(src, d)
    local stock = {}
    for i, e in ipairs(d.stock) do
        stock[i] = { index = i, name = e.meta.strainName, product = Recipes.Products[e.meta.product] and Recipes.Products[e.meta.product].label or '?',
                     quality = e.meta.quality, count = e.count, price = T.PriceOf(d.owner, e.meta.strainKey, e.meta.baseValue) }
    end
    return { id = d.id, label = dealerLabel(d), zone = U.zoneAt(d).label, stock = stock, units = stockUnits(d), maxUnits = D.maxStockUnits,
             cash = math.floor(d.cash), commission = math.floor(d.commission * 100), loyalty = math.floor(d.loyalty * 100), active = d.active,
             items = myProducts(src), interval = D.intervalMinutes, group = groupLabel(d.group) }
end

T.Callback('dealer:info', function(src, id)
    local d = T.dealers[tonumber(id) or -1]
    if not d or not T.Near(src, d, 4.0) then return nil, 'Trop loin.' end
    if not T.CanManageDealer(src, d) then
        return { other = true, police = Config.Police.canDismantle and Bridge.HasPoliceAccess(src), label = dealerLabel(d) }
    end
    return dealerView(src, d)
end)

T.Callback('dealer:deposit', function(src, id, slot, qty)
    local d, why = myDealer(src, id)
    if not d then return false, why end
    local it = Bridge.GetSlot(src, tonumber(slot))
    local pid, finished
    if it then pid, finished = Mixing.ProductOfItem(it.name) end
    if not pid or not finished then return false, 'Seuls les produits finis (passés au mélangeur) se vendent.' end
    qty = U.int(qty, 1, it.count)
    if not qty then return false, 'Quantité invalide.' end
    if stockUnits(d) + qty > D.maxStockUnits then return false, ('Le dealer ne prend pas plus de %d unités.'):format(D.maxStockUnits) end
    local m = it.metadata or {}
    local line
    for _, e in ipairs(d.stock) do
        if e.item == it.name and e.meta.strainKey == m.strainKey and e.meta.quality == m.quality then line = e break end
    end
    if not line and #d.stock >= D.maxStockLines then return false, ('Maximum %d lots différents.'):format(D.maxStockLines) end
    if not Bridge.RemoveItem(src, it.name, qty, nil, it.slot) then return false end
    if line then line.count = line.count + qty
    else d.stock[#d.stock + 1] = { item = it.name, count = qty, meta = U.copy(m) } end
    saveDealer(d)
    return true, dealerView(src, d)
end)

T.Callback('dealer:withdraw', function(src, id, index, qty)
    local d, why = myDealer(src, id)
    if not d then return false, why end
    local e = d.stock[tonumber(index) or -1]
    if not e then return false end
    qty = U.int(qty, 1, e.count)
    if not qty then return false, 'Quantité invalide.' end
    if not Bridge.CanCarry(src, { { e.item, qty, e.meta } }) then return false, 'Tu ne peux pas porter tout ça.' end
    if not Bridge.AddItem(src, e.item, qty, e.meta) then return false end
    e.count = e.count - qty
    if e.count <= 0 then table.remove(d.stock, tonumber(index)) end
    saveDealer(d)
    return true, dealerView(src, d)
end)

T.Callback('dealer:collect', function(src, id)
    local d, why = myDealer(src, id)
    if not d then return false, why end
    local amount = math.floor(d.cash)
    if amount <= 0 then return false, 'Rien à récupérer.' end
    d.cash = 0
    if not Bridge.AddMoney(src, Config.Money.sale, amount, 'Trafic : dealer') then d.cash = amount return false, 'Impossible.' end
    saveDealer(d)
    return true, ('Tu récupères %d $.'):format(amount)
end)

T.Callback('dealer:toggle', function(src, id)
    local d, why = myDealer(src, id)
    if not d then return false, why end
    d.active = not d.active
    saveDealer(d)
    T.BroadcastDealer(d)
    return true, dealerView(src, d)
end)

T.Callback('dealer:fire', function(src, id)
    local d, why = myDealer(src, id)
    if not d then return false, why end
    if #d.stock > 0 or d.cash > 0 then return false, 'Récupère d\'abord son stock et son argent.' end
    MySQL.query.await('DELETE FROM `sched_dealers` WHERE `id` = ?', { d.id })
    T.dealers[d.id] = nil
    T.BroadcastDealer(d, true)
    return true, 'Dealer renvoyé.'
end)

-- Police : interpellation (stock et argent saisis)
T.Callback('dealer:arrest', function(src, id)
    if not Config.Police.canDismantle or not Bridge.HasPoliceAccess(src) then return false end
    local d = T.dealers[tonumber(id) or -1]
    if not d or not T.Near(src, d, 4.0) then return false, 'Trop loin.' end
    local units, cash = stockUnits(d), math.floor(d.cash)
    MySQL.query.await('DELETE FROM `sched_dealers` WHERE `id` = ?', { d.id })
    T.dealers[d.id] = nil
    T.BroadcastDealer(d, true)
    T.AddHeat(d.owner, 15)
    notifyManagers(d, { from = 'system', text = ('🚨 %s de %s s\'est fait arrêter (%d unités et %d $ saisis).'):format(d.group and 'Le dealer du groupe' or 'Ton dealer', dealerLabel(d), units, cash) })
    return true, ('Dealer interpellé : %d unités et %d $ saisis.'):format(units, cash)
end)

-- ---------------------------------------------------------------- dépouiller un dealer
local robbedAt, robberAt = {}, {}   -- [dealerId] / [identifiant] = horodatage
local function remaining(t, minutes) return t and (t + minutes * 60 - os.time()) or 0 end

T.Callback('dealer:robStart', function(src, id)
    if not R.enabled then return false, 'Désactivé.' end
    local d = T.dealers[tonumber(id) or -1]
    if not d or not T.Near(src, d, 3.0) then return false, 'Approche-toi du dealer.' end
    local me = T.Id(src)
    if d.owner == me or T.CanManageDealer(src, d) or sameGroup(src, d) then return false, 'Il travaille pour toi ou pour ton groupe.' end
    if Bridge.HasPoliceAccess(src) then return false, 'En service, interpelle-le plutôt.' end
    if not T.CanAct(src) then return false end
    if R.requireWeapon and not Bridge.IsArmed(src) then return false, 'Il te faut une arme en main.' end
    if (R.minPolice or 0) > 0 and Bridge.CountPolice() < R.minPolice then return false, ('Il faut au moins %d policier(s) en service.'):format(R.minPolice) end
    local left = remaining(robbedAt[d.id], R.dealerCooldownMinutes)
    if left > 0 then return false, ('Il vient déjà de se faire dépouiller (encore %d min).'):format(math.ceil(left / 60)) end
    left = remaining(robberAt[me], R.robberCooldownMinutes)
    if left > 0 then return false, ('Fais-toi oublier encore %d min.'):format(math.ceil(left / 60)) end
    if d.robbing and d.robbing.untilT > os.time() and d.robbing.src ~= src then return false, 'Quelqu\'un le braque déjà.' end
    if stockUnits(d) == 0 and d.cash < 1 then return false, 'Il n\'a rien sur lui.' end
    d.robbing = { src = src, untilT = os.time() + R.seconds + 30 }
    -- le propriétaire et son groupe sont prévenus tout de suite : ils ont le temps de venir
    local _, srcs = managers(d)
    for s in pairs(srcs) do TriggerClientEvent('trafic:dealerRobbed', s, { x = d.x, y = d.y, z = d.z, label = dealerLabel(d), seconds = R.blipSeconds }) end
    notifyManagers(d, { from = 'dealer', client = dealerLabel(d), text = '🔫 Je me fais braquer ! Venez vite !' })
    T.AddHeat(me, R.heat * 0.5)
    return true, { token = T.StartJob(src, 'rob', { id = d.id }, R.seconds), seconds = R.seconds }
end)

-- Tirage du résultat selon la fidélité du dealer : 'give' (il cède), 'flee' (il s'enfuit en lâchant un peu d'argent), 'resist'
function T.RobOutcome(d, roll)
    local flee = R.flee.base + d.loyalty * R.flee.loyalty
    local resist = R.resist.base + d.loyalty * R.resist.loyalty
    roll = roll or math.random()
    if roll < resist then return 'resist' end
    if roll < resist + flee then return 'flee' end
    return 'give'
end

local function frac(range) return range[1] + math.random() * (range[2] - range[1]) end

T.Callback('dealer:robFinish', function(src, token)
    local j, why = T.FinishJob(src, 'rob', token)
    if not j then return false, why end
    local d = T.dealers[j.id]
    if not d then return false, 'Le dealer a disparu.' end
    d.robbing = nil
    if not T.Near(src, d, 4.0) then return false, 'Tu t\'es éloigné : il en profite pour filer.' end
    if R.requireWeapon and not Bridge.IsArmed(src) then return false, 'Tu as rangé ton arme : il ne te prend plus au sérieux.' end
    local me = T.Id(src)
    robbedAt[d.id], robberAt[me] = os.time(), os.time()
    local outcome = T.RobOutcome(d)
    local units, cash, left = 0, 0, 0
    if outcome == 'give' then
        local share = frac(R.share)
        -- part de chaque lot (au moins 1 unité s'il a du stock)
        local takes = {}
        for i, e in ipairs(d.stock) do
            local n = math.floor(e.count * share)
            if n > 0 then takes[#takes + 1] = { i = i, n = n } end
        end
        if #takes == 0 and #d.stock > 0 then takes[1] = { i = 1, n = 1 } end
        for k = #takes, 1, -1 do
            local t = takes[k]
            local e = d.stock[t.i]
            if Bridge.CanCarry(src, { { e.item, t.n, e.meta } }) and Bridge.AddItem(src, e.item, t.n, e.meta) then
                e.count, units = e.count - t.n, units + t.n
                if e.count <= 0 then table.remove(d.stock, t.i) end
            else
                left = left + t.n
            end
        end
        cash = math.floor(d.cash * share)
    elseif outcome == 'flee' then
        cash = math.floor(d.cash * frac(R.fleeShare))
    end
    if cash > 0 then
        if Bridge.AddMoney(src, Config.Money.sale, cash, 'Trafic : dealer dépouillé') then d.cash = d.cash - cash else cash = 0 end
    end
    d.loyalty = U.clamp(d.loyalty - (R.loyaltyLoss or 0), 0, 1)
    saveDealer(d)
    local heat = T.AddHeat(me, R.heat * 0.5)
    local pos = vector3(d.x, d.y, d.z)
    local zh = T.AddZoneHeat(pos, R.heat * 0.5)
    T.MaybeAlert('r:' .. me, pos, math.max(heat, zh) + 20, 'Braquage à main armée signalé dans la rue.')
    local text
    if outcome == 'give' then text = ('😡 Je me suis fait dépouiller : %d unité(s) et %d $ partis.'):format(units, cash)
    elseif outcome == 'flee' then text = ('🏃 J\'ai réussi à filer, mais j\'ai lâché %d $.'):format(cash)
    else text = '💪 Un mec a voulu me braquer, je l\'ai envoyé balader. Rien perdu.' end
    notifyManagers(d, { from = 'dealer', client = dealerLabel(d), text = text })
    return true, { outcome = outcome, units = units, cash = cash, left = left }
end)

RegisterNetEvent('trafic:robAbort', function()
    local src = source
    local j = T.jobs[src]
    if j and j.kind == 'rob' then
        local d = T.dealers[j.data.id]
        if d then d.robbing = nil end
        T.jobs[src] = nil
    end
end)

-- ---------------------------------------------------------------- ventes automatiques
function T.DealerTick()
    for _, d in pairs(T.dealers) do
        if d.active and #d.stock > 0 then
            local zone = U.zoneAt(d)
            local units = math.max(0, U.round(math.random(D.unitsPerTick[1], D.unitsPerTick[2]) * (zone.demand or 1) * (0.8 + d.loyalty * 0.4)))
            local sold, revenue = 0, 0
            while units > 0 and #d.stock > 0 do
                local i = math.random(#d.stock)
                local e = d.stock[i]
                local n = math.min(units, e.count, math.random(1, 3))
                local unit = T.PriceOf(d.owner, e.meta.strainKey, tonumber(e.meta.baseValue) or 1)
                revenue = revenue + math.floor(unit * (zone.priceMult or 1) * n)
                e.count = e.count - n
                sold, units = sold + n, units - n
                if e.count <= 0 then table.remove(d.stock, i) end
            end
            if sold > 0 then
                local cut = math.floor(revenue * d.commission)
                d.cash = d.cash + revenue - cut
                d.loyalty = U.clamp(d.loyalty + 0.01, 0, 1)
                local zh = T.AddZoneHeat(d, Config.Heat.dealerSale * sold)
                T.MaybeAlert('d:' .. d.id, vector3(d.x, d.y, d.z), zh, 'Deal de rue signalé par des riverains.')
                saveDealer(d)
                notifyManagers(d, { from = 'dealer', client = dealerLabel(d),
                    text = ('Vendu %d unité(s) : %d $ à récupérer (commission %d $).%s'):format(sold, revenue - cut, cut, #d.stock == 0 and ' Je n\'ai plus rien !' or '') })
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(D.intervalMinutes * 60000)
        if T.ready then T.DealerTick() end
    end
end)
