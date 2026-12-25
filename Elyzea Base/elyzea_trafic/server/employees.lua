-- =====================================================================
--  ELYZEA TRAFIC · employés de labo (botaniste, chimiste, manutentionnaire)
--  Travaillent tant que la caisse de la propriété paie leur salaire et que
--  les étagères contiennent les matières premières.
-- =====================================================================
local E = Config.Employees
local G = Config.Grow

local function shelvesOf(propId)
    local out = {}
    for _, s in pairs(T.stations) do if s.property == propId and s.type == 'shelf' then out[#out + 1] = s end end
    return out
end
local function stationsOf(propId, ty)
    local out = {}
    for _, s in pairs(T.stations) do if s.property == propId and s.type == ty then out[#out + 1] = s end end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- Nombre d'unités d'un objet dans toutes les étagères (filtre facultatif sur les métadonnées)
local function shelfCount(shelves, name, filter)
    local n = 0
    for _, sh in ipairs(shelves) do
        for _, it in ipairs(Bridge.GetStashItems(T.ShelfStash(sh))) do
            if it.name == name and (not filter or filter(it.metadata or {})) then n = n + it.count end
        end
    end
    return n
end

-- Retire `count` unités des étagères ; renvoie la qualité moyenne et les métadonnées du premier lot, ou nil
local function shelfTake(shelves, name, count, filter)
    if shelfCount(shelves, name, filter) < count then return nil end
    local left, sumQ, firstMeta = count, 0, nil
    for _, sh in ipairs(shelves) do
        local id = T.ShelfStash(sh)
        for _, it in ipairs(Bridge.GetStashItems(id)) do
            if left <= 0 then break end
            if it.name == name and (not filter or filter(it.metadata or {})) then
                local n = math.min(left, it.count)
                if Bridge.StashRemoveItem(id, name, n, nil, it.slot) then
                    local m = it.metadata or {}
                    firstMeta = firstMeta or m
                    sumQ = sumQ + (tonumber(m.quality) or Recipes.Mixer.defaultQuality) * n
                    left = left - n
                end
            end
        end
        if left <= 0 then break end
    end
    if left > 0 then return nil end
    return sumQ / count, firstMeta
end

-- Range dans la première étagère qui a la place
local function shelfPut(shelves, name, count, meta)
    for _, sh in ipairs(shelves) do
        local id = T.ShelfStash(sh)
        if Bridge.StashCanCarry(id, name, count, meta) and Bridge.StashAddItem(id, name, count, meta) then return true end
    end
    return false
end

-- ---------------------------------------------------------------- tâches
local function botaniste(p, emp, et, shelves)
    local done = 0
    for _, s in ipairs(stationsOf(p.id, 'pot')) do
        if done >= et.perTick then break end
        local d = s.data
        if d.plant and (d.growth or 0) >= 100 then
            local item, n, meta = T.HarvestResult(s)
            if item and shelfPut(shelves, item, n, meta) then T.ResetPot(s) done = done + 1 end
        elseif d.plant then
            if (d.water or 0) < 40 and shelfTake(shelves, G.waterItem, 1) then d.water = math.min(100, (d.water or 0) + G.waterAmount) T.TouchStation(s) done = done + 1 end
            if (d.fert or 0) < 20 and shelfTake(shelves, G.fertilizerItem, 1) then d.fert = math.min(100, (d.fert or 0) + G.fertilizerAmount) T.TouchStation(s) done = done + 1 end
        else
            for seed, sd in pairs(Recipes.Seeds) do
                if shelfTake(shelves, seed, 1) then
                    s.data = { plant = sd.plant, seed = seed, stage = 1, growth = 0, water = d.water or 0, fert = d.fert or 0, careSum = 0, careN = 0, quality = 50, planted = os.time() }
                    T.TouchStation(s)
                    T.BroadcastStation(s)
                    done = done + 1
                    break
                end
            end
        end
    end
    return done > 0
end

local function chimiste(p, emp, et, shelves)
    local done = 0
    for _, ty in ipairs({ 'oven', 'press' }) do
        for _, s in ipairs(stationsOf(p.id, ty)) do
            if done >= et.perTick then return true end
            if not (s.data.busyUntil and s.data.busyUntil > os.time()) then
                for _, rid in ipairs(T.RecipesFor(ty)) do
                    local r = Recipes.Lab[rid]
                    local ok = true
                    for _, e in ipairs(r.inputs) do if shelfCount(shelves, e[1]) < e[2] then ok = false break end end
                    if ok then
                        local inputQ
                        for i, e in ipairs(r.inputs) do
                            local q = shelfTake(shelves, e[1], e[2])
                            if i == 1 then inputQ = q end
                        end
                        -- un employé fait comme un joueur moyen : skill de l'employé en % de mini-jeu parfait
                        local quality = T.LabQuality(r, (et.skill or 50) / 100, inputQ)
                        local out = r.output[1]
                        local meta = Mixing.ProductOfItem(out) and { quality = quality, label = ('%s (qualité %d %%)'):format(Bridge.ItemLabel(out), quality) } or nil
                        shelfPut(shelves, out, r.output[2], meta)
                        T.AddPropertyHeat(p.id, Config.Heat.lab)
                        done = done + 1
                        break
                    end
                end
            end
        end
    end
    return done > 0
end

local function manutention(p, emp, et, shelves)
    local done = 0
    for _, s in ipairs(stationsOf(p.id, 'mixer')) do
        local a = s.data.auto
        if a and Recipes.Products[a.product] then
            local prod = Recipes.Products[a.product]
            local n = math.min(et.perTick - done, Recipes.Mixer.maxBatch)
            -- bruts d'abord ; ingrédient éventuel
            local avail = shelfCount(shelves, prod.raw)
            if a.ingredient ~= 'none' then avail = math.min(avail, shelfCount(shelves, a.ingredient)) end
            n = math.min(n, avail)
            if n > 0 then
                local q = shelfTake(shelves, prod.raw, n)
                if q and (a.ingredient == 'none' or shelfTake(shelves, a.ingredient, n)) then
                    local meta = T.MixResult(a.product, { quality = U.round(q), effects = {} }, a.ingredient, a.name)
                    if shelfPut(shelves, prod.item, n, meta) then
                        T.Discover(p.owner, meta)
                        done = done + n
                    end
                end
            end
        end
        if done >= et.perTick then break end
    end
    return done > 0
end

local WORK = { botaniste = botaniste, chimiste = chimiste, manutention = manutention }

function T.EmployeeTick()
    for _, p in pairs(T.properties) do
        local def = U.propertyDef(p.type)
        if def and #p.employees > 0 then
            local shelves = shelvesOf(p.id)
            local changed = false
            for _, emp in ipairs(p.employees) do
                local et = E.types[emp.type]
                if et then
                    local before = emp.status
                    if p.cashBox < et.salary then
                        emp.status = 'unpaid'
                    elseif #shelves == 0 then
                        emp.status = 'noshelf'
                    else
                        p.cashBox = p.cashBox - et.salary
                        local okw, worked = pcall(WORK[emp.type], p, emp, et, shelves)
                        emp.status = (okw and worked) and 'ok' or 'idle'
                        if not okw then print(('^1[elyzea_trafic] employé %s : %s^0'):format(emp.type, tostring(worked))) end
                        emp.last = os.time()
                    end
                    if before ~= emp.status then
                        changed = true
                        if emp.status == 'unpaid' then
                            T.PhoneMessage(p.owner, { from = 'system', text = ('💸 %s (%s, %s) ne travaille plus : la caisse est vide.'):format(emp.name, et.label, def.label) })
                        end
                    end
                    changed = true
                end
            end
            if changed then T.SaveProperty(p) end
        end
    end
end

CreateThread(function()
    while true do
        Wait(E.tickMinutes * 60000)
        if T.ready then T.EmployeeTick() end
    end
end)
