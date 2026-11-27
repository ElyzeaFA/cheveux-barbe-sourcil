-- =====================================================================
--  LSPD ELYZEA - pages de section (§9) : membres, registres (VU, NU, SWAT,
--  IAD… formulaires modifiables), opérations (planification, équipe,
--  briefing, débriefing) et exercices tactiques SWAT.
-- =====================================================================
local function Registry(key)
    for _, r in ipairs(L.Setting('registries') or {}) do if r.key == key then return r end end
end

L.A.section = { fn = function(_, d, ctx)
    local key = L.Clean(d.key, 16)
    local s = L.sections[key]
    if not s or not s.enabled then return { error = 'Section inconnue.' } end
    local lvl = Rules.SectionLevel(ctx, key)
    if lvl < 1 then return { error = 'Vous n\'avez pas accès à cette section.' } end
    local members = {}
    for _, e in ipairs(L.Employees()) do
        local a = L.Agent(e.cid)
        local sg = L.AgentSectionGrades and L.AgentSectionGrades(e.cid)[key]
        if a.section == key or sg then
            members[#members + 1] = { cid = e.cid, name = e.name, matricule = e.matricule, grade = e.grade, level = e.level, role = a.role, func = a.func, online = L.SrcOf(e.cid) ~= nil,
                secGrade = sg and sg.name or nil, secGradeId = sg and sg.id or nil, secRank = sg and sg.rank or 0, head = sg and sg.head or (a.section == key and (a.role == 'responsable' or a.role == 'adjoint')) }
        end
    end
    table.sort(members, function(a, b)
        if (a.secRank or 0) ~= (b.secRank or 0) then return (a.secRank or 0) > (b.secRank or 0) end
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    local regs = {}
    for _, r in ipairs(L.Setting('registries') or {}) do if r.section == key then regs[#regs + 1] = { key = r.key, label = r.label } end end
    local counts = { open = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM `lspd_dossiers` WHERE `section` = ? AND `status` = \'ouvert\'', { key })) or 0 }
    return { section = s, level = lvl, members = members, registries = regs, counts = counts, head = Rules.IsHead(ctx, key) }
end }

-- ---------------------------------------------------------------------
-- Registres (établissements, saisies, inventaire tactique, sanctions…)
-- ---------------------------------------------------------------------
L.A.registry = { fn = function(_, d, ctx)
    local r = Registry(d.key)
    if not r then return { error = 'Registre inconnu.' } end
    local lvl = Rules.SectionLevel(ctx, r.section)
    if lvl < 1 then return { error = 'Registre réservé à la section ' .. r.section .. '.' } end
    local rows = MySQL.query.await('SELECT `id`, `data`, `dossier_id`, `author_name`, UNIX_TIMESTAMP(`created_at`) AS t, UNIX_TIMESTAMP(`updated_at`) AS u FROM `lspd_registry` WHERE `registry` = ? AND `archived` = ? ORDER BY `id` DESC LIMIT 200',
        { r.key, d.archived and 1 or 0 }) or {}
    for _, row in ipairs(rows) do row.data = L.Decode(row.data, {}) end
    return { registry = r, list = rows, level = lvl }
end }

L.A.registrySave = { fn = function(_, d, ctx)
    local r = Registry(d.key)
    if not r then return { error = 'Registre inconnu.' } end
    local lvl = Rules.SectionLevel(ctx, r.section)
    local id = L.Int(d.id, 1)
    if lvl < (id and 2 or 3) then return { error = id and 'Modification impossible avec votre grade.' or 'Création impossible avec votre grade.' } end
    local data, input = {}, type(d.data) == 'table' and d.data or {}
    for _, f in ipairs(r.fields or {}) do
        local v = input[f.key]
        if f.type == 'number' then v = tonumber(v)
        elseif f.type == 'select' then v = L.Has(f.options, v) and v or nil
        else v = L.Clean(v, f.type == 'textarea' and 2000 or 200) if v == '' then v = nil end end
        if f.required and v == nil then return { error = ('Champ obligatoire : %s.'):format(f.label) } end
        data[f.key] = v
    end
    local dossier = L.Int(d.dossier, 1)
    if dossier and not L.DossierFor(ctx, dossier, 2) then return { error = 'Dossier lié inaccessible.' } end
    if id then
        local old = MySQL.single.await('SELECT `data` FROM `lspd_registry` WHERE `id` = ? AND `registry` = ?', { id, r.key })
        if not old then return { error = 'Entrée introuvable.' } end
        MySQL.update.await('UPDATE `lspd_registry` SET `data` = ?, `dossier_id` = ? WHERE `id` = ?', { L.Encode(data), dossier, id })
        L.Audit(ctx, 'Registre modifié : ' .. r.label, 'registry', id, ('Ancienne valeur : %s'):format(tostring(old.data):sub(1, 400)), r.section == 'IAD')
        return { ok = true, id = id }
    end
    local nid = MySQL.insert.await('INSERT INTO `lspd_registry` (`registry`, `data`, `dossier_id`, `author_name`) VALUES (?, ?, ?, ?)', { r.key, L.Encode(data), dossier, ctx.name })
    L.Audit(ctx, 'Registre : ' .. r.label, 'registry', nid, nil, r.section == 'IAD')
    return { ok = true, id = nid }
end }

