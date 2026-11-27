-- =====================================================================
--  ELYZEA POLICE - pont vers le système informatique LSPD (dossier lspd/)
--  La police reste la référence des agents, grades et matricules :
--  le LSPD (dossier lspd/) lit ici et applique les changements de grade par ces exports
--  (mêmes fonctions que la tablette : core, téléphone, journal mis à jour).
--  Événement serveur émis à chaque mouvement du personnel :
--    TriggerEvent('elyzea_police:employee', kind, citizenid, info)
--    kind = 'hired' | 'grade' | 'transfer' | 'removed'
-- =====================================================================
local P = Police
-- Fonctions du pont : appelées directement par le LSPD (même ressource) et exportées pour les autres ressources
PoliceLspd = PoliceLspd or {}
local function Export(name, fn) PoliceLspd[name] = fn exports(name, fn) end
PoliceLspd.IsOnDuty = function(src) return P.OnDuty(tonumber(src)) end

-- Unité du téléphone de service d'une agence (même règle que server/phone.lua)
local function Unit(job) return job == Config.Job.name and GetCurrentResourceName() or (GetCurrentResourceName() .. ':' .. job) end

local function EmpView(e)
    local g = P.grades[e.grade_id]
    return { cid = e.citizenid, name = e.name, matricule = e.matricule, job = e.job, gradeId = e.grade_id, grade = g and g.name or '?', level = g and g.level or 0,
        recruited = e.recruited, unit = Unit(e.job), agency = P.AgencyLabel(e.job) }
end

Export('IsReady', function() return P.ready == true end)
Export('GetEmployee', function(cid) local e = P.employees[tostring(cid or '')] return e and EmpView(e) or nil end)
Export('GetEmployees', function(job)
    local out = {}
    for _, e in pairs(P.employees) do if not job or e.job == job then out[#out + 1] = EmpView(e) end end
    return out
end)
Export('GetGrades', function(job)
    local out = {}
    for _, g in ipairs(P.SortedGrades(job)) do out[#out + 1] = { id = g.id, job = g.job, name = g.name, level = g.level } end
    return out
end)
Export('GetOffenses', function() return Config.Fines.offenses end)
Export('GetMaxFine', function() return Config.Fines.maxAmount end)
Export('GetAlerts', function(job)
    return { general = P.GeneralAlertList and P.GeneralAlertList(job) or {}, agent = P.AgentAlertList and P.AgentAlertList(job) or {} }
end)

-- Changement de grade décidé dans le LSPD (droits vérifiés par lspd/shared/rules.lua)
Export('SetEmployeeGrade', function(cid, gradeId, actorName, reason)
    local e = P.employees[tostring(cid or '')]
    if not e then return false, 'Agent introuvable.' end
    local g = P.grades[tonumber(gradeId) or 0]
    if not g or g.job ~= e.job then return false, 'Grade introuvable.' end
    local old = P.grades[e.grade_id]
    if old and old.id == g.id then return false, 'Même grade.' end
    local promo = not old or g.level > old.level
    P.ApplyGrade(cid, g)
    e.promoted = os.date('%d/%m/%Y')
    MySQL.update('UPDATE `police_employees` SET `promoted_at` = NOW() WHERE `citizenid` = ?', { cid })
    P.AddLog(('LSPD · %s'):format(tostring(actorName or '?')), cid, e.name, promo and 'Promotion' or 'Rétrogradation', old and old.name, g.name, reason)
    local src = exports.elyzea_core:GetSourceByCitizenId(cid)
    if src then P.Notify(src, ('Votre grade est maintenant : %s.'):format(g.name), promo and 'success' or 'inform') end
    return true
end)

-- Contravention (carnet de PV du LSPD) : due, payable avec /amendes
Export('IssueFine', function(officerSrc, cid, name, offense, amount, reason)
    if P.IssueFine then return P.IssueFine(tonumber(officerSrc), cid, name, offense, amount, reason) end
    return nil
end)

-- Hiérarchie officielle : nouveaux grades (list = { {name, level, tier} }) et reclassement
-- mapping = { [ancien gradeId] = nouveau niveau }. Les anciens grades sont supprimés.
Export('InstallGrades', function(job, list, mapping, byName)
    if not P.agencies[job] then return false, 'Agence inconnue.' end
    if type(list) ~= 'table' or #list < 2 then return false, 'Liste de grades invalide.' end
    local old = P.SortedGrades(job)
    local oldPerms = {}
    for _, g in ipairs(old) do oldPerms[g.id] = g.perms end
    -- Permissions de tablette : celles de Config.DefaultGrades au même rang
    local function PermsFor(level)
        local d = Config.DefaultGrades[level] or Config.DefaultGrades[#Config.DefaultGrades]
        local set = {}
        if d.perms == 'all' then for _, p in ipairs(PolicePerms) do set[p.key] = true end
        else for _, k in ipairs(d.perms or {}) do set[k] = true end end
        return set
    end
    -- Niveaux temporaires pour éviter les doublons (job, level) / (job, name)
    for _, g in ipairs(old) do MySQL.update.await('UPDATE `police_grades` SET `level` = ?, `name` = ? WHERE `id` = ?', { g.level + 1000, g.name .. ' (ancien ' .. g.id .. ')', g.id }) end
    local byLevel = {}
    for _, t in ipairs(list) do
        local salary = (Config.DefaultGrades[t.level] or {}).salary or 0
        local id = MySQL.insert.await('INSERT INTO `police_grades` (`job`, `name`, `level`, `salary`, `perms`, `is_default`) VALUES (?, ?, ?, ?, ?, ?)',
            { job, tostring(t.name):sub(1, 50), t.level, salary, P.EncodePerms(PermsFor(t.level)), t.level == 1 and 1 or 0 })
        byLevel[t.level] = id
    end
    P.LoadGrades()
    local moved = 0
    for cid, e in pairs(P.employees) do
        if e.job == job then
            local lvl = mapping and tonumber(mapping[e.grade_id]) or 1
            local g = P.grades[byLevel[lvl] or byLevel[1]]
            if g then P.ApplyGrade(cid, g) moved = moved + 1 end
        end
    end
    for _, g in ipairs(old) do MySQL.update.await('DELETE FROM `police_grades` WHERE `id` = ?', { g.id }) end
    P.LoadGrades()
    P.SyncCoreJob(job)
    P.PushAll()
    P.AddLog(tostring(byName or 'Staff'), nil, nil, 'Hiérarchie officielle LSPD installée', nil, nil, ('%d grades, %d agent(s) reclassé(s)'):format(#list, moved), job)
    return true
end)
