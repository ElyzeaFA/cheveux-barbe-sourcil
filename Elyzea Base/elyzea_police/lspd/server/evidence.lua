-- =====================================================================
--  LSPD ELYZEA - preuves et chaîne de conservation (§11), analyses
--  scientifiques FSU / NU et leurs mini-jeux (§9.4, §9.8).
--  · Aucune suppression : chaque étape est ajoutée au journal de la preuve.
--  · La « vérité » d'une preuve (auteur réel, substance réelle) reste côté
--    serveur ; le mini-jeu ne sert qu'à mesurer la qualité de l'analyse.
-- =====================================================================
local STEPS, ORDER = {}, {}
for i, s in ipairs(LspdConfig.EvidenceSteps) do STEPS[s.key] = s ORDER[s.key] = i end
local ANALYSES = {}
for _, a in ipairs(LspdConfig.Analyses) do ANALYSES[a.key] = a end
L.games = {}   -- [src] = { analysis, kind, game, solution, started, tests }

local function Tool(ctx) return Rules.ToolLevel(ctx, 'evidence', L.SectionTools()) end

-- Preuve + droit (dossier lié : niveau sur le dossier ; sinon outil « preuves »)
function L.EvidenceFor(ctx, id, need)
    local ev = MySQL.single.await('SELECT *, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_evidence` WHERE `id` = ?', { tonumber(id) or 0 })
    if not ev then return nil, 'Preuve introuvable.' end
    local tool = Tool(ctx)
    if ev.dossier_id then
        local dos = L.LoadDossier(ev.dossier_id)
        local lvl = dos and Rules.Dossier(ctx, dos) or 0
        -- La police scientifique travaille sur toutes les preuves confidentielles qui lui sont confiées
        if dos and dos.classification == 'confidentiel' and not dos.sensitive and Rules.SectionLevel(ctx, 'FSU') >= 2 then lvl = math.max(lvl, 2) end
        if lvl < 1 then return nil, 'Preuve introuvable.' end
        if lvl < (need or 1) then return nil, 'Vos droits sur le dossier lié ne permettent pas cette action.' end
        return ev, lvl
    end
    if tool < (need or 1) then return nil, tool < 1 and 'Preuve introuvable.' or 'Accès insuffisant.' end
    return ev, tool
end

local function Log(ev, ctx, step, desc, custodian)
    MySQL.insert.await([[INSERT INTO `lspd_evidence_log` (`evidence_id`, `step`, `description`, `actor_cid`, `actor_name`, `actor_matricule`, `custodian_name`) VALUES (?, ?, ?, ?, ?, ?, ?)]],
        { ev.id, step, desc and tostring(desc):sub(1, 500) or nil, ctx.cid, ctx.name, ctx.matricule, custodian })
end
L.EvidenceLog = Log

local function View(ev)
    return { id = ev.id, seal = ev.seal, type = ev.type, description = ev.description, place = ev.place, photo = ev.photo_id, photoUrl = ev.photo_url,
        dossier = ev.dossier_id, step = ev.step, custodian = ev.custodian_name, createdBy = ev.created_by, t = ev.t, substance = nil }
end

