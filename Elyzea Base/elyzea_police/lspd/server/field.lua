-- =====================================================================
--  LSPD ELYZEA - terrain : carnet de PV + crayon (§9.1), contrôle
--  d'alcoolémie (mini-jeu, résultat calculé ici), insigne métallique et
--  carte professionnelle (§8 : génération, présentation, révocation).
--  Ces actions se font hors ordinateur : callback « lspd:field ».
-- =====================================================================
local inv = exports.elyzea_inventory
local I = LspdConfig.Items
local F = {}
L.alco = {}

local function Inv(fn, ...)
    if GetResourceState('elyzea_inventory') ~= 'started' then return nil end
    local args = table.pack(...)
    local ok, r, r2 = pcall(function() return inv[fn](inv, table.unpack(args, 1, args.n)) end)
    if not ok then print(('^1[LSPD] inventaire %s : %s^0'):format(fn, tostring(r))) return nil end
    return r, r2
end
local function Count(src, item) return tonumber(Inv('GetItemCount', src, item)) or 0 end
local function OnDuty(src) local ok, r = pcall(function() return PoliceLspd.IsOnDuty(src) end) return ok and r == true end

local function Nearby(src, dist)
    local me = L.Coords(src)
    local out = {}
    if not me then return out end
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= src then
            local c = L.Coords(id)
            if c and #(me - c) <= dist then out[#out + 1] = { id = id, dist = #(me - c) } end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return out
end
local function Near(src, target, dist)
    local a, b = L.Coords(src), L.Coords(target)
    return a and b and #(a - b) <= dist
end
local function Street(d) return L.Clean(d, 140) end

local function FieldCtx(src)
    local cid = L.Cid(src)
    local ctx = cid and L.Ctx(cid)
    if not ctx then return nil, 'Réservé au LSPD.' end
    return ctx
end

