-- =====================================================================
--  LSPD ELYZEA - personnel (§7, §12, §10.6) : fiches, promotions,
--  rétrogradations, affectations, suspensions, formations, distinctions,
--  discipline, autorisations individuelles, tableau de bord.
--  Les grades sont appliqués par elyzea_police (exports) : une seule vérité.
-- =====================================================================
L.pendingGrade = {}   -- [cid] = { by, actorCid, reason, comment } : changement lancé depuis l'ordinateur

local function Target(cid)
    local e = L.Emp(cid)
    if not e then return nil end
    local a = L.Agent(cid)
    return { cid = cid, level = e.level or 0, section = a.section, emp = e }
end

local function Career(cid, kind, old, new, reason, comment, actor)
    MySQL.insert.await([[INSERT INTO `lspd_career` (`citizenid`, `kind`, `old_value`, `new_value`, `reason`, `comment`, `actor_cid`, `actor_name`) VALUES (?, ?, ?, ?, ?, ?, ?, ?)]],
        { cid, kind, old, new, reason, comment, actor and actor.cid or nil, actor and actor.name or 'Système' })
end
L.Career = Career

local function Charinfo(cid)
    local r = MySQL.single.await('SELECT `charinfo` FROM `players` WHERE `citizenid` = ?', { cid })
    return r and L.Decode(r.charinfo, {}) or {}
end

-- ---------------------------------------------------------------------
-- Tableau de bord et notifications
-- ---------------------------------------------------------------------
L.A.home = { fn = function(_, _, ctx)
    local cid = ctx.cid
    local a = L.Agent(cid)
    local notifs = MySQL.query.await('SELECT `id`, `kind`, `body`, `link`, `is_read`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_notifications` WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 30', { cid }) or {}
    local mine = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM `lspd_dossiers` WHERE `creator_cid` = ? AND `status` = \'ouvert\'', { cid })) or 0
    local shared = MySQL.query.await([[SELECT d.`id`, d.`ref`, d.`title`, d.`classification`, s.`level` FROM `lspd_dossier_shares` s JOIN `lspd_dossiers` d ON d.`id` = s.`dossier_id`
        WHERE s.`citizenid` = ? ORDER BY s.`created_at` DESC LIMIT 10]], { cid }) or {}
    local pending = 0
    if Rules.SectionLevel(ctx, 'FSU') >= 1 then pending = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM `lspd_analyses` WHERE `status` = \'attente\'')) or 0 end
    local alerts = 0
    local al = L.Police('GetAlerts', ctx.emp.job)
    if type(al) == 'table' then alerts = #(al.general or {}) + #(al.agent or {}) end
    local acc = L.Account(cid)
    return { me = L.PublicCtx(ctx), notifs = notifs, mine = mine, shared = shared, pendingAnalyses = pending, alerts = alerts,
        xp = a.xp or 0, xpLevel = Rules.XpLevel(a.xp, L.Setting('xp').levels), lastLogin = acc and acc.last_login }
end }

L.A.notifRead = { fn = function(_, d, ctx)
    if d.all then MySQL.update.await('UPDATE `lspd_notifications` SET `is_read` = 1 WHERE `citizenid` = ?', { ctx.cid })
    else MySQL.update.await('UPDATE `lspd_notifications` SET `is_read` = 1 WHERE `citizenid` = ? AND `id` = ?', { ctx.cid, L.Int(d.id, 0) }) end
    return { ok = true }
end }

-- ---------------------------------------------------------------------
-- Liste et fiche des agents
-- ---------------------------------------------------------------------
L.A.agents = { fn = function(_, d, ctx)
    local list = {}
    local filter = L.Clean(d.section, 16)
    for _, e in ipairs(L.Employees()) do
        local a = L.Agent(e.cid)
        local t = { cid = e.cid, level = e.level, section = a.section }
        if Rules.CanViewAgent(ctx, t) and (filter == '' or a.section == filter) then
            list[#list + 1] = { cid = e.cid, name = e.name, matricule = e.matricule, grade = e.grade, level = e.level, section = a.section, role = a.role, func = a.func,
                online = L.SrcOf(e.cid) ~= nil, xp = a.xp or 0 }
        end
    end
    table.sort(list, function(x, y) if x.level ~= y.level then return x.level > y.level end return x.name < y.name end)
    return { list = list }
end }

