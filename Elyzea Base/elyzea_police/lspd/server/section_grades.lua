-- =====================================================================
--  LSPD ELYZEA - grades de section
--  · Chaque section a ses grades (lspd_section_grades) ; un agent a au plus un grade par
--    section, dans autant de sections qu'on veut (lspd_agent_section_grades).
--  · Avoir un grade de section = accès à la section (niveau « access ») ; un grade « head »
--    = responsable (shared/rules.lua : ctx.secGrades).
--  · Attribution : staff (/lspd_admin), direction (capacité « global »), ou responsable de la
--    section pour les grades INFÉRIEURS au sien (jamais sur lui-même).
-- =====================================================================
L.secGrades = {}        -- [id] = { id, section, name, rank, access, head }
L.agentSecGrades = {}   -- [cid] = { [section] = gradeId }

local function Tables()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `lspd_section_grades` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `section` VARCHAR(16) NOT NULL,
        `name` VARCHAR(60) NOT NULL, `rank` INT NOT NULL DEFAULT 1, `access` TINYINT NOT NULL DEFAULT 2, `head` TINYINT(1) NOT NULL DEFAULT 0,
        UNIQUE KEY `sec_name` (`section`, `name`)) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `lspd_agent_section_grades` (`citizenid` VARCHAR(50) NOT NULL, `section` VARCHAR(16) NOT NULL,
        `grade_id` INT NOT NULL, `by_name` VARCHAR(100) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`citizenid`, `section`)) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
end

