-- =====================================================================
--  LSPD ELYZEA - règles d'accès (fonctions pures, testées hors jeu)
--  Le serveur construit le « contexte » d'un agent (grade, section, droits
--  individuels) puis appelle ces fonctions à CHAQUE opération.
--  Le client ne reçoit ces résultats que pour l'affichage.
--
--  ctx = { cid, level, tier, caps = {clé=true}, section, role, secGrades = { [section] = {rank, access, head} }, grants = { {scope, target, level, expires} }, now }
--  Niveaux de rubrique (section, outils communs) : 0 aucun · 1 consultation · 2 modification · 3 gestion
--  Niveaux de dossier : 0 aucun · 1 consultation · 2 ajout d'informations · 3 modification · 4 gestion (partages, niveau, clôture)
-- =====================================================================
Rules = {}

local function max(a, b) return (a or 0) > (b or 0) and (a or 0) or (b or 0) end

-- Plafond général du grade : recrue = consultation, stagiaire = compléter, Officier I+ = créer
function Rules.GradeCap(ctx)
    if ctx.caps.global or ctx.caps.create then return 3 end
    if ctx.caps.complete then return 2 end
    return 1
end

-- Autorisation individuelle active. nil = aucune, 0 = retrait explicite
function Rules.Grant(ctx, scope, target)
    local best
    local now = ctx.now or 0
    for _, g in ipairs(ctx.grants or {}) do
        if g.scope == scope and tostring(g.target) == tostring(target) and (not g.expires or g.expires == 0 or g.expires > now) then
            if g.level == 0 then return 0 end
            best = max(best, g.level)
        end
    end
    return best
end

local function IsHead(ctx, sec)
    if ctx.section == sec and (ctx.role == 'responsable' or ctx.role == 'adjoint') then return true end
    local sg = ctx.secGrades and ctx.secGrades[sec]
    return sg ~= nil and sg.head == true
end
Rules.IsHead = IsHead

-- Niveau sur une section (sa base de données, ses dossiers, ses registres)
function Rules.SectionLevel(ctx, sec)
    if not sec or sec == '' then return 0 end
    if ctx.caps.global then return 3 end
    local g = Rules.Grant(ctx, 'rubric', 'sec:' .. sec)
    if g == 0 then return 0 end
    local base = 0
    if ctx.section == sec then base = IsHead(ctx, sec) and 3 or Rules.GradeCap(ctx) end
    -- Grade de section : accès à la section (consultation, compléter, créer) ; responsable = gestion
    local sg = ctx.secGrades and ctx.secGrades[sec]
    if sg then base = max(base, sg.head and 3 or (tonumber(sg.access) or 1)) end
    return max(base, g)
end

-- Outils communs (citoyens, véhicules, preuves, rapports, dispatch, formation)
-- sectionTools = { [section] = { citizens = 3, ... } }
function Rules.ToolLevel(ctx, tool, sectionTools)
    if ctx.caps.global then return 3 end
    local g = Rules.Grant(ctx, 'rubric', 'tool:' .. tool)
    if g == 0 then return 0 end
    local base = 0
    local t = ctx.section and sectionTools and sectionTools[ctx.section]
    if t then base = math.min(Rules.GradeCap(ctx), tonumber(t[tool]) or 0) end
    return max(base, g)
end

-- Accès à un dossier. d = { id, section, classification, creator, shares = { [cid] = niveau }, sensitive }
function Rules.Dossier(ctx, d)
    if ctx.caps.global then return 4 end
    if d.creator and d.creator == ctx.cid then return 4 end
    local g = Rules.Grant(ctx, 'dossier', d.id)
    if g == 0 then return 0 end
    local lvl = max(0, g)
    lvl = max(lvl, d.shares and tonumber(d.shares[ctx.cid]) or 0)
    local sl = Rules.SectionLevel(ctx, d.section)
    local cls = d.classification or 'confidentiel'
    if cls == 'confidentiel' then
        local ok = true
        -- Dossiers internes sensibles (IAD) : habilitation spécifique
        if d.sensitive and (Rules.Grant(ctx, 'rubric', 'iad_sensitive') or 0) <= 0 and not IsHead(ctx, d.section) then ok = false end
        if ok then lvl = max(lvl, (IsHead(ctx, d.section) and 4) or sl) end
    elseif cls == 'secret' then
        if ctx.caps.secret_all or ctx.caps.ts_all then lvl = max(lvl, max(1, sl)) end
    elseif cls == 'top_secret' then
        -- Lieutenant / Capitaine : seulement les siens et ceux partagés. Commandant+ : tous.
        if ctx.caps.ts_all then lvl = max(lvl, max(1, sl)) end
    end
    return lvl
end

function Rules.CanCreate(ctx, sec, cls)
    if Rules.SectionLevel(ctx, sec) < 3 then return false, 'Votre grade ou votre section ne permet pas de créer un dossier ici.' end
    if cls == 'top_secret' and not (ctx.caps.ts_create or ctx.caps.global) then return false, 'Création Top Secret réservée à partir du grade de Lieutenant.' end
    return true
