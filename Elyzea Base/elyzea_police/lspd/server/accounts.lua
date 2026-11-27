-- =====================================================================
--  LSPD ELYZEA - comptes informatiques et sessions (§2.2, §3)
--  · Compte créé automatiquement à l'entrée au LSPD, identifiants envoyés
--    sur le téléphone de service (elyzea_jobphone).
--  · Code personnel : seule une empreinte SHA-256 salée est enregistrée.
--  · Un personnage ne peut ouvrir QUE son propre compte.
-- =====================================================================
local function RandDigits(n) local t = {} for i = 1, n do t[i] = tostring(math.random(0, 9)) end return table.concat(t) end
local function RandHex(n) local t = {} for i = 1, n do t[i] = ('%x'):format(math.random(0, 15)) end return table.concat(t) end
local function Hash(salt, code) return Sha256(salt .. ':' .. tostring(code)) end
local function NowStr() return os.date('%Y-%m-%d %H:%M:%S') end

function L.Account(cid) return MySQL.single.await('SELECT * FROM `lspd_accounts` WHERE `citizenid` = ?', { cid }) end
local function ByLogin(login) return MySQL.single.await('SELECT * FROM `lspd_accounts` WHERE `login` = ?', { login }) end

local function LogLogin(cid, login, name, computer, ok, reason)
    MySQL.insert.await('INSERT INTO `lspd_logins` (`citizenid`, `login`, `name`, `computer`, `success`, `reason`) VALUES (?, ?, ?, ?, ?, ?)',
        { cid, login, name, computer, ok and 1 or 0, reason })
end

-- Identifiant : préfixe + numéro du matricule sur 4 chiffres (suivant libre si déjà pris)
local function NewLogin(e)
    local n = tonumber(tostring(e and e.matricule or ''):match('(%d+)%s*$')) or 1
    local fmt = LspdConfig.Login.prefix .. '%0' .. LspdConfig.Login.digits .. 'd'
    for i = 0, 9999 do
        local cand = fmt:format(n + i)
        if not ByLogin(cand) then return cand end
    end
    return LspdConfig.Login.prefix .. RandHex(6):upper()
end

local function ValidCode(code)
    code = tostring(code or '')
    local mn, mx = L.Sec('codeMin') or 4, L.Sec('codeMax') or 12
    if #code < mn or #code > mx then return false, ('Le code doit faire entre %d et %d caractères.'):format(mn, mx) end
    if not code:match('^[%w]+$') then return false, 'Lettres et chiffres uniquement.' end
    return true
end

-- Nouveau code temporaire (création ou réinitialisation) : renvoie le code en clair UNE fois
local function SetTempCode(cid)
    local code = RandDigits(L.Sec('codeLength') or 6)
    local salt = RandHex(16)
    MySQL.update.await('UPDATE `lspd_accounts` SET `hash` = ?, `salt` = ?, `must_change` = 1, `failed` = 0, `locked_until` = 0 WHERE `citizenid` = ?',
        { Hash(salt, code), salt, cid })
    return code
end

function L.CreateAccount(cid, e, by)
    local acc = L.Account(cid)
    if acc then return acc.login, nil end
    local login = NewLogin(e)
    local salt = RandHex(16)
    MySQL.insert.await('INSERT INTO `lspd_accounts` (`citizenid`, `login`, `hash`, `salt`) VALUES (?, ?, ?, ?)', { cid, login, Hash(salt, 'x'), salt })
    local code = SetTempCode(cid)
    L.Audit(by or 'Système', 'Compte informatique créé', 'agent', cid, ('%s (%s)'):format(login, e and e.name or cid))
    L.NotifyAgent(cid, 'compte', L.Setting('messages').welcome:format(login, code))
    return login, code
end

