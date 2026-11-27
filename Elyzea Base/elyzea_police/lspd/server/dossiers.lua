-- =====================================================================
--  LSPD ELYZEA - dossiers (§6, §9) : confidentialité, Top Secret,
--  partages individuels, personnes, véhicules, entrées, chronologie.
--  Chaque lecture / écriture passe par Rules.Dossier (niveau 0 à 4).
--  Un dossier inaccessible n'est même pas listé (pas de fuite par la liste,
--  un lien, une notification ou un identifiant deviné).
-- =====================================================================
local CLS = {}
for _, c in ipairs(LspdConfig.Classifications) do CLS[c.key] = c end
local STATUS = { ouvert = 'Ouvert', clos = 'Clos', archive = 'Archivé' }
L.chrono = {}   -- [src] = { id, order, started }

local function Row2D(r, shares)
    return { id = r.id, ref = r.ref, section = r.section, category = r.category, classification = r.classification, sensitive = r.sensitive == 1 or r.sensitive == true,
        title = r.title, summary = r.summary, status = r.status, creator = r.creator_cid, creatorName = r.creator_name, orgId = r.org_id,
        chrono = r.chrono, t = r.t, u = r.u, shares = shares or {} }
end

local function Shares(id)
    local s = {}
    for _, r in ipairs(MySQL.query.await('SELECT `citizenid`, `level` FROM `lspd_dossier_shares` WHERE `dossier_id` = ?', { id }) or {}) do s[r.citizenid] = tonumber(r.level) end
    return s
end

function L.LoadDossier(id)
    id = tonumber(id)
    if not id then return nil end
    local r = MySQL.single.await('SELECT *, UNIX_TIMESTAMP(`created_at`) AS t, UNIX_TIMESTAMP(`updated_at`) AS u FROM `lspd_dossiers` WHERE `id` = ?', { id })
    if not r then return nil end
    return Row2D(r, Shares(id))
end

-- Dossier + niveau du demandeur (nil si introuvable OU inaccessible : même message)
function L.DossierFor(ctx, id, need)
    local d = L.LoadDossier(id)
    if not d then return nil, 'Dossier introuvable.' end
    local lvl = Rules.Dossier(ctx, d)
    if lvl < (need or 1) then
        if lvl < 1 then return nil, 'Dossier introuvable.' end
        return nil, 'Vos droits sur ce dossier ne permettent pas cette action.'
    end
    return d, lvl
end

local function History(d, ctx, action, details, sensitive)
    L.Audit(ctx, action, 'dossier', d.id, details, sensitive == nil and d.classification ~= 'confidentiel' or sensitive)
end

