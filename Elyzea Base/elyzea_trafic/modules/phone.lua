-- =====================================================================
--  ELYZEA TRAFIC · téléphone jetable (serveur)
--  Clients PNJ, commandes, négociation, livraisons (PNJ / dead drop),
--  prospection, variétés et prix, équipe. Tous les montants sont calculés ici.
-- =====================================================================
local C = Config.Clients
T.orders = {}      -- [owner] = { [orderId] = order }
T.messages = {}    -- [owner] = { message, ... } (plus récent en dernier)
local nextOrder = 1
local lastSample = {}

local function now() return os.time() end

-- ---------------------------------------------------------------- clients
local function saveClient(c)
    MySQL.update('UPDATE `sched_clients` SET `addiction_level` = ?, `loyalty` = ?, `last_order` = ?, `max_budget` = ?, `preferred_effects_json` = ? WHERE `id` = ?',
        { math.floor(c.addiction * 1000) / 1000, math.floor(c.loyalty * 1000) / 1000, c.lastOrder, c.budget, json.encode(c.prefs), c.id })
end
T.SaveClient = saveClient

local function randomEffects(n)
    local pool = U.copy(Recipes.EffectOrder)
    local out = {}
    for _ = 1, n do
        if #pool == 0 then break end
        out[#out + 1] = table.remove(pool, math.random(#pool))
    end
    return out
end

-- Crée un client (prefs facultatif : { product, effects })
function T.NewClient(owner, prefs)
    T.clients[owner] = T.clients[owner] or {}
    if U.count(T.clients[owner]) >= C.max then return nil end
    prefs = prefs or { product = Recipes.ProductOrder[math.random(#Recipes.ProductOrder)], effects = randomEffects(math.random(1, 2)) }
    local name = C.firstNames[math.random(#C.firstNames)] .. ' ' .. C.lastNames[math.random(#C.lastNames)]
    local phone = ('555-%04d'):format(math.random(0, 9999))
    local budget = math.random(C.budget[1], C.budget[2])
    local addiction = math.random(5, 25) / 100
    local id = MySQL.insert.await('INSERT INTO `sched_clients` (`owner_identifier`, `client_name`, `phone_number`, `addiction_level`, `preferred_effects_json`, `max_budget`, `loyalty`, `last_order`) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { owner, name, phone, addiction, json.encode(prefs), budget, 0.3, 0 })
    if not id then return nil end
    local c = { id = id, owner = owner, name = name, phone = phone, addiction = addiction, prefs = prefs, budget = budget, loyalty = 0.3, lastOrder = 0 }
    T.clients[owner][id] = c
    return c
end

-- ---------------------------------------------------------------- messages
local function push(owner, msg)
    T.messages[owner] = T.messages[owner] or {}
    local list = T.messages[owner]
    msg.t = msg.t or now()
    list[#list + 1] = msg
    while #list > Config.Phone.maxMessages do table.remove(list, 1) end
    local src = Bridge.GetSourceByIdentifier(owner)
    if src then TriggerClientEvent('trafic:phoneMessage', src, msg) end
end
T.PhoneMessage = push

local function publicOrder(o)
    return { id = o.id, client = o.clientName, phone = o.phone, product = o.product, productLabel = Recipes.Products[o.product].label,
             strainName = o.strainName, strainKey = o.strainKey, qty = o.qty, offer = o.offer, status = o.status, expires = o.expires,
             deadline = o.deadline, countered = o.countered, spot = o.status == 'accepted' and o.spot or nil }
end
T.PublicOrder = publicOrder

local function sendOrder(owner, o, removed)
    local src = Bridge.GetSourceByIdentifier(owner)
    if src then TriggerClientEvent('trafic:phoneOrder', src, o.id, removed and nil or publicOrder(o)) end
end

local function ordersOf(owner)
    T.orders[owner] = T.orders[owner] or {}
    return T.orders[owner]
end

-- ---------------------------------------------------------------- génération des commandes
-- Variété du joueur qui correspond le mieux au client
local function pickStrain(owner, c)
    local p = T.PlayerData(owner)
    local best, bestScore
    for key, e in pairs(p.products) do
        local score = (e.product == c.prefs.product) and 10 or 0
        for _, eff in ipairs(c.prefs.effects or {}) do if U.contains(e.effects, eff) then score = score + 3 end end
        score = score + math.random() -- départage
        if not bestScore or score > bestScore then best, bestScore = e, score end
    end
    return best, bestScore and math.floor(bestScore / 3) or 0
end

function T.CreateOrder(owner, c)
    local e, match = pickStrain(owner, c)
    if not e then return nil end
    local value = Mixing.Value(e.product, e.best or 50, e.effects)
    local unit = T.PriceOf(owner, e.key, value)
    local qty = math.random(1, 1 + math.floor(c.addiction * 6))
    while qty > 1 and unit * qty > c.budget do qty = qty - 1 end
    local offer = math.floor(math.min(c.budget, unit * qty) * (0.9 + c.loyalty * 0.2 + math.min(match, 3) * 0.04))
    offer = math.max(1, offer)
    local id = nextOrder
    nextOrder = nextOrder + 1
    local o = { id = id, owner = owner, client = c.id, clientName = c.name, phone = c.phone, product = e.product, strainKey = e.key,
                strainName = e.name, qty = qty, offer = offer, status = 'pending', created = now(), expires = now() + C.orderExpireMinutes * 60 }
    ordersOf(owner)[id] = o
    c.lastOrder = now()
    saveClient(c)
    push(owner, { from = 'client', client = c.name, phone = c.phone, order = id,
        text = ('T\'as %d g de %s ? Je pose %d $.'):format(qty, e.name, offer) })
    sendOrder(owner, o)
    return o
end

local function hasPendingFrom(owner, clientId)
    for _, o in pairs(ordersOf(owner)) do if o.client == clientId then return true end end
    return false
end

CreateThread(function()
    while true do
        Wait(C.orderTick * 1000)
        if T.ready then
            for src, owner in pairs(T.online) do
                local list = T.clients[owner]
                if list and Bridge.GetItemCount(src, Config.Phone.item) > 0 and U.count(T.PlayerData(owner).products) > 0 then
                    local active = U.count(ordersOf(owner))
                    for _, c in pairs(list) do
                        if active >= C.maxPending then break end
                        local cd = (C.cooldownMinutes[2] - (C.cooldownMinutes[2] - C.cooldownMinutes[1]) * c.addiction) * 60
                        if not hasPendingFrom(owner, c.id) and now() - c.lastOrder >= cd
                            and math.random() * 100 < C.orderChance * (0.5 + c.addiction * 1.5) then
                            if T.CreateOrder(owner, c) then active = active + 1 end
                        end
                    end
                end
            end
            -- commandes expirées
            for owner, list in pairs(T.orders) do
                for id, o in pairs(list) do
                    if o.status == 'pending' and now() > o.expires then
                        list[id] = nil
                        sendOrder(owner, o, true)
                        push(owner, { from = 'client', client = o.clientName, phone = o.phone, text = 'Bon, tant pis. Je vais voir ailleurs.' })
                    elseif o.status == 'accepted' and now() > o.deadline then
                        list[id] = nil
                        local c = T.clients[owner] and T.clients[owner][o.client]
                        if c then c.loyalty = U.clamp(c.loyalty - 0.08, 0, 1) saveClient(c) end
                        sendOrder(owner, o, true)
                        push(owner, { from = 'client', client = o.clientName, phone = o.phone, text = 'T\'es où ?! J\'ai attendu pour rien. Laisse tomber.' })
                    end
                end
            end
        end
    end
end)

-- ---------------------------------------------------------------- accepter / refuser / négocier
local function chooseSpot(src)
    local pos = T.Pos(src)
    local cands, nearest, nd = {}, nil, nil
    for i, sp in ipairs(Config.Delivery.spots) do
        local d = U.dist2d(pos, sp.coords)
        if d >= Config.Delivery.minDistance and d <= Config.Delivery.maxDistance then cands[#cands + 1] = i end
        if d >= Config.Delivery.minDistance and (not nd or d < nd) then nearest, nd = i, d end
    end
    local i = #cands > 0 and cands[math.random(#cands)] or nearest or math.random(#Config.Delivery.spots)
    local sp = Config.Delivery.spots[i]
    local models = Config.Delivery.npcModels
    return { x = sp.coords.x, y = sp.coords.y, z = sp.coords.z, h = sp.heading or 0.0, kind = sp.kind or 'npc', model = models[math.random(#models)] }
end

local function acceptOrder(src, owner, o)
    o.status = 'accepted'
    o.spot = chooseSpot(src)
    o.deadline = now() + C.deliveryMinutes * 60
    sendOrder(owner, o)
    push(owner, { from = 'client', client = o.clientName, phone = o.phone, order = o.id,
        text = o.spot.kind == 'drop' and 'Ok. Dépose-le au point que je t\'envoie, je paie quand c\'est récupéré.' or 'Parfait. Rejoins-moi au point GPS.' })
    return publicOrder(o)
end

local function myOrder(src, id)
    local owner = T.Id(src)
    local o = ordersOf(owner)[tonumber(id) or -1]
    return o, owner
end

T.Callback('phone:accept', function(src, id)
    local o, owner = myOrder(src, id)
    if not o or o.status ~= 'pending' then return false, 'Commande introuvable.' end
    if now() > o.expires then return false, 'Trop tard.' end
    return true, acceptOrder(src, owner, o)
end)

T.Callback('phone:refuse', function(src, id)
    local o, owner = myOrder(src, id)
    if not o then return false end
    ordersOf(owner)[o.id] = nil
    local c = T.clients[owner] and T.clients[owner][o.client]
    if c then c.loyalty = U.clamp(c.loyalty - (o.status == 'accepted' and 0.06 or 0.03), 0, 1) saveClient(c) end
    T.AddHeat(owner, Config.Heat.refusal)
    sendOrder(owner, o, true)
    push(owner, { from = 'me', text = 'Pas dispo, désolé.' })
    return true
end)

-- Probabilité qu'un client accepte un prix (0 à 1)
function T.CounterChance(c, offer, price)
    local gap = (price - offer) / math.max(1, offer)
    local p = 0.5 + c.loyalty * 0.3 + c.addiction * 0.35
    if gap > 0 then p = p - gap * 2.2 else p = p + 0.3 end
    return U.clamp(p, 0.02, 0.98)
end

T.Callback('phone:counter', function(src, id, price)
    local o, owner = myOrder(src, id)
    if not o or o.status ~= 'pending' then return false, 'Commande introuvable.' end
    if C.counterOnce and o.countered then return false, 'Tu as déjà fait une contre-proposition.' end
    price = U.int(price, 1, o.offer * 3)
    if not price then return false, ('Prix invalide (1 à %d $).'):format(o.offer * 3) end
    local c = T.clients[owner] and T.clients[owner][o.client]
    if not c then return false end
    o.countered = true
    push(owner, { from = 'me', text = ('Je te le fais à %d $.'):format(price) })
    if math.random() < T.CounterChance(c, o.offer, price) then
        o.offer = price
        push(owner, { from = 'client', client = o.clientName, phone = o.phone, text = 'Ça marche, deal.' })
        return true, { accepted = true, order = acceptOrder(src, owner, o) }
    end
    ordersOf(owner)[o.id] = nil
    c.loyalty = U.clamp(c.loyalty - 0.05, 0, 1)
    saveClient(c)
    T.AddHeat(owner, Config.Heat.refusal)
    sendOrder(owner, o, true)
    push(owner, { from = 'client', client = o.clientName, phone = o.phone, text = 'Trop cher. Oublie.' })
    return true, { accepted = false }
end)

-- ---------------------------------------------------------------- livraison
-- Retire qty unités de la variété (plusieurs lots possibles). Renvoie la qualité moyenne et les effets, ou nil.
local function takeStrain(src, pid, key, qty)
    local item = Recipes.Products[pid].item
    local slots = Bridge.GetItems(src, item, { strainKey = key })
    local total = 0
    for _, it in ipairs(slots) do total = total + it.count end
    if total < qty then return nil end
    table.sort(slots, function(a, b) return (tonumber(a.metadata.quality) or 0) > (tonumber(b.metadata.quality) or 0) end)
    local left, sumQ, effects = qty, 0, nil
    for _, it in ipairs(slots) do
        if left <= 0 then break end
        local n = math.min(left, it.count)
        if Bridge.RemoveItem(src, item, n, nil, it.slot) then
            sumQ = sumQ + (tonumber(it.metadata.quality) or 50) * n
            effects = effects or it.metadata.effects
            left = left - n
        end
    end
    if left > 0 then return nil end
    return sumQ / qty, Mixing.CleanEffects(effects)
end
T.TakeStrain = takeStrain

T.Callback('phone:deliver', function(src, id)
    local o, owner = myOrder(src, id)
    if not o or o.status ~= 'accepted' then return false, 'Commande introuvable.' end
    if now() > o.deadline then return false, 'Trop tard.' end
    if not T.CanAct(src) then return false end
    local sp = o.spot
    if not T.Near(src, vector3(sp.x, sp.y, sp.z), 4.0) then return false, 'Tu n\'es pas au point de rendez-vous.' end
    local q, effects = takeStrain(src, o.product, o.strainKey, o.qty)
    if not q then return false, ('Il te faut %d × %s (%s).'):format(o.qty, o.strainName, Recipes.Products[o.product].label) end
    ordersOf(owner)[o.id] = nil
    sendOrder(owner, o, true)
    local c = T.clients[owner] and T.clients[owner][o.client]
    if c then
        c.loyalty = U.clamp(c.loyalty + 0.03 + q / 2000, 0, 1)
        c.addiction = U.clamp(c.addiction + 0.02 + #effects * 0.01, 0, 1)
        c.budget = math.min(C.budget[2] * 2, c.budget + math.floor(q / 10))
        c.lastOrder = now()
        saveClient(c)
    end
    local pos = vector3(sp.x, sp.y, sp.z)
    local heat = T.AddHeat(owner, sp.kind == 'drop' and Config.Heat.delivery or Config.Heat.sale)
    local zh = T.AddZoneHeat(pos, sp.kind == 'drop' and Config.Heat.delivery or Config.Heat.sale)
    T.MaybeAlert('p:' .. owner, pos, math.max(heat, zh), sp.kind == 'drop' and 'Dépôt suspect signalé par un passant.' or 'Échange de main à main suspect signalé.')
    if sp.kind == 'drop' then
        local amount = o.offer
        push(owner, { from = 'system', text = ('Colis déposé. Paiement de %d $ dans %d s.'):format(amount, Config.Delivery.dropPayDelay) })
        SetTimeout(Config.Delivery.dropPayDelay * 1000, function()
            T.PayOrDefer(owner, amount, 'Trafic : dead drop')
            push(owner, { from = 'client', client = o.clientName, phone = o.phone, text = ('Récupéré. %d $ envoyés.'):format(amount) })
        end)
        return true, { drop = true, amount = amount }
    end
    if not Bridge.AddMoney(src, Config.Money.sale, o.offer, 'Trafic : livraison') then T.PayOrDefer(owner, o.offer, 'Trafic : livraison') end
    push(owner, { from = 'client', client = o.clientName, phone = o.phone, text = 'Merci. À la prochaine.' })
    return true, { drop = false, amount = o.offer }
end)

-- ---------------------------------------------------------------- prospection : échantillon gratuit à un passant
T.Callback('phone:sample', function(src, slot)
    local owner = T.Id(src)
    if lastSample[owner] and now() - lastSample[owner] < C.sample.cooldown then
        return false, ('Attends %d s avant le prochain échantillon.'):format(C.sample.cooldown - (now() - lastSample[owner]))
    end
    if not T.CanAct(src) then return false end
    local it = Bridge.GetSlot(src, tonumber(slot))
    local pid, finished
    if it then pid, finished = Mixing.ProductOfItem(it.name) end
    if not pid or not finished then return false, 'Choisis un produit fini (passé au mélangeur).' end
    if U.count(T.clients[owner] or {}) >= C.max then return false, 'Ton carnet de clients est plein.' end
    if not Bridge.RemoveItem(src, it.name, 1, nil, it.slot) then return false end
    lastSample[owner] = now()
    local m = it.metadata or {}
    local effects = Mixing.CleanEffects(m.effects)
    local chance = math.min(85, C.sample.baseChance + (tonumber(m.quality) or 50) / 4 + #effects * 5)
    T.AddHeat(owner, 0.5)
    if math.random() * 100 >= chance then return true, { won = false, chance = math.floor(chance) } end
    local prefs = { product = pid, effects = {} }
    for i = 1, math.min(2, #effects) do prefs.effects[i] = effects[i] end
    if #prefs.effects == 0 then prefs.effects = randomEffects(1) end
    local c = T.NewClient(owner, prefs)
    if not c then return true, { won = false, chance = math.floor(chance) } end
    push(owner, { from = 'client', client = c.name, phone = c.phone, text = 'Pas mal ton truc… Garde mon numéro, je te recontacte.' })
    return true, { won = true, name = c.name, chance = math.floor(chance) }
end)

-- ---------------------------------------------------------------- données du téléphone
local function productsTab(owner)
    local p = T.PlayerData(owner)
    local out = {}
    for key, e in pairs(p.products) do
        local value = Mixing.Value(e.product, e.best or 50, e.effects)
        out[#out + 1] = { key = key, name = e.name, product = e.product, productLabel = Recipes.Products[e.product] and Recipes.Products[e.product].label or e.product,
                          effects = e.effects, best = e.best, tier = Mixing.Tier(e.best or 50).label, value = value, price = tonumber(p.prices[key]) or value }
    end
    table.sort(out, function(a, b) return a.value > b.value end)
    return out
end

local function clientsTab(owner)
    local out = {}
    for _, c in pairs(T.clients[owner] or {}) do
        out[#out + 1] = { name = c.name, phone = c.phone, addiction = math.floor(c.addiction * 100), loyalty = math.floor(c.loyalty * 100), budget = c.budget,
                          product = Recipes.Products[c.prefs.product] and Recipes.Products[c.prefs.product].label or '?', effects = c.prefs.effects or {} }
    end
    table.sort(out, function(a, b) return a.loyalty > b.loyalty end)
    return out
end

local function sampleItems(src)
    local out = {}
    for _, pid in ipairs(Recipes.ProductOrder) do
        for _, it in ipairs(Bridge.GetItems(src, Recipes.Products[pid].item)) do
            out[#out + 1] = { slot = it.slot, label = it.label, count = it.count }
        end
    end
    return out
end

function T.PhoneData(src)
    local owner = T.Id(src)
    if not T.clients[owner] or U.count(T.clients[owner]) == 0 then
        for _ = 1, C.starting do T.NewClient(owner) end
        push(owner, { from = 'system', text = 'Téléphone activé. Tes premiers clients t\'écriront dès que tu auras une variété à vendre (passe un produit au mélangeur).' })
    end
    local pos = T.Pos(src)
    local zone = U.zoneAt(pos)
    local orders = {}
    for _, o in pairs(ordersOf(owner)) do orders[#orders + 1] = publicOrder(o) end
    table.sort(orders, function(a, b) return a.id < b.id end)
    return {
        heat = math.floor(T.GetHeat(owner)), zone = zone.label, zoneHeat = math.floor(T.zoneHeat[zone.id] or 0),
        orders = orders, messages = T.messages[owner] or {}, products = productsTab(owner), clients = clientsTab(owner),
        samples = sampleItems(src), team = { dealers = T.MyDealers and T.MyDealers(owner, src) or {}, properties = T.MyProperties(owner),
        businesses = T.MyBusinesses and T.MyBusinesses(owner) or {} }, now = now(), maxPrice = 3,
    }
end

T.Callback('phone:open', function(src)
    if Bridge.GetItemCount(src, Config.Phone.item) < 1 then return false, 'Il te faut un téléphone jetable.' end
    return true, T.PhoneData(src)
end)

T.Callback('phone:setPrice', function(src, key, price)
    local owner = T.Id(src)
    local p = T.PlayerData(owner)
    local e = type(key) == 'string' and p.products[key]
    if not e then return false end
    local value = Mixing.Value(e.product, e.best or 50, e.effects)
    price = U.int(price, 1, value * 3)
    if not price then return false, ('Prix entre 1 et %d $.'):format(value * 3) end
    p.prices[key] = price
    T.TouchPlayer(owner)
    return true, price
end)

T.Callback('phone:rename', function(src, key, name)
    local owner = T.Id(src)
    local p = T.PlayerData(owner)
    local e = type(key) == 'string' and p.products[key]
    local clean = Mixing.CleanName(name)
    if not e or not clean then return false, 'Nom invalide (3 à 24 caractères).' end
    e.name = clean
    T.TouchPlayer(owner)
    return true, clean
end)

