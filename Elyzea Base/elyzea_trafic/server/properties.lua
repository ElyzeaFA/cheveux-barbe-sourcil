-- =====================================================================
--  ELYZEA TRAFIC · propriétés (labos / serres) : achat, caisse des salaires,
--  employés ; synchronisation du « monde » vers les clients.
--  Les commerces de blanchiment utilisent la même table (voir laundering.lua).
-- =====================================================================

-- Ligne de propriété d'un id de config (property_type)
function T.PropByType(typeId)
    for _, p in pairs(T.properties) do if p.type == typeId then return p end end
    return nil
end

-- Propriété du joueur qui contient la position (nil sinon)
function T.OwnedPropertyAt(owner, pos)
    for _, p in pairs(T.properties) do
        local def = U.propertyDef(p.type)
        if def and p.owner == owner and U.dist(pos, def.coords) <= def.radius then return p, def end
    end
    return nil
end

function T.SaveProperty(p)
    MySQL.update('UPDATE `sched_properties` SET `employees_json` = ?, `cash_box` = ?, `heat_level` = ? WHERE `id` = ?',
        { json.encode(p.employees or {}), math.floor(p.cashBox), math.floor(p.heat * 10) / 10, p.id })
end

-- ---------------------------------------------------------------- monde (envoyé à chaque client)
function T.PublicStation(s, viewer)
    local d = s.data or {}
    return { id = s.id, type = s.type, x = s.x, y = s.y, z = s.z, h = s.h, mine = s.owner == viewer,
             plant = d.plant, stage = d.stage or 0, busy = d.busyUntil and d.busyUntil > os.time() or nil }
end
-- mine : le joueur peut gérer ce dealer (le sien, ou celui de son groupe avec la permission)
function T.PublicDealer(d, viewer, src)
    local mine = d.owner == viewer and not d.group
    if src and T.CanManageDealer then mine = T.CanManageDealer(src, d) end
    return { id = d.id, model = d.model, x = d.x, y = d.y, z = d.z, h = d.h, mine = mine, active = d.active, group = d.group ~= nil }
end

