-- =====================================================================
--  ELYZEA TRAFIC · dealers PNJ
--  Recrutés à un emplacement, ils vendent seuls le stock confié (boucle
--  serveur), gardent leur commission et mettent l'argent de côté.
-- =====================================================================
local D = Config.Dealers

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

-- Onglet Équipe du téléphone
function T.MyDealers(owner)
    local out = {}
    for _, d in pairs(T.dealers) do
        if d.owner == owner then
            out[#out + 1] = { id = d.id, label = dealerLabel(d), stock = stockUnits(d), lines = #d.stock, cash = math.floor(d.cash),
                              commission = math.floor(d.commission * 100), loyalty = math.floor(d.loyalty * 100), active = d.active,
                              zone = U.zoneAt(d).label }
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
    local n = 0
    for _, d in pairs(T.dealers) do if d.owner == owner then n = n + 1 end end
    return { label = sp.label, zone = U.zoneAt(sp.coords).label, taken = spotTaken(sp.id) ~= nil, cost = D.hireCost, mine = n, max = D.maxPerPlayer,
             commission = math.floor(D.commission * 100) }
end)

T.Callback('dealer:hire', function(src, spotId)
    local sp = U.dealerSpot(spotId)
    if not sp or not T.Near(src, sp.coords, 5.0) then return false, 'Trop loin.' end
    if spotTaken(sp.id) then return false, 'Quelqu\'un tient déjà ce coin.' end
    local owner = T.Id(src)
    local n = 0
    for _, d in pairs(T.dealers) do if d.owner == owner then n = n + 1 end end
    if n >= D.maxPerPlayer then return false, ('Maximum %d dealers.'):format(D.maxPerPlayer) end
    if not Bridge.RemoveMoney(src, Config.Money.hire, D.hireCost, 'Recrutement d\'un dealer') then return false, 'Pas assez d\'argent.' end
    local model = D.models[math.random(#D.models)]
    local c = sp.coords
    local id = MySQL.insert.await('INSERT INTO `sched_dealers` (`owner_identifier`, `npc_model`, `coords`, `heading`, `commission_rate`, `stock_json`, `cash_earned`, `loyalty`, `is_active`, `spot`) VALUES (?, ?, ?, ?, ?, ?, 0, 0.5, 1, ?)',
        { owner, model, T.EncodeCoords(c.x, c.y, c.z), sp.heading or 0.0, D.commission, '[]', sp.id })
    if not id then Bridge.AddMoney(src, Config.Money.hire, D.hireCost) return false, 'Impossible (base de données).' end
    local d = { id = id, owner = owner, model = model, spot = sp.id, x = c.x, y = c.y, z = c.z, h = sp.heading or 0.0, commission = D.commission,
                stock = {}, cash = 0, loyalty = 0.5, active = true }
    T.dealers[id] = d
    T.BroadcastDealer(d)
    return true, ('Dealer recruté à %s. Confie-lui du stock (E sur lui).'):format(sp.label)
end)

-- ---------------------------------------------------------------- gestion
local function myDealer(src, id)
    local d = T.dealers[tonumber(id) or -1]
    if not d then return nil, 'Dealer introuvable.' end
    if not T.Near(src, d, 4.0) then return nil, 'Trop loin.' end
    if d.owner ~= T.Id(src) then return nil, 'Ce n\'est pas ton dealer.' end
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
             items = myProducts(src), interval = D.intervalMinutes }
end

T.Callback('dealer:info', function(src, id)
    local d = T.dealers[tonumber(id) or -1]
    if not d or not T.Near(src, d, 4.0) then return nil, 'Trop loin.' end
    if d.owner ~= T.Id(src) then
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
    T.PhoneMessage(d.owner, { from = 'system', text = ('🚨 Ton dealer de %s s\'est fait arrêter (%d unités et %d $ saisis).'):format(dealerLabel(d), units, cash) })
    return true, ('Dealer interpellé : %d unités et %d $ saisis.'):format(units, cash)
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
                T.PhoneMessage(d.owner, { from = 'dealer', client = dealerLabel(d),
                    text = ('Vendu %d unité(s) : %d $ pour toi (commission %d $).%s'):format(sold, revenue - cut, cut, #d.stock == 0 and ' Je n\'ai plus rien !' or '') })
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
