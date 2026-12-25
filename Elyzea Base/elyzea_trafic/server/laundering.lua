-- =====================================================================
--  ELYZEA TRAFIC · blanchiment
--  Commerces achetables (laverie, garage, fast-food). Un dépôt d'argent sale
--  à la fois par commerce, plafond journalier, minuterie réelle en base
--  (started_at / finish_at), puis retrait en argent propre.
-- =====================================================================
local L = Config.Laundering

local function today() return os.date('%Y-%m-%d') end

-- Ligne de blanchiment (créée au besoin)
local function account(owner, biz)
    local row = MySQL.single.await([[SELECT `id`, `pending_amount`, `daily_limit`, `daily_used`,
        UNIX_TIMESTAMP(`started_at`) AS `started`, UNIX_TIMESTAMP(`finish_at`) AS `finish`
        FROM `sched_laundering` WHERE `owner_identifier` = ? AND `business_id` = ?]], { owner, biz.id })
    if not row then
        MySQL.insert.await('INSERT IGNORE INTO `sched_laundering` (`owner_identifier`, `business_id`, `daily_limit`) VALUES (?, ?, ?)', { owner, biz.id, biz.dailyLimit })
        return { pending = 0, limit = biz.dailyLimit, used = 0 }
    end
    local a = { id = row.id, pending = tonumber(row.pending_amount) or 0, limit = biz.dailyLimit, used = tonumber(row.daily_used) or 0,
                started = tonumber(row.started), finish = tonumber(row.finish) }
    -- le plafond repart à zéro chaque jour (jour du dernier dépôt)
    if a.started and os.date('%Y-%m-%d', a.started) ~= today() then a.used = 0 end
    return a
end

local function ownedBy(bizId)
    local row = T.PropByType(bizId)
    return row and row.owner or nil
end

-- Onglet Équipe du téléphone
function T.MyBusinesses(owner)
    local out = {}
    for _, b in ipairs(L.businesses) do
        if ownedBy(b.id) == owner then
            local a = account(owner, b)
            out[#out + 1] = { label = b.label, pending = a.pending, finish = a.finish, used = a.used, limit = b.dailyLimit, fee = math.floor(b.fee * 100) }
        end
    end
    return out
end

T.Callback('biz:info', function(src, bizId)
    local b = U.businessDef(bizId)
    if not b or not T.Near(src, b.coords, 4.0) then return nil, 'Trop loin.' end
    local me = T.Id(src)
    local owner = ownedBy(b.id)
    local out = { id = b.id, label = b.label, type = b.type, price = b.price, dailyLimit = b.dailyLimit, minutes = b.minutes, fee = math.floor(b.fee * 100),
                  owned = owner ~= nil, mine = owner == me, now = os.time(), minDeposit = L.minDeposit }
    if out.mine then
        local a = account(me, b)
        out.pending, out.finish, out.used = a.pending, a.finish, a.used
        out.dirty = Bridge.GetMoney(src, 'dirty')
    end
    return out
end)

T.Callback('biz:buy', function(src, bizId)
    local b = U.businessDef(bizId)
    if not b or not T.Near(src, b.coords, 4.0) then return false, 'Trop loin.' end
    if ownedBy(b.id) then return false, 'Ce commerce a déjà un propriétaire.' end
    local me = T.Id(src)
    if not Bridge.RemoveMoney(src, Config.Money.property, b.price, 'Achat : ' .. b.label) then return false, 'Pas assez d\'argent.' end
    local id = MySQL.insert.await('INSERT INTO `sched_properties` (`owner_identifier`, `property_type`, `coords`, `rotation`, `employees_json`) VALUES (?, ?, ?, 0, ?)',
        { me, b.id, T.EncodeCoords(b.coords.x, b.coords.y, b.coords.z), '[]' })
    if not id then Bridge.AddMoney(src, Config.Money.property, b.price) return false, 'Impossible (base de données).' end
    T.properties[id] = { id = id, owner = me, type = b.id, x = b.coords.x, y = b.coords.y, z = b.coords.z, h = 0.0, heat = 0, employees = {}, cashBox = 0 }
    account(me, b)
    T.BroadcastOwnership()
    return true, ('%s est à toi. Dépose de l\'argent sale pour le blanchir.'):format(b.label)
end)

T.Callback('biz:deposit', function(src, bizId, amount)
    local b = U.businessDef(bizId)
    if not b or not T.Near(src, b.coords, 4.0) then return false, 'Trop loin.' end
    local me = T.Id(src)
    if ownedBy(b.id) ~= me then return false, 'Ce commerce n\'est pas à toi.' end
    amount = U.int(amount, L.minDeposit, 100000000)
    if not amount then return false, ('Minimum %d $.'):format(L.minDeposit) end
    local a = account(me, b)
    if a.pending > 0 then return false, 'Un blanchiment est déjà en cours ici.' end
    if a.used + amount > b.dailyLimit then return false, ('Plafond du jour : encore %d $ possibles.'):format(math.max(0, b.dailyLimit - a.used)) end
    if not Bridge.RemoveMoney(src, 'dirty', amount, 'Blanchiment : ' .. b.label) then return false, 'Tu n\'as pas autant d\'argent sale.' end
    local finish = os.time() + b.minutes * 60
    local n = MySQL.update.await([[UPDATE `sched_laundering` SET `pending_amount` = ?, `started_at` = FROM_UNIXTIME(?), `finish_at` = FROM_UNIXTIME(?),
        `daily_limit` = ?, `daily_used` = ? WHERE `owner_identifier` = ? AND `business_id` = ? AND `pending_amount` = 0]],
        { amount, os.time(), finish, b.dailyLimit, a.used + amount, me, b.id })
    if not n or n < 1 then
        Bridge.AddMoney(src, 'dirty', amount, 'Blanchiment annulé')
        return false, 'Impossible pour le moment.'
    end
    T.AddHeat(me, 1)
    return true, ('%d $ en cours de blanchiment : prêt dans %d min (commission %d %%).'):format(amount, b.minutes, math.floor(b.fee * 100))
end)

T.Callback('biz:collect', function(src, bizId)
    local b = U.businessDef(bizId)
    if not b or not T.Near(src, b.coords, 4.0) then return false, 'Trop loin.' end
    local me = T.Id(src)
    if ownedBy(b.id) ~= me then return false end
    local a = account(me, b)
    if a.pending <= 0 then return false, 'Rien à récupérer.' end
    if not a.finish or os.time() < a.finish then return false, ('Encore %d min.'):format(math.ceil(((a.finish or os.time()) - os.time()) / 60)) end
    -- remise à zéro conditionnelle : un seul retrait possible
    local n = MySQL.update.await('UPDATE `sched_laundering` SET `pending_amount` = 0 WHERE `owner_identifier` = ? AND `business_id` = ? AND `pending_amount` = ?',
        { me, b.id, a.pending })
    if not n or n < 1 then return false end
    local clean = math.floor(a.pending * (1 - b.fee))
    if not Bridge.AddMoney(src, Config.Money.launderOut, clean, 'Blanchiment : ' .. b.label) then
        MySQL.update.await('UPDATE `sched_laundering` SET `pending_amount` = ? WHERE `owner_identifier` = ? AND `business_id` = ?', { a.pending, me, b.id })
        return false, 'Impossible pour le moment.'
    end
    return true, ('%d $ propres versés (commission %d $).'):format(clean, a.pending - clean)
end)