-- ---------------------------------------------------------------------
-- Procès-verbal (carnet + crayon)
-- ---------------------------------------------------------------------
function F.pvOpen(src)
    local ctx, err = FieldCtx(src)
    if not ctx then return { error = err } end
    if not OnDuty(src) then return { error = 'Prenez votre service pour verbaliser.' } end
    if Count(src, I.carnet) < 1 or Count(src, I.crayon) < 1 then return { error = 'Il vous faut un carnet de PV et un crayon.' } end
    local near = {}
    for _, n in ipairs(Nearby(src, 5.0)) do near[#near + 1] = { id = n.id, label = ('Personne à %.1f m · ID %d'):format(n.dist, n.id) } end
    return { offenses = L.Offenses(), near = near, maxAmount = L.Police('GetMaxFine') or 100000, officer = { name = ctx.name, matricule = ctx.matricule } }
end

function F.pv(src, d)
    local ctx, err = FieldCtx(src)
    if not ctx then return { error = err } end
    if not OnDuty(src) then return { error = 'Prenez votre service pour verbaliser.' } end
    if Count(src, I.carnet) < 1 or Count(src, I.crayon) < 1 then return { error = 'Il vous faut un carnet de PV et un crayon.' } end
    local name = L.Clean(d.name, 100)
    local cid
    local target = tonumber(d.target)
    if target then
        if not Near(src, target, 5.0) then return { error = 'La personne est trop loin.' } end
        cid = L.Cid(target)
        if cid and name == '' then name = L.CharName(target) end
    end
    if #name < 3 then return { error = 'Nom et prénom du contrevenant ?' } end
    local offense = L.Clean(d.offense, 140)
    if #offense < 3 then return { error = 'Infraction ?' } end
    local amount = L.Int(d.amount, 0, L.Police('GetMaxFine') or 100000, 0)
    local id = MySQL.insert.await([[INSERT INTO `lspd_pv` (`ref`, `citizenid`, `name`, `birthdate`, `offense`, `place`, `amount`, `observations`, `officer_cid`, `officer_name`, `officer_matricule`)
        VALUES ('tmp', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], { cid, name, L.Clean(d.birthdate, 20), offense, Street(d.place), amount, L.Clean(d.observations, 500), ctx.cid, ctx.name, ctx.matricule })
    local ref = ('PV-%s-%06d'):format(os.date('%Y'), id)
    local fineId
    -- Contravention payable (/amendes) quand le contrevenant est identifié
    if cid and amount > 0 then fineId = L.Police('IssueFine', src, cid, name, offense, amount, ('%s · %s'):format(ref, L.Clean(d.observations, 100))) end
    MySQL.update.await('UPDATE `lspd_pv` SET `ref` = ?, `fine_id` = ? WHERE `id` = ?', { ref, tonumber(fineId), id })
    L.Audit(ctx, 'Procès-verbal', 'citizen', cid or name, ('%s · %s · %d $'):format(ref, offense, amount), false)
    L.AddXp(ctx.cid, 'pv', 'PD', ref)
    if target then L.Notify(target, ('Procès-verbal %s : %s · %d $ (/amendes pour payer).'):format(ref, offense, amount), 'inform') end
    return { ok = true, ref = ref, message = ('Procès-verbal %s rédigé.'):format(ref) }
end

-- ---------------------------------------------------------------------
-- Contrôle d'alcoolémie : le souffle (mini-jeu) mesure la qualité,
-- la valeur vient de l'alcool réellement consommé (elyzea_ems)
-- ---------------------------------------------------------------------
function F.alcoStart(src, d)
    local ctx, err = FieldCtx(src)
    if not ctx then return { error = err } end
    if not OnDuty(src) then return { error = 'Prenez votre service.' } end
    if Count(src, I.alcotest) < 1 then return { error = 'Il vous faut un éthylotest.' } end
    local target = tonumber(d.target)
    if not target then local n = Nearby(src, 3.0)[1] target = n and n.id end
    if not target or not Near(src, target, 3.0) then return { error = 'Personne à contrôler à moins de 3 m.' } end
    local mg = L.Setting('minigames').alcotest or LspdConfig.Minigames.alcotest
    L.alco[src] = { target = target, started = GetGameTimer(), hold = mg.holdMs or 4000 }
    TriggerClientEvent('elyzea_lspd:client:alcoTarget', target, mg.holdMs or 4000)
    return { ok = true, holdMs = mg.holdMs or 4000, tolerance = mg.tolerance or 0.12, target = target }
end

local function Bac(cid)
    if GetResourceState('elyzea_ems') ~= 'started' then return 0.0 end
    local ok, r = pcall(function() return exports.elyzea_ems:GetAlcohol(cid) end)
    return ok and tonumber(r) or 0.0
end

function F.alcoEnd(src, d)
    local g = L.alco[src]
    L.alco[src] = nil
    if not g then return { error = 'Aucun contrôle en cours.' } end
    local ctx = FieldCtx(src)
    if not ctx then return { error = 'Réservé au LSPD.' } end
    if not Near(src, g.target, 4.0) then return { error = 'La personne s\'est éloignée.' } end
    local held = L.Int(d.held, 0, 60000, 0)
    -- Le temps annoncé ne peut pas dépasser le temps réellement écoulé
    local elapsed = GetGameTimer() - g.started
    if held > elapsed + 500 then held = elapsed end
    local ratio = held / g.hold
    if ratio < 0.6 then return { ok = true, retry = true, message = 'Souffle insuffisant : le test doit être refait.' } end
    local quality = math.max(0, math.floor(100 - math.abs(1 - ratio) * 150 + 0.5))
    local cid = L.Cid(g.target)
    local bac = cid and Bac(cid) or 0.0
    -- Imprécision de mesure selon la qualité du souffle (± 0.05 g/L au pire)
    local err = (100 - quality) / 100 * 0.05 * (math.random() * 2 - 1)
    local measured = math.max(0, math.floor((bac + (bac > 0 and err or 0)) * 100 + 0.5) / 100)
    local breath = math.floor(measured / 2 * 100 + 0.5) / 100
    local th = L.Setting('alcohol') or LspdConfig.Alcohol
    local verdict = measured < (th.legal or 0.5) and 'negatif' or (measured < (th.offence or 0.8) and 'contravention' or 'delit')
    local name = L.CharName(g.target)
    MySQL.insert.await([[INSERT INTO `lspd_alcotests` (`citizenid`, `name`, `bac`, `breath`, `verdict`, `quality`, `officer_cid`, `officer_name`, `place`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]],
        { cid, name, measured, breath, verdict, quality, ctx.cid, ctx.name, Street(d.place) })
    L.Audit(ctx, 'Contrôle d\'alcoolémie', 'citizen', cid, ('%.2f mg/L · %s'):format(breath, verdict), false)
    L.AddXp(ctx.cid, 'alcotest', 'PD', 'Alcootest')
    local labels = { negatif = 'Négatif', contravention = 'Positif (contravention)', delit = 'Positif (délit)' }
    L.Notify(g.target, ('Éthylotest : %.2f mg/L d\'air expiré · %s.'):format(breath, labels[verdict]), verdict == 'negatif' and 'success' or 'error')
    return { ok = true, breath = breath, bac = measured, verdict = verdict, label = labels[verdict], quality = quality, name = name }
end

-- ---------------------------------------------------------------------
-- Insigne et carte professionnelle
-- ---------------------------------------------------------------------
local function Serial(kind)
    for _ = 1, 20 do
        local s = ('LSPD-%s-%06d'):format(kind == 'badge' and 'B' or 'C', math.random(0, 999999))
        if not MySQL.single.await('SELECT `serial` FROM `lspd_badges` WHERE `serial` = ?', { s }) then return s end
    end
    return ('LSPD-%s-%d'):format(kind, os.time())
end

local function RemoveItems(src, serials)
    if not src then return end
    for _, item in ipairs({ I.badge, I.card }) do
        local list = Inv('Search', src, 'slots', item) or {}
        for _, it in ipairs(type(list) == 'table' and list or {}) do
            local m = it.metadata or {}
            if m.serial and serials[m.serial] then Inv('RemoveItem', src, item, 1, nil, it.slot) end
        end
    end
end

function L.RevokeBadges(cid, reason)
    local rows = MySQL.query.await('SELECT `serial` FROM `lspd_badges` WHERE `citizenid` = ? AND `status` = \'valide\'', { cid }) or {}
    if #rows == 0 then return 0 end
    local set = {}
    for _, r in ipairs(rows) do set[r.serial] = true end
    MySQL.update.await('UPDATE `lspd_badges` SET `status` = \'revoque\', `revoked_at` = NOW(), `revoke_reason` = ? WHERE `citizenid` = ? AND `status` = \'valide\'', { reason, cid })
    RemoveItems(L.SrcOf(cid), set)
    L.Audit('Système', 'Badges révoqués', 'agent', cid, reason, true)
    return #rows
end

function L.IssueBadges(actorName, cid)
    local src = L.SrcOf(cid)
    if not src then return false, 'L\'agent doit être connecté pour recevoir ses objets.' end
    local e = L.Emp(cid)
    if not e then return false, 'Agent introuvable.' end
    local a = L.Agent(cid)
    local ci = {}
    local p = L.Player(src)
    if p then ci = p.PlayerData.charinfo or {} end
    local sec = a.section and L.sections[a.section]
    L.RevokeBadges(cid, 'Remplacé par une nouvelle génération')
    local base = { name = e.name, firstname = ci.firstname, lastname = ci.lastname, matricule = e.matricule, grade = e.grade, section = a.section,
        sectionLabel = sec and sec.label or 'Sans affectation', photo = a.photo, issued = os.date('%d/%m/%Y'), owner = cid }
    local out = {}
    for _, kind in ipairs({ 'badge', 'card' }) do
        local m = {}
        for k, v in pairs(base) do m[k] = v end
        m.serial = Serial(kind)
        m.kind = kind
        m.description = kind == 'badge' and ('Insigne LSPD · %s · %s'):format(e.matricule or '?', e.grade or '') or ('Carte professionnelle · %s · %s'):format(e.name, e.matricule or '?')
        local ok = Inv('AddItem', src, kind == 'badge' and I.badge or I.card, 1, m)
        if not ok then return false, 'Inventaire plein : faites de la place.' end
        MySQL.insert.await('INSERT INTO `lspd_badges` (`serial`, `citizenid`, `kind`, `data`, `issued_by`) VALUES (?, ?, ?, ?, ?)', { m.serial, cid, kind, L.Encode(m), actorName })
        out[#out + 1] = m.serial
    end
    L.Audit(actorName, 'Carte et insigne générés', 'agent', cid, table.concat(out, ', '), true)
    L.Notify(src, 'Vous recevez votre insigne LSPD et votre carte professionnelle.', 'success')
    return true, out
end

-- Grade / section changés : anciens objets invalides, remplacés si possible
function L.ReplaceBadges(cid, reason)
    local n = L.RevokeBadges(cid, reason)
    if n == 0 then return end
    if LspdConfig.AutoReplaceBadges and L.SrcOf(cid) and L.Emp(cid) then
        L.IssueBadges('Système (' .. reason .. ')', cid)
    else
        L.NotifyAgent(cid, 'personnel', 'Votre carte professionnelle et votre insigne ne sont plus valides : faites-les régénérer par un supérieur.', nil, true)
    end
end

L.A.issueBadges = { fn = function(_, d, ctx)
    local cid = L.Clean(d.cid, 50)
    local e = L.Emp(cid)
    if not e then return { error = 'Agent introuvable.' } end
    if not (ctx.caps.badge or ctx.caps.global) then return { error = 'Votre grade ne permet pas de générer les objets professionnels.' } end
    if cid ~= ctx.cid then
        local ok, err = Rules.CanManage(ctx, { cid = cid, level = e.level, section = L.Agent(cid).section }, 'badge')
        if not ok then return { error = err } end
    end
    local ok, r = L.IssueBadges(('%s (%s)'):format(ctx.name, ctx.matricule or '?'), cid)
    if not ok then return { error = r } end
    return { ok = true, message = 'Carte professionnelle et insigne générés (' .. table.concat(r, ', ') .. ').' }
end }

-- Validité : numéro connu, non révoqué, titulaire toujours au LSPD
local function Validity(meta)
    if type(meta) ~= 'table' or not meta.serial then return false, 'Objet vierge' end
    local r = MySQL.single.await('SELECT `status`, `citizenid`, `revoke_reason` FROM `lspd_badges` WHERE `serial` = ?', { tostring(meta.serial) })
    if not r then return false, 'Numéro inconnu des services' end
    if r.status ~= 'valide' then return false, 'Révoqué : ' .. (r.revoke_reason or '') end
    if not L.Emp(r.citizenid) then return false, 'Titulaire hors du LSPD' end
    return true, 'Valide'
end

local function CardPayload(meta)
    local valid, status = Validity(meta)
    local photo
    if tonumber(meta.photo) then
        local p = MySQL.single.await('SELECT `data` FROM `lspd_photos` WHERE `id` = ?', { tonumber(meta.photo) })
        photo = p and p.data or nil
    end
    return { meta = { kind = meta.kind, serial = meta.serial, name = meta.name, firstname = meta.firstname, lastname = meta.lastname, matricule = meta.matricule,
        grade = meta.grade, section = meta.section, sectionLabel = meta.sectionLabel, issued = meta.issued }, valid = valid, status = status, photo = photo }
end

local function UseCard(src, item)
    local meta = item and item.metadata
    if type(meta) ~= 'table' or not meta.serial then return L.Notify(src, 'Objet vierge.', 'error') end
    local p = CardPayload(meta)
    p.slot = item.slot
    TriggerClientEvent('elyzea_lspd:client:card', src, p, nil)
end

function F.show(src, d)
    local it = Inv('GetSlot', src, L.Int(d.slot, 1, 200, 0))
    if not it or (it.name ~= I.badge and it.name ~= I.card) then return { error = 'Objet introuvable.' } end
    local n = Nearby(src, LspdConfig.ShowDistance or 3.0)[1]
    if not n then return { error = 'Personne à proximité.' } end
    TriggerClientEvent('elyzea_lspd:client:card', n.id, CardPayload(it.metadata or {}), src)
    return { ok = true, message = 'Vous présentez ' .. (it.name == I.badge and 'votre insigne.' or 'votre carte professionnelle.') }
end

CreateThread(function()
    Wait(1000)
    if GetResourceState('elyzea_inventory') ~= 'started' then return end
    pcall(function()
        inv:RegisterUsableItem(I.badge, function(src, item) UseCard(src, item) end)
        inv:RegisterUsableItem(I.card, function(src, item) UseCard(src, item) end)
        inv:RegisterUsableItem(I.carnet, function(src) TriggerClientEvent('elyzea_lspd:client:pv', src) end)
        inv:RegisterUsableItem(I.alcotest, function(src) TriggerClientEvent('elyzea_lspd:client:alcotest', src) end)
    end)
end)

local rate = {}
Ely.callback.register('lspd:field', function(src, op, d)
    if not L.ready then return { error = 'Système indisponible.' } end
    local now = GetGameTimer()
    if rate[src] and now - rate[src] < 400 then return { error = 'Doucement.' } end
    rate[src] = now
    local f = F[tostring(op)]
    if not f then return { error = 'Action inconnue.' } end
    local ok, r = pcall(f, src, type(d) == 'table' and d or {})
    if not ok then print(('^1[LSPD/terrain] %s : %s^0'):format(tostring(op), tostring(r))) return { error = 'Erreur serveur.' } end
    return r
end)
AddEventHandler('playerDropped', function() rate[source] = nil L.alco[source] = nil end)
L.Field = F