function L.LoadSectionGrades()
    Tables()
    L.secGrades, L.agentSecGrades = {}, {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `lspd_section_grades`') or {}) do
        L.secGrades[r.id] = { id = r.id, section = r.section, name = r.name, rank = tonumber(r.rank) or 1, access = tonumber(r.access) or 2, head = r.head == 1 or r.head == true }
    end
    -- Grades de départ pour chaque section qui n'en a pas encore
    local has = {}
    for _, g in pairs(L.secGrades) do has[g.section] = true end
    for key in pairs(L.sections) do
        if not has[key] then
            local list = LspdConfig.SectionGrades[key] or LspdConfig.SectionGrades._default
            for i, g in ipairs(list) do
                local id = MySQL.insert.await('INSERT IGNORE INTO `lspd_section_grades` (`section`, `name`, `rank`, `access`, `head`) VALUES (?, ?, ?, ?, ?)',
                    { key, g[1], i, g[2] or 2, g[3] and 1 or 0 })
                if id then L.secGrades[id] = { id = id, section = key, name = g[1], rank = i, access = g[2] or 2, head = g[3] == true } end
            end
        end
    end
    for _, r in ipairs(MySQL.query.await('SELECT `citizenid`, `section`, `grade_id` FROM `lspd_agent_section_grades`') or {}) do
        if L.secGrades[tonumber(r.grade_id)] then
            L.agentSecGrades[r.citizenid] = L.agentSecGrades[r.citizenid] or {}
            L.agentSecGrades[r.citizenid][r.section] = tonumber(r.grade_id)
        end
    end
end

function L.SectionGradeList(sec)
    local out = {}
    for _, g in pairs(L.secGrades) do if not sec or g.section == sec then out[#out + 1] = { id = g.id, section = g.section, name = g.name, rank = g.rank, access = g.access, head = g.head } end end
    table.sort(out, function(a, b) if a.section ~= b.section then return a.section < b.section end return a.rank < b.rank end)
    return out
end

-- Grades de section d'un agent, pour le contexte d'accès : { [section] = { id, name, rank, access, head } }
function L.AgentSectionGrades(cid)
    local out = {}
    for sec, gid in pairs(L.agentSecGrades[cid] or {}) do
        local g = L.secGrades[gid]
        if g and L.sections[sec] and L.sections[sec].enabled then out[sec] = { id = g.id, name = g.name, rank = g.rank, access = g.access, head = g.head } end
    end
    return out
end

-- ---------------------------------------------------------------------
-- Qui gère les sections sur l'ordinateur
--  · le Commissaire = le plus haut grade de police de son agence : tout, y compris choisir
--    quels grades peuvent attribuer des sections (capacité « sections_assign ») ;
--  · les grades qu'il autorise (et la direction, capacité « global ») : attribuer des sections
--    aux agents de grade de police inférieur ;
--  · le responsable d'une section : les grades inférieurs au sien dans sa section.
-- ---------------------------------------------------------------------
function L.TopPoliceLevel(job)
    local top = 0
    for _, g in ipairs(L.Grades()) do if (not job or g.job == job) and (tonumber(g.level) or 0) > top then top = tonumber(g.level) or 0 end end
    return top
end
function L.IsTopGrade(ctx)
    if not ctx or not ctx.emp then return false end
    local top = L.TopPoliceLevel(ctx.emp.job)
    return top > 0 and (tonumber(ctx.level) or 0) >= top
end
function L.CanAssignSections(ctx)
    return ctx ~= nil and (L.IsTopGrade(ctx) or ctx.caps.global == true or ctx.caps.sections_assign == true)
end

-- Attribuer / retirer (gradeId nil) un grade de section. actor = ctx d'agent, ou { staff = true, name }
function L.SetSectionGrade(actor, cid, sec, gradeId)
    if not L.Emp(cid) then return false, 'Agent introuvable.' end
    if not L.sections[sec] then return false, 'Section inconnue.' end
    local g = gradeId and L.secGrades[tonumber(gradeId)] or nil
    if gradeId and (not g or g.section ~= sec) then return false, 'Grade de section introuvable.' end
    local curId = (L.agentSecGrades[cid] or {})[sec]
    local cur = curId and L.secGrades[curId]
    if not actor.staff then
        if actor.cid == cid then return false, 'Vous ne pouvez pas modifier votre propre grade de section.' end
        if L.CanAssignSections(actor) then
            -- Commissaire (plus haut grade) : tout le monde ; grades autorisés : agents de grade de police inférieur
            local t = L.Emp(cid)
            if not L.IsTopGrade(actor) and t and (tonumber(t.level) or 0) >= (tonumber(actor.level) or 0) then
                return false, 'Cet agent a un grade de police égal ou supérieur au vôtre.'
            end
        else
            local mine = actor.secGrades and actor.secGrades[sec]
            if not (mine and mine.head) then return false, 'Réservé au Commissaire, aux grades autorisés par lui, ou au responsable de la section.' end
            if g and g.rank >= mine.rank then return false, 'Vous ne pouvez attribuer qu\'un grade inférieur au vôtre.' end
            if cur and cur.rank >= mine.rank then return false, 'Cet agent a un grade de section égal ou supérieur au vôtre.' end
        end
    end
    if (cur and cur.id) == (g and g.id) then return false, 'Aucun changement.' end
    if g then
        MySQL.query.await('INSERT INTO `lspd_agent_section_grades` (`citizenid`, `section`, `grade_id`, `by_name`) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE `grade_id` = VALUES(`grade_id`), `by_name` = VALUES(`by_name`)',
            { cid, sec, g.id, actor.name })
        L.agentSecGrades[cid] = L.agentSecGrades[cid] or {}
        L.agentSecGrades[cid][sec] = g.id
    else
        MySQL.update.await('DELETE FROM `lspd_agent_section_grades` WHERE `citizenid` = ? AND `section` = ?', { cid, sec })
        if L.agentSecGrades[cid] then L.agentSecGrades[cid][sec] = nil end
    end
    local oldTxt, newTxt = cur and (sec .. ' · ' .. cur.name) or nil, g and (sec .. ' · ' .. g.name) or nil
    L.Career(cid, 'section', oldTxt, newTxt or ('Retiré de ' .. sec), actor.name, nil, actor)
    L.Audit(actor.staff and { cid = actor.cid, name = actor.name } or actor, 'Grade de section', 'agent', cid, ('%s → %s'):format(oldTxt or '—', newTxt or '—'), sec == 'IAD')
    L.NotifyAgent(cid, 'section', g and ('Grade de section : %s (%s). La section apparaît sur votre ordinateur.'):format(g.name, L.sections[sec].label)
        or ('Vous n\'avez plus de grade dans la section %s.'):format(L.sections[sec].label), nil, true)
    local s = L.SrcOf(cid)
    if s then TriggerClientEvent('elyzea_lspd:client:refresh', s) end
    return true, g and ('%s : %s.'):format(L.Emp(cid).name, g.name) or 'Grade de section retiré.'
end

-- ---------------------------------------------------------------------
-- Ordinateur (agents) : grades d'une section, attribution par le responsable
-- ---------------------------------------------------------------------
L.A.secGrades = { fn = function(_, d, ctx)
    local sec = L.Clean(d.section, 16)
    if Rules.SectionLevel(ctx, sec) < 1 then return { error = 'Vous n\'avez pas accès à cette section.' } end
    local mine = ctx.secGrades and ctx.secGrades[sec]
    local manage = L.CanAssignSections(ctx)
    return { grades = L.SectionGradeList(sec), canAssign = manage or (mine and mine.head) or false, myRank = manage and 999 or (mine and mine.rank or 0) }
end }
L.A.secAssign = { fn = function(_, d, ctx)
    local ok, msg = L.SetSectionGrade(ctx, L.Clean(d.cid, 50), L.Clean(d.section, 16), d.gradeId and tonumber(d.gradeId) or nil)
    if not ok then return { error = msg } end
    return { ok = true, message = msg }
end }

-- ---------------------------------------------------------------------
-- Ordinateur › « Gestion des sections » (Commissaire et grades qu'il autorise)
-- ---------------------------------------------------------------------
local function GuardManage(ctx)
    if not L.CanAssignSections(ctx) then return 'Réservé au Commissaire et aux grades qu\'il autorise à attribuer des sections.' end
end

L.A.secAdmin = { fn = function(_, _, ctx)
    local why = GuardManage(ctx)
    if why then return { error = why } end
    local top = L.IsTopGrade(ctx)
    local agents = {}
    for _, e in ipairs(L.Employees()) do
        local secs = {}
        for sec, gid in pairs(L.agentSecGrades[e.cid] or {}) do secs[sec] = gid end
        agents[#agents + 1] = { cid = e.cid, name = e.name, matricule = e.matricule, grade = e.grade, level = tonumber(e.level) or 0, secGrades = secs,
            section = L.Agent(e.cid).section, online = L.SrcOf(e.cid) ~= nil, self = e.cid == ctx.cid,
            locked = e.cid == ctx.cid or (not top and (tonumber(e.level) or 0) >= (tonumber(ctx.level) or 0)) }
    end
    table.sort(agents, function(a, b) if a.level ~= b.level then return a.level > b.level end return a.name < b.name end)
    local rights
    if top then
        rights = {}
        for _, g in ipairs(L.Grades()) do
            if g.job == ctx.emp.job then
                local r = L.Rule(g.id)
                rights[#rights + 1] = { id = g.id, name = g.name, level = tonumber(g.level) or 0, on = r.caps.sections_assign == true or r.caps.global == true,
                    global = r.caps.global == true, top = (tonumber(g.level) or 0) >= L.TopPoliceLevel(g.job) }
            end
        end
        table.sort(rights, function(a, b) return a.level > b.level end)
    end
    return { sections = L.SectionList(), grades = L.SectionGradeList(), agents = agents, top = top, rights = rights }
end }

-- Plusieurs sections d'un coup : grades = { [section] = gradeId | 0 (retirer) }
L.A.secAssignMany = { fn = function(_, d, ctx)
    local why = GuardManage(ctx)
    if why then return { error = why } end
    local cid = L.Clean(d.cid, 50)
    if type(d.grades) ~= 'table' then return { error = 'Rien à enregistrer.' } end
    local done, errs = 0, {}
    for sec, gid in pairs(d.grades) do
        sec = L.Clean(sec, 16)
        local want = tonumber(gid) or 0
        local cur = (L.agentSecGrades[cid] or {})[sec]
        if L.sections[sec] and (cur or 0) ~= want then
            local ok, msg = L.SetSectionGrade(ctx, cid, sec, want > 0 and want or nil)
            if ok then done = done + 1 else errs[#errs + 1] = sec .. ' : ' .. tostring(msg) end
        end
    end
    if done == 0 and #errs > 0 then return { error = table.concat(errs, ' · ') } end
    if done == 0 then return { ok = true, message = 'Aucun changement.' } end
    return { ok = true, message = ('%d section(s) mise(s) à jour.%s'):format(done, #errs > 0 and (' Refusé : ' .. table.concat(errs, ' · ')) or '') }
end }

-- Le Commissaire choisit quels grades de police peuvent attribuer des sections
L.A.secRight = { fn = function(_, d, ctx)
    if not L.IsTopGrade(ctx) then return { error = 'Réservé au Commissaire (plus haut grade de la police).' } end
    local g = L.GradeById(d.gradeId)
    if not g or g.job ~= ctx.emp.job then return { error = 'Grade introuvable.' } end
    if (tonumber(g.level) or 0) >= L.TopPoliceLevel(g.job) then return { error = 'Le plus haut grade a toujours ce droit.' } end
    local r = L.Rule(g.id)
    local caps = {}
    for k in pairs(r.caps) do caps[k] = true end
    caps.sections_assign = d.on == true or nil
    L.SaveRule(g.id, r.tier, caps)
    L.Audit(ctx, 'Droit : attribuer des sections', 'grade', g.id, ('%s : %s'):format(g.name, d.on and 'autorisé' or 'retiré'), true)
    for _, e in ipairs(L.Employees()) do
        if tonumber(e.gradeId) == tonumber(g.id) then local s = L.SrcOf(e.cid) if s then TriggerClientEvent('elyzea_lspd:client:refresh', s) end end
    end
    return { ok = true, message = ('%s : %s.'):format(g.name, d.on and 'peut attribuer des sections' or 'ne peut plus attribuer de sections') }
end }

-- ---------------------------------------------------------------------
-- Staff (/lspd_admin) : créer, modifier, supprimer des grades de section ; tout attribuer
-- ---------------------------------------------------------------------
local A = L.Admin
local function Staff(src) return { staff = true, cid = L.Cid(src), name = L.StaffName(src) } end
A.secGrades = { fn = function() return { list = L.SectionGradeList(), assigned = L.agentSecGrades } end }
A.secGradeSave = { fn = function(src, d)
    local sec = L.Clean(d.section, 16)
    if not L.sections[sec] then return { error = 'Section inconnue.' } end
    local name = L.Clean(d.name, 60)
    if #name < 2 then return { error = 'Nom trop court.' } end
    local rank, access = L.Int(d.rank, 1, 50, 1), L.Int(d.access, 1, 3, 2)
    local head = d.head == true
    local id = tonumber(d.id)
    for _, g in pairs(L.secGrades) do
        if g.section == sec and g.id ~= id and g.name:lower() == name:lower() then return { error = 'Ce nom existe déjà dans la section.' } end
    end
    if id then
        local g = L.secGrades[id]
        if not g then return { error = 'Grade introuvable.' } end
        MySQL.update.await('UPDATE `lspd_section_grades` SET `name` = ?, `rank` = ?, `access` = ?, `head` = ? WHERE `id` = ?', { name, rank, access, head and 1 or 0, id })
        g.name, g.rank, g.access, g.head = name, rank, access, head
    else
        id = MySQL.insert.await('INSERT INTO `lspd_section_grades` (`section`, `name`, `rank`, `access`, `head`) VALUES (?, ?, ?, ?, ?)', { sec, name, rank, access, head and 1 or 0 })
        if not id then return { error = 'Enregistrement impossible.' } end
        L.secGrades[id] = { id = id, section = sec, name = name, rank = rank, access = access, head = head }
    end
    L.Audit(Staff(src), 'Admin : grade de section', 'section', sec, ('%s (rang %d, accès %d%s)'):format(name, rank, access, head and ', responsable' or ''), true)
    for cid, secs in pairs(L.agentSecGrades) do if secs[sec] == id then local s = L.SrcOf(cid) if s then TriggerClientEvent('elyzea_lspd:client:refresh', s) end end end
    return { ok = true, message = 'Grade de section enregistré.' }
end }
A.secGradeDelete = { fn = function(src, d)
    local g = L.secGrades[tonumber(d.id) or -1]
    if not g then return { error = 'Grade introuvable.' } end
    local n = 0
    for _, secs in pairs(L.agentSecGrades) do if secs[g.section] == g.id then n = n + 1 end end
    if n > 0 then return { error = ('%d agent(s) ont ce grade : retirez-le d\'abord.'):format(n) } end
    MySQL.update.await('DELETE FROM `lspd_section_grades` WHERE `id` = ?', { g.id })
    L.secGrades[g.id] = nil
    L.Audit(Staff(src), 'Admin : grade de section supprimé', 'section', g.section, g.name, true)
    return { ok = true, message = 'Grade de section supprimé.' }
end }
A.secAssign = { fn = function(src, d)
    local ok, msg = L.SetSectionGrade(Staff(src), L.Clean(d.cid, 50), L.Clean(d.section, 16), d.gradeId and tonumber(d.gradeId) or nil)
    if not ok then return { error = msg } end
    return { ok = true, message = msg }
end }

-- Le Commissaire gère aussi les grades de chaque section depuis l'ordinateur (mêmes règles que le staff)
L.A.secGradeSave = { fn = function(src, d, ctx)
    if not L.IsTopGrade(ctx) then return { error = 'Réservé au Commissaire (plus haut grade de la police).' } end
    return A.secGradeSave.fn(src, d)
end }
L.A.secGradeDelete = { fn = function(src, d, ctx)
    if not L.IsTopGrade(ctx) then return { error = 'Réservé au Commissaire (plus haut grade de la police).' } end
    return A.secGradeDelete.fn(src, d)
end }