L.A.registryArchive = { fn = function(_, d, ctx)
    local r = Registry(d.key)
    if not r or Rules.SectionLevel(ctx, r.section) < 3 then return { error = 'Accès refusé.' } end
    MySQL.update.await('UPDATE `lspd_registry` SET `archived` = ? WHERE `id` = ? AND `registry` = ?', { d.restore and 0 or 1, L.Int(d.id, 1), r.key })
    L.Audit(ctx, d.restore and 'Registre : restauré' or 'Registre : archivé', 'registry', d.id, r.label)
    return { ok = true }
end }

-- ---------------------------------------------------------------------
-- Opérations (SWAT, sous couverture VU, toute section)
-- ---------------------------------------------------------------------
local OSTATUS = { planifiee = 'Planifiée', en_cours = 'En cours', terminee = 'Terminée', annulee = 'Annulée' }
local function OpLevel(ctx, op)
    local lvl = Rules.SectionLevel(ctx, op.section)
    -- Membres de l'équipe : consultation et débriefing
    for _, m in ipairs(L.Decode(op.team, {})) do if m.cid == ctx.cid then lvl = math.max(lvl, 2) end end
    return lvl
end

L.A.operations = { fn = function(_, d, ctx)
    local sec = L.Clean(d.section, 16)
    local rows = MySQL.query.await('SELECT *, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_operations` WHERE (? = \'\' OR `section` = ?) ORDER BY `id` DESC LIMIT 100', { sec, sec }) or {}
    local list = {}
    for _, op in ipairs(rows) do
        if OpLevel(ctx, op) >= 1 then
            list[#list + 1] = { id = op.id, section = op.section, kind = op.kind, title = op.title, status = op.status, planned = op.planned_at, author = op.author_name, t = op.t,
                team = #L.Decode(op.team, {}) }
        end
    end
    return { list = list }
end }

L.A.operation = { fn = function(_, d, ctx)
    local op = MySQL.single.await('SELECT *, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_operations` WHERE `id` = ?', { L.Int(d.id, 1) })
    local lvl = op and OpLevel(ctx, op) or 0
    if lvl < 1 then return { error = 'Opération introuvable.' } end
    op.team, op.equipment, op.level = L.Decode(op.team, {}), L.Decode(op.equipment, {}), lvl
    return { operation = op }
end }

L.A.operationSave = { fn = function(_, d, ctx)
    local id = L.Int(d.id, 1)
    local sec = L.Clean(d.section, 16)
    local old
    if id then
        old = MySQL.single.await('SELECT * FROM `lspd_operations` WHERE `id` = ?', { id })
        if not old then return { error = 'Opération introuvable.' } end
        sec = old.section
        if OpLevel(ctx, old) < 2 then return { error = 'Modification impossible.' } end
    elseif not L.sections[sec] or Rules.SectionLevel(ctx, sec) < 3 then return { error = 'Planification réservée aux agents pouvant créer des dossiers dans la section.' } end
    local kind = L.Clean(d.kind, 40)
    if not L.Has(L.Setting('operationKinds'), kind) then kind = (L.Setting('operationKinds') or { 'Opération' })[1] end
    local title = L.Clean(d.title, 140)
    if #title < 3 then return { error = 'Titre de l\'opération ?' } end
    local team = {}
    for _, m in ipairs(type(d.team) == 'table' and d.team or {}) do
        local e = L.Emp(L.Clean(type(m) == 'table' and m.cid or m, 50))
        if e and #team < 30 then team[#team + 1] = { cid = e.cid, name = e.name, matricule = e.matricule, role = L.Clean(type(m) == 'table' and m.role or '', 40) } end
    end
    local equip = {}
    for _, x in ipairs(type(d.equipment) == 'table' and d.equipment or {}) do
        local s = L.Clean(x, 80)
        if s ~= '' and #equip < 40 then equip[#equip + 1] = s end
    end
    local status = OSTATUS[d.status] and d.status or (old and old.status) or 'planifiee'
    local dossier = L.Int(d.dossier, 1)
    if dossier and not L.DossierFor(ctx, dossier, 1) then return { error = 'Dossier lié inaccessible.' } end
    if id then
        MySQL.update.await('UPDATE `lspd_operations` SET `kind` = ?, `title` = ?, `briefing` = ?, `team` = ?, `equipment` = ?, `status` = ?, `debriefing` = ?, `dossier_id` = ?, `planned_at` = ? WHERE `id` = ?',
            { kind, title, L.Clean(d.briefing, 6000), L.Encode(team), L.Encode(equip), status, L.Clean(d.debriefing, 6000), dossier, L.Clean(d.planned, 40), id })
        L.Audit(ctx, 'Opération mise à jour', 'operation', id, ('%s · %s'):format(title, OSTATUS[status]), sec == 'IAD' or sec == 'VU')
        if status == 'terminee' and old.status ~= 'terminee' then for _, m in ipairs(team) do L.AddXp(m.cid, 'operation', sec, 'Opération ' .. title) end end
    else
        id = MySQL.insert.await([[INSERT INTO `lspd_operations` (`section`, `kind`, `title`, `briefing`, `team`, `equipment`, `status`, `dossier_id`, `planned_at`, `author_cid`, `author_name`)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], { sec, kind, title, L.Clean(d.briefing, 6000), L.Encode(team), L.Encode(equip), status, dossier, L.Clean(d.planned, 40), ctx.cid, ctx.name })
        L.Audit(ctx, 'Opération planifiée', 'operation', id, title, sec == 'IAD' or sec == 'VU')
        for _, m in ipairs(team) do
            if m.cid ~= ctx.cid then L.NotifyAgent(m.cid, 'operation', ('Opération « %s » : vous êtes dans l\'équipe (%s).'):format(title, m.role ~= '' and m.role or 'membre'), 'operation:' .. id) end
        end
    end
    return { ok = true, id = id, message = 'Opération enregistrée.' }
end }

-- ---------------------------------------------------------------------
-- Exercices tactiques (SWAT) : réponses vérifiées ici
-- ---------------------------------------------------------------------
L.tactical = {}
L.A.tacticalStart = { fn = function(src, _, ctx)
    if Rules.SectionLevel(ctx, 'SWAT') < 1 then return { error = 'Exercices réservés au SWAT.' } end
    local sc = L.Setting('tactical') or LspdConfig.TacticalScenarios
    local qs = {}
    for i, s in ipairs(sc) do qs[#qs + 1] = { i = i, q = s.q, a = s.a } end
    L.tactical[src] = { started = os.time(), n = #qs }
    return { questions = qs }
end }

L.A.tacticalSubmit = { fn = function(src, d, ctx)
    local g = L.tactical[src]
    L.tactical[src] = nil
    if not g then return { error = 'Aucun exercice en cours.' } end
    local sc = L.Setting('tactical') or LspdConfig.TacticalScenarios
    local good, details = 0, {}
    local ans = type(d.answers) == 'table' and d.answers or {}
    for i, s in ipairs(sc) do
        local ok = tonumber(ans[i]) == s.good
        if ok then good = good + 1 end
        details[i] = { ok = ok, good = s.good }
    end
    local score = #sc > 0 and math.floor(good / #sc * 100 + 0.5) or 0
    MySQL.insert.await('INSERT INTO `lspd_trainings` (`citizenid`, `training`, `result`, `score`, `notes`, `instructor`) VALUES (?, ?, ?, ?, ?, ?)',
        { ctx.cid, 'exercice_tactique', score >= 75 and 'valide' or 'echec', score, ('%d/%d bonnes décisions en %d s'):format(good, #sc, os.time() - g.started), 'Exercice automatique' })
    if score >= 75 then L.AddXp(ctx.cid, 'minigame', 'SWAT', 'Exercice tactique') end
    return { score = score, good = good, total = #sc, details = details }
end }
AddEventHandler('playerDropped', function() L.tactical[source] = nil end)
