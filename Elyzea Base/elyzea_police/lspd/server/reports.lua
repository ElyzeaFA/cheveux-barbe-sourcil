-- =====================================================================
--  LSPD ELYZEA - rapports (§10.4) et pellicule photo (capture d'écran)
-- =====================================================================
local function Tool(ctx) return Rules.ToolLevel(ctx, 'reports', L.SectionTools()) end

-- Droit sur un rapport : dossier lié → droits du dossier ; sinon auteur ou section
local function ReportLevel(ctx, r)
    if r.dossier_id then
        local dos = L.LoadDossier(r.dossier_id)
        local lvl = dos and Rules.Dossier(ctx, dos) or 0
        if r.author_cid == ctx.cid then lvl = math.max(lvl, 3) end
        return lvl
    end
    if r.author_cid == ctx.cid then return 3 end
    if ctx.caps.global then return 4 end
    if r.section and Rules.SectionLevel(ctx, r.section) >= 1 and Tool(ctx) >= 1 then return Rules.IsHead(ctx, r.section) and 3 or 1 end
    return 0
end

L.A.reports = { fn = function(_, d, ctx)
    if Tool(ctx) < 1 then return { error = 'Accès aux rapports refusé.' } end
    local where, p = { '1 = 1' }, {}
    local kinds = L.Setting('reportKinds') or LspdConfig.ReportKinds
    if kinds[d.kind] then where[#where + 1] = '`kind` = ?' p[#p + 1] = d.kind end
    if d.mine then where[#where + 1] = '`author_cid` = ?' p[#p + 1] = ctx.cid end
    if tonumber(d.dossier) then where[#where + 1] = '`dossier_id` = ?' p[#p + 1] = tonumber(d.dossier) end
    local q = L.Clean(d.q, 60)
    if q ~= '' then where[#where + 1] = '(`title` LIKE ? OR `ref` LIKE ?)' p[#p + 1] = L.Like(q) p[#p + 1] = L.Like(q) end
    local rows = MySQL.query.await(('SELECT `id`, `ref`, `kind`, `section`, `dossier_id`, `title`, `author_cid`, `author_name`, `author_matricule`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_reports` WHERE %s ORDER BY `id` DESC LIMIT 300')
        :format(table.concat(where, ' AND ')), p) or {}
    local list = {}
    for _, r in ipairs(rows) do
        if ReportLevel(ctx, r) >= 1 then r.mine = r.author_cid == ctx.cid r.author_cid = nil list[#list + 1] = r end
        if #list >= 100 then break end
    end
    return { list = list }
end }

L.A.report = { fn = function(_, d, ctx)
    local r = MySQL.single.await('SELECT *, UNIX_TIMESTAMP(`created_at`) AS t, UNIX_TIMESTAMP(`updated_at`) AS u FROM `lspd_reports` WHERE `id` = ?', { L.Int(d.id, 1) })
    local lvl = r and ReportLevel(ctx, r) or 0
    if lvl < 1 then return { error = 'Rapport introuvable.' } end
    r.level, r.mine = lvl, r.author_cid == ctx.cid
    r.author_cid = nil
    return { report = r }
end }

L.A.reportSave = { fn = function(_, d, ctx)
    if Tool(ctx) < 2 then return { error = 'Votre grade ne permet pas de rédiger un rapport.' } end
    local kinds = L.Setting('reportKinds') or LspdConfig.ReportKinds
    local kind = kinds[d.kind] and d.kind or 'intervention'
    local title = L.Clean(d.title, 140)
    local body = L.Clean(d.body, 20000)
    if #title < 3 or #body < 10 then return { error = 'Titre et contenu (10 caractères minimum) obligatoires.' } end
    local dossier = L.Int(d.dossier, 1)
    if dossier and not L.DossierFor(ctx, dossier, 2) then return { error = 'Dossier lié inaccessible.' } end
    local id = L.Int(d.id, 1)
    if id then
        local r = MySQL.single.await('SELECT * FROM `lspd_reports` WHERE `id` = ?', { id })
        if not r or ReportLevel(ctx, r) < 3 then return { error = 'Modification impossible.' } end
        MySQL.update.await('UPDATE `lspd_reports` SET `kind` = ?, `title` = ?, `body` = ?, `dossier_id` = ? WHERE `id` = ?', { kind, title, body, dossier, id })
        L.Audit(ctx, 'Rapport modifié', 'report', id, ('%s · ancien texte : %s'):format(r.ref, tostring(r.body):sub(1, 350)), false)
        return { ok = true, id = id, message = 'Rapport mis à jour.' }
    end
    local sec = ctx.section
    if dossier then local dos = L.LoadDossier(dossier) sec = dos and dos.section or sec end
    local nid = MySQL.insert.await([[INSERT INTO `lspd_reports` (`ref`, `kind`, `section`, `dossier_id`, `title`, `body`, `author_cid`, `author_name`, `author_matricule`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]],
        { 'tmp', kind, sec, dossier, title, body, ctx.cid, ctx.name, ctx.matricule })
    local ref = ('RAP-%s-%05d'):format(os.date('%Y'), nid)
    MySQL.update.await('UPDATE `lspd_reports` SET `ref` = ? WHERE `id` = ?', { ref, nid })
    L.Audit(ctx, 'Rapport rédigé', 'report', nid, ref .. ' · ' .. title, false)
    if dossier then L.Audit(ctx, 'Rapport lié : ' .. ref, 'dossier', dossier, title, false) end
    L.AddXp(ctx.cid, 'report', sec, 'Rapport ' .. ref)
    return { ok = true, id = nid, ref = ref, message = ('Rapport %s enregistré.'):format(ref) }
end }

-- ---------------------------------------------------------------------
-- Pellicule : photos prises en jeu (/lspd_photo), jointes aux preuves et dossiers
-- ---------------------------------------------------------------------
local lastShot = {}
RegisterNetEvent('elyzea_lspd:server:photo', function(data, caption, place)
    local src = source
    local cid = L.Cid(src)
    if not cid or not L.Emp(cid) then return end
    local now = os.time()
    if lastShot[src] and now - lastShot[src] < 3 then return end
    lastShot[src] = now
    if type(data) ~= 'string' or #data > 2600000 or not data:match('^data:image/[%a]+;base64,[%w%+/=]+$') then
        return L.Notify(src, 'Photo refusée (format ou taille).', 'error')
    end
    local n = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM `lspd_photos` WHERE `citizenid` = ?', { cid })) or 0
    if n >= (LspdConfig.Photos.maxPerAgent or 60) then return L.Notify(src, 'Pellicule pleine : supprimez des photos depuis un ordinateur du LSPD.', 'error') end
    local id = MySQL.insert.await('INSERT INTO `lspd_photos` (`citizenid`, `data`, `caption`, `place`) VALUES (?, ?, ?, ?)', { cid, data, L.Clean(caption, 200), L.Clean(place, 140) })
    L.Notify(src, ('Photo n°%d enregistrée dans votre pellicule LSPD.'):format(id), 'success')
end)
AddEventHandler('playerDropped', function() lastShot[source] = nil end)

L.A.photos = { fn = function(_, _, ctx)
    local mine = MySQL.query.await('SELECT `id`, `caption`, `place`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_photos` WHERE `citizenid` = ? ORDER BY `id` DESC', { ctx.cid }) or {}
    local shared = {}
    for _, g in ipairs(ctx.grants) do
        if g.scope == 'photo' and (g.level or 0) > 0 then
            local p = MySQL.single.await('SELECT `id`, `caption`, `place`, `citizenid`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_photos` WHERE `id` = ?', { tonumber(g.target) })
            if p then local e = L.Emp(p.citizenid) p.from = e and e.name or '?' p.citizenid = nil shared[#shared + 1] = p end
        end
    end
    return { list = mine, shared = shared }
end }

-- Lecture d'une photo : propriétaire, partage, ou pièce jointe d'un élément visible
local function CanSeePhoto(ctx, id, via)
    local p = MySQL.single.await('SELECT `citizenid` FROM `lspd_photos` WHERE `id` = ?', { id })
    if not p then return false end
    if p.citizenid == ctx.cid or ctx.caps.global then return true end
    if (Rules.Grant(ctx, 'photo', id) or 0) > 0 then return true end
    via = type(via) == 'table' and via or {}
    if via.dossier then
        local dos = L.DossierFor(ctx, via.dossier, 1)
        if dos and MySQL.single.await('SELECT `id` FROM `lspd_dossier_entries` WHERE `dossier_id` = ? AND `attachments` LIKE ?', { dos.id, '%"photo":' .. id .. '%' }) then return true end
    end
    if via.evidence then
        local ev = L.EvidenceFor(ctx, via.evidence, 1)
        if ev and tonumber(ev.photo_id) == id then return true end
    end
    if via.agent then
        local a = L.agents[via.agent]
        local e = L.Emp(via.agent)
        if a and tonumber(a.photo) == id and e and Rules.CanViewAgent(ctx, { cid = via.agent, level = e.level, section = a.section }) then return true end
    end
    return false
end
L.CanSeePhoto = CanSeePhoto

L.A.photo = { fn = function(_, d, ctx)
    local id = L.Int(d.id, 1)
    if not id or not CanSeePhoto(ctx, id, d.via) then return { error = 'Photo inaccessible.' } end
    local p = MySQL.single.await('SELECT `data`, `caption`, `place`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_photos` WHERE `id` = ?', { id })
    return { photo = p }
end }

L.A.photoCaption = { fn = function(_, d, ctx)
    MySQL.update.await('UPDATE `lspd_photos` SET `caption` = ? WHERE `id` = ? AND `citizenid` = ?', { L.Clean(d.caption, 200), L.Int(d.id, 1), ctx.cid })
    return { ok = true }
end }

L.A.photoDelete = { fn = function(_, d, ctx)
    local id = L.Int(d.id, 1)
    local p = id and MySQL.single.await('SELECT `id` FROM `lspd_photos` WHERE `id` = ? AND `citizenid` = ?', { id, ctx.cid })
    if not p then return { error = 'Photo introuvable.' } end
    local used = MySQL.single.await('SELECT `id` FROM `lspd_evidence` WHERE `photo_id` = ?', { id })
        or MySQL.single.await('SELECT `id` FROM `lspd_dossier_entries` WHERE `attachments` LIKE ?', { '%"photo":' .. id .. '%' })
    if used then return { error = 'Cette photo est jointe à une preuve ou un dossier : elle ne peut plus être supprimée.' } end
    MySQL.query.await('DELETE FROM `lspd_photos` WHERE `id` = ?', { id })
    return { ok = true }
end }

-- Transmettre une photo à un collègue (téléphone de service + pellicule partagée)
L.A.photoShare = { fn = function(_, d, ctx)
    local id = L.Int(d.id, 1)
    if not id or not MySQL.single.await('SELECT `id` FROM `lspd_photos` WHERE `id` = ? AND `citizenid` = ?', { id, ctx.cid }) then return { error = 'Photo introuvable.' } end
    local e = L.Emp(L.Clean(d.cid, 50))
    if not e or e.cid == ctx.cid then return { error = 'Destinataire ?' } end
    L.AddGrant(ctx, e.cid, 'photo', tostring(id), 1, 0, 'Photo transmise')
    L.NotifyAgent(e.cid, 'photo', ('%s vous transmet la photo LSPD n°%d%s. Consultable dans « Pellicule » sur un ordinateur du LSPD.'):format(ctx.name, id, d.note and (' : ' .. L.Clean(d.note, 120)) or ''), 'photo:' .. id)
    return { ok = true, message = 'Photo transmise.' }
end }