local function Eligibility(cid, e, a)
    local rule = L.Rule(e.gradeId)
    local idx
    for i, t in ipairs(LspdConfig.Tiers) do if t.key == rule.tier then idx = i end end
    local nextTier = idx and LspdConfig.Tiers[idx + 1]
    if not nextTier then return nil end
    local req = (L.Setting('xp').eligibility or {})[nextTier.key]
    if not req then return { next = nextTier.name, manual = true } end
    local days = math.floor((os.time() - (tonumber(e.recruitedT) or a.joined or os.time())) / 86400)
    return { next = nextTier.name, xp = req.xp, days = req.days, haveXp = a.xp or 0, haveDays = days, ok = (a.xp or 0) >= (req.xp or 0) and days >= (req.days or 0) }
end

L.A.agent = { fn = function(_, d, ctx)
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    if not Rules.CanViewAgent(ctx, t) then return { error = 'Cette fiche est hors de votre périmètre.' } end
    local e, a = t.emp, L.Agent(cid)
    local ci = Charinfo(cid)
    local acc = L.Account(cid)
    local r = {
        cid = cid, name = e.name, firstname = ci.firstname, lastname = ci.lastname, birthdate = ci.birthdate, matricule = e.matricule, grade = e.grade,
        gradeId = e.gradeId, level = e.level, section = a.section, role = a.role, func = a.func, photo = a.photo, recruited = e.recruited, xp = a.xp or 0,
        spec = a.spec, xpLevel = Rules.XpLevel(a.xp, L.Setting('xp').levels), distinctions = a.distinctions, online = L.SrcOf(cid) ~= nil,
        account = acc and { login = (ctx.caps.reset_code or ctx.caps.global or cid == ctx.cid) and acc.login or nil, status = acc.status, lastLogin = acc.last_login } or nil,
        eligibility = Eligibility(cid, e, a),
    }
    r.career = MySQL.query.await([[SELECT `kind`, `old_value`, `new_value`, `reason`, `comment`, `actor_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_career`
        WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 50]], { cid }) or {}
    r.trainings = MySQL.query.await([[SELECT `id`, `training`, `result`, `score`, `expires_at`, `notes`, `instructor`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_trainings`
        WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 50]], { cid }) or {}
    r.badges = MySQL.query.await('SELECT `serial`, `kind`, `status`, UNIX_TIMESTAMP(`created_at`) AS t, `revoke_reason` FROM `lspd_badges` WHERE `citizenid` = ? ORDER BY `created_at` DESC LIMIT 10', { cid }) or {}
    if Rules.CanViewDiscipline(ctx, t) then
        r.discipline = MySQL.query.await('SELECT `id`, `kind`, `reason`, `dossier_id`, `author_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_discipline` WHERE `citizenid` = ? ORDER BY `id` DESC', { cid }) or {}
    end
    if ctx.caps.grants or ctx.caps.global then
        r.grants = MySQL.query.await([[SELECT `id`, `scope`, `target`, `level`, `expires_at`, `reason`, `granted_by`, UNIX_TIMESTAMP(`created_at`) AS t, `revoked_at`, `revoked_by`
            FROM `lspd_grants` WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 40]], { cid }) or {}
    end
    local function can(cap) return Rules.CanManage(ctx, t, cap) == true end
    r.can = { promote = can('promote'), demote = can('demote'), assign = can('assign'), suspend = can('suspend'), reset = can('reset_code'),
        badge = (ctx.caps.badge or ctx.caps.global) and (cid == ctx.cid or can('badge')), grants = ctx.caps.grants or ctx.caps.global,
        discipline = Rules.SectionLevel(ctx, 'IAD') >= 2, training = Rules.ToolLevel(ctx, 'training', L.SectionTools()) >= 2 or ctx.caps.staff_view == true }
    if r.can.promote or r.can.demote then
        r.grades = {}
        for _, g in ipairs(L.Grades()) do if g.job == e.job and g.level < ctx.level then r.grades[#r.grades + 1] = g end end
    end
    if cid ~= ctx.cid then L.Audit(ctx, 'Consultation fiche agent', 'agent', cid, e.name, false) end
    return { agent = r }
end }

-- ---------------------------------------------------------------------
-- Promotion / rétrogradation (confirmation et motif obligatoires)
-- ---------------------------------------------------------------------
L.A.setGrade = { fn = function(_, d, ctx)
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    local g = L.GradeById(d.gradeId)
    if not g or g.job ~= t.emp.job then return { error = 'Grade introuvable.' } end
    if g.id == t.emp.gradeId then return { error = 'L\'agent a déjà ce grade.' } end
    local ok, cap = Rules.CanSetGrade(ctx, t, g.level)
    if not ok then return { error = cap } end
    if d.confirm ~= true then return { error = 'Confirmation requise.' } end
    local reason = L.Clean(d.reason, 300)
    if #reason < 3 then return { error = 'Indiquez le motif.' } end
    L.pendingGrade[cid] = { by = ('%s (%s)'):format(ctx.name, ctx.matricule or '?'), actorCid = ctx.cid, reason = reason, comment = L.Clean(d.comment, 300), cap = cap }
    local done, err = L.Police('SetEmployeeGrade', cid, g.id, ('%s · %s'):format(ctx.name, ctx.matricule or '?'), reason)
    if done ~= true then L.pendingGrade[cid] = nil return { error = err or 'Changement de grade impossible.' } end
    -- L'événement d'elyzea_police (OnGradeChanged) a fait le reste ; sécurité si la ressource ne le déclenche pas
    if L.pendingGrade[cid] then L.OnGradeChanged(cid, { old = t.emp.grade, new = g.name }) end
    return { ok = true, message = ('%s : %s → %s.'):format(t.emp.name, t.emp.grade, g.name) }
end }

-- Appelé à chaque changement de grade / mutation (ordinateur, tablette police, staff, /setjob)
function L.OnGradeChanged(cid, info)
    local p = L.pendingGrade[cid]
    L.pendingGrade[cid] = nil
    local e = L.Emp(cid)
    local kind = (p and p.cap == 'demote') and 'retrogradation' or (p and 'promotion') or 'grade'
    if not p and info.oldLevel and info.newLevel then kind = info.newLevel > info.oldLevel and 'promotion' or 'retrogradation' end
    Career(cid, kind, info.old, info.new or (e and e.grade), p and p.reason or info.reason or 'Modifié hors de l\'ordinateur', p and p.comment or nil,
        { cid = p and p.actorCid, name = p and p.by or info.by or 'elyzea_police' })
    L.Audit(p and { cid = p.actorCid, name = p.by } or 'elyzea_police', kind == 'retrogradation' and 'Rétrogradation' or 'Promotion / grade', 'agent', cid,
        ('%s → %s · %s'):format(tostring(info.old), tostring(info.new), p and p.reason or ''), true)
    if e then
        L.NotifyAgent(cid, 'personnel', L.Setting('messages').grade:format(tostring(info.old or '?'), tostring(info.new or e.grade), p and p.by or 'l\'administration', p and p.reason or '—'))
    end
    if L.ReplaceBadges then L.ReplaceBadges(cid, 'Changement de grade') end
    -- Sessions ouvertes : droits recalculés à la prochaine requête ; on prévient l'interface
    local src = L.SrcOf(cid)
    if src then TriggerClientEvent('elyzea_lspd:client:refresh', src) end
end

-- ---------------------------------------------------------------------
-- Affectation (section, rôle, fonction)
-- ---------------------------------------------------------------------
local ROLES = { membre = 'Membre', adjoint = 'Responsable adjoint', responsable = 'Responsable' }
L.A.assign = { fn = function(_, d, ctx)
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    local ok, err = Rules.CanManage(ctx, t, 'assign')
    if not ok then return { error = err } end
    local sec = L.Clean(d.section, 16)
    if sec ~= '' and not L.sections[sec] then return { error = 'Section inconnue.' } end
    local role = ROLES[d.role] and d.role or 'membre'
    if role ~= 'membre' and not ctx.caps.global then return { error = 'Seule la direction nomme les responsables de section.' } end
    -- Hors direction : on n'affecte que dans sa propre section ou depuis elle
    if not ctx.caps.global and sec ~= ctx.section and t.section ~= ctx.section then return { error = 'Affectation hors de votre section : demandez à la direction.' } end
    local a = L.Agent(cid)
    local old = ('%s · %s'):format(a.section or '—', a.func or '—')
    a.section = sec ~= '' and sec or nil
    a.role = role
    a.func = L.Clean(d.func, 80)
    if a.func == '' then a.func = nil end
    L.SaveAgent(cid)
    local new = ('%s · %s'):format(a.section or '—', a.func or '—')
    Career(cid, 'affectation', old, new, L.Clean(d.reason, 300), ROLES[role], ctx)
    L.Audit(ctx, 'Affectation', 'agent', cid, ('%s → %s (%s)'):format(old, new, ROLES[role]), true)
    L.NotifyAgent(cid, 'personnel', L.Setting('messages').section:format(a.section and (L.sections[a.section].label .. ' (' .. a.section .. ')') or 'aucune', (a.func or ROLES[role])))
    if L.ReplaceBadges then L.ReplaceBadges(cid, 'Changement de section') end
    local src = L.SrcOf(cid)
    if src then TriggerClientEvent('elyzea_lspd:client:refresh', src) end
    return { ok = true, message = 'Affectation enregistrée.' }
end }

L.A.suspend = { fn = function(_, d, ctx)
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    local ok, err = Rules.CanManage(ctx, t, 'suspend')
    if not ok then return { error = err } end
    local on = d.on == true
    local reason = L.Clean(d.reason, 200)
    if on and #reason < 3 then return { error = 'Indiquez le motif de la suspension.' } end
    L.SetAccountStatus(cid, on and 'suspended' or 'active', ctx, reason)
    Career(cid, on and 'suspension' or 'reactivation', nil, nil, reason, nil, ctx)
    L.NotifyAgent(cid, 'personnel', L.Setting('messages').suspend:format(on and 'suspendu' or 'réactivé'))
    return { ok = true, message = on and 'Accès informatique suspendu.' or 'Accès informatique réactivé.' }
end }

L.A.resetCode = { fn = function(_, d, ctx)
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    local ok, err = Rules.CanManage(ctx, t, 'reset_code')
    if not ok then return { error = err } end
    if not L.ResetCode(cid, ('%s (%s)'):format(ctx.name, ctx.matricule or '?')) then return { error = 'Aucun compte pour cet agent.' } end
    L.Audit(ctx, 'Code réinitialisé', 'agent', cid, t.emp.name, true)
    return { ok = true, message = 'Nouveau code envoyé sur le téléphone de service de l\'agent.' }
end }

L.A.distinction = { fn = function(_, d, ctx)
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    local ok, err = Rules.CanManage(ctx, t, 'promote')
    if not ok then return { error = err } end
    local label = L.Clean(d.label, 80)
    if #label < 3 then return { error = 'Intitulé de la distinction ?' } end
    local a = L.Agent(cid)
    table.insert(a.distinctions, { label = label, by = ctx.name, t = os.time() })
    L.SaveAgent(cid)
    Career(cid, 'distinction', nil, label, L.Clean(d.reason, 300), nil, ctx)
    L.NotifyAgent(cid, 'personnel', ('Distinction reçue : %s.'):format(label))
    return { ok = true, message = 'Distinction attribuée.' }
end }

-- ---------------------------------------------------------------------
-- Formations et certifications
-- ---------------------------------------------------------------------
-- Formation validée et non expirée (dernier résultat enregistré pour cette formation) : utilisée par le K9 (centre cynophile)
function L.HasTraining(cid, key)
    if not cid or not key then return false end
    local r = MySQL.single.await('SELECT `result`, `expires_at` FROM `lspd_trainings` WHERE `citizenid` = ? AND `training` = ? ORDER BY `id` DESC LIMIT 1', { cid, key })
    if not r or r.result ~= 'valide' then return false end
    local exp = tonumber(r.expires_at) or 0
    return exp == 0 or exp > os.time()
end

local function TrainingDef(key) for _, t in ipairs(L.Setting('trainings') or {}) do if t.key == key then return t end end end
L.A.trainingAdd = { fn = function(_, d, ctx)
    if not (Rules.ToolLevel(ctx, 'training', L.SectionTools()) >= 2 or ctx.caps.staff_view) then return { error = 'Réservé aux formateurs (Sergent ou autorisation).' } end
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    local def = TrainingDef(d.training)
    if not def then return { error = 'Formation inconnue.' } end
    local result = ({ valide = true, echec = true, en_cours = true })[d.result] and d.result or 'valide'
    local exp = (result == 'valide' and (tonumber(def.validityDays) or 0) > 0) and (os.time() + def.validityDays * 86400) or 0
    MySQL.insert.await('INSERT INTO `lspd_trainings` (`citizenid`, `training`, `result`, `score`, `expires_at`, `notes`, `instructor`) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { cid, def.key, result, L.Int(d.score, 0, 100), exp, L.Clean(d.notes, 300), ctx.name })
    if result == 'valide' then L.AddXp(cid, 'training', nil, 'Formation : ' .. def.label) end
    Career(cid, 'formation', nil, ('%s (%s)'):format(def.label, result), nil, nil, ctx)
    L.NotifyAgent(cid, 'formation', ('Formation « %s » : %s.'):format(def.label, result == 'valide' and 'validée' or result == 'echec' and 'non validée' or 'en cours'), nil, true)
    return { ok = true, message = 'Formation enregistrée.' }
end }

L.A.myTrainings = { fn = function(_, _, ctx)
    local rows = MySQL.query.await('SELECT `training`, `result`, `score`, `expires_at`, `instructor`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_trainings` WHERE `citizenid` = ? ORDER BY `id` DESC', { ctx.cid }) or {}
    local status = {}
    for _, def in ipairs(L.Setting('trainings') or {}) do
        local st = { key = def.key, label = def.label, mandatory = def.mandatory, state = 'a_faire' }
        for _, r in ipairs(rows) do
            if r.training == def.key and r.result == 'valide' then
                st.state = (r.expires_at > 0 and r.expires_at < os.time()) and 'expiree' or 'valide'
                st.expires = r.expires_at
                break
            end
        end
        status[#status + 1] = st
    end
    return { list = rows, status = status }
end }

-- ---------------------------------------------------------------------
-- Discipline (IAD)
-- ---------------------------------------------------------------------
L.A.disciplineAdd = { fn = function(_, d, ctx)
    if Rules.SectionLevel(ctx, 'IAD') < 2 then return { error = 'Réservé aux Affaires internes.' } end
    local cid = L.Clean(d.cid, 50)
    local t = Target(cid)
    if not t then return { error = 'Agent introuvable.' } end
    if cid == ctx.cid then return { error = 'Impossible sur vous-même.' } end
    local reason = L.Clean(d.reason, 2000)
    if #reason < 5 then return { error = 'Détaillez le motif.' } end
    MySQL.insert.await('INSERT INTO `lspd_discipline` (`citizenid`, `kind`, `reason`, `dossier_id`, `author_name`) VALUES (?, ?, ?, ?, ?)',
        { cid, L.Clean(d.kind, 30), reason, L.Int(d.dossier, 1), ctx.name })
    L.Audit(ctx, 'Mesure disciplinaire', 'agent', cid, L.Clean(d.kind, 30), true)
    return { ok = true, message = 'Mesure enregistrée au dossier disciplinaire.' }
end }

-- ---------------------------------------------------------------------
-- Autorisations individuelles (§5.3) : exceptions contrôlées et journalisées
-- scope : rubric (sec:XX, tool:xx, iad_sensitive, personnel, discipline) | dossier (id) | org (id GMU)
-- ---------------------------------------------------------------------
local SCOPES = { rubric = true, dossier = true, org = true, photo = true }
function L.AddGrant(actor, cid, scope, target, level, hours, reason)
    if not SCOPES[scope] then return nil, 'Type d\'autorisation inconnu.' end
    target = L.Clean(target, 40)
    if target == '' then return nil, 'Cible manquante.' end
    level = L.Int(level, 0, 4, 1)
    local exp = (tonumber(hours) or 0) > 0 and (os.time() + math.floor(hours * 3600)) or 0
    local id = MySQL.insert.await('INSERT INTO `lspd_grants` (`citizenid`, `scope`, `target`, `level`, `expires_at`, `reason`, `granted_by`) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { cid, scope, target, level, exp, L.Clean(reason, 200), actor.name })
    L.grants[cid] = L.grants[cid] or {}
    table.insert(L.grants[cid], { id = id, scope = scope, target = target, level = level, expires = exp })
    L.Audit(actor, level == 0 and 'Retrait d\'accès' or 'Autorisation individuelle', 'grant', id, ('%s → %s:%s niveau %d%s'):format(cid, scope, target, level, exp > 0 and (' jusqu\'au ' .. os.date('%d/%m %H:%M', exp)) or ''), true)
    return id
end
function L.RevokeGrant(actor, id)
    id = tonumber(id)
    local r = id and MySQL.single.await('SELECT `citizenid` FROM `lspd_grants` WHERE `id` = ? AND `revoked_at` IS NULL', { id })
    if not r then return false end
    MySQL.update.await('UPDATE `lspd_grants` SET `revoked_at` = NOW(), `revoked_by` = ? WHERE `id` = ?', { actor.name, id })
    for i, g in ipairs(L.grants[r.citizenid] or {}) do if g.id == id then table.remove(L.grants[r.citizenid], i) break end end
    L.Audit(actor, 'Autorisation retirée', 'grant', id, r.citizenid, true)
    return true
end

L.A.grantAdd = { fn = function(_, d, ctx)
    if not (ctx.caps.grants or ctx.caps.global) then return { error = 'Votre grade ne permet pas d\'attribuer des autorisations.' } end
    local cid = L.Clean(d.cid, 50)
    if not L.Emp(cid) then return { error = 'Agent introuvable.' } end
    if cid == ctx.cid then return { error = 'Impossible pour vous-même.' } end
    -- On ne donne jamais plus que ce que l'on a soi-même
    local lvl = L.Int(d.level, 0, 4, 1)
    if d.scope == 'dossier' then
        local dos = L.LoadDossier and L.LoadDossier(L.Int(d.target, 1))
        if not dos then return { error = 'Dossier introuvable.' } end
        if Rules.Dossier(ctx, dos) < math.max(lvl, 4) and not ctx.caps.global then return { error = 'Il faut gérer ce dossier pour en modifier les accès.' } end
    elseif d.scope == 'rubric' then
        local sec = tostring(d.target or ''):match('^sec:(.+)$')
        if sec and Rules.SectionLevel(ctx, sec) < math.max(lvl, 1) then return { error = 'Vous ne disposez pas de ce niveau sur cette section.' } end
    end
    local id, err = L.AddGrant(ctx, cid, d.scope, d.target, lvl, tonumber(d.hours) or 0, d.reason)
    if not id then return { error = err } end
    return { ok = true, message = 'Autorisation enregistrée.' }
end }

L.A.grantRevoke = { fn = function(_, d, ctx)
    if not (ctx.caps.grants or ctx.caps.global) then return { error = 'Accès refusé.' } end
    return L.RevokeGrant(ctx, d.id) and { ok = true, message = 'Autorisation retirée.' } or { error = 'Autorisation introuvable.' }
end }

-- Journaux d'accès sensibles
L.A.audit = { fn = function(_, d, ctx)
    if not (ctx.caps.audit or ctx.caps.global) then return { error = 'Accès refusé.' } end
    local where, p = { '1 = 1' }, {}
    if d.sensitive then where[#where + 1] = '`sensitive` = 1' end
    local q = L.Clean(d.q, 60)
    if q ~= '' then where[#where + 1] = '(`action` LIKE ? OR `actor_name` LIKE ? OR `details` LIKE ? OR `tid` = ?)' p = { L.Like(q), L.Like(q), L.Like(q), q } end
    return { list = MySQL.query.await(('SELECT `actor_name`, `action`, `ttype`, `tid`, `details`, `sensitive`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_audit` WHERE %s ORDER BY `id` DESC LIMIT 150'):format(table.concat(where, ' AND ')), p) or {} }
end }

-- Photo d'identité de l'agent (choisie dans sa pellicule)
L.A.setMyPhoto = { fn = function(_, d, ctx)
    local id = L.Int(d.photo, 1)
    local ph = id and MySQL.single.await('SELECT `id` FROM `lspd_photos` WHERE `id` = ? AND `citizenid` = ?', { id, ctx.cid })
    if not ph then return { error = 'Photo introuvable dans votre pellicule.' } end
    local a = L.Agent(ctx.cid)
    a.photo = id
    L.SaveAgent(ctx.cid)
    return { ok = true, message = 'Photo d\'identité mise à jour (pensez à régénérer votre carte).' }
end }
