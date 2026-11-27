-- =====================================================================
--  LSPD ELYZEA - serveur : base de données, réglages, contexte d'accès,
--  journal (traçabilité) et point d'entrée UNIQUE des requêtes.
--  · Les agents, matricules et grades viennent d'elyzea_police (référence).
--  · Chaque requête passe par L.A[action] : session, ordinateur, compte,
--    appartenance au LSPD et limite de fréquence vérifiés ICI ; chaque
--    module revérifie ensuite le droit précis (Rules.*).
-- =====================================================================
L = {
    A = {},            -- actions des agents : [nom] = { fn(src, d, ctx, S), open = true (sans session) , unlocked = true }
    Admin = {},        -- actions du staff : [nom] = { fn(src, d) }
    sessions = {},     -- [src] = { cid, computer, at, last, locked, staff }
    settings = {},     -- [clé] = valeur décodée
    sections = {},     -- [clé] = { key, label, color, icon, description, tools, categories, enabled, sort }
    rules = {},        -- [gradeId] = { tier, caps = {} }
    agents = {},       -- [cid] = { section, role, func, photo, xp, spec, distinctions, joined }
    grants = {},       -- [cid] = { {id, scope, target, level, expires} }
    ready = false,
}
local core = exports.elyzea_core
local JOBS = {}
for _, j in ipairs(LspdConfig.Jobs) do JOBS[j] = true end