-- Statut du compte : active | suspended (suspendu par un supérieur) | disabled (départ du LSPD)
function L.SetAccountStatus(cid, status, by, reason)
    MySQL.update.await('UPDATE `lspd_accounts` SET `status` = ? WHERE `citizenid` = ?', { status, cid })
    if status ~= 'active' then
        for src, s in pairs(L.sessions) do if s.cid == cid then L.EndSession(src, 'Compte ' .. status) end end
    end
    L.Audit(by or 'Système', 'Compte : ' .. status, 'agent', cid, reason, true)
end

function L.ResetCode(cid, byName)
    local acc = L.Account(cid)
    if not acc then return nil end
    local code = SetTempCode(cid)
    for src, s in pairs(L.sessions) do if s.cid == cid then L.EndSession(src, 'Code réinitialisé') end end
    L.NotifyAgent(cid, 'compte', L.Setting('messages').reset:format(byName or 'l\'administration', acc.login, code))
    return code
end

-- Comptes de tous les agents (démarrage, recrutement, départs)
function L.SyncAccounts()
    local members = {}
    for _, e in ipairs(L.Employees()) do
        members[e.cid] = true
        local acc = L.Account(e.cid)
        if not acc then L.CreateAccount(e.cid, e)
        elseif acc.status == 'disabled' then
            -- Retour au LSPD : compte réactivé avec un nouveau code
            MySQL.update.await('UPDATE `lspd_accounts` SET `status` = \'active\' WHERE `citizenid` = ?', { e.cid })
            L.ResetCode(e.cid, 'l\'administration (réintégration)')
        end
        local a = L.Agent(e.cid)
        if a.left then a.left = false L.SaveAgent(e.cid) end
    end
    for _, r in ipairs(MySQL.query.await('SELECT `citizenid` FROM `lspd_accounts` WHERE `status` <> \'disabled\'') or {}) do
        if not members[r.citizenid] then L.Departure(r.citizenid, 'Ne fait plus partie du LSPD') end
    end
end

-- Départ du LSPD : compte désactivé, sessions fermées, badges révoqués
function L.Departure(cid, reason)
    L.SetAccountStatus(cid, 'disabled', 'Système', reason)
    if L.RevokeBadges then L.RevokeBadges(cid, 'Départ du LSPD') end
    local a = L.agents[cid]
    if a then a.left = true L.SaveAgent(cid) end
    MySQL.insert.await('INSERT INTO `lspd_career` (`citizenid`, `kind`, `reason`, `actor_name`) VALUES (?, ?, ?, ?)', { cid, 'depart', reason, 'Système' })
end

-- ---------------------------------------------------------------------
-- Sessions
-- ---------------------------------------------------------------------
function L.EndSession(src, reason)
    local s = L.sessions[src]
    if not s then return end
    L.sessions[src] = nil
    if GetPlayerName(src) then TriggerClientEvent('elyzea_lspd:client:ended', src, reason) end
end

function L.CheckSession(src, allowLocked)
    local s = L.sessions[src]
    if not s then return nil, 'Session fermée. Identifiez-vous sur un ordinateur du LSPD.' end
    if s.cid ~= L.Cid(src) then L.EndSession(src, 'Personnage changé') return nil, 'Session fermée.' end
    local now = os.time()
    if now - s.last > (L.Sec('idleLogoutMinutes') or 20) * 60 then
        L.EndSession(src, 'Déconnexion automatique (inactivité)')
        return nil, 'Déconnexion automatique après inactivité.'
    end
    if now - s.last > (L.Sec('idleLockMinutes') or 5) * 60 then s.locked = true end
    if s.locked and not allowLocked then return nil, 'Session verrouillée : saisissez votre code.', true end
    local acc = L.Account(s.cid)
    if not acc or acc.status ~= 'active' then L.EndSession(src, 'Compte inactif') return nil, 'Compte désactivé ou suspendu.' end
    local ctx = L.Ctx(s.cid)
    if not ctx then return nil, 'Accès réservé au personnel du LSPD.' end
    local ok, err = L.ComputerAccess(src, s.computer, ctx)
    if not ok then return nil, err end
    if not s.locked then s.last = now end
    return s
end

