-- =====================================================================
--  LSPD ELYZEA - GMU (§9.3) : organisations criminelles, membres connus,
--  alliances / conflits, activités (source et fiabilité), territoires et
--  carte interactive avec historique des changements.
--  Réservé à la GMU. Les autres sections : partage contrôlé et journalisé
--  (autorisation individuelle « org » sur une organisation, ou « sec:GMU »).
-- =====================================================================
local RELIABILITY = { A = 'A · Confirmée', B = 'B · Probable', C = 'C · Possible', D = 'D · Douteuse', E = 'E · Non évaluée' }
local RELATIONS = { alliance = 'Alliance', conflit = 'Conflit', neutre = 'Neutre', rivalite = 'Rivalité' }

local function OrgLevel(ctx, id)
    local lvl = Rules.SectionLevel(ctx, 'GMU')
    local g = Rules.Grant(ctx, 'org', id)
    if g == 0 and not ctx.caps.global then return 0 end
    return math.max(lvl, g or 0)
end
L.OrgLevel = OrgLevel

-- Import des dossiers d'origine (texte conservé tel quel)
function L.SeedGmu(force)
    if not GmuSeed then return 0 end
    if not force and (tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM `lspd_orgs`')) or 0) > 0 then return 0 end
    local n = 0
    for _, o in ipairs(GmuSeed) do
        local exists = MySQL.single.await('SELECT `id` FROM `lspd_orgs` WHERE `ref` = ?', { o.ref })
        if not exists then
            local id = MySQL.insert.await([[INSERT INTO `lspd_orgs` (`ref`, `code`, `name`, `status`, `threat`, `origin`, `territory`, `color`, `history`, `markers`, `chronology`, `annotation`, `source`, `reliability`)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], { o.ref, o.code, o.name, o.status, o.threat, o.origin, o.territory, o.color, o.history, o.markers, o.chronology,
                o.annotation .. '\n\n' .. (o.note or ''), 'Archives LSPD · ' .. o.file, 'B' })
            if o.zone then
                local tid = MySQL.insert.await('INSERT INTO `lspd_territories` (`org_id`, `name`, `points`, `notes`) VALUES (?, ?, ?, ?)',
                    { id, o.territory, L.Encode(o.zone), 'Emprise indicative autour du point d\'ancrage cité par le dossier source. À affiner par la GMU.' })
                MySQL.insert.await('INSERT INTO `lspd_territory_history` (`territory_id`, `action`, `details`, `author_name`) VALUES (?, ?, ?, ?)', { tid, 'Import', o.file, 'Système' })
            end
            n = n + 1
        end
    end
    if n > 0 then print(('^2[LSPD] GMU : %d dossier(s) d\'organisation importé(s).^0'):format(n)) end
    return n
end

L.A.orgs = { fn = function(_, d, ctx)
    local all = Rules.SectionLevel(ctx, 'GMU') >= 1
    local rows = MySQL.query.await('SELECT `id`, `ref`, `name`, `status`, `threat`, `origin`, `territory`, `color` FROM `lspd_orgs` ORDER BY `name`') or {}
    local list = {}
    for _, r in ipairs(rows) do if all or OrgLevel(ctx, r.id) >= 1 then r.level = OrgLevel(ctx, r.id) list[#list + 1] = r end end
    if #list == 0 and not all then return { error = 'Base GMU réservée à l\'unité de lutte contre les gangs.' } end
    return { list = list, level = Rules.SectionLevel(ctx, 'GMU') }
end }

L.A.org = { fn = function(_, d, ctx)
    local id = L.Int(d.id, 1)
    local lvl = id and OrgLevel(ctx, id) or 0
    if lvl < 1 then return { error = 'Organisation introuvable.' } end
    local o = MySQL.single.await('SELECT *, UNIX_TIMESTAMP(`updated_at`) AS u FROM `lspd_orgs` WHERE `id` = ?', { id })
    if not o then return { error = 'Organisation introuvable.' } end
    o.markers, o.chronology = L.Decode(o.markers, {}), L.Decode(o.chronology, {})
    o.level = lvl
    o.members = MySQL.query.await('SELECT `id`, `citizenid`, `name`, `rank`, `status`, `reliability`, `source`, `notes` FROM `lspd_org_members` WHERE `org_id` = ?', { id }) or {}
    o.relations = MySQL.query.await([[SELECT r.`id`, r.`kind`, r.`notes`, IF(r.`org_a` = ?, r.`org_b`, r.`org_a`) AS other, o.`name` AS otherName, o.`color` AS otherColor
        FROM `lspd_org_relations` r JOIN `lspd_orgs` o ON o.`id` = IF(r.`org_a` = ?, r.`org_b`, r.`org_a`) WHERE r.`org_a` = ? OR r.`org_b` = ?]], { id, id, id, id }) or {}
    o.events = MySQL.query.await('SELECT `id`, `kind`, `body`, `source`, `reliability`, `author_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_org_events` WHERE `org_id` = ? ORDER BY `id` DESC', { id }) or {}
    o.territories = MySQL.query.await('SELECT `id`, `name`, `kind`, `contested`, `active` FROM `lspd_territories` WHERE `org_id` = ?', { id }) or {}
    local dl = {}
    for _, r in ipairs(MySQL.query.await('SELECT `id` FROM `lspd_dossiers` WHERE `org_id` = ?', { id }) or {}) do
        local dos = L.LoadDossier(r.id)
        if dos and Rules.Dossier(ctx, dos) >= 1 then dl[#dl + 1] = { id = dos.id, ref = dos.ref, title = dos.title, classification = dos.classification } end
    end
    o.dossiers = dl
    if Rules.SectionLevel(ctx, 'GMU') < 1 then L.Audit(ctx, 'Consultation GMU (partage)', 'org', id, o.name, true) end
    return { org = o }
end }

L.A.orgSave = { fn = function(_, d, ctx)
    local id = L.Int(d.id, 1)
    if id then if OrgLevel(ctx, id) < 2 then return { error = 'Modification réservée à la GMU.' } end
    elseif Rules.SectionLevel(ctx, 'GMU') < 3 then return { error = 'Création réservée aux agents GMU pouvant créer des dossiers.' } end
    local name = L.Clean(d.name, 80)
    if #name < 2 then return { error = 'Nom de l\'organisation ?' } end
    local color = tostring(d.color or ''):match('^#%x%x%x%x%x%x$') or '#ef4444'
    local vals = { name, L.Clean(d.status, 160), L.Clean(d.threat, 20), L.Clean(d.origin, 120), L.Clean(d.territory, 160), color, L.Clean(d.annotation, 4000),
        L.Clean(d.source, 120), RELIABILITY[d.reliability] and d.reliability or 'E' }
    if id then
        local old = MySQL.single.await('SELECT `name` FROM `lspd_orgs` WHERE `id` = ?', { id })
        if not old then return { error = 'Organisation introuvable.' } end
        vals[#vals + 1] = id
        MySQL.update.await('UPDATE `lspd_orgs` SET `name` = ?, `status` = ?, `threat` = ?, `origin` = ?, `territory` = ?, `color` = ?, `annotation` = ?, `source` = ?, `reliability` = ? WHERE `id` = ?', vals)
        L.Audit(ctx, 'GMU : organisation modifiée', 'org', id, name, true)
        return { ok = true, id = id, message = 'Fiche mise à jour.' }
    end
    local nid = MySQL.insert.await('INSERT INTO `lspd_orgs` (`name`, `status`, `threat`, `origin`, `territory`, `color`, `annotation`, `source`, `reliability`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)', vals)
    L.Audit(ctx, 'GMU : organisation créée', 'org', nid, name, true)
    return { ok = true, id = nid, message = 'Organisation créée.' }
end }

L.A.orgMember = { fn = function(_, d, ctx)
    local id = L.Int(d.org, 1)
    if not id or OrgLevel(ctx, id) < 2 then return { error = 'Modification réservée à la GMU.' } end
    if d.remove then
        MySQL.query.await('DELETE FROM `lspd_org_members` WHERE `id` = ? AND `org_id` = ?', { L.Int(d.remove, 1), id })
        L.Audit(ctx, 'GMU : membre retiré', 'org', id, tostring(d.remove), true)
        return { ok = true }
    end
    local cid = L.Clean(d.cid, 50)
    local name = L.Clean(d.name, 100)
    if cid ~= '' then
        local r = MySQL.single.await('SELECT `charinfo` FROM `players` WHERE `citizenid` = ?', { cid })
        if not r then return { error = 'Citoyen introuvable.' } end
        local ci = L.Decode(r.charinfo, {})
        name = ('%s %s'):format(ci.firstname or '', ci.lastname or '')
    else cid = nil end
    if #name < 2 then return { error = 'Nom ou alias ?' } end
    MySQL.insert.await('INSERT INTO `lspd_org_members` (`org_id`, `citizenid`, `name`, `rank`, `status`, `reliability`, `source`, `notes`) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { id, cid, name, L.Clean(d.rank, 60), L.Clean(d.status, 20), RELIABILITY[d.reliability] and d.reliability or 'E', L.Clean(d.source, 140), L.Clean(d.notes, 400) })
    L.Audit(ctx, 'GMU : membre ajouté', 'org', id, name, true)
    return { ok = true }
end }

L.A.orgRelation = { fn = function(_, d, ctx)
    local a, b = L.Int(d.org, 1), L.Int(d.other, 1)
    if not a or OrgLevel(ctx, a) < 2 then return { error = 'Modification réservée à la GMU.' } end
    if d.remove then
        MySQL.query.await('DELETE FROM `lspd_org_relations` WHERE `id` = ? AND (`org_a` = ? OR `org_b` = ?)', { L.Int(d.remove, 1), a, a })
        return { ok = true }
    end
    if not b or a == b or not RELATIONS[d.kind] then return { error = 'Organisation et type de relation ?' } end
    MySQL.query.await('DELETE FROM `lspd_org_relations` WHERE (`org_a` = ? AND `org_b` = ?) OR (`org_a` = ? AND `org_b` = ?)', { a, b, b, a })
    MySQL.insert.await('INSERT INTO `lspd_org_relations` (`org_a`, `org_b`, `kind`, `notes`) VALUES (?, ?, ?, ?)', { a, b, d.kind, L.Clean(d.notes, 300) })
    L.Audit(ctx, 'GMU : relation ' .. RELATIONS[d.kind], 'org', a, tostring(b), true)
    return { ok = true }
end }

L.A.orgEvent = { fn = function(_, d, ctx)
    local id = L.Int(d.org, 1)
    if not id or OrgLevel(ctx, id) < 2 then return { error = 'Ajout réservé à la GMU (ou partage avec ajout).' } end
    local body = L.Clean(d.body, 3000)
    if #body < 3 then return { error = 'Contenu ?' } end
    local kind = ({ activite = true, historique = true, renseignement = true, incident = true })[d.kind] and d.kind or 'renseignement'
    MySQL.insert.await('INSERT INTO `lspd_org_events` (`org_id`, `kind`, `body`, `source`, `reliability`, `author_name`) VALUES (?, ?, ?, ?, ?, ?)',
        { id, kind, body, L.Clean(d.source, 140), RELIABILITY[d.reliability] and d.reliability or 'E', ctx.name })
    L.Audit(ctx, 'GMU : ' .. kind, 'org', id, body:sub(1, 120), true)
    return { ok = true }
end }

-- ---------------------------------------------------------------------
-- Carte des territoires
-- ---------------------------------------------------------------------
L.A.territories = { fn = function(_, d, ctx)
    local all = Rules.SectionLevel(ctx, 'GMU') >= 1
    local rows = MySQL.query.await([[SELECT t.`id`, t.`org_id`, t.`name`, t.`kind`, t.`points`, t.`contested`, t.`contested_by`, t.`notes`, t.`active`, o.`name` AS org, o.`color`
        FROM `lspd_territories` t LEFT JOIN `lspd_orgs` o ON o.`id` = t.`org_id` WHERE t.`active` = 1]]) or {}
    local list = {}
    for _, r in ipairs(rows) do
        if all or (r.org_id and OrgLevel(ctx, r.org_id) >= 1) then
            r.points = L.Decode(r.points, {})
            r.contested = r.contested == 1 or r.contested == true
            list[#list + 1] = r
        end
    end
    if not all and #list == 0 then return { error = 'Carte réservée à la GMU.' } end
    return { list = list, level = Rules.SectionLevel(ctx, 'GMU') }
end }

local function ValidPoints(pts, kind)
    if type(pts) ~= 'table' then return nil end
    local out = {}
    for i, p in ipairs(pts) do
        if i > 40 then break end
        local x, y = tonumber(type(p) == 'table' and p.x), tonumber(type(p) == 'table' and p.y)
        if not x or not y or math.abs(x) > 12000 or math.abs(y) > 12000 then return nil end
        out[#out + 1] = { x = math.floor(x * 10) / 10, y = math.floor(y * 10) / 10 }
    end
    if kind == 'point' then return #out == 1 and out or nil end
    return #out >= 3 and out or nil
end

L.A.territorySave = { fn = function(_, d, ctx)
    if Rules.SectionLevel(ctx, 'GMU') < 2 then return { error = 'Carte modifiable par la GMU seulement.' } end
    local kind = d.kind == 'point' and 'point' or 'zone'
    local pts = ValidPoints(d.points, kind)
    if not pts then return { error = kind == 'point' and 'Placez un point sur la carte.' or 'Une zone demande au moins 3 points.' } end
    local name = L.Clean(d.name, 80)
    if #name < 2 then return { error = 'Nom de la zone ?' } end
    local org = L.Int(d.org, 1)
    local by = L.Int(d.contestedBy, 1)
    local contested = (d.contested == true or by ~= nil) and 1 or 0
    local id = L.Int(d.id, 1)
    if id then
        local old = MySQL.single.await('SELECT `org_id`, `contested`, `name` FROM `lspd_territories` WHERE `id` = ?', { id })
        if not old then return { error = 'Zone introuvable.' } end
        MySQL.update.await('UPDATE `lspd_territories` SET `org_id` = ?, `name` = ?, `kind` = ?, `points` = ?, `contested` = ?, `contested_by` = ?, `notes` = ? WHERE `id` = ?',
            { org, name, kind, L.Encode(pts), contested, by, L.Clean(d.notes, 300), id })
        local changes = {}
        if old.org_id ~= org then changes[#changes + 1] = ('contrôle : #%s → #%s'):format(tostring(old.org_id), tostring(org)) end
        if (old.contested == 1) ~= (contested == 1) then changes[#changes + 1] = contested == 1 and 'zone contestée' or 'fin de contestation' end
        changes[#changes + 1] = 'tracé / informations'
        MySQL.insert.await('INSERT INTO `lspd_territory_history` (`territory_id`, `action`, `details`, `author_name`) VALUES (?, ?, ?, ?)', { id, 'Modification', table.concat(changes, ', '), ctx.name })
        L.Audit(ctx, 'GMU : territoire modifié', 'territory', id, name, true)
        return { ok = true, id = id }
    end
    local nid = MySQL.insert.await('INSERT INTO `lspd_territories` (`org_id`, `name`, `kind`, `points`, `contested`, `contested_by`, `notes`) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { org, name, kind, L.Encode(pts), contested, by, L.Clean(d.notes, 300) })
    MySQL.insert.await('INSERT INTO `lspd_territory_history` (`territory_id`, `action`, `details`, `author_name`) VALUES (?, ?, ?, ?)', { nid, 'Création', name, ctx.name })
    L.Audit(ctx, 'GMU : territoire créé', 'territory', nid, name, true)
    return { ok = true, id = nid }
end }

L.A.territoryRemove = { fn = function(_, d, ctx)
    if Rules.SectionLevel(ctx, 'GMU') < 3 then return { error = 'Réservé aux agents GMU habilités.' } end
    local id = L.Int(d.id, 1)
    MySQL.update.await('UPDATE `lspd_territories` SET `active` = 0 WHERE `id` = ?', { id })
    MySQL.insert.await('INSERT INTO `lspd_territory_history` (`territory_id`, `action`, `details`, `author_name`) VALUES (?, ?, ?, ?)', { id, 'Retrait de la carte', L.Clean(d.reason, 200), ctx.name })
    return { ok = true }
end }

L.A.territoryHistory = { fn = function(_, d, ctx)
    if Rules.SectionLevel(ctx, 'GMU') < 1 then return { error = 'Réservé à la GMU.' } end
    return { list = MySQL.query.await([[SELECT h.`action`, h.`details`, h.`author_name`, UNIX_TIMESTAMP(h.`created_at`) AS t, t.`name` FROM `lspd_territory_history` h
        JOIN `lspd_territories` t ON t.`id` = h.`territory_id` WHERE (? = 0 OR h.`territory_id` = ?) ORDER BY h.`id` DESC LIMIT 100]], { L.Int(d.id, 0, nil, 0), L.Int(d.id, 0, nil, 0) }) or {} }
end }