L.A.evidenceList = { fn = function(_, d, ctx)
    if Tool(ctx) < 1 and Rules.SectionLevel(ctx, 'FSU') < 1 then return { error = 'Accès aux preuves refusé.' } end
    local where, p = { '1 = 1' }, {}
    if STEPS[d.step] then where[#where + 1] = '`step` = ?' p[#p + 1] = d.step end
    local q = L.Clean(d.q, 40)
    if q ~= '' then where[#where + 1] = '(`seal` LIKE ? OR `type` LIKE ? OR `description` LIKE ?)' p[#p + 1] = L.Like(q) p[#p + 1] = L.Like(q) p[#p + 1] = L.Like(q) end
    if tonumber(d.dossier) then where[#where + 1] = '`dossier_id` = ?' p[#p + 1] = tonumber(d.dossier) end
    local rows = MySQL.query.await(('SELECT *, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_evidence` WHERE %s ORDER BY `id` DESC LIMIT 200'):format(table.concat(where, ' AND ')), p) or {}
    local list = {}
    for _, ev in ipairs(rows) do
        if L.EvidenceFor(ctx, ev.id, 1) then list[#list + 1] = View(ev) end
    end
    return { list = list }
end }

local function NewSeal(id) return ('%s%s-%06d'):format(LspdConfig.SealPrefix, os.date('%Y'), id) end

-- Enregistrement (étapes Découverte + Enregistrement, photo facultative)
function L.CreateEvidence(ctx, d, hidden)
    local etype = L.Clean(d.type, 40)
    if not L.Has(L.Setting('evidenceTypes'), etype) then etype = 'Autre' end
    local dossier = L.Int(d.dossier, 1)
    if dossier then
        local dos, err = L.DossierFor(ctx, dossier, 2)
        if not dos then return nil, err end
    elseif Tool(ctx) < 2 then return nil, 'Votre grade ne permet pas d\'enregistrer une preuve.' end
    local url = L.Url(d.photoUrl)
    if url == false then return nil, 'Lien de photo invalide.' end
    local photo = L.Int(d.photo, 1)
    if photo and not MySQL.single.await('SELECT `id` FROM `lspd_photos` WHERE `id` = ? AND `citizenid` = ?', { photo, ctx.cid }) then photo = nil end
    hidden = hidden or {}
    local sub = hidden.substance or (L.Clean(d.substance, 20) ~= '' and L.Clean(d.substance, 20)) or nil
    local id = MySQL.insert.await([[INSERT INTO `lspd_evidence` (`seal`, `type`, `description`, `place`, `photo_id`, `photo_url`, `dossier_id`, `step`, `custodian_cid`, `custodian_name`,
        `substance`, `source_cid`, `section`, `created_by`) VALUES (?, ?, ?, ?, ?, ?, ?, 'enregistrement', ?, ?, ?, ?, ?, ?)]],
        { 'tmp-' .. os.time() .. math.random(100000, 999999), etype, L.Clean(d.description, 2000), L.Clean(d.place, 140), photo, url or nil, dossier, ctx.cid, ctx.name,
          sub, hidden.source, ctx.section, ctx.name })
    local seal = NewSeal(id)
    MySQL.update.await('UPDATE `lspd_evidence` SET `seal` = ? WHERE `id` = ?', { seal, id })
    local ev = { id = id }
    Log(ev, ctx, 'decouverte', L.Clean(d.place, 140) ~= '' and ('Lieu : ' .. L.Clean(d.place, 140)) or nil, ctx.name)
    if photo or url then Log(ev, ctx, 'photo', 'Photographie jointe', ctx.name) end
    Log(ev, ctx, 'enregistrement', ('%s · %s'):format(etype, seal), ctx.name)
    L.Audit(ctx, 'Preuve enregistrée', 'evidence', id, seal, false)
    if ctx.cid ~= 'system' then L.AddXp(ctx.cid, 'evidence', 'FSU', 'Preuve ' .. seal) end
    return id, seal
end

L.A.evidenceCreate = { fn = function(_, d, ctx)
    local id, seal = L.CreateEvidence(ctx, d)
    if not id then return { error = seal } end
    return { ok = true, id = id, seal = seal, message = ('Preuve enregistrée sous scellé provisoire %s.'):format(seal) }
end }

local seen = {}
L.A.evidence = { fn = function(_, d, ctx)
    local ev, lvl = L.EvidenceFor(ctx, d.id, 1)
    if not ev then return { error = lvl } end
    -- Consultation tracée dans la chaîne (au plus une fois par heure et par agent)
    local key = ctx.cid .. ':' .. ev.id
    if not seen[key] or os.time() - seen[key] > 3600 then seen[key] = os.time() Log(ev, ctx, 'consultation', nil, ev.custodian_name) end
    local v = View(ev)
    v.level = lvl
    v.log = MySQL.query.await('SELECT `step`, `description`, `actor_name`, `actor_matricule`, `custodian_name`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_evidence_log` WHERE `evidence_id` = ? ORDER BY `id`', { ev.id }) or {}
    v.analyses = MySQL.query.await([[SELECT `id`, `kind`, `status`, `requested_by`, `analyst_name`, `result`, `limits`, `reliability`, UNIX_TIMESTAMP(`created_at`) AS t, UNIX_TIMESTAMP(`done_at`) AS dt
        FROM `lspd_analyses` WHERE `evidence_id` = ? ORDER BY `id` DESC]], { ev.id }) or {}
    return { evidence = v }
end }

-- Étape suivante de la chaîne (jamais de retour en arrière, rien n'est effacé)
L.A.evidenceStep = { fn = function(_, d, ctx)
    local ev, lvl = L.EvidenceFor(ctx, d.id, 2)
    if not ev then return { error = lvl } end
    local step = STEPS[d.step] and d.step or nil
    if not step then return { error = 'Étape inconnue.' } end
    if ev.step == 'archive' then return { error = 'Preuve archivée : plus aucune action possible.' } end
    if step ~= 'consultation' and step ~= 'photo' and ORDER[step] < ORDER[ev.step] then return { error = 'La chaîne de conservation ne revient pas en arrière.' } end
    local desc = L.Clean(d.description, 500)
    local custodianCid, custodianName = ev.custodian_cid, ev.custodian_name
    if step == 'scelle' then
        local num = L.Clean(d.seal, 30)
        if num ~= '' then
            if MySQL.single.await('SELECT `id` FROM `lspd_evidence` WHERE `seal` = ? AND `id` <> ?', { num, ev.id }) then return { error = 'Ce numéro de scellé existe déjà.' } end
            MySQL.update.await('UPDATE `lspd_evidence` SET `seal` = ? WHERE `id` = ?', { num, ev.id })
            desc = ('Scellé n° %s%s'):format(num, desc ~= '' and (' · ' .. desc) or '')
        else desc = ('Scellé n° %s%s'):format(ev.seal, desc ~= '' and (' · ' .. desc) or '') end
    elseif step == 'transfert' then
        local e = L.Emp(L.Clean(d.custodian, 50))
        if not e then return { error = 'Choisissez l\'agent qui reçoit la preuve.' } end
        custodianCid, custodianName = e.cid, ('%s (%s)'):format(e.name, e.matricule or '?')
        desc = ('Transfert de %s à %s%s'):format(ev.custodian_name or '?', custodianName, desc ~= '' and (' · ' .. desc) or '')
    elseif step == 'photo' then
        local photo = L.Int(d.photo, 1)
        if photo and MySQL.single.await('SELECT `id` FROM `lspd_photos` WHERE `id` = ? AND `citizenid` = ?', { photo, ctx.cid }) then
            MySQL.update.await('UPDATE `lspd_evidence` SET `photo_id` = ? WHERE `id` = ?', { photo, ev.id })
        end
    elseif step == 'analyse' then
        local kind = ANALYSES[d.kind] and d.kind or nil
        if not kind then return { error = 'Type d\'analyse ?' } end
        MySQL.insert.await('INSERT INTO `lspd_analyses` (`evidence_id`, `kind`, `requested_by`, `dossier_id`) VALUES (?, ?, ?, ?)', { ev.id, kind, ctx.name, ev.dossier_id })
        desc = ('Analyse demandée : %s%s'):format(ANALYSES[kind].label, desc ~= '' and (' · ' .. desc) or '')
        for _, e in ipairs(L.Employees()) do
            if L.Agent(e.cid).section == 'FSU' and L.SrcOf(e.cid) then L.NotifyAgent(e.cid, 'analyse', ('Nouvelle analyse en attente : %s (%s).'):format(ANALYSES[kind].label, ev.seal), 'evidence:' .. ev.id, true) end
        end
    end
    local newStep = (step == 'consultation' or step == 'photo') and ev.step or step
    MySQL.update.await('UPDATE `lspd_evidence` SET `step` = ?, `custodian_cid` = ?, `custodian_name` = ? WHERE `id` = ?', { newStep, custodianCid, custodianName, ev.id })
    Log(ev, ctx, step, desc ~= '' and desc or nil, custodianName)
    L.Audit(ctx, 'Preuve : ' .. STEPS[step].label, 'evidence', ev.id, desc, false)
    return { ok = true, message = STEPS[step].label .. ' enregistrée.' }
end }

-- ---------------------------------------------------------------------
-- Analyses (FSU ; NU pour les substances)
-- ---------------------------------------------------------------------
local function CanAnalyse(ctx, kind)
    if Rules.SectionLevel(ctx, 'FSU') >= 2 then return true end
    return kind == 'substance' and Rules.SectionLevel(ctx, 'NU') >= 2
end

L.A.analyses = { fn = function(_, d, ctx)
    if Rules.SectionLevel(ctx, 'FSU') < 1 and Rules.SectionLevel(ctx, 'NU') < 1 then return { error = 'Réservé à la police scientifique et aux stupéfiants.' } end
    local st = ({ attente = true, termine = true })[d.status] and d.status or 'attente'
    local rows = MySQL.query.await([[SELECT a.`id`, a.`kind`, a.`status`, a.`requested_by`, a.`analyst_name`, a.`reliability`, a.`evidence_id`, e.`seal`, e.`type`,
        UNIX_TIMESTAMP(a.`created_at`) AS t FROM `lspd_analyses` a JOIN `lspd_evidence` e ON e.`id` = a.`evidence_id` WHERE a.`status` = ? ORDER BY a.`id` DESC LIMIT 100]], { st }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        if (Rules.SectionLevel(ctx, 'FSU') >= 1 or r.kind == 'substance') and L.EvidenceFor(ctx, r.evidence_id, 1) then list[#list + 1] = r end
    end
    return { list = list }
end }

local function Shuffle(t) for i = #t, 2, -1 do local j = math.random(1, i) t[i], t[j] = t[j], t[i] end return t end
local function Pattern(n, alphabet) local p = {} for i = 1, n do p[i] = alphabet[math.random(1, #alphabet)] end return p end
local function Noise(p, k, alphabet)
    local q = {}
    for i, v in ipairs(p) do q[i] = v end
    for _ = 1, k do local i = math.random(1, #q) q[i] = alphabet[math.random(1, #alphabet)] end
    return q
end

L.A.analysisStart = { fn = function(src, d, ctx)
    local an = MySQL.single.await('SELECT * FROM `lspd_analyses` WHERE `id` = ?', { L.Int(d.id, 1) })
    if not an or an.status ~= 'attente' then return { error = 'Analyse introuvable ou déjà réalisée.' } end
    if not CanAnalyse(ctx, an.kind) then return { error = 'Analyse réservée à la police scientifique.' } end
    local ev = L.EvidenceFor(ctx, an.evidence_id, 1)
    if not ev then return { error = 'Preuve inaccessible.' } end
    local def = ANALYSES[an.kind]
    local g = { analysis = an.id, evidence = ev.id, kind = an.kind, game = def.game, started = os.time(), tests = 0 }
    local out = { game = def.game, label = def.label, seal = ev.seal, seconds = (L.Setting('minigames').analysis or {}).seconds or 90 }
    if def.game == 'match' or def.game == 'sequence' then
        -- Candidats : personnes du dossier lié (jusqu'à 4) + « aucune correspondance »
        local alphabet = def.game == 'sequence' and { 'A', 'C', 'G', 'T' } or { 0, 1, 2, 3 }
        local n = def.game == 'sequence' and 16 or 20
        local sample = Pattern(n, alphabet)
        local cands = {}
        local people = ev.dossier_id and MySQL.query.await('SELECT `citizenid`, `name` FROM `lspd_dossier_people` WHERE `dossier_id` = ? AND `citizenid` IS NOT NULL LIMIT 4', { ev.dossier_id }) or {}
        local truth = nil
        for _, p in ipairs(people) do
            local isTrue = ev.source_cid ~= nil and p.citizenid == ev.source_cid
            cands[#cands + 1] = { label = p.name, cid = p.citizenid, pattern = isTrue and Noise(sample, 1, alphabet) or Noise(sample, math.floor(n * 0.45), alphabet) }
            if isTrue then truth = p.citizenid end
        end
        if #cands == 0 then
            -- Pas de suspect enregistré : comparaison à des échantillons de référence anonymes
            local good = math.random(1, 3)
            for i = 1, 3 do cands[i] = { label = ('Référence %d'):format(i), cid = 'ref' .. i, pattern = i == good and Noise(sample, 1, alphabet) or Noise(sample, math.floor(n * 0.45), alphabet) } end
            truth = 'ref' .. good
        end
        cands[#cands + 1] = { label = 'Aucune correspondance', cid = 'none', pattern = nil }
        g.solution = truth or 'none'
        g.cands = {}
        for _, c in ipairs(cands) do g.cands[c.cid] = c.label end
        out.sample = sample
        out.candidates = {}
        for _, c in ipairs(Shuffle(cands)) do out.candidates[#out.candidates + 1] = { id = c.cid, label = c.label, pattern = c.pattern } end
        out.alphabet = alphabet
    elseif def.game == 'puzzle' then
        local order = Shuffle({ 1, 2, 3, 4, 5, 6, 7, 8, 9 })
        g.solution = 'puzzle'
        out.tiles = order
    elseif def.game == 'reagent' then
        local subs = L.Setting('substances') or LspdConfig.Substances
        local truth = ev.substance
        local known = false
        for _, s in ipairs(subs) do if s.key == truth then known = true end end
        if not known then truth = subs[math.random(1, #subs)].key end
        g.solution = truth
        out.reagents = LspdConfig.Reagents
        out.substances = {}
        for _, s in ipairs(subs) do out.substances[#out.substances + 1] = { key = s.key, label = s.label } end
    end
    L.games[src] = g
    return out
end }

-- Réactif (NU) : couleur observée pour la substance réelle, calculée ici
L.A.analysisReagent = { fn = function(src, d)
    local g = L.games[src]
    if not g or g.game ~= 'reagent' then return { error = 'Aucune analyse en cours.' } end
    local idx
    for i, r in ipairs(LspdConfig.Reagents) do if r == d.reagent then idx = i end end
    if not idx then return { error = 'Réactif inconnu.' } end
    g.tests = g.tests + 1
    for _, s in ipairs(L.Setting('substances') or LspdConfig.Substances) do
        if s.key == g.solution then return { color = s.colors[idx] or '#cbd5e1', tests = g.tests } end
    end
    return { color = '#cbd5e1', tests = g.tests }
end }

L.A.analysisSubmit = { fn = function(src, d, ctx)
    local g = L.games[src]
    L.games[src] = nil
    if not g then return { error = 'Aucune analyse en cours.' } end
    local an = MySQL.single.await('SELECT * FROM `lspd_analyses` WHERE `id` = ? AND `status` = \'attente\'', { g.analysis })
    if not an then return { error = 'Analyse déjà réalisée.' } end
    local ev = L.EvidenceFor(ctx, g.evidence, 1)
    if not ev then return { error = 'Preuve inaccessible.' } end
    local seconds = os.time() - g.started
    local maxS = (L.Setting('minigames').analysis or {}).seconds or 90
    local timeBonus = math.max(0, math.min(1, 1 - seconds / (maxS * 2)))
    local score, conclusion
    if g.game == 'puzzle' then
        local ans = type(d.order) == 'table' and d.order or {}
        local good = 0
        for i = 1, 9 do if tonumber(ans[i]) == i then good = good + 1 end end
        local moves = L.Int(d.moves, 0, 999, 99)
        score = math.floor((good / 9) * 80 + timeBonus * 10 + math.max(0, 10 - moves / 4) + 0.5)
        conclusion = good == 9 and 'Empreinte reconstituée : exploitable pour comparaison.' or ('Empreinte partiellement reconstituée (%d/9 fragments).'):format(good)
    elseif g.game == 'reagent' then
        local ok = d.answer == g.solution
        local label = '?'
        for _, s in ipairs(L.Setting('substances') or LspdConfig.Substances) do if s.key == d.answer then label = s.label end end
        score = ok and math.floor(70 + timeBonus * 15 + math.max(0, 15 - (g.tests - 2) * 4) + 0.5) or math.floor(15 + timeBonus * 10)
        conclusion = ('Substance identifiée : %s (%d test(s) chimique(s)).'):format(label, g.tests)
    else
        local ans = L.Clean(d.answer, 50)
        local ok = ans == g.solution
        score = ok and math.floor(75 + timeBonus * 25 + 0.5) or math.floor(10 + timeBonus * 10)
        local label = g.cands and g.cands[ans] or '?'
        conclusion = ans == 'none' and 'Aucune correspondance établie avec les éléments de comparaison.' or ('Correspondance établie avec : %s.'):format(label)
    end
    score = math.max(0, math.min(100, score))
    local limits = L.Clean(d.limits, 500)
    if limits == '' then limits = 'Analyse simulée en laboratoire LSPD ; résultat à corroborer par d\'autres éléments.' end
    local result = L.Clean(d.result, 2000)
    result = result ~= '' and (conclusion .. '\n' .. result) or conclusion
    MySQL.update.await([[UPDATE `lspd_analyses` SET `status` = 'termine', `analyst_cid` = ?, `analyst_name` = ?, `result` = ?, `limits` = ?, `reliability` = ?, `score` = ?, `done_at` = NOW()
        WHERE `id` = ?]], { ctx.cid, ('%s (%s)'):format(ctx.name, ctx.matricule or '?'), result, limits, score, score, an.id })
    Log(ev, ctx, 'resultat', ('%s · fiabilité %d %%'):format((ANALYSES[an.kind] or {}).label or an.kind, score), ev.custodian_name)
    MySQL.update.await('UPDATE `lspd_evidence` SET `step` = \'resultat\' WHERE `id` = ? AND `step` <> \'archive\'', { ev.id })
    if ev.dossier_id then
        MySQL.insert.await([[INSERT INTO `lspd_dossier_entries` (`dossier_id`, `kind`, `title`, `body`, `author_cid`, `author_name`) VALUES (?, 'analyse', ?, ?, ?, ?)]],
            { ev.dossier_id, ('Résultat d\'analyse · %s'):format(ev.seal), ('%s\nFiabilité : %d %%\nLimites : %s'):format(result, score, limits), ctx.cid, ctx.name })
    end
    L.Audit(ctx, 'Analyse réalisée', 'evidence', ev.id, ('%s · %d %%'):format(an.kind, score), false)
    L.AddXp(ctx.cid, 'analysis', an.kind == 'substance' and 'NU' or 'FSU', 'Analyse ' .. ev.seal)
    return { ok = true, score = score, conclusion = conclusion, message = ('Analyse enregistrée (fiabilité %d %%).'):format(score) }
end }

AddEventHandler('playerDropped', function() L.games[source] = nil end)

-- Autres scripts : preuve enregistrée automatiquement (ex. douille avec le tireur réel)
-- exports.elyzea_police:AddEvidence({ type = 'Douille', description = '…', place = 'Grove Street' }, { source = citizenidDuTireur, substance = 'cocaine' })
function L.SystemEvidence(d, hidden)
    local ctx = { cid = 'system', name = 'Système', matricule = nil, caps = { global = true }, grants = {}, now = os.time() }
    return L.CreateEvidence(ctx, d or {}, hidden)
end