-- ---------------------------------------------------------------------
-- Liste
-- ---------------------------------------------------------------------
L.A.dossiers = { fn = function(_, d, ctx)
    local where, p = { '1 = 1' }, {}
    local sec = L.Clean(d.section, 16)
    if sec ~= '' then where[#where + 1] = '`section` = ?' p[#p + 1] = sec end
    if CLS[d.classification] then where[#where + 1] = '`classification` = ?' p[#p + 1] = d.classification end
    if STATUS[d.status] then where[#where + 1] = '`status` = ?' p[#p + 1] = d.status
    elseif d.status ~= 'all' then where[#where + 1] = '`status` <> \'archive\'' end
    if d.scope == 'mine' then where[#where + 1] = '`creator_cid` = ?' p[#p + 1] = ctx.cid end
    if d.scope == 'shared' then where[#where + 1] = '`id` IN (SELECT `dossier_id` FROM `lspd_dossier_shares` WHERE `citizenid` = ?)' p[#p + 1] = ctx.cid end
    local q = L.Clean(d.q, 60)
    if q ~= '' then where[#where + 1] = '(`title` LIKE ? OR `ref` LIKE ? OR `category` LIKE ?)' p[#p + 1] = L.Like(q) p[#p + 1] = L.Like(q) p[#p + 1] = L.Like(q) end
    local rows = MySQL.query.await(('SELECT *, UNIX_TIMESTAMP(`created_at`) AS t, UNIX_TIMESTAMP(`updated_at`) AS u FROM `lspd_dossiers` WHERE %s ORDER BY `updated_at` DESC LIMIT 400')
        :format(table.concat(where, ' AND ')), p) or {}
    local list = {}
    for _, r in ipairs(rows) do
        local dd = Row2D(r, Shares(r.id))
        local lvl = Rules.Dossier(ctx, dd)
        if lvl >= 1 then
            list[#list + 1] = { id = dd.id, ref = dd.ref, section = dd.section, category = dd.category, classification = dd.classification, title = dd.title,
                status = dd.status, creatorName = dd.creatorName, t = dd.t, u = dd.u, level = lvl, shared = dd.shares[ctx.cid] ~= nil, sensitive = dd.sensitive }
            if #list >= 120 then break end
        end
    end
    return { list = list }
end }

-- ---------------------------------------------------------------------
-- Création
-- ---------------------------------------------------------------------
L.A.dossierCreate = { fn = function(_, d, ctx)
    local sec = L.Clean(d.section, 16)
    if not L.sections[sec] or not L.sections[sec].enabled then return { error = 'Section inconnue.' } end
    local cls = CLS[d.classification] and d.classification or 'confidentiel'
    local ok, err = Rules.CanCreate(ctx, sec, cls)
    if not ok then return { error = err } end
    local title = L.Clean(d.title, 140)
    if #title < 3 then return { error = 'Indiquez un titre.' } end
    local cat = L.Clean(d.category, 60)
    if not L.Has(L.Categories(sec), cat) then cat = L.Categories(sec)[1] end
    local sensitive = (sec == 'IAD' and d.sensitive == true) and 1 or 0
    local org = L.Int(d.orgId, 1)
    local id = MySQL.insert.await([[INSERT INTO `lspd_dossiers` (`ref`, `section`, `category`, `classification`, `sensitive`, `title`, `summary`, `creator_cid`, `creator_name`, `org_id`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], { 'tmp-' .. ctx.cid .. os.time() .. math.random(1000, 9999), sec, cat, cls, sensitive, title, L.Clean(d.summary, 5000), ctx.cid, ctx.name, org })
    if not id then return { error = 'Création impossible.' } end
    local ref = ('%s-%s-%05d'):format(sec, os.date('%Y'), id)
    MySQL.update.await('UPDATE `lspd_dossiers` SET `ref` = ? WHERE `id` = ?', { ref, id })
    L.Audit(ctx, 'Création de dossier', 'dossier', id, ('%s · %s · %s'):format(ref, CLS[cls].label, title), cls ~= 'confidentiel')
    L.AddXp(ctx.cid, 'case_create', sec, 'Dossier ' .. ref)
    return { ok = true, id = id, ref = ref, message = ('Dossier %s créé.'):format(ref) }
end }

-- ---------------------------------------------------------------------
-- Consultation
-- ---------------------------------------------------------------------
L.A.dossier = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 1)
    if not dos then return { error = lvl } end
    local id = dos.id
    dos.level = lvl
    dos.people = MySQL.query.await('SELECT `id`, `citizenid`, `name`, `role`, `notes` FROM `lspd_dossier_people` WHERE `dossier_id` = ?', { id }) or {}
    dos.vehicles = MySQL.query.await('SELECT `id`, `plate`, `notes` FROM `lspd_dossier_vehicles` WHERE `dossier_id` = ?', { id }) or {}
    local entries = MySQL.query.await([[SELECT `id`, `kind`, `title`, `body`, `event_at`, `attachments`, `author_cid`, `author_name`, UNIX_TIMESTAMP(`created_at`) AS t,
        UNIX_TIMESTAMP(`edited_at`) AS e FROM `lspd_dossier_entries` WHERE `dossier_id` = ? ORDER BY `id` ASC]], { id }) or {}
    dos.entries = {}
    for _, en in ipairs(entries) do
        -- Notes confidentielles : niveau « modification » ou auteur
        if en.kind ~= 'note_conf' or lvl >= 3 or en.author_cid == ctx.cid then
            en.attachments = L.Decode(en.attachments, {})
            en.mine = en.author_cid == ctx.cid
            en.author_cid = nil
            dos.entries[#dos.entries + 1] = en
        end
    end
    dos.evidence = MySQL.query.await('SELECT `id`, `seal`, `type`, `step`, `custodian_name` FROM `lspd_evidence` WHERE `dossier_id` = ? ORDER BY `id`', { id }) or {}
    dos.reports = MySQL.query.await('SELECT `id`, `ref`, `kind`, `title`, `author_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_reports` WHERE `dossier_id` = ? ORDER BY `id` DESC', { id }) or {}
    dos.chrono = L.Decode(dos.chrono, {})
    if lvl >= 4 then
        dos.shareList = MySQL.query.await('SELECT `citizenid`, `level`, `by_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_dossier_shares` WHERE `dossier_id` = ?', { id }) or {}
        for _, s in ipairs(dos.shareList) do local e = L.Emp(s.citizenid) s.name = e and e.name or 'Ancien agent' s.matricule = e and e.matricule end
    end
    if lvl >= 4 or ctx.caps.audit or ctx.caps.global then
        dos.history = MySQL.query.await([[SELECT `actor_name`, `action`, `details`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_audit` WHERE `ttype` = 'dossier' AND `tid` = ?
            ORDER BY `id` DESC LIMIT 100]], { tostring(id) }) or {}
    end
    dos.shares = nil
    dos.creator = nil
    dos.canClassifyTs = ctx.caps.ts_create == true or ctx.caps.global == true
    -- Consultation sensible tracée (Secret, Top Secret, IAD sensible)
    if dos.classification ~= 'confidentiel' or dos.sensitive then History(dos, ctx, 'Consultation', dos.ref, true) end
    return { dossier = dos }
end }

-- ---------------------------------------------------------------------
-- Modification, statut, confidentialité
-- ---------------------------------------------------------------------
L.A.dossierUpdate = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 3)
    if not dos then return { error = lvl } end
    if dos.status == 'archive' then return { error = 'Dossier archivé : lecture seule.' } end
    local title = L.Clean(d.title, 140)
    if #title < 3 then return { error = 'Titre trop court.' } end
    local cat = L.Clean(d.category, 60)
    if not L.Has(L.Categories(dos.section), cat) then cat = dos.category end
    MySQL.update.await('UPDATE `lspd_dossiers` SET `title` = ?, `summary` = ?, `category` = ? WHERE `id` = ?', { title, L.Clean(d.summary, 5000), cat, dos.id })
    History(dos, ctx, 'Modification', ('Titre / résumé / catégorie (ancien titre : %s)'):format(dos.title))
    return { ok = true, message = 'Dossier mis à jour.' }
end }

L.A.dossierStatus = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 4)
    if not dos then return { error = lvl } end
    if not STATUS[d.status] then return { error = 'Statut inconnu.' } end
    if d.status == dos.status then return { ok = true } end
    MySQL.update.await('UPDATE `lspd_dossiers` SET `status` = ?, `closed_at` = ? WHERE `id` = ?', { d.status, d.status ~= 'ouvert' and os.date('%Y-%m-%d %H:%M:%S') or nil, dos.id })
    History(dos, ctx, d.status == 'archive' and 'Archivage' or (d.status == 'clos' and 'Clôture' or 'Réouverture'), dos.ref, true)
    if d.status == 'clos' and dos.status == 'ouvert' then L.AddXp(dos.creator, 'case_close', dos.section, 'Clôture ' .. dos.ref) end
    return { ok = true, message = 'Statut : ' .. STATUS[d.status] .. '.' }
end }

L.A.dossierClassify = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 4)
    if not dos then return { error = lvl } end
    if not CLS[d.classification] then return { error = 'Niveau inconnu.' } end
    if not Rules.CanClassify(ctx, lvl, d.classification) then return { error = 'Classement Top Secret réservé à partir du grade de Lieutenant.' } end
    MySQL.update.await('UPDATE `lspd_dossiers` SET `classification` = ? WHERE `id` = ?', { d.classification, dos.id })
    History(dos, ctx, 'Changement de confidentialité', ('%s → %s'):format(CLS[dos.classification].label, CLS[d.classification].label), true)
    return { ok = true, message = 'Niveau de confidentialité : ' .. CLS[d.classification].label .. '.' }
end }

-- ---------------------------------------------------------------------
-- Partages individuels (y compris entre sections)
-- niveaux : 1 consultation · 2 consultation + ajout · 3 modification · 4 gestion des personnes
-- ---------------------------------------------------------------------
local SHARE = { 'Consultation', 'Consultation et ajout d\'informations', 'Modification', 'Gestion des personnes autorisées' }
L.A.dossierShare = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 4)
    if not dos then return { error = lvl } end
    local level = L.Int(d.level, 1, 4, 1)
    -- Niveau 4 (gérer les personnes) : seulement le créateur ou la direction
    if level == 4 and dos.creator ~= ctx.cid and not ctx.caps.global then return { error = 'Seul le créateur ou la direction donne la gestion des accès.' } end
    if not Rules.CanShare(lvl, level) then return { error = 'Partage impossible à ce niveau.' } end
    local cid = L.Clean(d.cid, 50)
    local e = L.Emp(cid)
    if not e then return { error = 'Agent introuvable.' } end
    if cid == dos.creator then return { error = 'Le créateur a déjà tous les droits.' } end
    MySQL.query.await('INSERT INTO `lspd_dossier_shares` (`dossier_id`, `citizenid`, `level`, `by_name`) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE `level` = VALUES(`level`), `by_name` = VALUES(`by_name`)',
        { dos.id, cid, level, ctx.name })
    History(dos, ctx, 'Partage', ('%s (%s) : %s'):format(e.name, e.matricule or '?', SHARE[level]), true)
    L.NotifyAgent(cid, 'partage', L.Setting('messages').share:format(ctx.name, dos.ref, dos.title, SHARE[level]), 'dossier:' .. dos.id)
    return { ok = true, message = ('Dossier partagé avec %s.'):format(e.name) }
end }

L.A.dossierUnshare = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 4)
    if not dos then return { error = lvl } end
    local cid = L.Clean(d.cid, 50)
    if not dos.shares[cid] then return { error = 'Cet agent n\'a pas de partage.' } end
    if dos.shares[cid] >= 4 and dos.creator ~= ctx.cid and not ctx.caps.global then return { error = 'Seul le créateur retire un gestionnaire.' } end
    MySQL.query.await('DELETE FROM `lspd_dossier_shares` WHERE `dossier_id` = ? AND `citizenid` = ?', { dos.id, cid })
    local e = L.Emp(cid)
    History(dos, ctx, 'Retrait d\'accès', e and e.name or cid, true)
    return { ok = true, message = 'Accès retiré.' }
end }

-- ---------------------------------------------------------------------
-- Personnes et véhicules associés
-- ---------------------------------------------------------------------
local function Open(dos) return dos.status ~= 'archive' end

L.A.personAdd = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 2)
    if not dos then return { error = lvl } end
    if not Open(dos) then return { error = 'Dossier archivé.' } end
    local role = LspdConfig.PersonRoles[d.role] and d.role or 'autre'
    local cid = L.Clean(d.cid, 50)
    local name = L.Clean(d.name, 100)
    if cid ~= '' then
        local r = MySQL.single.await('SELECT `charinfo` FROM `players` WHERE `citizenid` = ?', { cid })
        if not r then return { error = 'Citoyen introuvable.' } end
        local ci = L.Decode(r.charinfo, {})
        name = ('%s %s'):format(ci.firstname or '', ci.lastname or '')
    else cid = nil end
    if #name < 2 then return { error = 'Nom de la personne ?' } end
    MySQL.insert.await('INSERT INTO `lspd_dossier_people` (`dossier_id`, `citizenid`, `name`, `role`, `notes`) VALUES (?, ?, ?, ?, ?)', { dos.id, cid, name, role, L.Clean(d.notes, 300) })
    History(dos, ctx, 'Personne associée', ('%s (%s)'):format(name, LspdConfig.PersonRoles[role]))
    return { ok = true }
end }

L.A.personRemove = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 3)
    if not dos then return { error = lvl } end
    local r = MySQL.single.await('SELECT `name` FROM `lspd_dossier_people` WHERE `id` = ? AND `dossier_id` = ?', { L.Int(d.pid, 1), dos.id })
    if not r then return { error = 'Introuvable.' } end
    MySQL.query.await('DELETE FROM `lspd_dossier_people` WHERE `id` = ?', { L.Int(d.pid, 1) })
    History(dos, ctx, 'Personne retirée', r.name)
    return { ok = true }
end }

L.A.vehicleAdd = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 2)
    if not dos then return { error = lvl } end
    if not Open(dos) then return { error = 'Dossier archivé.' } end
    local plate = L.Clean(d.plate, 12):upper()
    if #plate < 2 then return { error = 'Plaque ?' } end
    MySQL.insert.await('INSERT INTO `lspd_dossier_vehicles` (`dossier_id`, `plate`, `notes`) VALUES (?, ?, ?)', { dos.id, plate, L.Clean(d.notes, 300) })
    History(dos, ctx, 'Véhicule associé', plate)
    return { ok = true }
end }

L.A.vehicleRemove = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 3)
    if not dos then return { error = lvl } end
    local r = MySQL.single.await('SELECT `plate` FROM `lspd_dossier_vehicles` WHERE `id` = ? AND `dossier_id` = ?', { L.Int(d.vid, 1), dos.id })
    if not r then return { error = 'Introuvable.' } end
    MySQL.query.await('DELETE FROM `lspd_dossier_vehicles` WHERE `id` = ?', { L.Int(d.vid, 1) })
    History(dos, ctx, 'Véhicule retiré', r.plate)
    return { ok = true }
end }

-- ---------------------------------------------------------------------
-- Entrées (notes, témoignages, auditions, événements…) — jamais supprimées
-- ---------------------------------------------------------------------
-- Pièces jointes : photos de la pellicule de l'auteur (id) ou liens d'images
function L.CleanAttachments(list, cid)
    local out = {}
    for _, a in ipairs(type(list) == 'table' and list or {}) do
        if #out >= 6 then break end
        if type(a) == 'table' and tonumber(a.photo) then
            local ok = MySQL.single.await('SELECT `id` FROM `lspd_photos` WHERE `id` = ? AND `citizenid` = ?', { tonumber(a.photo), cid })
            if ok then out[#out + 1] = { photo = tonumber(a.photo) } end
        elseif type(a) == 'table' and a.url then
            local u = L.Url(a.url)
            if u then out[#out + 1] = { url = u } end
        end
    end
    return out
end

L.A.entryAdd = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 2)
    if not dos then return { error = lvl } end
    if not Open(dos) then return { error = 'Dossier archivé.' } end
    local kinds = L.Setting('entryKinds') or LspdConfig.EntryKinds
    local kind = kinds[d.kind] and d.kind or 'note'
    if kind == 'note_conf' and lvl < 3 then return { error = 'Notes confidentielles : niveau « modification » requis.' } end
    local body = L.Clean(d.body, 6000)
    if #body < 2 then return { error = 'Contenu vide.' } end
    local at = L.Clean(d.eventAt, 40)
    if kind == 'evenement' and not at:match('^%d%d%d%d%-%d%d%-%d%d') then return { error = 'Date de l\'événement au format AAAA-MM-JJ HH:MM.' } end
    local att = L.CleanAttachments(d.attachments, ctx.cid)
    local id = MySQL.insert.await([[INSERT INTO `lspd_dossier_entries` (`dossier_id`, `kind`, `title`, `body`, `event_at`, `attachments`, `author_cid`, `author_name`) VALUES (?, ?, ?, ?, ?, ?, ?, ?)]],
        { dos.id, kind, L.Clean(d.title, 140), body, at ~= '' and at or nil, L.Encode(att), ctx.cid, ctx.name })
    MySQL.update.await('UPDATE `lspd_dossiers` SET `updated_at` = NOW() WHERE `id` = ?', { dos.id })
    History(dos, ctx, 'Ajout : ' .. (kinds[kind] or kind), L.Clean(d.title, 140))
    return { ok = true, id = id }
end }

-- Correction d'une entrée par son auteur : ancien texte conservé dans l'historique
L.A.entryEdit = { fn = function(_, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 2)
    if not dos then return { error = lvl } end
    if not Open(dos) then return { error = 'Dossier archivé.' } end
    local en = MySQL.single.await('SELECT `id`, `body`, `author_cid` FROM `lspd_dossier_entries` WHERE `id` = ? AND `dossier_id` = ?', { L.Int(d.eid, 1), dos.id })
    if not en then return { error = 'Entrée introuvable.' } end
    if en.author_cid ~= ctx.cid and lvl < 4 then return { error = 'Seul l\'auteur peut corriger son entrée.' } end
    local body = L.Clean(d.body, 6000)
    if #body < 2 then return { error = 'Contenu vide.' } end
    MySQL.update.await('UPDATE `lspd_dossier_entries` SET `body` = ?, `edited_at` = NOW() WHERE `id` = ?', { body, en.id })
    History(dos, ctx, 'Correction d\'une entrée', ('#%d · ancien texte : %s'):format(en.id, tostring(en.body):sub(1, 380)))
    return { ok = true }
end }

-- ---------------------------------------------------------------------
-- Mini-jeu chronologique (CID) : remettre les événements dans l'ordre
-- La référence = les entrées « Événement » triées par date ; le serveur garde l'ordre.
-- ---------------------------------------------------------------------
L.A.chronoStart = { fn = function(src, d, ctx)
    local dos, lvl = L.DossierFor(ctx, d.id, 1)
    if not dos then return { error = lvl } end
    local evs = MySQL.query.await('SELECT `id`, `title`, `body`, `event_at` FROM `lspd_dossier_entries` WHERE `dossier_id` = ? AND `kind` = \'evenement\' ORDER BY `event_at`, `id`', { dos.id }) or {}
    local mg = L.Setting('minigames').chrono or LspdConfig.Minigames.chrono
    if #evs < (mg.minEvents or 3) then return { error = ('Il faut au moins %d événements datés dans le dossier.'):format(mg.minEvents or 3) } end
    local order, cards = {}, {}
    for _, e in ipairs(evs) do order[#order + 1] = e.id cards[#cards + 1] = { id = e.id, title = (e.title and e.title ~= '') and e.title or tostring(e.body):sub(1, 60), body = tostring(e.body):sub(1, 240) } end
    for i = #cards, 2, -1 do local j = math.random(1, i) cards[i], cards[j] = cards[j], cards[i] end
    L.chrono[src] = { id = dos.id, order = order, started = os.time() }
    return { cards = cards, maxSeconds = mg.maxSeconds or 180 }
end }

L.A.chronoSubmit = { fn = function(src, d, ctx)
    local g = L.chrono[src]
    L.chrono[src] = nil
    if not g then return { error = 'Aucune reconstitution en cours.' } end
    local dos = L.DossierFor(ctx, g.id, 1)
    if not dos then return { error = 'Dossier introuvable.' } end
    local answer = {}
    for _, v in ipairs(type(d.order) == 'table' and d.order or {}) do answer[#answer + 1] = tonumber(v) end
    local seconds = os.time() - g.started
    local mg = L.Setting('minigames').chrono or LspdConfig.Minigames.chrono
    local score, errors = Rules.ChronoScore(g.order, answer, seconds, mg.maxSeconds or 180)
    local hist = L.Decode(dos.chrono, {})
    table.insert(hist, 1, { by = ctx.name, score = score, errors = errors, seconds = seconds, t = os.time() })
    while #hist > 10 do table.remove(hist) end
    MySQL.update.await('UPDATE `lspd_dossiers` SET `chrono` = ? WHERE `id` = ?', { L.Encode(hist), dos.id })
    History(dos, ctx, 'Reconstitution chronologique', ('Score %d/100, %d erreur(s), %d s'):format(score, errors, seconds), false)
    if score >= 60 then L.AddXp(ctx.cid, 'minigame', 'CID', 'Chronologie') end
    return { score = score, errors = errors, seconds = seconds, reference = g.order }
end }

AddEventHandler('playerDropped', function() L.chrono[source] = nil end)