-- Ouverture d'un ordinateur : écran d'identification, ou déverrouillage d'une session déjà ouverte
L.A.open = { open = true, fn = function(src, d)
    local cid = L.Cid(src)
    local ctx = cid and L.Ctx(cid)
    if not ctx then return { error = 'Accès réservé au personnel du LSPD.' } end
    local ok, c = L.ComputerAccess(src, d.computer, ctx)
    if not ok then return { error = c } end
    local s = L.sessions[src]
    if s and s.cid == cid then
        s.computer, s.locked = c.id, true
        return { screen = 'locked', computer = c.name, login = s.login, name = ctx.name }
    end
    return { screen = 'login', computer = c.name, name = ctx.name }
end }

L.A.login = { open = true, fn = function(src, d)
    local cid = L.Cid(src)
    local ctx = cid and L.Ctx(cid)
    if not ctx then return { error = 'Accès réservé au personnel du LSPD.' } end
    local ok, c = L.ComputerAccess(src, d.computer, ctx)
    if not ok then return { error = c } end
    local login = L.Clean(d.login, 20):upper()
    local code = tostring(d.code or ''):sub(1, 32)
    local acc = login ~= '' and ByLogin(login) or nil
    local now = os.time()
    if not acc then
        LogLogin(cid, login, ctx.name, c.name, false, 'Identifiant inconnu')
        return { error = 'Identifiant ou code incorrect.' }
    end
    if acc.citizenid ~= cid then
        -- Tentative sur le compte d'un autre agent : comptée sur ce compte, journal sensible
        MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = `failed` + 1 WHERE `citizenid` = ?', { acc.citizenid })
        LogLogin(acc.citizenid, login, ctx.name, c.name, false, 'Tentative par un autre agent')
        L.Audit(ctx, 'Tentative sur le compte d\'un autre agent', 'agent', acc.citizenid, login, true)
        return { error = 'Identifiant ou code incorrect.' }
    end
    if acc.status ~= 'active' then
        LogLogin(cid, login, ctx.name, c.name, false, 'Compte ' .. acc.status)
        return { error = acc.status == 'suspended' and 'Votre accès informatique est suspendu.' or 'Compte désactivé.' }
    end
    if (tonumber(acc.locked_until) or 0) > now then
        return { error = ('Compte bloqué après plusieurs tentatives. Réessayez dans %d min.'):format(math.ceil((acc.locked_until - now) / 60)) }
    end
    if Hash(acc.salt, code) ~= acc.hash then
        local failed = (tonumber(acc.failed) or 0) + 1
        local max = L.Sec('maxAttempts') or 5
        if failed >= max then
            MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = 0, `locked_until` = ? WHERE `citizenid` = ?', { now + (L.Sec('lockMinutes') or 5) * 60, cid })
            LogLogin(cid, login, ctx.name, c.name, false, 'Code incorrect · compte bloqué')
            L.Audit(ctx, 'Compte bloqué (tentatives)', 'agent', cid, login, true)
            return { error = ('Code incorrect. Compte bloqué %d min.'):format(L.Sec('lockMinutes') or 5) }
        end
        MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = ? WHERE `citizenid` = ?', { failed, cid })
        LogLogin(cid, login, ctx.name, c.name, false, 'Code incorrect')
        return { error = ('Identifiant ou code incorrect (%d essai(s) restant(s)).'):format(max - failed) }
    end
    MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = 0, `last_login` = ? WHERE `citizenid` = ?', { NowStr(), cid })
    LogLogin(cid, login, ctx.name, c.name, true, nil)
    L.sessions[src] = { cid = cid, login = login, computer = c.id, at = now, last = now, locked = false }
    return { ok = true, mustChange = acc.must_change == 1 or acc.must_change == true, me = L.PublicCtx(ctx), cfg = L.PublicConfig(), computer = c.name }
end }

