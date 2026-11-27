-- =====================================================================
--  LSPD ELYZEA : vrais fichiers serveur sur une vraie base MariaDB.
--  PHASE 1 : critères de validation (§17). PHASE 2 : redémarrage (même base).
-- =====================================================================
Fails, Passes = 0, 0
local function check(cond, label)
    if cond then Passes = Passes + 1 print('  ok   ' .. label)
    else Fails = Fails + 1 print('  ÉCHEC ' .. label) end
end
print(('\n=== PHASE %d ==='):format(PHASE))

-- ---------------- Imitations FiveM ----------------
MySQL = {
    query = { await = function(s, a) return py_query(s, a) end },
    single = { await = function(s, a) return py_single(s, a) end },
    scalar = { await = function(s, a) return py_scalar(s, a) end },
    update = setmetatable({ await = function(s, a) return py_update(s, a) end }, { __call = function(_, s, a) return py_update(s, a) end }),
    insert = setmetatable({ await = function(s, a) return py_insert(s, a) end }, { __call = function(_, s, a) return py_insert(s, a) end }),
}
json = { encode = function(t) return py_json_encode(t) end, decode = function(s) return py_json_decode(s) end }
local V = {}
V.__index = V
V.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
THREADS = {}
function CreateThread(fn) THREADS[#THREADS + 1] = fn end   -- lancés après le chargement de tous les fichiers (comme en jeu)
function Wait() end
function SetTimeout(_, fn) end
Clock = 100000
function GetGameTimer() Clock = Clock + 100 return Clock end
GlobalState = {}
CB, NET, HANDLERS, CLIENT = {}, {}, {}, {}
function RegisterNetEvent(n, fn) if fn then NET[n] = fn end end
function AddEventHandler(n, fn) HANDLERS[n] = HANDLERS[n] or {} table.insert(HANDLERS[n], fn) end
function TriggerEvent(n, ...) for _, f in ipairs(HANDLERS[n] or {}) do f(...) end end
function TriggerClientEvent(n, s, ...) CLIENT[#CLIENT + 1] = { n = n, s = s, a = { ... } } end
function RegisterCommand() end
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'elyzea_police' end
function IsPlayerAceAllowed(s, ace) return tonumber(s) == 10 end
function SetEntityCoords() end
Ely = { callback = { register = function(n, fn) CB[n] = fn end } }

-- Joueurs : src → personnage
POS, CHAR = {}, {}
function GetPlayerName(s) return CHAR[tonumber(s)] and ('J' .. s) or nil end
function GetPlayers() local t = {} for s in pairs(CHAR) do t[#t + 1] = tostring(s) end return t end
function GetPlayerPed(s) return CHAR[tonumber(s)] and tonumber(s) or 0 end
function GetEntityCoords(p) return POS[p] or vector3(0, 0, 0) end
local function addPlayer(src, cid, first, last, pos)
    CHAR[src] = { cid = cid, firstname = first, lastname = last, birthdate = '01/01/1990' }
    POS[src] = pos or vector3(0, 0, 30)
    if PHASE == 1 then py_update('INSERT INTO players (citizenid, charinfo, job, metadata) VALUES (?, ?, ?, ?)', { cid, json.encode({ firstname = first, lastname = last, birthdate = '01/01/1990' }), '{}', '{}' }) end
end

-- Agents (elyzea_police imité) : 14 grades officiels
GRADES = {}
local names = { 'Recrue', 'Officier stagiaire', 'Officier I', 'Officier II', 'Officier III', 'Officier supérieur', 'Sergent', 'Sergent-chef', 'Lieutenant', 'Capitaine',
    'Commandant', 'Directeur adjoint de la police', 'Chef adjoint de la police', 'Chef de la police' }
for i, n in ipairs(names) do GRADES[#GRADES + 1] = { id = 100 + i, job = 'police', name = n, level = i } end
local function G(level) return GRADES[level] end
EMP = {}
DUTY = {}
local function emp(cid, level, mat)
    local g = G(level)
    EMP[cid] = { cid = cid, name = cid, matricule = mat, job = 'police', gradeId = g.id, grade = g.name, level = g.level, recruited = '01/01/2026', unit = 'elyzea_police' }
end
local function srcOf(cid) for s, c in pairs(CHAR) do if c.cid == cid then return s end end end
PHONE = {}
INV = {}
BAC = {}
local function invSlots(src) INV[src] = INV[src] or {} return INV[src] end

exports = setmetatable({}, { __call = function(_, n, fn) _G['EXPORT_' .. n] = fn end, __index = function(_, res)
    local R = {
        elyzea_core = {
            GetPlayer = function(_, s) local c = CHAR[tonumber(s)] return c and { PlayerData = { citizenid = c.cid, charinfo = c } } or nil end,
            GetSourceByCitizenId = function(_, cid) return srcOf(cid) end,
            Notify = function() end, ToUtf8mb4 = function() end,
        },
        elyzea_police = {
            IsReady = function() return true end,
            GetEmployee = function(_, cid) local e = EMP[cid] if not e then return nil end local c = {} for k, v in pairs(e) do c[k] = v end return c end,
            GetEmployees = function() local t = {} for _, e in pairs(EMP) do t[#t + 1] = e end return t end,
            GetGrades = function(_, job) local t = {} for _, g in ipairs(GRADES) do if g.job == job then t[#t + 1] = g end end return t end,
            IsOnDuty = function(_, s) return DUTY[tonumber(s)] == true end,
            SetEmployeeGrade = function(_, cid, gid)
                local e = EMP[cid]
                for _, g in ipairs(GRADES) do if g.id == gid then
                    local old = e.grade local ol = e.level
                    e.gradeId, e.grade, e.level = g.id, g.name, g.level
                    TriggerEvent('elyzea_police:employee', 'grade', cid, { old = old, new = g.name, oldLevel = ol, newLevel = g.level })
                    return true end end
                return false, 'grade ?'
            end,
            IssueFine = function(_, src, cid, name, offense, amount, reason)
                return py_insert('INSERT INTO police_fines (citizenid, offense, reason, amount) VALUES (?, ?, ?, ?)', { cid, offense, reason, amount })
            end,
            GetOffenses = function() return { { id = 'speed', label = 'Excès de vitesse', amount = 250 } } end,
            GetMaxFine = function() return 100000 end,
            GetAlerts = function() return { general = {}, agent = {} } end,
            GetOnDutyUnits = function() return {} end,
        },
        elyzea_jobphone = { SystemMessage = function(_, unit, cid, sender, body) PHONE[cid] = PHONE[cid] or {} table.insert(PHONE[cid], body) return true end },
        elyzea_inventory = {
            AddItem = function(_, s, name, count, meta) local t = invSlots(s) t[#t + 1] = { name = name, count = count, metadata = meta, slot = #t + 1 } return true end,
            Search = function(_, s, kind, name) local out = {} for i, it in pairs(invSlots(s)) do if it.name == name then out[#out + 1] = { name = it.name, metadata = it.metadata, slot = i } end end return out end,
            RemoveItem = function(_, s, name, count, meta, slot) local t = invSlots(s) if t[slot] and t[slot].name == name then t[slot] = nil return true end return false end,
            GetItemCount = function(_, s, name) local n = 0 for _, it in pairs(invSlots(s)) do if it.name == name then n = n + (it.count or 1) end end return n end,
            GetSlot = function(_, s, slot) return invSlots(s)[slot] end,
            RegisterUsableItem = function() end,
        },
        elyzea_ems = { GetAlcohol = function(_, cid) return BAC[cid] or 0.0 end },
        admin_menu = { HasPermission = function(_, s, p) return tonumber(s) == 10 end, GetPropsByRole = function() return { { id = 7, x = 900.0, y = 0.0, z = 30.0 } } end, AddLog = function() end },
    }
    return R[res] or setmetatable({}, { __index = function() return function() end end })
end })

-- Personnages
addPlayer(1, 'R1', 'Rita', 'Recrue')
addPlayer(2, 'S1', 'Sam', 'Stagiaire')
addPlayer(3, 'O1', 'Omar', 'Officier')
addPlayer(4, 'L1', 'Lea', 'Lieutenant')
addPlayer(5, 'L2', 'Luc', 'Lieutenant')
addPlayer(6, 'C1', 'Carla', 'Capitaine')
addPlayer(7, 'K1', 'Karl', 'Commandant')
addPlayer(8, 'H1', 'Hugo', 'Chef')
addPlayer(9, 'Z1', 'Zoe', 'Civile', vector3(2, 0, 30))
addPlayer(10, 'ST', 'Staff', 'Admin')
addPlayer(11, 'F1', 'Fanny', 'Scientifique')
emp('R1', 1, 'LSPD-001') emp('S1', 2, 'LSPD-002') emp('O1', 3, 'LSPD-003') emp('L1', 9, 'LSPD-009') emp('L2', 9, 'LSPD-010')
emp('C1', 10, 'LSPD-011') emp('K1', 11, 'LSPD-012') emp('H1', 14, 'LSPD-014') emp('F1', 4, 'LSPD-015')
if PHASE == 2 then
    -- État conservé par elyzea_police après la phase 1
    local st = py_single('SELECT v FROM lspd_settings WHERE k = ?', { 'test_state' })
    local s = st and json.decode(st.v) or {}
    for cid, lvl in pairs(s.levels or {}) do emp(cid, lvl, EMP[cid] and EMP[cid].matricule or 'LSPD-0') end
    for _, cid in ipairs(s.removed or {}) do EMP[cid] = nil end
    if s.newcomer then emp('N1', 1, 'LSPD-020') end
end

-- Pont police (server/lspd.lua remplit PoliceLspd dans la même ressource) : ici, les fonctions imitées ci-dessus
do
    local PX = exports.elyzea_police
    PoliceLspd = setmetatable({}, { __index = function(_, k) local f = PX[k] return f and function(...) return f(PX, ...) end or nil end })
end
-- ---------------- Chargement des vrais fichiers (elyzea_police/lspd/) ----------------
for _, f in ipairs({ 'config.lua', 'shared/sha256.lua', 'shared/rules.lua', 'data/gmu_seed.lua', 'server/main.lua', 'server/computers.lua', 'server/accounts.lua',
    'server/personnel.lua', 'server/dossiers.lua', 'server/citizens.lua', 'server/evidence.lua', 'server/gmu.lua', 'server/sections.lua', 'server/reports.lua',
    'server/field.lua', 'server/dispatch.lua', 'server/admin.lua', 'server/section_grades.lua', 'server/api.lua' }) do
    local chunk, err = load(py_read(f), '@' .. f)
    if not chunk then error(err) end
    chunk()
end
for _, fn in ipairs(THREADS) do local co = coroutine.create(fn) local ok, err = coroutine.resume(co) if not ok then error(err) end end
check(L.ready == true, 'démarrage du système')

local function req(src, action, data) Clock = Clock + 2000 return CB['lspd:req'](src, action, data or {}) end
local function admin(src, action, data) Clock = Clock + 2000 return CB['lspd:admin'](src, action, data or {}) end
local function field(src, op, data) Clock = Clock + 2000 return CB['lspd:field'](src, op, data or {}) end
local function codeOf(cid) local m = PHONE[cid] and PHONE[cid][#PHONE[cid]] return m and m:match('Code personnel : (%w+)') or (m and m:match('Nouveau code : (%w+)')) end
local function loginOf(cid) local r = py_single('SELECT login FROM lspd_accounts WHERE citizenid = ?', { cid }) return r and r.login end
local CODES = {}
local function connect(src, cid, pc)
    local r = req(src, 'open', { computer = pc or 'db:1' })
    if r.error then return r end
    local code = CODES[cid] or codeOf(cid)
    r = req(src, 'login', { computer = pc or 'db:1', login = loginOf(cid), code = code })
    if r.ok and r.mustChange then
        local nc = 'Code' .. cid
        req(src, 'changeCode', { old = code, new = nc })
        CODES[cid] = nc
    end
    return r
end

if PHASE == 1 then
    -- 1. Identifiants envoyés automatiquement sur le téléphone de service
    check(PHONE.R1 and PHONE.R1[1] and PHONE.R1[1]:find('Identifiant : LSPD%-') ~= nil and codeOf('R1') ~= nil, 'compte créé et identifiants reçus sur le téléphone (agents existants)')
    emp('N1', 1, 'LSPD-020')
    addPlayer(12, 'N1', 'Nina', 'Nouvelle')
    TriggerEvent('elyzea_police:employee', 'hired', 'N1', {})
    check(PHONE.N1 and codeOf('N1') and loginOf('N1') == 'LSPD-0020', 'recrutement : compte LSPD-0020 et code envoyés automatiquement')
    check(py_scalar('SELECT COUNT(*) FROM lspd_accounts') == 10, 'un compte par agent')
    check(py_single('SELECT hash FROM lspd_accounts WHERE citizenid = ?', { 'R1' }).hash ~= codeOf('R1'), 'code non stocké en clair')

    -- Administration : ordinateurs et affectations
    local r = admin(9, 'overview')
    check(r.error ~= nil, 'menu admin refusé à un non-staff')
    POS[10] = vector3(0, 0, 30)
    r = admin(10, 'computerSave', { name = 'Accueil', here = true, radius = 2.0 })
    check(r.ok and r.id == 'db:1', 'ordinateur placé depuis l\'admin menu')
    POS[10] = vector3(500, 0, 30)
    r = admin(10, 'computerSave', { name = 'Bureau CID', here = true, sections = { 'CID' } })
    check(r.ok and r.id == 'db:2', 'ordinateur réservé au CID')
    check(#GlobalState.lspdComputers == 3, 'ordinateurs publiés (2 + 1 posé avec l\'éditeur)')
    for cid, sec in pairs({ R1 = 'PD', S1 = 'PD', O1 = 'PD', L1 = 'CID', L2 = 'GMU', C1 = 'PD', K1 = 'IAD', F1 = 'FSU', N1 = 'PD' }) do admin(10, 'assign', { cid = cid, section = sec }) end
    check(L.Agent('L1').section == 'CID', 'affectations enregistrées')

    -- 2. Connexion depuis n'importe quel ordinateur, droits identiques
    r = req(1, 'open', { computer = 'db:1' })
    check(r.screen == 'login', 'écran d\'identification')
    r = req(1, 'login', { computer = 'db:1', login = loginOf('R1'), code = '000000' })
    check(r.error and r.error:find('incorrect'), 'mauvais code refusé')
    r = req(1, 'login', { computer = 'db:1', login = loginOf('O1'), code = codeOf('O1') })
    check(r.error ~= nil, 'impossible d\'ouvrir le compte d\'un autre agent')
    check(py_scalar('SELECT failed FROM lspd_accounts WHERE citizenid = ?', { 'O1' }) == 1, 'tentative comptée sur le compte visé')
    r = connect(1, 'R1')
    check(r.ok and r.mustChange, 'connexion recrue + changement de code obligatoire')
    check(req(1, 'home').me ~= nil, 'session ouverte')
    r = connect(4, 'L1', 'db:1')
    local lv1 = req(4, 'home').me.sections
    req(4, 'logout')
    POS[4] = vector3(500, 0, 30)
    r = connect(4, 'L1', 'db:2')
    local lv2 = req(4, 'home').me.sections
    check(r.ok and lv1.CID == lv2.CID and lv1.GMU == lv2.GMU, 'mêmes droits depuis deux ordinateurs')
    POS[1] = vector3(500, 0, 30)
    check(req(1, 'open', { computer = 'db:2' }).error ~= nil, 'ordinateur CID refusé à une recrue PD')
    POS[1] = vector3(60, 0, 30)
    check((req(1, 'home').error or ''):find('loin') ~= nil, 'trop loin de l\'ordinateur : requête refusée')
    POS[1] = vector3(0, 0, 30)
    POS[4] = vector3(0, 0, 30)
    req(4, 'logout') connect(4, 'L1', 'db:1')
    for _, p in ipairs({ { 2, 'S1' }, { 3, 'O1' }, { 5, 'L2' }, { 6, 'C1' }, { 7, 'K1' }, { 8, 'H1' }, { 11, 'F1' } }) do connect(p[1], p[2]) end
    check(req(8, 'home').me ~= nil, 'toutes les sessions ouvertes')

    -- Blocage après plusieurs tentatives
    POS[12] = vector3(0, 0, 30)
    req(12, 'open', { computer = 'db:1' })
    for _ = 1, 5 do r = req(12, 'login', { computer = 'db:1', login = 'LSPD-0020', code = 'faux' }) end
    check(r.error and r.error:find('bloqué'), 'compte bloqué après 5 tentatives')
    r = req(12, 'login', { computer = 'db:1', login = 'LSPD-0020', code = codeOf('N1') })
    check(r.error and r.error:find('bloqué'), 'bon code refusé pendant le blocage')
    check(py_scalar('SELECT COUNT(*) FROM lspd_logins WHERE success = 0') >= 7, 'tentatives refusées journalisées')

    -- 3 à 5. Recrue, stagiaire, Officier I
    r = req(3, 'dossierCreate', { section = 'PD', title = 'Accident Vinewood', category = 'Intervention' })
    check(r.ok, 'Officier I : crée un dossier dans sa section')
    local pd = r.id
    check(req(3, 'dossierCreate', { section = 'CID', title = 'Hors périmètre' }).error ~= nil, 'Officier I : pas de dossier hors de sa section')
    check(req(3, 'dossierCreate', { section = 'PD', title = 'TS', classification = 'top_secret' }).error ~= nil, 'Officier I : pas de Top Secret')
    check(req(1, 'dossierCreate', { section = 'PD', title = 'Essai recrue' }).error ~= nil, 'Recrue : ne crée pas de dossier')
    local d1 = req(1, 'dossier', { id = pd })
    check(d1.dossier and d1.dossier.level == 1, 'Recrue : consulte les dossiers de sa section')
    check(req(1, 'entryAdd', { id = pd, kind = 'note', body = 'Je complète' }).error ~= nil, 'Recrue : ne complète pas')
    check(req(2, 'entryAdd', { id = pd, kind = 'note', body = 'Témoin entendu sur place.' }).ok, 'Stagiaire : complète un dossier existant')
    check(req(2, 'dossierCreate', { section = 'PD', title = 'Essai stagiaire' }).error ~= nil, 'Stagiaire : ne crée pas de dossier')
    check(req(4, 'dossier', { id = pd }).error ~= nil, 'Section CID : pas d\'accès au dossier PD')

    -- 6. Top Secret
    r = req(4, 'dossierCreate', { section = 'CID', title = 'Opération Corbeau', classification = 'top_secret', summary = 'Taupe au sein du LSPD' })
    check(r.ok, 'Lieutenant : crée un dossier Top Secret')
    local ts = r.id
    local function listed(src, id) for _, x in ipairs(req(src, 'dossiers', {}).list or {}) do if x.id == id then return true end end return false end
    check(not listed(5, ts) and req(5, 'dossier', { id = ts }).error == 'Dossier introuvable.', 'autre Lieutenant : ni listé ni consultable')
    check(not listed(6, ts), 'Capitaine : pas d\'accès automatique')
    check(listed(7, ts) and req(7, 'dossier', { id = ts }).dossier ~= nil, 'Commandant : consulte tous les Top Secret')
    check(req(8, 'dossier', { id = ts }).dossier.level == 4, 'Chef de la police : accès global')
    check(req(4, 'dossierShare', { id = ts, cid = 'L2', level = 1 }).ok, 'partage individuel CID → GMU')
    check(listed(5, ts) and req(5, 'dossier', { id = ts }).dossier.level == 1, 'Lieutenant GMU : consulte le dossier partagé')
    check(req(5, 'entryAdd', { id = ts, kind = 'note', body = 'ajout' }).error ~= nil, 'partage en consultation : pas d\'ajout')
    check(req(4, 'dossierShare', { id = ts, cid = 'C1', level = 2 }).ok and req(6, 'entryAdd', { id = ts, kind = 'note', body = 'Recoupement PD' }).ok, 'partage avec ajout : le Capitaine complète')
    check(not listed(5, pd), 'le partage ne donne accès à aucun autre dossier')
    check((PHONE.L2[#PHONE.L2] or ''):find('Dossier partagé') ~= nil, 'notification de partage sur le téléphone')
    check(py_scalar('SELECT COUNT(*) FROM lspd_audit WHERE ttype = ? AND tid = ? AND action = ? AND `sensitive` = 1', { 'dossier', tostring(ts), 'Consultation' }) >= 3, 'consultations Top Secret journalisées')
    check(req(3, 'dossierClassify', { id = pd, classification = 'top_secret' }).error ~= nil, 'Officier I : ne classe pas Top Secret')
    r = req(3, 'dossierCreate', { section = 'PD', title = 'Indic', classification = 'secret' })
    check(r.ok and not listed(1, r.id) and not listed(6, r.id) and listed(7, r.id), 'Secret : réservé aux autorisés (Commandant oui, section non)')

    -- Chronologie
    for i, at in ipairs({ '2026-01-03 10:00', '2026-01-01 08:00', '2026-01-02 09:00' }) do req(3, 'entryAdd', { id = pd, kind = 'evenement', title = 'E' .. i, body = 'Événement ' .. i, eventAt = at }) end
    r = req(3, 'chronoStart', { id = pd })
    check(r.cards and #r.cards == 3, 'mini-jeu chronologique : événements mélangés')
    local okOrder = {}
    for _, e in ipairs(py_query('SELECT id FROM lspd_dossier_entries WHERE dossier_id = ? AND kind = ? ORDER BY event_at', { pd, 'evenement' })) do okOrder[#okOrder + 1] = e.id end
    r = req(3, 'chronoSubmit', { order = okOrder })
    check(r.score and r.score >= 85 and r.errors == 0, 'chronologie exacte : score ' .. tostring(r.score))

    -- 7. Promotions / rétrogradations
    check(req(3, 'setGrade', { cid = 'R1', gradeId = G(2).id, reason = 'Test', confirm = true }).error ~= nil, 'Officier I : ne promeut pas')
    check(req(6, 'setGrade', { cid = 'R1', gradeId = G(2).id, reason = 'Formation validée' }).error ~= nil, 'promotion sans confirmation refusée')
    check(req(6, 'setGrade', { cid = 'R1', gradeId = G(10).id, reason = 'x', confirm = true }).error ~= nil, 'pas de nomination à un grade égal au sien')
    check(req(6, 'setGrade', { cid = 'K1', gradeId = G(9).id, reason = 'x', confirm = true }).error ~= nil, 'pas d\'action sur un supérieur')
    check(req(6, 'issueBadges', { cid = 'R1' }).ok and #INV[1] == 2, 'carte professionnelle et insigne générés depuis la fiche')
    local oldSerial = INV[1][1].metadata.serial
    check(EXPORT_IsBadgeValid(oldSerial) == true, 'insigne valide')
    r = req(6, 'setGrade', { cid = 'R1', gradeId = G(2).id, reason = 'Formation initiale validée', comment = 'RAS', confirm = true })
    check(r.ok and EMP.R1.level == 2, 'Capitaine : promotion d\'une recrue')
    local car = py_single('SELECT * FROM lspd_career WHERE citizenid = ? AND kind = ? ORDER BY id DESC', { 'R1', 'promotion' })
    check(car and car.old_value == 'Recrue' and car.new_value == 'Officier stagiaire' and car.reason == 'Formation initiale validée' and car.actor_cid == 'C1', 'promotion historisée (ancien, nouveau, auteur, motif)')
    check(EXPORT_IsBadgeValid(oldSerial) == false, 'ancien insigne invalidé après changement de grade')
    local newOk = false
    for _, it in pairs(INV[1]) do if it.metadata.serial ~= oldSerial and EXPORT_IsBadgeValid(it.metadata.serial) and it.metadata.grade == 'Officier stagiaire' then newOk = true end end
    check(newOk and #INV[1] == 2, 'nouveaux objets remis automatiquement, anciens retirés')
    check((PHONE.R1[#PHONE.R1] or ''):find('grade') ~= nil, 'notification de modification du personnel')
    r = req(6, 'setGrade', { cid = 'S1', gradeId = G(1).id, reason = 'Faute', confirm = true })
    check(r.ok and py_single('SELECT kind FROM lspd_career WHERE citizenid = ? ORDER BY id DESC', { 'S1' }).kind == 'retrogradation', 'rétrogradation historisée')

    -- 8. GMU : base réservée, dossiers d'origine importés, partage contrôlé
    check(py_scalar('SELECT COUNT(*) FROM lspd_orgs') == 8, 'les 8 dossiers d\'organisations sont importés')
    local mil = py_single('SELECT * FROM lspd_orgs WHERE name = ?', { 'Milicia' })
    check(mil and mil.ref == 'LSPD-2026-CASE-01' and mil.history:find('En 1940, un cultivateur de feuilles de Cayo') ~= nil, 'texte d\'origine conservé')
    check(req(3, 'orgs').error ~= nil, 'PD : base GMU inaccessible')
    check(#(req(5, 'orgs').list or {}) == 8, 'GMU : base consultable')
    check(#(req(5, 'territories').list or {}) >= 7, 'carte : territoires importés')
    r = req(5, 'territorySave', { name = 'Grove', kind = 'zone', org = mil.id, contestedBy = mil.id + 1, points = { { x = 0, y = 0 }, { x = 100, y = 0 }, { x = 100, y = 100 } } })
    check(r.ok and py_scalar('SELECT contested FROM lspd_territories WHERE id = ?', { r.id }) == 1, 'zone contestée tracée')
    check(req(3, 'territorySave', { name = 'X', points = { { x = 0, y = 0 }, { x = 1, y = 0 }, { x = 1, y = 1 } } }).error ~= nil, 'carte non modifiable hors GMU')
    check(req(7, 'grantAdd', { cid = 'O1', scope = 'org', target = tostring(mil.id), level = 1, reason = 'Enquête commune' }).ok, 'Commandant : autorisation sur une organisation')
    check(#(req(3, 'orgs').list or {}) == 1 and req(3, 'org', { id = mil.id }).org ~= nil, 'PD : consulte l\'organisation partagée seulement')
    check(py_scalar('SELECT COUNT(*) FROM lspd_audit WHERE action = ? AND actor_cid = ?', { 'Consultation GMU (partage)', 'O1' }) == 1, 'consultation partagée journalisée')
    check(req(3, 'orgMember', { org = mil.id, name = 'Alias' }).error ~= nil, 'partage en consultation : pas de modification')

    -- 9. Personnel : périmètre et IAD
    check(req(3, 'agent', { cid = 'L1' }).error ~= nil, 'Officier : pas de fiche d\'un autre agent')
    check(req(7, 'agent', { cid = 'R1' }).agent ~= nil, 'IAD : consulte les profils administratifs')
    check(req(6, 'agent', { cid = 'R1' }).agent.discipline == nil, 'Capitaine PD : pas de dossier disciplinaire')
    check(req(7, 'disciplineAdd', { cid = 'R1', kind = 'Avertissement', reason = 'Retard répété au briefing' }).ok, 'IAD : mesure disciplinaire')
    r = req(7, 'dossierCreate', { section = 'IAD', title = 'Enquête interne', sensitive = true })
    check(r.ok and not listed(1, r.id), 'dossier interne sensible protégé')

    -- 10. Terrain : PV, alcoolémie
    DUTY[3] = true
    INV[3] = { { name = 'carnet_pv', count = 1, slot = 1 }, { name = 'crayon', count = 1, slot = 2 }, { name = 'ethylotest', count = 1, slot = 3 } }
    POS[9] = vector3(2, 0, 30)
    r = field(3, 'pvOpen')
    check(r.near and #r.near >= 1, 'carnet : personnes à proximité')
    r = field(3, 'pv', { target = 9, offense = 'Excès de vitesse', amount = 250, place = 'Vinewood' })
    check(r.ok and py_scalar('SELECT COUNT(*) FROM police_fines WHERE citizenid = ?', { 'Z1' }) == 1, 'PV enregistré dans le dossier du citoyen (amende due)')
    check(field(2, 'pv', { target = 9, offense = 'x', amount = 1 }).error ~= nil, 'PV : carnet, crayon et service obligatoires')
    BAC.Z1 = 1.2
    r = field(3, 'alcoStart', { target = 9 })
    Clock = Clock + 5000
    r = field(3, 'alcoEnd', { held = r.holdMs })
    check(r.ok and r.verdict == 'delit' and r.breath > 0.5, 'alcoolémie calculée côté serveur : ' .. tostring(r.breath) .. ' mg/L')
    r = req(3, 'citizen', { cid = 'Z1' })
    check(r.citizen and #r.citizen.pv == 1 and #r.citizen.alcotests == 1 and r.citizen.file == nil and #r.citizen.records == 0, 'fiche citoyen : PV et alcootest, ni fiche ni casier automatiques')
    check(req(1, 'citizenFile', { cid = 'Z1', notes = 'x' }).error ~= nil, 'Recrue : pas de fiche citoyenne')

    -- 11. Preuves : chaîne de conservation, analyse
    r = req(3, 'evidenceCreate', { type = 'Stupéfiant', description = 'Sachet de poudre', dossier = pd, substance = 'cocaine' })
    check(r.ok, 'preuve enregistrée')
    local ev = r.id
    check(req(3, 'evidenceStep', { id = ev, step = 'scelle', seal = 'SC-TEST-1' }).ok, 'mise sous scellé')
    check(req(3, 'evidenceStep', { id = ev, step = 'transfert', custodian = 'F1' }).ok, 'transfert à la police scientifique')
    check(req(3, 'evidenceStep', { id = ev, step = 'collecte' }).error ~= nil, 'pas de retour en arrière dans la chaîne')
    check(req(3, 'evidenceStep', { id = ev, step = 'analyse', kind = 'substance' }).ok, 'analyse demandée')
    local an = py_single('SELECT id FROM lspd_analyses WHERE evidence_id = ?', { ev }).id
    check(req(3, 'analysisStart', { id = an }).error ~= nil, 'analyse réservée au laboratoire')
    r = req(11, 'analysisStart', { id = an })
    check(r.game == 'reagent' and r.substances ~= nil, 'FSU : mini-jeu des réactifs')
    req(11, 'analysisReagent', { reagent = 'Scott' })
    r = req(11, 'analysisSubmit', { answer = 'cocaine', limits = 'Échantillon unique' })
    check(r.ok and r.score >= 70, 'substance identifiée, fiabilité ' .. tostring(r.score) .. ' %')
    local a = py_single('SELECT * FROM lspd_analyses WHERE id = ?', { an })
    check(a.analyst_cid == 'F1' and a.result and a.limits == 'Échantillon unique' and a.reliability == r.score and a.dossier_id == pd, 'résultat : analyste, date, preuve, limites, fiabilité, dossier')
    check(py_scalar('SELECT COUNT(*) FROM lspd_evidence_log WHERE evidence_id = ?', { ev }) >= 6, 'chaque étape est tracée')

    -- Inactivité, départ du LSPD
    L.sessions[2].last = os.time() - 3600
    check(req(2, 'home').session == false, 'déconnexion automatique après inactivité')
    EMP.R1 = nil
    TriggerEvent('elyzea_police:employee', 'removed', 'R1', {})
    check(py_scalar('SELECT status FROM lspd_accounts WHERE citizenid = ?', { 'R1' }) == 'disabled', 'départ : compte désactivé')
    check(next(INV[1]) == nil, 'départ : objets professionnels retirés')
    check(req(1, 'home').error ~= nil, 'départ : session fermée')
    check(py_scalar('SELECT COUNT(*) FROM lspd_badges WHERE citizenid = ? AND status = ?', { 'R1', 'valide' }) == 0, 'départ : badges révoqués')

    -- Grades de section (attribuables, plusieurs sections par agent)
    local function gid(sec, name) local r = py_single('SELECT id FROM lspd_section_grades WHERE section = ? AND name = ?', { sec, name }) return r and r.id end
    check(py_scalar('SELECT COUNT(*) FROM lspd_section_grades WHERE section = ?', { 'CID' }) == 4 and gid('CID', 'Chef du CID') ~= nil, 'grades de section créés au démarrage (CID : 4 grades)')
    check(Rules.SectionLevel(L.Ctx('N1'), 'CID') == 0, 'recrue de la PD : pas d\'accès au CID')
    check(admin(9, 'secAssign', { cid = 'N1', section = 'CID', gradeId = gid('CID', 'Inspecteur') }).error ~= nil, 'non-staff : attribution refusée (admin)')
    check(admin(10, 'secAssign', { cid = 'N1', section = 'CID', gradeId = gid('CID', 'Inspecteur') }).ok, 'staff : Nina reçoit « Inspecteur » au CID')
    check(Rules.SectionLevel(L.Ctx('N1'), 'CID') == 3 and L.PublicCtx(L.Ctx('N1')).sections.CID == 3, 'grade de section : le CID apparaît sur son ordinateur (création)')
    check(Rules.SectionLevel(L.Ctx('N1'), 'PD') >= 1, 'et elle garde sa section principale (PD)')
    check(py_scalar('SELECT COUNT(*) FROM lspd_notifications WHERE citizenid = ? AND kind = ?', { 'N1', 'section' }) >= 1, 'agent prévenu (notification de l\'ordinateur)')
    admin(10, 'secAssign', { cid = 'O1', section = 'CID', gradeId = gid('CID', 'Chef du CID') })
    local o1 = L.Ctx('O1')
    check(Rules.IsHead(o1, 'CID'), 'Omar « Chef du CID » : responsable de la section')
    local secA = L.A.secAssign.fn
    check(secA(nil, { cid = 'S1', section = 'CID', gradeId = gid('CID', 'Inspecteur stagiaire') }, o1).ok, 'le responsable attribue un grade inférieur au sien')
    check(secA(nil, { cid = 'S1', section = 'CID', gradeId = gid('CID', 'Chef du CID') }, o1).error ~= nil, 'grade égal au sien : refusé')
    check(secA(nil, { cid = 'O1', section = 'CID' }, o1).error ~= nil, 'sur lui-même : refusé')
    check(secA(nil, { cid = 'N1', section = 'CID' }, L.Ctx('S1')).error ~= nil, 'simple membre : ne peut pas attribuer')
    check(secA(nil, { cid = 'N1', section = 'GMU', gradeId = gid('GMU', 'Analyste') }, o1).error ~= nil, 'responsable du CID : rien dans une autre section')
    check(secA(nil, { cid = 'N1', section = 'CID' }, o1).ok and Rules.SectionLevel(L.Ctx('N1'), 'CID') == 0, 'retrait du grade : le CID disparaît de son ordinateur')
    check(admin(10, 'secGradeSave', { section = 'SWAT', name = 'Tireur d\'élite', rank = 4, access = 3 }).ok and gid('SWAT', 'Tireur d\'élite') ~= nil, 'staff : nouveau grade de section')
    check(admin(10, 'secGradeDelete', { id = gid('CID', 'Chef du CID') }).error ~= nil, 'grade porté par un agent : suppression refusée')

    -- Le Commissaire (plus haut grade) gère les sections sur l'ordinateur et choisit qui peut en attribuer
    local function A(name, d, cid) return L.A[name].fn(nil, d or {}, L.Ctx(cid)) end
    check(L.IsTopGrade(L.Ctx('H1')) and not L.IsTopGrade(L.Ctx('K1')), 'plus haut grade de police reconnu (Chef de la police)')
    check(L.PublicCtx(L.Ctx('H1')).secManage and L.PublicCtx(L.Ctx('H1')).secTop, 'ordinateur du Commissaire : application « Gestion des sections »')
    check(A('secAdmin', {}, 'C1').error ~= nil and not L.PublicCtx(L.Ctx('C1')).secManage, 'Capitaine non autorisé : pas de gestion des sections')
    local sa = A('secAdmin', {}, 'H1')
    check(sa.top and #sa.agents >= 8 and sa.rights and #sa.rights == 14, 'Commissaire : agents, sections, droits des 14 grades')
    local r = A('secAssignMany', { cid = 'O1', grades = { CID = 0, GMU = gid('GMU', 'Analyste'), SWAT = gid('SWAT', 'Opérateur') } }, 'H1')
    check(r.ok and Rules.SectionLevel(L.Ctx('O1'), 'GMU') >= 1 and Rules.SectionLevel(L.Ctx('O1'), 'SWAT') >= 1, 'Commissaire : plusieurs sections d\'un coup (GMU, SWAT)')
    check(not Rules.IsHead(L.Ctx('O1'), 'CID'), 'et retire une section dans le même enregistrement (CID)')
    check(A('secAssignMany', { cid = 'H1', grades = { PD = gid('PD', 'Patrouilleur') } }, 'H1').error ~= nil, 'jamais sur soi-même')
    local capId = G(10).id
    check(A('secRight', { gradeId = capId, on = true }, 'C1').error ~= nil, 'seul le Commissaire choisit les grades autorisés')
    check(A('secRight', { gradeId = G(14).id, on = false }, 'H1').error ~= nil, 'le plus haut grade garde toujours ce droit')
    check(A('secRight', { gradeId = capId, on = true }, 'H1').ok and L.Ctx('C1').caps.sections_assign, 'Commissaire : autorise le grade Capitaine')
    check(L.PublicCtx(L.Ctx('C1')).secManage and not L.PublicCtx(L.Ctx('C1')).secTop, 'Capitaine : gestion des sections (sans les droits)')
    check(A('secAssignMany', { cid = 'S1', grades = { NU = gid('NU', 'Enquêteur stupéfiants') } }, 'C1').ok and Rules.SectionLevel(L.Ctx('S1'), 'NU') == 3, 'Capitaine autorisé : attribue une section à un grade inférieur')
    check(A('secAssignMany', { cid = 'K1', grades = { NU = gid('NU', 'Enquêteur stupéfiants') } }, 'C1').error ~= nil, 'mais pas à un grade de police supérieur (Commandant)')
    check(A('secAdmin', {}, 'C1').rights == nil, 'Capitaine : ne voit pas l\'onglet des droits')
    check(A('secRight', { gradeId = capId, on = false }, 'H1').ok and not L.Ctx('C1').caps.sections_assign, 'Commissaire : retire le droit')

    -- Sauvegarde / restauration de configuration
    check(admin(10, 'snapshot', { label = 'Test' }).ok, 'sauvegarde de configuration')
    admin(10, 'setting', { key = 'alcohol', value = { legal = 0.2, offence = 0.4 } })
    local snap = py_single('SELECT id FROM lspd_snapshots WHERE label = ?', { 'Test' }).id
    check(admin(10, 'restore', { id = snap, confirm = true }).ok and L.Setting('alcohol').legal == 0.5, 'configuration restaurée')

    -- État pour la phase 2
    L.SetSetting('test_state', { levels = { S1 = 1 }, removed = { 'R1' }, newcomer = true, ts = ts, pd = pd }, 'test')
else
    local s = L.Setting('test_state')
    check(GlobalState.lspdComputers and #GlobalState.lspdComputers == 3, 'ordinateurs conservés après redémarrage')
    check(L.Agent('L1').section == 'CID' and L.Agent('L2').section == 'GMU', 'affectations conservées')
    check(Rules.SectionLevel(L.Ctx('O1'), 'GMU') >= 1 and Rules.SectionLevel(L.Ctx('O1'), 'SWAT') >= 1 and Rules.SectionLevel(L.Ctx('S1'), 'NU') == 3, 'grades de section conservés après redémarrage (plusieurs sections)')
    check(not L.Ctx('C1').caps.sections_assign and L.IsTopGrade(L.Ctx('H1')), 'droits « attribuer des sections » conservés')
    CODES.L1, CODES.L2, CODES.K1 = 'CodeL1', 'CodeL2', 'CodeK1'
    check(connect(4, 'L1').ok, 'connexion avec le code choisi avant le redémarrage')
    connect(5, 'L2')
    connect(7, 'K1')
    local function listed(src, id) for _, x in ipairs(req(src, 'dossiers', {}).list or {}) do if x.id == id then return true end end return false end
    check(listed(5, s.ts) and listed(4, s.ts) and listed(7, s.ts), 'Top Secret et partages conservés')
    check(py_scalar('SELECT COUNT(*) FROM lspd_career') >= 3, 'historique de carrière conservé')
    check(py_scalar('SELECT COUNT(*) FROM lspd_orgs') == 8, 'pas de double import GMU')
    check(py_scalar('SELECT status FROM lspd_accounts WHERE citizenid = ?', { 'R1' }) == 'disabled', 'ancien agent toujours désactivé')
    check(req(4, 'dossier', { id = s.pd }).error ~= nil, 'cloisonnement des sections conservé')
end
print(('\nPHASE %d : %d vérification(s), %d échec(s)'):format(PHASE, Passes, Fails))
