-- =====================================================================
--  LSPD ELYZEA - menu administrateur (§13) : /lspd_admin
--  Permission admin_menu « lspd_admin » (ou ACE elyzea.lspd.admin).
--  Grades, sections, permissions, ordinateurs, contenus, comptes,
--  historiques, sauvegardes et restauration de configuration.
-- =====================================================================
local A = L.Admin
local function Staff(src) return { cid = L.Cid(src), name = L.StaffName(src) } end

local function RuleView(g)
    local r = L.Rule(g.id)
    local caps = {}
    for k in pairs(r.caps) do caps[k] = true end
    return { id = g.id, job = g.job, name = g.name, level = g.level, tier = r.tier, caps = caps, auto = r.auto == true }
end

A.overview = { fn = function()
    local grades = {}
    for _, g in ipairs(L.Grades()) do grades[#grades + 1] = RuleView(g) end
    local counts = {}
    for _, k in ipairs({ 'lspd_accounts', 'lspd_dossiers', 'lspd_evidence', 'lspd_reports', 'lspd_orgs' }) do counts[k] = tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(k))) or 0 end
    local settings = {}
    for k in pairs(L.DEFAULTS) do settings[k] = L.Setting(k) end
    if not settings.offenses then settings.offenses = L.Offenses() end
    return { grades = grades, sections = L.SectionList(), computers = L.ComputerList(), settings = settings, counts = counts, caps = LspdConfig.Caps, tiers = LspdConfig.Tiers,
        tools = LspdConfig.Tools, map = LspdConfig.Map, jobs = LspdConfig.Jobs }
end }

-- ---------------------------------------------------------------------
-- Grades : tier et capacités par grade (les noms / niveaux restent dans elyzea_police)
-- ---------------------------------------------------------------------
A.gradeRule = { fn = function(src, d)
    local g = L.GradeById(d.id)
    if not g then return { error = 'Grade introuvable.' } end
    local tier
    for _, t in ipairs(LspdConfig.Tiers) do if t.key == d.tier then tier = t.key end end
    if not tier then return { error = 'Rôle officiel inconnu.' } end
    local caps = {}
    if d.resetCaps then caps = L.TierCaps(tier)
    else for _, c in ipairs(LspdConfig.Caps) do if type(d.caps) == 'table' and d.caps[c.key] then caps[c.key] = true end end end
    L.SaveRule(g.id, tier, caps)
    L.Audit(Staff(src), 'Admin : droits du grade', 'grade', g.id, ('%s → %s'):format(g.name, tier), true)
    return { ok = true, message = 'Droits du grade enregistrés.' }
end }