L.A.unlock = { unlocked = true, fn = function(src, d, ctx, S)
    local acc = L.Account(S.cid)
    local now = os.time()
    if (tonumber(acc.locked_until) or 0) > now then return { error = 'Compte bloqué, réessayez plus tard.' } end
    if Hash(acc.salt, tostring(d.code or ''):sub(1, 32)) ~= acc.hash then
        local failed = (tonumber(acc.failed) or 0) + 1
        if failed >= (L.Sec('maxAttempts') or 5) then
            MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = 0, `locked_until` = ? WHERE `citizenid` = ?', { now + (L.Sec('lockMinutes') or 5) * 60, S.cid })
            L.EndSession(src, 'Trop de tentatives')
            return { error = 'Trop de tentatives : session fermée et compte bloqué.', session = false }
        end
        MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = ? WHERE `citizenid` = ?', { failed, S.cid })
        return { error = 'Code incorrect.' }
    end
    MySQL.update.await('UPDATE `lspd_accounts` SET `failed` = 0 WHERE `citizenid` = ?', { S.cid })
    S.locked, S.last = false, now
    return { ok = true, mustChange = acc.must_change == 1 or acc.must_change == true, me = L.PublicCtx(ctx), cfg = L.PublicConfig() }
end }

L.A.lock = { unlocked = true, fn = function(_, _, _, S) S.locked = true return { ok = true } end }
L.A.close = { unlocked = true, fn = function(_, _, _, S) S.locked = true return { ok = true } end }
L.A.logout = { unlocked = true, fn = function(src) L.EndSession(src, nil) return { ok = true } end }
L.A.ping = { fn = function() return { ok = true } end }

L.A.changeCode = { fn = function(src, d, ctx, S)
    local acc = L.Account(S.cid)
    if Hash(acc.salt, tostring(d.old or '')) ~= acc.hash then return { error = 'Code actuel incorrect.' } end
    local ok, err = ValidCode(d.new)
    if not ok then return { error = err } end
    if tostring(d.new) == tostring(d.old) then return { error = 'Choisissez un code différent.' } end
    local salt = RandHex(16)
    MySQL.update.await('UPDATE `lspd_accounts` SET `hash` = ?, `salt` = ?, `must_change` = 0 WHERE `citizenid` = ?', { Hash(salt, d.new), salt, S.cid })
    L.Audit(ctx, 'Code personnel modifié', 'agent', S.cid, nil)
    return { ok = true, message = 'Code personnel modifié.' }
end }

L.A.myLogins = { fn = function(_, _, _, S)
    return { list = MySQL.query.await([[SELECT `computer`, `success`, `reason`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_logins` WHERE `citizenid` = ? ORDER BY `id` DESC LIMIT 30]], { S.cid }) or {} }
end }

AddEventHandler('playerDropped', function() L.sessions[source] = nil end)
AddEventHandler('elyzea:server:playerUnloaded', function(src) L.sessions[tonumber(src) or -1] = nil end)

-- Mouvements du personnel signalés par elyzea_police (recrutement, grade, mutation, départ)
AddEventHandler('elyzea_police:employee', function(kind, cid, info)
    if not L.ready or type(cid) ~= 'string' then return end
    info = type(info) == 'table' and info or {}
    if kind == 'hired' then
        local e = L.Emp(cid)
        if not e then return end
        local acc = L.Account(cid)
        if not acc then L.CreateAccount(cid, e)
        elseif acc.status == 'disabled' then
            MySQL.update.await('UPDATE `lspd_accounts` SET `status` = \'active\' WHERE `citizenid` = ?', { cid })
            L.ResetCode(cid, 'l\'administration (réintégration)')
        end
        local a = L.Agent(cid)
        a.left = false
        L.SaveAgent(cid)
        MySQL.insert.await('INSERT INTO `lspd_career` (`citizenid`, `kind`, `new_value`, `actor_name`) VALUES (?, ?, ?, ?)', { cid, 'integration', e.grade, info.by or 'Système' })
    elseif kind == 'removed' then
        L.Departure(cid, info.reason or 'Départ du LSPD')
    elseif kind == 'grade' or kind == 'transfer' then
        if L.OnGradeChanged then L.OnGradeChanged(cid, info) end
    end
end)
