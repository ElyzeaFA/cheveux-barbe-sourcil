-- =====================================================================
--  LSPD ELYZEA - applications du bureau de l'ordinateur liées aux autres
--  parties de la police (même ressource) :
--   · Unité cynophile : chiens de la police (k9/), maîtres-chiens formés,
--     centres cynophiles posés par le staff.
--  (Le MDT de la police s'ouvre côté client : tablette d'elyzea_police.)
-- =====================================================================
L.A.k9Unit = { fn = function(_, _, ctx)
    local dogs = {}
    if K9S then
        local rows = MySQL.query.await([[SELECT `id`, `owner`, `name`, `breed`, `specialty`, `level`, `xp`, `health`, `injured_until`
            FROM `elyzea_k9_dogs` WHERE `side` = 'police' ORDER BY `level` DESC, `name` ASC]]) or {}
        local now = os.time()
        for _, r in ipairs(rows) do
            local e = L.Emp(r.owner)
            local b = K9 and K9.Breed(r.breed)
            local s = r.specialty and K9 and K9.Specialty(r.specialty)
            dogs[#dogs + 1] = { id = r.id, name = r.name, breed = b and b.label or r.breed, specialty = s and s.label or nil, level = tonumber(r.level) or 1,
                handler = e and e.name or '— (ancien agent)', matricule = e and e.matricule or nil, grade = e and e.grade or nil, mine = r.owner == ctx.cid,
                injured = (tonumber(r.injured_until) or 0) > now and math.ceil(((tonumber(r.injured_until) or 0) - now) / 60) or 0,
                active = K9S.Active and K9S.Active[r.id] ~= nil }
        end
    end
    -- Maîtres-chiens formés (formation K-9 validée et valable)
    local trained = {}
    local key = (K9Config and K9Config.Trainer and K9Config.Trainer.training) or 'k9'
    for _, e in ipairs(L.Employees()) do
        if L.HasTraining and L.HasTraining(e.cid, key) then
            local hasDog = false
            for _, d in ipairs(dogs) do if d.matricule and d.matricule == e.matricule then hasDog = true end end
            trained[#trained + 1] = { name = e.name, matricule = e.matricule, grade = e.grade, hasDog = hasDog }
        end
    end
    table.sort(trained, function(a, b) return a.name < b.name end)
    local centers = {}
    for _, t in ipairs(GlobalState.k9Trainers or {}) do centers[#centers + 1] = { name = t.name, x = t.x, y = t.y } end
    return { dogs = dogs, trained = trained, centers = centers, training = key }
end }

-- GPS vers un centre cynophile
L.A.k9Gps = { fn = function(src, d)
    local x, y = tonumber(d.x), tonumber(d.y)
    if not x or not y then return { error = 'Position inconnue.' } end
    TriggerClientEvent('elyzea_lspd:client:waypoint', src, x, y, 'Centre cynophile')
    return { ok = true, message = 'Itinéraire tracé vers le centre cynophile.' }
end }