-- Hiérarchie officielle (§4) : 14 grades créés dans elyzea_police, agents reclassés par rang
A.installOfficial = { fn = function(src, d)
    if d.confirm ~= true then return { error = 'Confirmation requise.' } end
    local job = L.Has(LspdConfig.Jobs, d.job) and d.job or LspdConfig.Jobs[1]
    local current = {}
    for _, g in ipairs(L.Grades()) do if g.job == job then current[#current + 1] = g end end
    local match = Rules.MatchTiers(current, LspdConfig.Tiers)
    local mapping, levels = {}, {}
    for i, t in ipairs(LspdConfig.Tiers) do levels[t.key] = i end
    for id, tier in pairs(match) do mapping[id] = levels[tier] end
    L.Admin.snapshot.fn(src, { label = 'Avant installation de la hiérarchie officielle' })
    local list = {}
    for i, t in ipairs(LspdConfig.Tiers) do list[#list + 1] = { name = t.name, level = i, tier = t.key } end
    local ok, res = L.Police('InstallGrades', job, list, mapping, L.StaffName(src))
    if ok ~= true then return { error = res or 'Installation impossible (elyzea_police).' } end
    -- Règles des nouveaux grades : celles de leur rôle officiel
    for _, g in ipairs(L.Grades()) do
        if g.job == job then
            for _, t in ipairs(list) do if t.level == g.level then L.SaveRule(g.id, t.tier, L.TierCaps(t.tier)) end end
        end
    end
    L.Audit(Staff(src), 'Admin : hiérarchie officielle installée', 'grade', job, ('%d grades'):format(#list), true)
    return { ok = true, message = 'Hiérarchie officielle installée (Recrue → Chef de la police). Agents reclassés selon leur rang.' }
end }

-- ---------------------------------------------------------------------
-- Sections
-- ---------------------------------------------------------------------
A.sectionSave = { fn = function(src, d)
    local key = L.Clean(d.key, 16):upper():gsub('[^%w]', '')
    if #key < 2 then return { error = 'Code de section (2 à 16 lettres) ?' } end
    local label = L.Clean(d.label, 80)
    if #label < 2 then return { error = 'Nom de la section ?' } end
    local tools = {}
    for _, t in ipairs(LspdConfig.Tools) do tools[t.key] = L.Int(type(d.tools) == 'table' and d.tools[t.key], 0, 3, 0) end
    local cats = nil
    if type(d.categories) == 'table' then
        cats = {}
        for _, c in ipairs(d.categories) do local s = L.Clean(c, 60) if s ~= '' and #cats < 30 then cats[#cats + 1] = s end end
        if #cats == 0 then cats = nil end
    end
    local old = L.sections[key]
    L.SaveSection({ key = key, label = label, color = tostring(d.color or ''):match('^#%x%x%x%x%x%x$') or (old and old.color) or '#3b82f6', icon = L.Clean(d.icon, 8),
        description = L.Clean(d.description, 400), tools = tools, categories = cats, enabled = d.enabled ~= false, sort = L.Int(d.sort, 0, 999, old and old.sort or 99) })
    L.Audit(Staff(src), old and 'Admin : section modifiée' or 'Admin : section créée', 'section', key, label, true)
    return { ok = true, message = 'Section enregistrée.' }
end }

A.sectionDelete = { fn = function(src, d)
    local key = L.Clean(d.key, 16)
    if not L.sections[key] then return { error = 'Section inconnue.' } end
    local used = (tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM `lspd_dossiers` WHERE `section` = ?', { key })) or 0)
    for _, a in pairs(L.agents) do if a.section == key then used = used + 1 end end
    if used > 0 then
        local s = L.sections[key]
        s.enabled = false
        L.SaveSection(s)
        L.Audit(Staff(src), 'Admin : section désactivée', 'section', key, 'Section utilisée : désactivée au lieu d\'être supprimée', true)
        return { ok = true, message = 'Section utilisée (dossiers ou agents) : désactivée au lieu d\'être supprimée.' }
    end
    MySQL.query.await('DELETE FROM `lspd_sections` WHERE `key` = ?', { key })
    L.sections[key] = nil
    L.Audit(Staff(src), 'Admin : section supprimée', 'section', key, nil, true)
    return { ok = true, message = 'Section supprimée.' }
end }

-- Membres et responsables (le staff peut tout affecter)
A.members = { fn = function()
    local list = {}
    for _, e in ipairs(L.Employees()) do
        local a = L.Agent(e.cid)
        local acc = L.Account(e.cid)
        list[#list + 1] = { cid = e.cid, name = e.name, matricule = e.matricule, grade = e.grade, level = e.level, section = a.section, role = a.role, func = a.func,
            login = acc and acc.login, status = acc and acc.status, lastLogin = acc and acc.last_login, failed = acc and acc.failed, lockedUntil = acc and acc.locked_until,
            online = L.SrcOf(e.cid) ~= nil }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return { list = list }
end }

A.assign = { fn = function(src, d)
    local cid = L.Clean(d.cid, 50)
    if not L.Emp(cid) then return { error = 'Agent introuvable.' } end
    local sec = L.Clean(d.section, 16)
    if sec ~= '' and not L.sections[sec] then return { error = 'Section inconnue.' } end
    local a = L.Agent(cid)
    local old = ('%s · %s'):format(a.section or '—', a.role or 'membre')
    a.section = sec ~= '' and sec or nil
    a.role = ({ membre = true, adjoint = true, responsable = true })[d.role] and d.role or 'membre'
    a.func = L.Clean(d.func, 80) ~= '' and L.Clean(d.func, 80) or nil
    L.SaveAgent(cid)
    L.Career(cid, 'affectation', old, ('%s · %s'):format(a.section or '—', a.role), 'Staff', a.func, Staff(src))
    L.Audit(Staff(src), 'Admin : affectation', 'agent', cid, ('%s → %s · %s'):format(old, a.section or '—', a.role), true)
    if L.ReplaceBadges then L.ReplaceBadges(cid, 'Changement de section') end
    local s = L.SrcOf(cid)
    if s then TriggerClientEvent('elyzea_lspd:client:refresh', s) end
    return { ok = true, message = 'Affectation enregistrée.' }
end }

-- ---------------------------------------------------------------------
-- Autorisations individuelles (staff)
-- ---------------------------------------------------------------------
A.grants = { fn = function(_, d)
    local cid = L.Clean(d.cid, 50)
    return { list = MySQL.query.await([[SELECT `id`, `citizenid`, `scope`, `target`, `level`, `expires_at`, `reason`, `granted_by`, UNIX_TIMESTAMP(`created_at`) AS t, `revoked_at`, `revoked_by`
        FROM `lspd_grants` WHERE (? = '' OR `citizenid` = ?) ORDER BY `id` DESC LIMIT 200]], { cid, cid }) or {} }
end }
A.grantAdd = { fn = function(src, d)
    local cid = L.Clean(d.cid, 50)
    if not L.Emp(cid) then return { error = 'Agent introuvable.' } end
    local id, err = L.AddGrant(Staff(src), cid, d.scope, d.target, d.level, tonumber(d.hours) or 0, d.reason)
    if not id then return { error = err } end
    return { ok = true, message = 'Autorisation enregistrée.' }
end }
A.grantRevoke = { fn = function(src, d) return L.RevokeGrant(Staff(src), d.id) and { ok = true } or { error = 'Introuvable.' } end }

-- ---------------------------------------------------------------------
-- Ordinateurs (points d'accès)
-- ---------------------------------------------------------------------
A.computerSave = { fn = function(src, d)
    local name = L.Clean(d.name, 80)
    if #name < 2 then return { error = 'Nom de l\'ordinateur ?' } end
    local secs = {}
    for _, s in ipairs(type(d.sections) == 'table' and d.sections or {}) do if L.sections[s] then secs[#secs + 1] = s end end
    local radius = math.max(0.5, math.min(10.0, tonumber(d.radius) or LspdConfig.Computers.defaultRadius))
    local x, y, z = tonumber(d.x), tonumber(d.y), tonumber(d.z)
    if d.here then local c = L.Coords(src) if c then x, y, z = c.x, c.y, c.z end end
    local id = tostring(d.id or '')
    if id:match('^prop:') then
        local over = L.Setting('editorComputers') or {}
        over[id] = { name = name, radius = radius, enabled = d.enabled ~= false, sections = secs, minLevel = L.Int(d.minLevel, 0, 99, 0), requireDuty = d.requireDuty == true,
            description = L.Clean(d.description, 200) }
        L.SetSetting('editorComputers', over, L.StaffName(src))
    else
        if not x or not y or not z then return { error = 'Position manquante (« Ma position » ou coordonnées).' } end
        local vals = { name, x, y, z, radius, d.enabled ~= false and 1 or 0, L.Encode(secs), L.Int(d.minLevel, 0, 99, 0), d.requireDuty == true and 1 or 0, L.Clean(d.description, 200) }
        local dbId = tonumber(id:match('^db:(%d+)$'))
        if dbId then
            vals[#vals + 1] = dbId
            MySQL.update.await('UPDATE `lspd_computers` SET `name` = ?, `x` = ?, `y` = ?, `z` = ?, `radius` = ?, `enabled` = ?, `sections` = ?, `min_level` = ?, `require_duty` = ?, `description` = ? WHERE `id` = ?', vals)
        else
            dbId = MySQL.insert.await('INSERT INTO `lspd_computers` (`name`, `x`, `y`, `z`, `radius`, `enabled`, `sections`, `min_level`, `require_duty`, `description`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', vals)
        end
        id = 'db:' .. dbId
    end
    L.LoadComputers()
    L.Audit(Staff(src), 'Admin : ordinateur', 'computer', id, name, true)
    return { ok = true, id = id, message = 'Ordinateur enregistré.' }
end }

A.computerDelete = { fn = function(src, d)
    local dbId = tonumber(tostring(d.id or ''):match('^db:(%d+)$'))
    if not dbId then return { error = 'Les PC posés avec l\'éditeur se suppriment dans admin_menu › Éditeur › Props (ou se désactivent ici).' } end
    MySQL.query.await('DELETE FROM `lspd_computers` WHERE `id` = ?', { dbId })
    for s, ss in pairs(L.sessions) do if ss.computer == d.id then L.EndSession(s, 'Ordinateur supprimé') end end
    L.LoadComputers()
    L.Audit(Staff(src), 'Admin : ordinateur supprimé', 'computer', d.id, nil, true)
    return { ok = true, message = 'Ordinateur supprimé.' }
end }

A.computerGoto = { fn = function(src, d)
    local c = L.computers[tostring(d.id or '')]
    if not c then return { error = 'Introuvable.' } end
    SetEntityCoords(GetPlayerPed(src), c.x, c.y, c.z + 0.5, false, false, false, false)
    return { ok = true }
end }

-- ---------------------------------------------------------------------
-- Contenus (formulaires, catégories, amendes, mini-jeux, XP, messages…)
-- ---------------------------------------------------------------------
A.setting = { fn = function(src, d)
    local k = tostring(d.key or '')
    if L.DEFAULTS[k] == nil then return { error = 'Réglage inconnu.' } end
    local v = d.value
    if d.reset then
        L.settings[k] = nil
        MySQL.query.await('DELETE FROM `lspd_settings` WHERE `k` = ?', { k })
        L.Audit(Staff(src), 'Admin : réglage par défaut', 'setting', k, nil, true)
        return { ok = true, message = 'Valeur par défaut rétablie.' }
    end
    if type(v) == 'string' then v = L.Decode(v, nil) end
    if type(v) ~= 'table' then return { error = 'Valeur invalide (JSON attendu).' } end
    local enc = L.Encode(v)
    if #enc > 200000 then return { error = 'Valeur trop volumineuse.' } end
    L.SetSetting(k, v, L.StaffName(src))
    L.Audit(Staff(src), 'Admin : réglage modifié', 'setting', k, enc:sub(1, 400), true)
    return { ok = true, message = 'Réglage enregistré.' }
end }

A.reseedGmu = { fn = function(src)
    local n = L.SeedGmu(true)
    L.Audit(Staff(src), 'Admin : import des dossiers GMU', 'org', nil, ('%d dossier(s)'):format(n), true)
    return { ok = true, message = n > 0 and ('%d dossier(s) importé(s).'):format(n) or 'Tous les dossiers d\'origine sont déjà présents.' }
end }

-- ---------------------------------------------------------------------
-- Comptes et sessions
-- ---------------------------------------------------------------------
A.accountReset = { fn = function(src, d)
    local cid = L.Clean(d.cid, 50)
    if not L.Account(cid) then
        local e = L.Emp(cid)
        if not e then return { error = 'Agent introuvable.' } end
        L.CreateAccount(cid, e, Staff(src))
        return { ok = true, message = 'Compte créé, identifiants envoyés sur le téléphone de service.' }
    end
    L.ResetCode(cid, L.StaffName(src))
    L.Audit(Staff(src), 'Admin : code réinitialisé', 'agent', cid, nil, true)
    return { ok = true, message = 'Nouveau code envoyé sur le téléphone de service.' }
end }

A.accountStatus = { fn = function(src, d)
    local cid = L.Clean(d.cid, 50)
    local st = ({ active = true, suspended = true, disabled = true })[d.status] and d.status or nil
    if not st or not L.Account(cid) then return { error = 'Compte ou statut inconnu.' } end
    L.SetAccountStatus(cid, st, Staff(src), L.Clean(d.reason, 200))
    if st == 'active' then MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = 0, `locked_until` = 0 WHERE `citizenid` = ?', { cid }) end
    return { ok = true, message = 'Statut du compte : ' .. st .. '.' }
end }

A.sessions = { fn = function()
    local list = {}
    for src, s in pairs(L.sessions) do
        local c = L.computers[s.computer]
        local e = L.Emp(s.cid)
        list[#list + 1] = { src = src, cid = s.cid, name = e and e.name or '?', login = s.login, computer = c and c.name or s.computer, since = s.at, last = s.last, locked = s.locked }
    end
    return { list = list }
end }
A.sessionEnd = { fn = function(src, d)
    local target = tonumber(d.src)
    if not target or not L.sessions[target] then return { error = 'Session introuvable.' } end
    local cid = L.sessions[target].cid
    L.EndSession(target, 'Session révoquée par le staff')
    L.Audit(Staff(src), 'Admin : session révoquée', 'agent', cid, nil, true)
    return { ok = true }
end }

A.logins = { fn = function(_, d)
    local cid = L.Clean(d.cid, 50)
    return { list = MySQL.query.await([[SELECT `citizenid`, `login`, `name`, `computer`, `success`, `reason`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_logins`
        WHERE (? = '' OR `citizenid` = ?) ORDER BY `id` DESC LIMIT 200]], { cid, cid }) or {} }
end }

A.audit = { fn = function(_, d)
    local q = L.Clean(d.q, 60)
    local where, p = { '1 = 1' }, {}
    if d.sensitive then where[#where + 1] = '`sensitive` = 1' end
    if d.admin then where[#where + 1] = '`action` LIKE \'Admin%\'' end
    if q ~= '' then where[#where + 1] = '(`action` LIKE ? OR `actor_name` LIKE ? OR `details` LIKE ? OR `tid` = ?)' p = { L.Like(q), L.Like(q), L.Like(q), q } end
    return { list = MySQL.query.await(('SELECT `actor_name`, `action`, `ttype`, `tid`, `details`, `sensitive`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_audit` WHERE %s ORDER BY `id` DESC LIMIT 300')
        :format(table.concat(where, ' AND ')), p) or {} }
end }

-- ---------------------------------------------------------------------
-- Sauvegardes de configuration (sections, règles de grade, réglages, ordinateurs)
-- ---------------------------------------------------------------------
A.snapshot = { fn = function(src, d)
    local data = {
        sections = MySQL.query.await('SELECT * FROM `lspd_sections`') or {},
        rules = MySQL.query.await('SELECT * FROM `lspd_grade_rules`') or {},
        settings = MySQL.query.await('SELECT `k`, `v` FROM `lspd_settings`') or {},
        computers = MySQL.query.await('SELECT `id`, `name`, `x`, `y`, `z`, `radius`, `enabled`, `sections`, `min_level`, `require_duty`, `description` FROM `lspd_computers`') or {},
    }
    local label = L.Clean(d.label, 120)
    if label == '' then label = 'Sauvegarde du ' .. os.date('%d/%m/%Y %H:%M') end
    local id = MySQL.insert.await('INSERT INTO `lspd_snapshots` (`label`, `data`, `author`) VALUES (?, ?, ?)', { label, L.Encode(data), L.StaffName(src) })
    L.Audit(Staff(src), 'Admin : sauvegarde de configuration', 'snapshot', id, label, true)
    return { ok = true, id = id, message = 'Configuration sauvegardée.' }
end }

A.snapshots = { fn = function()
    return { list = MySQL.query.await('SELECT `id`, `label`, `author`, UNIX_TIMESTAMP(`created_at`) AS t, LENGTH(`data`) AS size FROM `lspd_snapshots` ORDER BY `id` DESC LIMIT 50') or {} }
end }

A.restore = { fn = function(src, d)
    if d.confirm ~= true then return { error = 'Confirmation requise.' } end
    local r = MySQL.single.await('SELECT `data`, `label` FROM `lspd_snapshots` WHERE `id` = ?', { L.Int(d.id, 1) })
    if not r then return { error = 'Sauvegarde introuvable.' } end
    local data = L.Decode(r.data, nil)
    if type(data) ~= 'table' then return { error = 'Sauvegarde illisible.' } end
    A.snapshot.fn(src, { label = 'Avant restauration de « ' .. r.label .. ' »' })
    MySQL.query.await('DELETE FROM `lspd_sections`')
    for _, s in ipairs(data.sections or {}) do
        MySQL.insert.await('INSERT INTO `lspd_sections` (`key`, `label`, `color`, `icon`, `description`, `tools`, `categories`, `enabled`, `sort`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { s.key, s.label, s.color, s.icon, s.description, s.tools, s.categories, s.enabled, s.sort })
    end
    MySQL.query.await('DELETE FROM `lspd_grade_rules`')
    for _, g in ipairs(data.rules or {}) do MySQL.insert.await('INSERT INTO `lspd_grade_rules` (`grade_id`, `tier`, `caps`) VALUES (?, ?, ?)', { g.grade_id, g.tier, g.caps }) end
    MySQL.query.await('DELETE FROM `lspd_settings`')
    L.settings = {}
    for _, s in ipairs(data.settings or {}) do
        MySQL.insert.await('INSERT INTO `lspd_settings` (`k`, `v`, `updated_by`) VALUES (?, ?, ?)', { s.k, s.v, L.StaffName(src) })
        L.settings[s.k] = L.Decode(s.v, nil)
    end
    MySQL.query.await('DELETE FROM `lspd_computers`')
    for _, c in ipairs(data.computers or {}) do
        MySQL.insert.await('INSERT INTO `lspd_computers` (`id`, `name`, `x`, `y`, `z`, `radius`, `enabled`, `sections`, `min_level`, `require_duty`, `description`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { c.id, c.name, c.x, c.y, c.z, c.radius, c.enabled, c.sections, c.min_level, c.require_duty, c.description })
    end
    L.LoadSections()
    L.LoadRules()
    L.LoadComputers()
    L.Audit(Staff(src), 'Admin : configuration restaurée', 'snapshot', d.id, r.label, true)
    return { ok = true, message = ('Configuration « %s » restaurée.'):format(r.label) }
end }

RegisterCommand(LspdConfig.Admin.command, function(src)
    if src == 0 then return print('[LSPD] Commande en jeu uniquement.') end
    if not L.IsStaff(src) then return L.Notify(src, 'Réservé au staff (permission « lspd_admin »).', 'error') end
    TriggerClientEvent('elyzea_lspd:client:admin', src)
end, false)