-- ---------------------------------------------------------------------
-- Utilitaires
-- ---------------------------------------------------------------------
function L.Clean(s, max)
    s = tostring(s or ''):gsub('[%z\1-\8\11\12\14-\31<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    return s:sub(1, max or 120)
end
function L.Int(v, mn, mx, def)
    v = tonumber(v)
    if not v or v ~= v then return def end
    v = math.floor(v)
    if mn and v < mn then v = mn end
    if mx and v > mx then v = mx end
    return v
end
function L.Decode(s, def)
    if type(s) == 'table' then return s end
    if s == nil or s == '' then return def end
    local ok, v = pcall(json.decode, s)
    if ok and v ~= nil then return v end
    return def
end
function L.Encode(t) return json.encode(t) end
function L.Url(s)
    s = L.Clean(s, 500)
    if s == '' then return nil end
    return s:match('^https?://[%w%-%._~:/%?#%[%]@!%$&\'%(%)%*%+,;=%%]+$') and s or false
end
function L.Notify(src, msg, kind) pcall(function() core:Notify(src, msg, kind or 'inform') end) end
function L.Player(src) return core:GetPlayer(src) end
function L.Cid(src) local p = L.Player(src) return p and p.PlayerData.citizenid or nil end
function L.SrcOf(cid) return cid and core:GetSourceByCitizenId(cid) or nil end
function L.CharName(src)
    local p = L.Player(src)
    if not p then return GetPlayerName(src) or ('ID ' .. tostring(src)) end
    local ci = p.PlayerData.charinfo or {}
    return (('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end
function L.Coords(src)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and GetEntityCoords(ped) or nil
end
function L.Like(q) return '%' .. tostring(q):gsub('[%%_\\]', '') .. '%' end
function L.Has(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end

-- ---------------------------------------------------------------------
-- Pont elyzea_police (agents, grades, matricules : la police est la référence)
-- ---------------------------------------------------------------------
local function Police(fn, ...)
    local f = PoliceLspd and PoliceLspd[fn]
    if not f then return nil end
    local args = table.pack(...)
    local ok, r = pcall(function() return f(table.unpack(args, 1, args.n)) end)
    if not ok then print(('^1[LSPD] elyzea_police:%s : %s^0'):format(fn, tostring(r))) return nil end
    return r
end
L.Police = Police

-- Agent du LSPD (fiche elyzea_police d'une agence de LspdConfig.Jobs) ou nil
function L.Emp(cid)
    if not cid then return nil end
    local e = Police('GetEmployee', cid)
    if not e or not JOBS[e.job] then return nil end
    return e
end
function L.Employees()
    local out = {}
    for _, e in ipairs(Police('GetEmployees') or {}) do if JOBS[e.job] then out[#out + 1] = e end end
    return out
end
-- Grades des agences LSPD (du plus bas au plus haut)
function L.Grades()
    local out = {}
    for _, j in ipairs(LspdConfig.Jobs) do for _, g in ipairs(Police('GetGrades', j) or {}) do out[#out + 1] = g end end
    table.sort(out, function(a, b) if a.job ~= b.job then return a.job < b.job end return a.level < b.level end)
    return out
end
function L.GradeById(id)
    for _, g in ipairs(L.Grades()) do if g.id == tonumber(id) then return g end end
end

-- ---------------------------------------------------------------------
-- Base de données
-- ---------------------------------------------------------------------
local CS = ' DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci'
L.TABLES = {
    [[CREATE TABLE IF NOT EXISTS `lspd_settings` (`k` VARCHAR(64) NOT NULL PRIMARY KEY, `v` MEDIUMTEXT NOT NULL,
        `updated_by` VARCHAR(100) NULL, `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_sections` (`key` VARCHAR(16) NOT NULL PRIMARY KEY, `label` VARCHAR(80) NOT NULL, `color` VARCHAR(16) NOT NULL DEFAULT '#3b82f6',
        `icon` VARCHAR(16) NULL, `description` VARCHAR(400) NULL, `tools` TEXT NULL, `categories` TEXT NULL, `enabled` TINYINT(1) NOT NULL DEFAULT 1, `sort` INT NOT NULL DEFAULT 0)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_grade_rules` (`grade_id` INT NOT NULL PRIMARY KEY, `tier` VARCHAR(20) NOT NULL, `caps` TEXT NOT NULL)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_agents` (`citizenid` VARCHAR(50) NOT NULL PRIMARY KEY, `section` VARCHAR(16) NULL, `role` VARCHAR(16) NOT NULL DEFAULT 'membre',
        `func` VARCHAR(80) NULL, `photo_id` INT NULL, `xp` INT NOT NULL DEFAULT 0, `xp_spec` TEXT NULL, `distinctions` TEXT NULL,
        `joined_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, `left_at` DATETIME NULL, INDEX (`section`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_accounts` (`citizenid` VARCHAR(50) NOT NULL PRIMARY KEY, `login` VARCHAR(20) NOT NULL UNIQUE, `hash` CHAR(64) NOT NULL, `salt` VARCHAR(32) NOT NULL,
        `must_change` TINYINT(1) NOT NULL DEFAULT 1, `status` VARCHAR(12) NOT NULL DEFAULT 'active', `failed` INT NOT NULL DEFAULT 0, `locked_until` INT NOT NULL DEFAULT 0,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `last_login` DATETIME NULL)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_logins` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NULL, `login` VARCHAR(20) NULL, `name` VARCHAR(100) NULL,
        `computer` VARCHAR(80) NULL, `success` TINYINT(1) NOT NULL, `reason` VARCHAR(120) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_computers` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `name` VARCHAR(80) NOT NULL, `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,
        `radius` FLOAT NOT NULL DEFAULT 1.6, `enabled` TINYINT(1) NOT NULL DEFAULT 1, `sections` TEXT NULL, `min_level` INT NOT NULL DEFAULT 0, `require_duty` TINYINT(1) NOT NULL DEFAULT 0,
        `description` VARCHAR(200) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_grants` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `scope` VARCHAR(16) NOT NULL, `target` VARCHAR(40) NOT NULL,
        `level` TINYINT NOT NULL, `expires_at` INT NOT NULL DEFAULT 0, `reason` VARCHAR(200) NULL, `granted_by` VARCHAR(100) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `revoked_at` DATETIME NULL, `revoked_by` VARCHAR(100) NULL, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_audit` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `actor_cid` VARCHAR(50) NULL, `actor_name` VARCHAR(100) NULL, `action` VARCHAR(60) NOT NULL,
        `ttype` VARCHAR(20) NULL, `tid` VARCHAR(50) NULL, `details` VARCHAR(500) NULL, `sensitive` TINYINT(1) NOT NULL DEFAULT 0,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`ttype`, `tid`), INDEX (`actor_cid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_career` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `kind` VARCHAR(20) NOT NULL, `old_value` VARCHAR(80) NULL,
        `new_value` VARCHAR(80) NULL, `reason` VARCHAR(300) NULL, `comment` VARCHAR(300) NULL, `actor_cid` VARCHAR(50) NULL, `actor_name` VARCHAR(100) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_notifications` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `kind` VARCHAR(20) NOT NULL,
        `body` VARCHAR(600) NOT NULL, `link` VARCHAR(60) NULL, `is_read` TINYINT(1) NOT NULL DEFAULT 0, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`, `id`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_dossiers` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `ref` VARCHAR(30) NOT NULL UNIQUE, `section` VARCHAR(16) NOT NULL, `category` VARCHAR(60) NULL,
        `classification` VARCHAR(16) NOT NULL DEFAULT 'confidentiel', `sensitive` TINYINT(1) NOT NULL DEFAULT 0, `title` VARCHAR(140) NOT NULL, `summary` TEXT NULL,
        `status` VARCHAR(12) NOT NULL DEFAULT 'ouvert', `creator_cid` VARCHAR(50) NOT NULL, `creator_name` VARCHAR(100) NOT NULL, `org_id` INT NULL,
        `chrono` TEXT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        `closed_at` DATETIME NULL, INDEX (`section`), INDEX (`classification`), INDEX (`creator_cid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_dossier_shares` (`dossier_id` INT NOT NULL, `citizenid` VARCHAR(50) NOT NULL, `level` TINYINT NOT NULL, `by_name` VARCHAR(100) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (`dossier_id`, `citizenid`), INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_dossier_people` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `dossier_id` INT NOT NULL, `citizenid` VARCHAR(50) NULL, `name` VARCHAR(100) NOT NULL,
        `role` VARCHAR(16) NOT NULL, `notes` VARCHAR(300) NULL, INDEX (`dossier_id`), INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_dossier_vehicles` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `dossier_id` INT NOT NULL, `plate` VARCHAR(12) NOT NULL, `notes` VARCHAR(300) NULL,
        INDEX (`dossier_id`), INDEX (`plate`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_dossier_entries` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `dossier_id` INT NOT NULL, `kind` VARCHAR(16) NOT NULL, `title` VARCHAR(140) NULL,
        `body` TEXT NOT NULL, `event_at` VARCHAR(40) NULL, `attachments` TEXT NULL, `author_cid` VARCHAR(50) NOT NULL, `author_name` VARCHAR(100) NOT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `edited_at` DATETIME NULL, INDEX (`dossier_id`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_citizen_files` (`citizenid` VARCHAR(50) NOT NULL PRIMARY KEY, `notes` TEXT NULL, `photo` VARCHAR(500) NULL, `marks` VARCHAR(300) NULL,
        `danger` TINYINT NOT NULL DEFAULT 0, `created_by` VARCHAR(100) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_records` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `offense` VARCHAR(140) NOT NULL, `sentence` VARCHAR(200) NULL,
        `dossier_id` INT NULL, `author_name` VARCHAR(100) NOT NULL, `author_matricule` VARCHAR(20) NULL, `status` VARCHAR(12) NOT NULL DEFAULT 'actif',
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_pv` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `ref` VARCHAR(30) NOT NULL, `citizenid` VARCHAR(50) NULL, `name` VARCHAR(100) NOT NULL,
        `birthdate` VARCHAR(20) NULL, `offense` VARCHAR(140) NOT NULL, `place` VARCHAR(140) NULL, `amount` INT NOT NULL DEFAULT 0, `observations` VARCHAR(500) NULL,
        `officer_cid` VARCHAR(50) NOT NULL, `officer_name` VARCHAR(100) NOT NULL, `officer_matricule` VARCHAR(20) NULL, `fine_id` INT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_alcotests` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NULL, `name` VARCHAR(100) NULL, `bac` FLOAT NOT NULL,
        `breath` FLOAT NOT NULL, `verdict` VARCHAR(20) NOT NULL, `quality` INT NOT NULL DEFAULT 100, `officer_cid` VARCHAR(50) NOT NULL, `officer_name` VARCHAR(100) NOT NULL,
        `place` VARCHAR(140) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_vehicle_flags` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `plate` VARCHAR(12) NOT NULL, `kind` VARCHAR(16) NOT NULL, `reason` VARCHAR(200) NOT NULL,
        `status` VARCHAR(10) NOT NULL DEFAULT 'actif', `author_name` VARCHAR(100) NOT NULL, `closed_by` VARCHAR(100) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`plate`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_vehicle_checks` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `plate` VARCHAR(12) NOT NULL, `result` VARCHAR(200) NULL, `place` VARCHAR(140) NULL,
        `officer_name` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`plate`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_evidence` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `seal` VARCHAR(30) NOT NULL UNIQUE, `type` VARCHAR(40) NOT NULL, `description` TEXT NULL,
        `place` VARCHAR(140) NULL, `photo_id` INT NULL, `photo_url` VARCHAR(500) NULL, `dossier_id` INT NULL, `step` VARCHAR(16) NOT NULL DEFAULT 'decouverte',
        `custodian_cid` VARCHAR(50) NULL, `custodian_name` VARCHAR(100) NULL, `substance` VARCHAR(20) NULL, `source_cid` VARCHAR(50) NULL, `section` VARCHAR(16) NULL,
        `created_by` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`dossier_id`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_evidence_log` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `evidence_id` INT NOT NULL, `step` VARCHAR(16) NOT NULL, `description` VARCHAR(500) NULL,
        `actor_cid` VARCHAR(50) NOT NULL, `actor_name` VARCHAR(100) NOT NULL, `actor_matricule` VARCHAR(20) NULL, `custodian_name` VARCHAR(100) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`evidence_id`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_analyses` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `evidence_id` INT NOT NULL, `kind` VARCHAR(20) NOT NULL, `status` VARCHAR(12) NOT NULL DEFAULT 'attente',
        `requested_by` VARCHAR(100) NULL, `analyst_cid` VARCHAR(50) NULL, `analyst_name` VARCHAR(100) NULL, `result` TEXT NULL, `limits` VARCHAR(500) NULL, `reliability` INT NULL,
        `score` INT NULL, `dossier_id` INT NULL, `game` TEXT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `done_at` DATETIME NULL, INDEX (`evidence_id`), INDEX (`status`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_reports` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `ref` VARCHAR(30) NOT NULL, `kind` VARCHAR(16) NOT NULL, `section` VARCHAR(16) NULL,
        `dossier_id` INT NULL, `title` VARCHAR(140) NOT NULL, `body` MEDIUMTEXT NOT NULL, `author_cid` VARCHAR(50) NOT NULL, `author_name` VARCHAR(100) NOT NULL,
        `author_matricule` VARCHAR(20) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        INDEX (`section`), INDEX (`dossier_id`), INDEX (`author_cid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_orgs` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `ref` VARCHAR(30) NULL, `code` VARCHAR(30) NULL, `name` VARCHAR(80) NOT NULL,
        `status` VARCHAR(160) NULL, `threat` VARCHAR(20) NULL, `origin` VARCHAR(120) NULL, `territory` VARCHAR(160) NULL, `color` VARCHAR(16) NOT NULL DEFAULT '#ef4444',
        `history` MEDIUMTEXT NULL, `markers` TEXT NULL, `chronology` TEXT NULL, `annotation` TEXT NULL, `source` VARCHAR(120) NULL, `reliability` VARCHAR(20) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_org_members` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `org_id` INT NOT NULL, `citizenid` VARCHAR(50) NULL, `name` VARCHAR(100) NOT NULL,
        `rank` VARCHAR(60) NULL, `status` VARCHAR(20) NULL, `reliability` VARCHAR(20) NULL, `source` VARCHAR(140) NULL, `notes` VARCHAR(400) NULL, INDEX (`org_id`), INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_org_relations` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `org_a` INT NOT NULL, `org_b` INT NOT NULL, `kind` VARCHAR(12) NOT NULL,
        `notes` VARCHAR(300) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_org_events` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `org_id` INT NOT NULL, `kind` VARCHAR(16) NOT NULL, `body` TEXT NOT NULL,
        `source` VARCHAR(140) NULL, `reliability` VARCHAR(20) NULL, `author_name` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`org_id`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_territories` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `org_id` INT NULL, `name` VARCHAR(80) NOT NULL, `kind` VARCHAR(12) NOT NULL DEFAULT 'zone',
        `points` TEXT NOT NULL, `contested` TINYINT(1) NOT NULL DEFAULT 0, `contested_by` INT NULL, `notes` VARCHAR(300) NULL, `active` TINYINT(1) NOT NULL DEFAULT 1,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_territory_history` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `territory_id` INT NOT NULL, `action` VARCHAR(40) NOT NULL, `details` VARCHAR(300) NULL,
        `author_name` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`territory_id`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_registry` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `registry` VARCHAR(30) NOT NULL, `data` TEXT NOT NULL, `dossier_id` INT NULL,
        `author_name` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        `archived` TINYINT(1) NOT NULL DEFAULT 0, INDEX (`registry`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_operations` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `section` VARCHAR(16) NOT NULL, `kind` VARCHAR(40) NOT NULL, `title` VARCHAR(140) NOT NULL,
        `briefing` TEXT NULL, `team` TEXT NULL, `equipment` TEXT NULL, `status` VARCHAR(12) NOT NULL DEFAULT 'planifiee', `debriefing` TEXT NULL, `dossier_id` INT NULL,
        `planned_at` VARCHAR(40) NULL, `author_cid` VARCHAR(50) NOT NULL, `author_name` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`section`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_trainings` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `training` VARCHAR(30) NOT NULL, `result` VARCHAR(20) NOT NULL,
        `score` INT NULL, `expires_at` INT NOT NULL DEFAULT 0, `notes` VARCHAR(300) NULL, `instructor` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_xp_log` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `amount` INT NOT NULL, `spec` VARCHAR(16) NULL,
        `reason` VARCHAR(120) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_discipline` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `kind` VARCHAR(30) NOT NULL, `reason` TEXT NOT NULL,
        `dossier_id` INT NULL, `author_name` VARCHAR(100) NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_badges` (`serial` VARCHAR(24) NOT NULL PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `kind` VARCHAR(8) NOT NULL, `status` VARCHAR(10) NOT NULL DEFAULT 'valide',
        `data` TEXT NOT NULL, `issued_by` VARCHAR(100) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `revoked_at` DATETIME NULL, `revoke_reason` VARCHAR(120) NULL,
        INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_photos` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `citizenid` VARCHAR(50) NOT NULL, `kind` VARCHAR(10) NOT NULL DEFAULT 'photo',
        `data` MEDIUMTEXT NOT NULL, `caption` VARCHAR(200) NULL, `place` VARCHAR(140) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, INDEX (`citizenid`))]],
    [[CREATE TABLE IF NOT EXISTS `lspd_assignments` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `alert_id` VARCHAR(30) NULL, `title` VARCHAR(140) NOT NULL, `citizenid` VARCHAR(50) NOT NULL,
        `agent_name` VARCHAR(100) NOT NULL, `by_name` VARCHAR(100) NOT NULL, `notes` VARCHAR(300) NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]],
    [[CREATE TABLE IF NOT EXISTS `lspd_snapshots` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `label` VARCHAR(120) NOT NULL, `data` MEDIUMTEXT NOT NULL, `author` VARCHAR(100) NOT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]],
}

local function InitDb()
    for _, q in ipairs(L.TABLES) do
        local ok, err = pcall(MySQL.query.await, q .. CS)
        if not ok then print(('^1[LSPD] Table non créée : %s^0'):format(tostring(err))) end
    end
    local names = {}
    for _, q in ipairs(L.TABLES) do names[#names + 1] = q:match('`(lspd_[%w_]+)`') end
    pcall(function() core:ToUtf8mb4(names) end)
end

-- ---------------------------------------------------------------------
-- Réglages (contenus modifiables : infractions, catégories, mini-jeux, XP…)
-- ---------------------------------------------------------------------
L.DEFAULTS = {
    categories = LspdConfig.Categories, registries = LspdConfig.Registries, trainings = LspdConfig.Trainings, xp = LspdConfig.XP,
    minigames = LspdConfig.Minigames, alcohol = LspdConfig.Alcohol, messages = LspdConfig.Messages, substances = LspdConfig.Substances,
    tactical = LspdConfig.TacticalScenarios, operationKinds = LspdConfig.OperationKinds, evidenceTypes = LspdConfig.EvidenceTypes,
    reportKinds = LspdConfig.ReportKinds, entryKinds = LspdConfig.EntryKinds, security = LspdConfig.Security,
    offenses = false,   -- false = liste des amendes d'elyzea_police (Config.Fines.offenses de la police)
}
function L.Setting(k)
    local v = L.settings[k]
    if v ~= nil then return v end
    return L.DEFAULTS[k]
end
function L.SetSetting(k, v, by)
    L.settings[k] = v
    MySQL.query.await('INSERT INTO `lspd_settings` (`k`, `v`, `updated_by`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `v` = VALUES(`v`), `updated_by` = VALUES(`updated_by`)',
        { k, L.Encode(v), by })
end
function L.Offenses()
    local o = L.Setting('offenses')
    if type(o) == 'table' and #o > 0 then return o end
    return Police('GetOffenses') or {}
end
function L.Sec(k) return L.Setting('security')[k] or LspdConfig.Security[k] end

-- ---------------------------------------------------------------------
-- Sections et règles de grade
-- ---------------------------------------------------------------------
function L.LoadSections()
    L.sections = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `lspd_sections` ORDER BY `sort`') or {}) do
        L.sections[r.key] = { key = r.key, label = r.label, color = r.color, icon = r.icon, description = r.description,
            tools = L.Decode(r.tools, {}), categories = L.Decode(r.categories, nil), enabled = r.enabled == 1 or r.enabled == true, sort = r.sort }
    end
end
function L.SaveSection(s)
    MySQL.query.await([[INSERT INTO `lspd_sections` (`key`, `label`, `color`, `icon`, `description`, `tools`, `categories`, `enabled`, `sort`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE `label` = VALUES(`label`), `color` = VALUES(`color`), `icon` = VALUES(`icon`), `description` = VALUES(`description`),
        `tools` = VALUES(`tools`), `categories` = VALUES(`categories`), `enabled` = VALUES(`enabled`), `sort` = VALUES(`sort`)]],
        { s.key, s.label, s.color, s.icon, s.description, L.Encode(s.tools or {}), s.categories and L.Encode(s.categories) or nil, s.enabled and 1 or 0, s.sort or 0 })
    L.sections[s.key] = s
end
function L.SectionList()
    local list = {}
    for _, s in pairs(L.sections) do list[#list + 1] = s end
    table.sort(list, function(a, b) return (a.sort or 0) < (b.sort or 0) end)
    return list
end
function L.SectionTools()
    local t = {}
    for k, s in pairs(L.sections) do if s.enabled then t[k] = s.tools end end
    return t
end
function L.Categories(sec)
    local s = L.sections[sec]
    if s and type(s.categories) == 'table' and #s.categories > 0 then return s.categories end
    return (L.Setting('categories') or {})[sec] or { 'Général' }
end

function L.LoadRules()
    L.rules = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `lspd_grade_rules`') or {}) do
        local set = {}
        for _, k in ipairs(L.Decode(r.caps, {})) do set[k] = true end
        L.rules[r.grade_id] = { tier = r.tier, caps = set }
    end
end
function L.TierCaps(tier)
    local set = {}
    for _, k in ipairs(LspdConfig.TierCaps[tier] or {}) do set[k] = true end
    return set
end
-- Règle d'un grade : enregistrée, sinon déduite de son nom / rang
function L.Rule(gradeId)
    gradeId = tonumber(gradeId)
    if L.rules[gradeId] then return L.rules[gradeId] end
    local grades, all, job = {}, L.Grades(), nil
    for _, g in ipairs(all) do if g.id == gradeId then job = g.job end end
    for _, g in ipairs(all) do if g.job == job then grades[#grades + 1] = g end end
    local tier = Rules.MatchTiers(grades, LspdConfig.Tiers)[gradeId] or 'recrue'
    return { tier = tier, caps = L.TierCaps(tier), auto = true }
end
function L.SaveRule(gradeId, tier, caps)
    local list = {}
    for _, c in ipairs(LspdConfig.Caps) do if caps[c.key] then list[#list + 1] = c.key end end
    MySQL.query.await('INSERT INTO `lspd_grade_rules` (`grade_id`, `tier`, `caps`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `tier` = VALUES(`tier`), `caps` = VALUES(`caps`)',
        { gradeId, tier, L.Encode(list) })
    L.rules[gradeId] = { tier = tier, caps = caps }
end

-- ---------------------------------------------------------------------
-- Agents (complément LSPD de la fiche elyzea_police) et autorisations individuelles
-- ---------------------------------------------------------------------
function L.LoadAgents()
    L.agents = {}
    for _, r in ipairs(MySQL.query.await('SELECT `citizenid`, `section`, `role`, `func`, `photo_id`, `xp`, `xp_spec`, `distinctions`, UNIX_TIMESTAMP(`joined_at`) AS joined, `left_at` FROM `lspd_agents`') or {}) do
        L.agents[r.citizenid] = { section = r.section, role = r.role or 'membre', func = r.func, photo = r.photo_id, xp = tonumber(r.xp) or 0,
            spec = L.Decode(r.xp_spec, {}), distinctions = L.Decode(r.distinctions, {}), joined = tonumber(r.joined), left = r.left_at ~= nil }
    end
end
function L.Agent(cid)
    local a = L.agents[cid]
    if not a then
        a = { section = nil, role = 'membre', xp = 0, spec = {}, distinctions = {}, joined = os.time() }
        L.agents[cid] = a
        MySQL.query.await('INSERT IGNORE INTO `lspd_agents` (`citizenid`) VALUES (?)', { cid })
    end
    return a
end
function L.SaveAgent(cid)
    local a = L.agents[cid]
    if not a then return end
    MySQL.update.await('UPDATE `lspd_agents` SET `section` = ?, `role` = ?, `func` = ?, `photo_id` = ?, `xp` = ?, `xp_spec` = ?, `distinctions` = ?, `left_at` = ? WHERE `citizenid` = ?',
        { a.section, a.role or 'membre', a.func, a.photo, a.xp or 0, L.Encode(a.spec or {}), L.Encode(a.distinctions or {}), a.left and os.date('%Y-%m-%d %H:%M:%S') or nil, cid })
end

function L.LoadGrants()
    L.grants = {}
    for _, r in ipairs(MySQL.query.await('SELECT `id`, `citizenid`, `scope`, `target`, `level`, `expires_at` FROM `lspd_grants` WHERE `revoked_at` IS NULL') or {}) do
        L.grants[r.citizenid] = L.grants[r.citizenid] or {}
        table.insert(L.grants[r.citizenid], { id = r.id, scope = r.scope, target = r.target, level = tonumber(r.level), expires = tonumber(r.expires_at) or 0 })
    end
end

-- Contexte d'accès d'un agent (cid) : nil si pas (ou plus) au LSPD
function L.Ctx(cid)
    local e = L.Emp(cid)
    if not e then return nil end
    local rule = L.Rule(e.gradeId)
    local a = L.Agent(cid)
    local caps = {}
    for k in pairs(rule.caps) do caps[k] = true end
    return { cid = cid, level = e.level or 0, tier = rule.tier, caps = caps, section = a.section, role = a.role or 'membre',
        secGrades = L.AgentSectionGrades and L.AgentSectionGrades(cid) or {},
        grants = L.grants[cid] or {}, now = os.time(), emp = e, name = e.name, matricule = e.matricule, grade = e.grade }
end

-- Ce que l'interface peut afficher (le serveur revérifie à chaque action)
function L.PublicCtx(ctx)
    local tools, secs = {}, {}
    local st = L.SectionTools()
    for _, t in ipairs(LspdConfig.Tools) do tools[t.key] = Rules.ToolLevel(ctx, t.key, st) end
    for k, s in pairs(L.sections) do if s.enabled then secs[k] = Rules.SectionLevel(ctx, k) end end
    local caps = {}
    for k in pairs(ctx.caps) do caps[k] = true end
    return { cid = ctx.cid, name = ctx.name, matricule = ctx.matricule, grade = ctx.grade, level = ctx.level, tier = ctx.tier, section = ctx.section,
        role = ctx.role, func = L.Agent(ctx.cid).func, caps = caps, tools = tools, sections = secs, secGrades = ctx.secGrades or {},
        secManage = L.CanAssignSections and L.CanAssignSections(ctx) or false, secTop = L.IsTopGrade and L.IsTopGrade(ctx) or false }
end

-- ---------------------------------------------------------------------
-- Journal (traçabilité) et notifications
-- ---------------------------------------------------------------------
function L.Audit(actor, action, ttype, tid, details, sensitive)
    local cid, name
    if type(actor) == 'table' then cid, name = actor.cid, actor.name
    elseif type(actor) == 'number' and actor > 0 then cid, name = L.Cid(actor), L.CharName(actor)
    else name = tostring(actor or 'Système') end
    MySQL.insert.await('INSERT INTO `lspd_audit` (`actor_cid`, `actor_name`, `action`, `ttype`, `tid`, `details`, `sensitive`) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { cid, name, tostring(action):sub(1, 60), ttype, tid and tostring(tid) or nil, details and tostring(details):sub(1, 500) or nil, sensitive and 1 or 0 })
end

-- Unité du téléphone de service d'un agent (elyzea_jobphone)
function L.PhoneUnit(e) return e and e.unit or 'elyzea_police' end

-- Message sur le téléphone de service (reçu même hors ligne) + centre de notifications de l'ordinateur
function L.NotifyAgent(cid, kind, body, link, noPhone)
    if not cid then return end
    MySQL.insert.await('INSERT INTO `lspd_notifications` (`citizenid`, `kind`, `body`, `link`) VALUES (?, ?, ?, ?)', { cid, kind, tostring(body):sub(1, 600), link })
    local phoned = false
    if not noPhone and GetResourceState('elyzea_jobphone') == 'started' then
        local e = Police('GetEmployee', cid)
        local ok, r = pcall(function() return exports.elyzea_jobphone:SystemMessage(L.PhoneUnit(e), cid, L.Setting('messages').sender or 'Administration LSPD', tostring(body)) end)
        phoned = ok and r == true
    end
    local src = L.SrcOf(cid)
    if src then
        TriggerClientEvent('elyzea_lspd:client:notif', src, { kind = kind, body = body, link = link })
        if not phoned then L.Notify(src, tostring(body):gsub('\n.*', ''), 'inform') end
    end
    return phoned
end

-- XP (§12) : n'accorde jamais de grade
function L.AddXp(cid, key, spec, reason)
    local amount = tonumber((L.Setting('xp').actions or {})[key]) or 0
    if amount <= 0 or not cid then return 0 end
    local a = L.Agent(cid)
    a.xp = (a.xp or 0) + amount
    if spec then a.spec[spec] = (tonumber(a.spec[spec]) or 0) + amount end
    L.SaveAgent(cid)
    MySQL.insert.await('INSERT INTO `lspd_xp_log` (`citizenid`, `amount`, `spec`, `reason`) VALUES (?, ?, ?, ?)', { cid, amount, spec, tostring(reason or key):sub(1, 120) })
    return amount
end

-- ---------------------------------------------------------------------
-- Point d'entrée unique
-- ---------------------------------------------------------------------
local rate = {}
local function Allowed(src)
    local now = GetGameTimer()
    local r = rate[src]
    if not r or now - r.t > 1000 then rate[src] = { t = now, n = 1 } return true end
    r.n = r.n + 1
    return r.n <= (L.Sec('rate') or 15)
end
AddEventHandler('playerDropped', function() rate[source] = nil end)

Ely.callback.register('lspd:req', function(src, action, data)
    if not L.ready then return { error = 'Le système informatique démarre, réessayez.' } end
    if not Allowed(src) then return { error = 'Trop de demandes, patientez une seconde.' } end
    action = tostring(action)
    local a = L.A[action]
    if not a then return { error = 'Action inconnue.' } end
    data = type(data) == 'table' and data or {}
    local ctx, S
    if not a.open then
        local err, locked
        S, err, locked = L.CheckSession(src, a.unlocked)
        if not S then return { error = err, session = locked and 'locked' or false } end
        ctx = L.Ctx(S.cid)
        if not ctx then L.EndSession(src, 'Plus membre du LSPD') return { error = 'Accès retiré : vous ne faites plus partie du LSPD.', session = false } end
        if a.need and not a.need(ctx) then return { error = 'Accès refusé.' } end
    end
    local ok, res = pcall(a.fn, src, data, ctx, S)
    if not ok then
        print(('^1[LSPD] Erreur « %s » : %s^0'):format(action, tostring(res)))
        return { error = 'Erreur serveur.' }
    end
    return res or {}
end)

-- Staff : /lspd_admin (permission admin_menu « lspd_admin » ou ACE)
function L.IsStaff(src)
    if src == 0 then return true end
    if IsPlayerAceAllowed(src, LspdConfig.Admin.ace) then return true end
    if GetResourceState('admin_menu') == 'started' then
        local ok, r = pcall(function() return exports.admin_menu:HasPermission(src, LspdConfig.Admin.perm) end)
        if ok and r == true then return true end
    end
    return false
end
function L.StaffName(src) return ('Staff · %s'):format(GetPlayerName(src) or '?') end

Ely.callback.register('lspd:admin', function(src, action, data)
    if not L.ready then return { error = 'Le système démarre.' } end
    if not Allowed(src) then return { error = 'Trop de demandes.' } end
    if not L.IsStaff(src) then return { error = 'Réservé au staff (permission « lspd_admin »).' } end
    local a = L.Admin[tostring(action)]
    if not a then return { error = 'Action inconnue.' } end
    local ok, res = pcall(a.fn, src, type(data) == 'table' and data or {})
    if not ok then
        print(('^1[LSPD/admin] Erreur « %s » : %s^0'):format(tostring(action), tostring(res)))
        return { error = 'Erreur serveur.' }
    end
    return res or {}
end)

-- Données publiques de configuration
function L.PublicConfig()
    local cls, cats = {}, {}
    for _, c in ipairs(LspdConfig.Classifications) do cls[#cls + 1] = c end
    for k in pairs(L.sections) do cats[k] = L.Categories(k) end
    return {
        sections = L.SectionList(), classifications = cls, categories = cats, tools = LspdConfig.Tools, caps = LspdConfig.Caps, tiers = LspdConfig.Tiers,
        roles = LspdConfig.PersonRoles, entryKinds = L.Setting('entryKinds'), reportKinds = L.Setting('reportKinds'),
        evidenceSteps = LspdConfig.EvidenceSteps, evidenceTypes = L.Setting('evidenceTypes'), analyses = LspdConfig.Analyses,
        reagents = LspdConfig.Reagents, substances = L.Setting('substances'), registries = L.Setting('registries'),
        trainings = L.Setting('trainings'), operationKinds = L.Setting('operationKinds'), offenses = L.Offenses(),
        map = LspdConfig.Map, minigames = L.Setting('minigames'), xpLevels = L.Setting('xp').levels,
        idleLock = L.Sec('idleLockMinutes'), idleLogout = L.Sec('idleLogoutMinutes'),
    }
end

-- ---------------------------------------------------------------------
-- Démarrage
-- ---------------------------------------------------------------------
function L.Boot()
    InitDb()
    for _, r in ipairs(MySQL.query.await('SELECT `k`, `v` FROM `lspd_settings`') or {}) do L.settings[r.k] = L.Decode(r.v, nil) end
    L.LoadSections()
    if next(L.sections) == nil then
        for i, s in ipairs(LspdConfig.Sections) do
            L.SaveSection({ key = s.key, label = s.label, color = s.color, icon = s.icon, description = s.description, tools = s.tools, enabled = true, sort = i })
        end
        print('^2[LSPD] Sections créées (PD, CID, GMU, NU, VU, SWAT, IAD, FSU).^0')
    end
    L.LoadRules()
    L.LoadAgents()
    L.LoadGrants()
    if L.LoadSectionGrades then L.LoadSectionGrades() end
    if L.LoadComputers then L.LoadComputers() end
    if L.SeedGmu then L.SeedGmu() end
    L.ready = true
    if L.SyncAccounts then L.SyncAccounts() end
    print(('^2[LSPD] Système informatique prêt : %d section(s).^0'):format(#L.SectionList()))
end

CreateThread(function()
    Wait(0)   -- tous les fichiers de la ressource sont chargés
    -- la police (même ressource) doit avoir chargé ses agents
    local t = 0
    while t < 60 do
        if PoliceLspd and PoliceLspd.IsReady and PoliceLspd.IsReady() then break end
        t = t + 1
        Wait(1000)
    end
    -- Le téléphone de service démarre après la police : on l'attend (30 s au plus) pour que les
    -- identifiants des nouveaux comptes partent bien sur le téléphone des agents
    t = 0
    while t < 30 and GetResourceState('elyzea_jobphone') ~= 'started' and GetResourceState('elyzea_jobphone') ~= 'missing' do
        t = t + 1
        Wait(1000)
    end
    local ok, err = pcall(L.Boot)
    if not ok then print(('^1[LSPD] Démarrage impossible : %s^0'):format(tostring(err))) end
end)