function T.SendWorld(src)
    local viewer = T.Id(src)
    local props = {}
    for _, def in ipairs(Config.Properties) do
        local row = T.PropByType(def.id)
        props[#props + 1] = { id = def.id, owned = row ~= nil, mine = row ~= nil and row.owner == viewer }
    end
    local biz = {}
    for _, def in ipairs(Config.Laundering.businesses) do
        local row = T.PropByType(def.id)
        biz[#biz + 1] = { id = def.id, owned = row ~= nil, mine = row ~= nil and row.owner == viewer }
    end
    local st = {}
    for _, s in pairs(T.stations) do st[#st + 1] = T.PublicStation(s, viewer) end
    local dl = {}
    for _, d in pairs(T.dealers) do dl[#dl + 1] = T.PublicDealer(d, viewer, src) end
    TriggerClientEvent('trafic:world', src, { properties = props, businesses = biz, stations = st, dealers = dl })
end

-- Mise à jour d'un poste (ou suppression si removed) pour tous les joueurs connectés
function T.BroadcastStation(s, removed)
    for src, id in pairs(T.online) do
        if removed then TriggerClientEvent('trafic:station', src, s.id, nil)
        else TriggerClientEvent('trafic:station', src, s.id, T.PublicStation(s, id)) end
    end
end
function T.BroadcastDealer(d, removed)
    for src, id in pairs(T.online) do
        if removed then TriggerClientEvent('trafic:dealer', src, d.id, nil)
        else TriggerClientEvent('trafic:dealer', src, d.id, T.PublicDealer(d, id, src)) end
    end
end
function T.BroadcastOwnership()
    for src in pairs(T.online) do
        local viewer = T.online[src]
        local props, biz = {}, {}
        for _, def in ipairs(Config.Properties) do
            local row = T.PropByType(def.id)
            props[#props + 1] = { id = def.id, owned = row ~= nil, mine = row ~= nil and row.owner == viewer }
        end
        for _, def in ipairs(Config.Laundering.businesses) do
            local row = T.PropByType(def.id)
            biz[#biz + 1] = { id = def.id, owned = row ~= nil, mine = row ~= nil and row.owner == viewer }
        end
        TriggerClientEvent('trafic:ownership', src, props, biz)
    end
end

-- ---------------------------------------------------------------- rappels
local function stationsIn(propId)
    local n = 0
    for _, s in pairs(T.stations) do if s.property == propId then n = n + 1 end end
    return n
end
T.StationsIn = stationsIn

T.Callback('property:info', function(src, typeId)
    local def = U.propertyDef(typeId)
    if not def then return nil end
    if not T.Near(src, def.coords, def.radius) then return nil, 'Trop loin.' end
    local me = T.Id(src)
    local row = T.PropByType(typeId)
    local out = { id = def.id, label = def.label, price = def.price, radius = def.radius, maxStations = def.maxStations,
                  maxEmployees = def.maxEmployees, owned = row ~= nil, mine = row ~= nil and row.owner == me }
    if out.mine then
        out.cashBox = row.cashBox
        out.heat = math.floor(row.heat)
        out.stations = stationsIn(row.id)
        out.employees = row.employees
        out.resale = stationsIn(row.id) == 0 and math.floor(def.price * Config.PropertyResale) or nil
        out.types = {}
        for id, t in pairs(Config.Employees.types) do
            out.types[#out.types + 1] = { id = id, label = t.label, icon = t.icon, hireCost = t.hireCost, salary = t.salary, desc = t.desc }
        end
        table.sort(out.types, function(a, b) return a.hireCost < b.hireCost end)
        out.salaryAccount = Config.Money.cashBox
    end
    return out
end)

T.Callback('property:buy', function(src, typeId)
    local def = U.propertyDef(typeId)
    if not def or not T.Near(src, def.coords, 4.0) then return false, 'Approche-toi de l\'entrée.' end
    if T.PropByType(typeId) then return false, 'Déjà vendue.' end
    local me = T.Id(src)
    if not Bridge.RemoveMoney(src, Config.Money.property, def.price, 'Achat : ' .. def.label) then return false, 'Pas assez d\'argent.' end
    local id = MySQL.insert.await('INSERT INTO `sched_properties` (`owner_identifier`, `property_type`, `coords`, `rotation`, `employees_json`) VALUES (?, ?, ?, ?, ?)',
        { me, def.id, T.EncodeCoords(def.coords.x, def.coords.y, def.coords.z), def.heading or 0.0, '[]' })
    if not id then
        Bridge.AddMoney(src, Config.Money.property, def.price, 'Remboursement : ' .. def.label)
        return false, 'Achat impossible (base de données).'
    end
    T.properties[id] = { id = id, owner = me, type = def.id, x = def.coords.x, y = def.coords.y, z = def.coords.z, h = def.heading or 0.0,
                         heat = 0, employees = {}, cashBox = 0 }
    T.BroadcastOwnership()
    return true, ('%s achetée. Pose tes postes (pots, mélangeur, four…) dans un rayon de %d m.'):format(def.label, math.floor(def.radius))
end)

T.Callback('property:sell', function(src, typeId)
    local def = U.propertyDef(typeId)
    local row = T.PropByType(typeId)
    if not def or not row or row.owner ~= T.Id(src) then return false end
    if not T.Near(src, def.coords, 4.0) then return false, 'Approche-toi de l\'entrée.' end
    if stationsIn(row.id) > 0 then return false, 'Ramasse d\'abord tous tes postes.' end
    local refund = math.floor(def.price * Config.PropertyResale) + math.floor(row.cashBox)
    MySQL.query.await('DELETE FROM `sched_properties` WHERE `id` = ?', { row.id })
    T.properties[row.id] = nil
    Bridge.AddMoney(src, Config.Money.property, math.floor(def.price * Config.PropertyResale), 'Revente : ' .. def.label)
    if row.cashBox > 0 then Bridge.AddMoney(src, Config.Money.cashBox, math.floor(row.cashBox), 'Caisse : ' .. def.label) end
    T.BroadcastOwnership()
    return true, ('Revendue : %d $ (caisse comprise).'):format(refund)
end)

T.Callback('property:cash', function(src, typeId, action, amount)
    local def = U.propertyDef(typeId)
    local row = T.PropByType(typeId)
    if not def or not row or row.owner ~= T.Id(src) then return false end
    if not T.Near(src, def.coords, def.radius) then return false, 'Trop loin.' end
    amount = U.int(amount, 1, 10000000)
    if not amount then return false, 'Montant invalide.' end
    if action == 'deposit' then
        if not Bridge.RemoveMoney(src, Config.Money.cashBox, amount, 'Caisse : ' .. def.label) then return false, 'Pas assez d\'argent.' end
        row.cashBox = row.cashBox + amount
    elseif action == 'withdraw' then
        if row.cashBox < amount then return false, 'La caisse ne contient pas autant.' end
        row.cashBox = row.cashBox - amount
        if not Bridge.AddMoney(src, Config.Money.cashBox, amount, 'Caisse : ' .. def.label) then row.cashBox = row.cashBox + amount return false, 'Impossible.' end
    else return false end
    T.SaveProperty(row)
    return true, row.cashBox
end)

T.Callback('property:hire', function(src, typeId, empType)
    local def = U.propertyDef(typeId)
    local row = T.PropByType(typeId)
    local et = Config.Employees.types[empType]
    if not def or not row or not et or row.owner ~= T.Id(src) then return false end
    if not T.Near(src, def.coords, def.radius) then return false, 'Trop loin.' end
    if #row.employees >= (def.maxEmployees or 1) then return false, 'Plus de place pour un employé ici.' end
    if not Bridge.RemoveMoney(src, Config.Money.hire, et.hireCost, 'Embauche : ' .. et.label) then return false, 'Pas assez d\'argent.' end
    local names = Config.Employees.names
    local emp = { id = math.random(100000, 999999), type = empType, name = names[math.random(#names)], hired = os.time(), status = 'ok' }
    row.employees[#row.employees + 1] = emp
    T.SaveProperty(row)
    return true, ('%s %s rejoint la propriété (salaire : %d $ toutes les %d min, pris dans la caisse).'):format(et.label, emp.name, et.salary, Config.Employees.tickMinutes)
end)

T.Callback('property:fire', function(src, typeId, empId)
    local def = U.propertyDef(typeId)
    local row = T.PropByType(typeId)
    if not def or not row or row.owner ~= T.Id(src) then return false end
    if not T.Near(src, def.coords, def.radius) then return false, 'Trop loin.' end
    for i, e in ipairs(row.employees) do
        if e.id == tonumber(empId) then
            table.remove(row.employees, i)
            T.SaveProperty(row)
            return true, e.name .. ' est renvoyé.'
        end
    end
    return false
end)

-- Liste de mes propriétés (téléphone, onglet Équipe)
function T.MyProperties(owner)
    local out = {}
    for _, p in pairs(T.properties) do
        local def = U.propertyDef(p.type)
        if def and p.owner == owner then
            local emps = {}
            for _, e in ipairs(p.employees) do
                local et = Config.Employees.types[e.type]
                emps[#emps + 1] = { name = e.name, label = et and et.label or e.type, icon = et and et.icon or '👤', status = e.status, last = e.last }
            end
            out[#out + 1] = { label = def.label, cashBox = p.cashBox, heat = math.floor(p.heat), stations = stationsIn(p.id), employees = emps }
        end
    end
    return out
end
