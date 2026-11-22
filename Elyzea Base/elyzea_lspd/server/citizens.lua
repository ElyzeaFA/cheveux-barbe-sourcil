-- =====================================================================
--  LSPD ELYZEA - base citoyenne et base véhicules (§10.1, §10.2)
--  Trois choses distinctes (§9.2) :
--   1. la fiche citoyenne (notes LSPD, créée explicitement),
--   2. le casier judiciaire (condamnations, jamais créé automatiquement),
--   3. les dossiers d'enquête (lspd_dossiers) où la personne apparaît.
--  Contraventions : police_fines d'elyzea_police (paiement /amendes) + PV du carnet.
-- =====================================================================
local NAME_SQL = [[CONCAT(JSON_UNQUOTE(JSON_EXTRACT(`charinfo`, '$.firstname')), ' ', JSON_UNQUOTE(JSON_EXTRACT(`charinfo`, '$.lastname')))]]
local NAME_REV = [[CONCAT(JSON_UNQUOTE(JSON_EXTRACT(`charinfo`, '$.lastname')), ' ', JSON_UNQUOTE(JSON_EXTRACT(`charinfo`, '$.firstname')))]]

local function Tool(ctx, key) return Rules.ToolLevel(ctx, key, L.SectionTools()) end
local function FullName(ci) return (('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

L.A.citizenSearch = { fn = function(_, d, ctx)
    if Tool(ctx, 'citizens') < 1 then return { error = 'Accès à la base citoyenne refusé.' } end
    local q = L.Clean(d.q, 60)
    if #q < 2 then return { error = 'Tapez au moins 2 lettres.' } end
    local rows = MySQL.query.await(('SELECT `citizenid`, `charinfo` FROM `players` WHERE %s LIKE ? OR %s LIKE ? OR `citizenid` = ? LIMIT 40'):format(NAME_SQL, NAME_REV),
        { L.Like(q), L.Like(q), q }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        local ci = L.Decode(r.charinfo, {})
        list[#list + 1] = { cid = r.citizenid, name = FullName(ci), birthdate = ci.birthdate, gender = tonumber(ci.gender) or 0 }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return { list = list }
end }

-- Dossiers où apparaît un citoyen, filtrés par les droits du demandeur
local function DossiersOf(ctx, cid)
    local rows = MySQL.query.await([[SELECT DISTINCT d.`id`, p.`role` FROM `lspd_dossier_people` p JOIN `lspd_dossiers` d ON d.`id` = p.`dossier_id` WHERE p.`citizenid` = ? LIMIT 80]], { cid }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local dos = L.LoadDossier(r.id)
        if dos and Rules.Dossier(ctx, dos) >= 1 then
            out[#out + 1] = { id = dos.id, ref = dos.ref, title = dos.title, section = dos.section, classification = dos.classification, status = dos.status, role = r.role }
        end
    end
    return out
end

L.A.citizen = { fn = function(_, d, ctx)
    local lvl = Tool(ctx, 'citizens')
    if lvl < 1 then return { error = 'Accès à la base citoyenne refusé.' } end
    local cid = L.Clean(d.cid, 50)
    local r = MySQL.single.await('SELECT `citizenid`, `charinfo`, `job`, `metadata` FROM `players` WHERE `citizenid` = ?', { cid })
    if not r then return { error = 'Citoyen introuvable.' } end
    local ci, job, md = L.Decode(r.charinfo, {}), L.Decode(r.job, {}), L.Decode(r.metadata, {})
    local lic = type(md.licences) == 'table' and md.licences or {}
    local c = { cid = cid, name = FullName(ci), firstname = ci.firstname, lastname = ci.lastname, birthdate = ci.birthdate, gender = tonumber(ci.gender) or 0,
        nationality = ci.nationality, phone = ci.phone, job = job.label or job.name, licences = { driver = lic.driver == true, weapon = lic.weapon == true },
        level = lvl, isAgent = L.Emp(cid) ~= nil }
    c.file = MySQL.single.await('SELECT `notes`, `photo`, `marks`, `danger`, `created_by`, UNIX_TIMESTAMP(`created_at`) AS t, UNIX_TIMESTAMP(`updated_at`) AS u FROM `lspd_citizen_files` WHERE `citizenid` = ?', { cid })
    c.records = MySQL.query.await([[SELECT `id`, `offense`, `sentence`, `dossier_id`, `author_name`, `author_matricule`, `status`, UNIX_TIMESTAMP(`created_at`) AS t
        FROM `lspd_records` WHERE `citizenid` = ? ORDER BY `id` DESC]], { cid }) or {}
    c.fines = MySQL.query.await([[SELECT `id`, `offense`, `reason`, `amount`, `paid`, `officer_name`, `officer_matricule`, UNIX_TIMESTAMP(`created_at`) AS t
        FROM `police_fines` WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 40]], { cid }) or {}
    c.pv = MySQL.query.await('SELECT `ref`, `offense`, `place`, `amount`, `officer_name`, `officer_matricule`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_pv` WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 40', { cid }) or {}
    c.alcotests = MySQL.query.await('SELECT `breath`, `verdict`, `officer_name`, `place`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_alcotests` WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 20', { cid }) or {}
    c.wanted = MySQL.query.await('SELECT `reason`, `danger`, `author_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `police_wanted` WHERE `citizenid` = ? AND `status` = \'active\'', { cid }) or {}
    c.vehicles = MySQL.query.await('SELECT `plate`, `vehicle` FROM `player_vehicles` WHERE `citizenid` = ? LIMIT 30', { cid }) or {}
    c.dossiers = DossiersOf(ctx, cid)
    -- La GMU voit l'appartenance connue aux organisations ; les autres non
    if Rules.SectionLevel(ctx, 'GMU') >= 1 then
        c.orgs = MySQL.query.await('SELECT o.`id`, o.`name`, m.`rank`, m.`reliability` FROM `lspd_org_members` m JOIN `lspd_orgs` o ON o.`id` = m.`org_id` WHERE m.`citizenid` = ?', { cid }) or {}
    end
    L.Audit(ctx, 'Consultation fiche citoyen', 'citizen', cid, c.name, false)
    return { citizen = c }
end }

-- Fiche citoyenne : création / mise à jour explicite (niveau « modification »)
L.A.citizenFile = { fn = function(_, d, ctx)
    if Tool(ctx, 'citizens') < 2 then return { error = 'Votre grade ne permet pas de modifier les fiches.' } end
    local cid = L.Clean(d.cid, 50)
    if not MySQL.single.await('SELECT `citizenid` FROM `players` WHERE `citizenid` = ?', { cid }) then return { error = 'Citoyen introuvable.' } end
    local exists = MySQL.single.await('SELECT `citizenid` FROM `lspd_citizen_files` WHERE `citizenid` = ?', { cid })
    if not exists and Tool(ctx, 'citizens') < 3 then return { error = 'Création de fiche réservée aux agents pouvant créer des dossiers.' } end
    local photo = L.Url(d.photo)
    if photo == false then return { error = 'Lien de photo invalide (http(s)://…).' } end
    MySQL.query.await([[INSERT INTO `lspd_citizen_files` (`citizenid`, `notes`, `photo`, `marks`, `danger`, `created_by`) VALUES (?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE `notes` = VALUES(`notes`), `photo` = VALUES(`photo`), `marks` = VALUES(`marks`), `danger` = VALUES(`danger`)]],
        { cid, L.Clean(d.notes, 4000), photo, L.Clean(d.marks, 300), L.Int(d.danger, 0, 3, 0), ctx.name })
    L.Audit(ctx, exists and 'Fiche citoyenne modifiée' or 'Fiche citoyenne créée', 'citizen', cid, nil)
    return { ok = true, message = exists and 'Fiche mise à jour.' or 'Fiche citoyenne créée.' }
end }

-- Casier judiciaire : inscription d'une condamnation (gestion), jamais automatique
L.A.recordAdd = { fn = function(_, d, ctx)
    if Tool(ctx, 'citizens') < 3 then return { error = 'Inscription au casier réservée aux agents pouvant créer des dossiers.' } end
    local cid = L.Clean(d.cid, 50)
    if not MySQL.single.await('SELECT `citizenid` FROM `players` WHERE `citizenid` = ?', { cid }) then return { error = 'Citoyen introuvable.' } end
    local offense = L.Clean(d.offense, 140)
    if #offense < 3 then return { error = 'Infraction ?' } end
    local dossier = L.Int(d.dossier, 1)
    if dossier and not L.DossierFor(ctx, dossier, 1) then return { error = 'Dossier lié introuvable.' } end
    local id = MySQL.insert.await('INSERT INTO `lspd_records` (`citizenid`, `offense`, `sentence`, `dossier_id`, `author_name`, `author_matricule`) VALUES (?, ?, ?, ?, ?, ?)',
        { cid, offense, L.Clean(d.sentence, 200), dossier, ctx.name, ctx.matricule })
    L.Audit(ctx, 'Inscription au casier', 'citizen', cid, offense, true)
    return { ok = true, id = id, message = 'Inscrit au casier judiciaire.' }
end }

L.A.recordStatus = { fn = function(_, d, ctx)
    if not (ctx.caps.global or Tool(ctx, 'citizens') >= 3 and ctx.caps.staff_view) then return { error = 'Réservé à l\'encadrement.' } end
    local id = L.Int(d.id, 1)
    local st = d.status == 'efface' and 'efface' or 'actif'
    local r = id and MySQL.single.await('SELECT `citizenid` FROM `lspd_records` WHERE `id` = ?', { id })
    if not r then return { error = 'Inscription introuvable.' } end
    MySQL.update.await('UPDATE `lspd_records` SET `status` = ? WHERE `id` = ?', { st, id })
    L.Audit(ctx, st == 'efface' and 'Casier : mention effacée' or 'Casier : mention rétablie', 'citizen', r.citizenid, ('#%d · %s'):format(id, L.Clean(d.reason, 200)), true)
    return { ok = true }
end }

-- ---------------------------------------------------------------------
-- Véhicules
-- ---------------------------------------------------------------------
local FLAGS = { recherche = 'Recherché', vole = 'Volé', signalement = 'Signalement' }
L.A.vehicle = { fn = function(_, d, ctx)
    if Tool(ctx, 'vehicles') < 1 then return { error = 'Accès à la base véhicules refusé.' } end
    local plate = L.Clean(d.plate, 12):upper()
    if #plate < 2 then return { error = 'Plaque ?' } end
    local v = MySQL.single.await('SELECT `plate`, `citizenid`, `vehicle`, `state` FROM `player_vehicles` WHERE UPPER(`plate`) = ?', { plate })
    local out = { plate = plate, registered = v ~= nil, model = v and v.vehicle, state = v and v.state }
    if v and v.citizenid then
        local p = MySQL.single.await('SELECT `charinfo` FROM `players` WHERE `citizenid` = ?', { v.citizenid })
        out.owner = { cid = v.citizenid, name = p and FullName(L.Decode(p.charinfo, {})) or '?' }
    end
    out.flags = MySQL.query.await('SELECT `id`, `kind`, `reason`, `status`, `author_name`, `closed_by`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_vehicle_flags` WHERE `plate` = ? ORDER BY `id` DESC', { plate }) or {}
    out.checks = MySQL.query.await('SELECT `result`, `place`, `officer_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_vehicle_checks` WHERE `plate` = ? ORDER BY `id` DESC LIMIT 30', { plate }) or {}
    local dl = {}
    for _, r in ipairs(MySQL.query.await('SELECT DISTINCT `dossier_id` FROM `lspd_dossier_vehicles` WHERE `plate` = ?', { plate }) or {}) do
        local dos = L.LoadDossier(r.dossier_id)
        if dos and Rules.Dossier(ctx, dos) >= 1 then dl[#dl + 1] = { id = dos.id, ref = dos.ref, title = dos.title } end
    end
    out.dossiers = dl
    out.level = Tool(ctx, 'vehicles')
    return { vehicle = out }
end }

L.A.vehicleSearch = { fn = function(_, d, ctx)
    if Tool(ctx, 'vehicles') < 1 then return { error = 'Accès refusé.' } end
    local q = L.Clean(d.q, 12):upper()
    if #q < 2 then
        return { list = MySQL.query.await('SELECT `plate`, `kind`, `reason`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_vehicle_flags` WHERE `status` = \'actif\' ORDER BY `id` DESC LIMIT 60') or {}, flagged = true }
    end
    return { list = MySQL.query.await('SELECT `plate`, `vehicle` FROM `player_vehicles` WHERE UPPER(`plate`) LIKE ? LIMIT 30', { L.Like(q) }) or {} }
end }

L.A.vehicleFlag = { fn = function(_, d, ctx)
    if Tool(ctx, 'vehicles') < 2 then return { error = 'Votre grade ne permet pas de signaler un véhicule.' } end
    local plate = L.Clean(d.plate, 12):upper()
    if d.close then
        local id = L.Int(d.close, 1)
        MySQL.update.await('UPDATE `lspd_vehicle_flags` SET `status` = \'leve\', `closed_by` = ? WHERE `id` = ? AND `plate` = ?', { ctx.name, id, plate })
        L.Audit(ctx, 'Signalement véhicule levé', 'vehicle', plate, nil)
        return { ok = true }
    end
    local kind = FLAGS[d.kind] and d.kind or 'signalement'
    local reason = L.Clean(d.reason, 200)
    if #plate < 2 or #reason < 3 then return { error = 'Plaque et motif obligatoires.' } end
    MySQL.insert.await('INSERT INTO `lspd_vehicle_flags` (`plate`, `kind`, `reason`, `author_name`) VALUES (?, ?, ?, ?)', { plate, kind, reason, ctx.name })
    L.Audit(ctx, 'Véhicule ' .. FLAGS[kind], 'vehicle', plate, reason)
    return { ok = true, message = ('Véhicule %s : %s.'):format(plate, FLAGS[kind]) }
end }

L.A.vehicleCheck = { fn = function(_, d, ctx)
    if Tool(ctx, 'vehicles') < 2 then return { error = 'Accès refusé.' } end
    local plate = L.Clean(d.plate, 12):upper()
    if #plate < 2 then return { error = 'Plaque ?' } end
    MySQL.insert.await('INSERT INTO `lspd_vehicle_checks` (`plate`, `result`, `place`, `officer_name`) VALUES (?, ?, ?, ?)', { plate, L.Clean(d.result, 200), L.Clean(d.place, 140), ctx.name })
    return { ok = true, message = 'Contrôle enregistré.' }
end }

-- Agents du LSPD pour les listes (partage, équipe, dispatch) : nom, matricule, grade, section
L.A.roster = { fn = function()
    local list = {}
    for _, e in ipairs(L.Employees()) do
        local a = L.Agent(e.cid)
        list[#list + 1] = { cid = e.cid, name = e.name, matricule = e.matricule, grade = e.grade, level = e.level, section = a.section, online = L.SrcOf(e.cid) ~= nil }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return { list = list }
end }