end

-- Changement de niveau de confidentialité : gestion du dossier, et Top Secret seulement avec ts_create
function Rules.CanClassify(ctx, dossierLevel, cls)
    if dossierLevel < 4 then return false end
    if cls == 'top_secret' and not (ctx.caps.ts_create or ctx.caps.global) then return false end
    return true
end

-- Partage : gestion du dossier ; on ne donne jamais plus que ce que l'on a
function Rules.CanShare(dossierLevel, wanted)
    wanted = tonumber(wanted) or 0
    return dossierLevel >= 4 and wanted >= 1 and wanted <= dossierLevel
end

-- ---------------------------------------------------------------------
-- Personnel : hiérarchie
-- actor/target = { level, section, caps }
-- ---------------------------------------------------------------------
function Rules.CanViewAgent(ctx, target)
    if ctx.caps.global then return true end
    if ctx.cid == target.cid then return true end
    if ctx.section == 'IAD' and Rules.SectionLevel(ctx, 'IAD') >= 1 then return true end   -- l'IAD consulte les profils administratifs
    if (Rules.Grant(ctx, 'rubric', 'personnel') or 0) >= 1 then return true end
    if ctx.caps.staff_view and target.section and target.section == ctx.section then return true end
    if IsHead(ctx, target.section) then return true end
    return false
end

function Rules.CanViewDiscipline(ctx, target)
    if ctx.caps.global then return true end
    if Rules.SectionLevel(ctx, 'IAD') >= 1 then return true end
    return (Rules.Grant(ctx, 'rubric', 'discipline') or 0) >= 1
end

-- Action sur un agent (cap requise) : toujours sur un grade inférieur au sien
function Rules.CanManage(ctx, target, cap)
    if ctx.cid == target.cid then return false, 'Impossible sur vous-même.' end
    if not ctx.caps[cap] and not ctx.caps.global then return false, 'Votre grade ne permet pas cette action.' end
    if (target.level or 0) >= (ctx.level or 0) then return false, 'Impossible sur un grade égal ou supérieur au vôtre.' end
    if not ctx.caps.global and not Rules.CanViewAgent(ctx, target) then return false, 'Agent hors de votre périmètre.' end
    return true
end

function Rules.CanSetGrade(ctx, target, newLevel)
    local cap = (newLevel or 0) > (target.level or 0) and 'promote' or 'demote'
    local ok, err = Rules.CanManage(ctx, target, cap)
    if not ok then return false, err end
    if (newLevel or 0) >= (ctx.level or 0) then return false, 'Vous ne pouvez pas nommer à un grade égal ou supérieur au vôtre.' end
    return true, cap
end

-- Tier d'un grade d'elyzea_police : par nom (sans accents ni casse), sinon par rang
local function Norm(s)
    s = tostring(s or ''):lower()
    local map = { ['é'] = 'e', ['è'] = 'e', ['ê'] = 'e', ['à'] = 'a', ['â'] = 'a', ['ô'] = 'o', ['î'] = 'i', ['ï'] = 'i', ['ç'] = 'c', ['û'] = 'u', ['ù'] = 'u' }
    for a, b in pairs(map) do s = s:gsub(a, b) end
    return (s:gsub('[^%w]', ''))
end
Rules.Norm = Norm

-- grades = liste triée du plus bas au plus haut ; renvoie { [gradeId] = tierKey }
function Rules.MatchTiers(grades, tiers)
    local byName, out = {}, {}
    for _, t in ipairs(tiers) do byName[Norm(t.name)] = t.key end
    local n = #grades
    for i, g in ipairs(grades) do
        local k = byName[Norm(g.name)]
        if not k then
            -- Rang relatif : le plus bas = recrue, le plus haut = chef
            local idx = n <= 1 and #tiers or math.floor((i - 1) * (#tiers - 1) / math.max(1, n - 1) + 1.5)
            k = tiers[math.max(1, math.min(#tiers, idx))].key
        end
        out[g.id] = k
    end
    return out
end

-- XP → niveau de compétence
function Rules.XpLevel(xp, levels)
    local lvl = 0
    for i, v in ipairs(levels or {}) do if (xp or 0) >= v then lvl = i end end
    return lvl
end

-- Score d'un ordre chronologique : positions exactes, temps, erreurs → 0..100
function Rules.ChronoScore(reference, answer, seconds, maxSeconds)
    local n = #reference
    if n == 0 or #answer ~= n then return 0, n end
    local seen, good = {}, 0
    for i = 1, n do
        if seen[answer[i]] then return 0, n end
        seen[answer[i]] = true
        if answer[i] == reference[i] then good = good + 1 end
    end
    local errors = n - good
    local acc = good / n
    local t = math.max(0, math.min(1, 1 - (seconds or 0) / math.max(1, maxSeconds or 180)))
    return math.floor(acc * 85 + t * 15 * acc + 0.5), errors
end

return Rules
