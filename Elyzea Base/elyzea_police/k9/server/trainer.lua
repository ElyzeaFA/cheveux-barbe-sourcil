-- =====================================================================
--  ELYZEA K9 - SERVEUR : centre cynophile (PNJ policier, choix du chien)
--  · Positions gardées en base (elyzea_k9_trainers), publiées à tous (GlobalState.k9Trainers).
--  · Adoption d'un chien de police : à côté d'un PNJ ET formation K-9 validée dans le LSPD.
--  · PNJ posés avec l'éditeur de map d'admin_menu (rôle « Chiens K9 ») : police OU illégal
--    (export admin_menu:GetK9Trainers). Les groupes choisissent leur chien chez l'éleveur (PNJ illégal).
-- =====================================================================
local T = K9Config.Trainer
local Trainers = {}

local function Publish()
    local pub = {}
    for _, t in pairs(Trainers) do pub[#pub + 1] = { id = t.id, x = t.x, y = t.y, z = t.z, h = t.h, name = t.name } end
    table.sort(pub, function(a, b) return a.id < b.id end)
    GlobalState.k9Trainers = pub
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `elyzea_k9_trainers` (`id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `name` VARCHAR(60) NOT NULL,
        `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `h` FLOAT NOT NULL DEFAULT 0, `created_by` VARCHAR(100) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `elyzea_k9_trainers`') or {}) do
        Trainers[r.id] = { id = r.id, name = r.name, x = r.x + 0.0, y = r.y + 0.0, z = r.z + 0.0, h = (r.h or 0) + 0.0 }
    end
    Publish()
end)

-- PNJ de l'éditeur de map (admin_menu) : { id, side = 'police' | 'gang', name, x, y, z }
function K9S.EditorTrainers()
    if GetResourceState('admin_menu') ~= 'started' then return {} end
    local ok, list = pcall(function() return exports.admin_menu:GetK9Trainers() end)
    return (ok and type(list) == 'table') and list or {}
end

-- Le joueur est-il à côté d'un PNJ ? side = 'police' (défaut) ou 'gang'
function K9S.NearTrainer(src, side)
    side = side or 'police'
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local c = GetEntityCoords(ped)
    local reach = ((side == 'gang' and (K9Config.GangTrainer or {}).distance) or T.distance or 2.2) + 2.5
    if side == 'police' then
        for _, t in pairs(Trainers) do
            if #(c - vector3(t.x, t.y, t.z)) <= reach then return t end
        end
    end
    for _, t in ipairs(K9S.EditorTrainers()) do
        if t.side == side and #(c - vector3(t.x + 0.0, t.y + 0.0, t.z + 0.0)) <= reach + 1.5 then return t end
    end
    return nil
end

-- Groupes : le chien se choisit chez l'éleveur (PNJ illégal) → { ok, trained, atTrainer, reason }
function K9S.GangAdopt(src)
    local G = K9Config.GangTrainer or {}
    if G.required == false then return { ok = true, trained = true, atTrainer = true } end
    local at = K9S.NearTrainer(src, 'gang') ~= nil
    return { ok = at, trained = true, atTrainer = at, reason = not at and 'Va voir l\'éleveur du milieu (PNJ) : c\'est lui qui te présentera les chiens.' or nil }
end

-- Formation K-9 validée (dernier résultat « validé », pas expiré) dans le LSPD
function K9S.HasK9Training(cid)
    if not T.requireTraining then return true end
    if L and L.HasTraining then return L.HasTraining(cid, T.training) end
    return false
end

-- Peut-il adopter un chien de police maintenant ? → { ok, trained, atTrainer, reason }
function K9S.PoliceAdopt(src)
    if not T.enabled then return { ok = true, trained = true, atTrainer = true } end
    local cid = K9S.Cid(src)
    local trained = cid ~= nil and K9S.HasK9Training(cid)
    local at = K9S.NearTrainer(src) ~= nil
    local reason
    if not trained then reason = 'Ta formation « Maître-chien (K-9) » doit être validée par un formateur (ordinateur LSPD › Formations).'
    elseif not at then reason = 'Rends-toi au centre cynophile : le PNJ policier te présentera les chiens.' end
    return { ok = trained and at, trained = trained, atTrainer = at, reason = reason }
end

-- E devant le PNJ : vérifications avant d'ouvrir le menu (side : 'police' par défaut, 'gang' pour l'éleveur)
Ely.callback.register('elyzea_k9:trainer', function(src, side)
    side = side == 'gang' and 'gang' or 'police'
    if not K9S.NearTrainer(src, side) then return { ok = false, error = 'Approche-toi du PNJ.' } end
    local cid = K9S.Cid(src)
    if not cid then return { ok = false, error = 'Personnage non chargé.' } end
    if side == 'gang' then
        local ok, why = K9S.Access(src, 'gang', false)
        if not ok then return { ok = false, error = why } end
        return { ok = true, side = 'gang', hasDog = K9S.Load(cid, 'gang') ~= nil }
    end
    if not (Police and Police.IsCop and Police.IsCop(src)) then return { ok = false, error = 'Le centre cynophile est réservé aux agents de police.' } end
    if K9S.Load(cid, 'police') then return { ok = true, side = 'police', hasDog = true } end
    local a = K9S.PoliceAdopt(src)
    if not a.trained then return { ok = false, error = a.reason } end
    return { ok = true, side = 'police' }
end)

-- ---------------------------------------------------------------------
-- Staff : poser / retirer un PNJ
-- ---------------------------------------------------------------------
local function IsStaff(src)
    if src == 0 then return true end
    if L and L.IsStaff then return L.IsStaff(src) end
    return IsPlayerAceAllowed(tostring(src), 'elyzea.lspd.admin')
end
local function Say(src, msg, kind)
    if src == 0 then print('[K9] ' .. msg) return end
    TriggerClientEvent('elyzea_k9:client:notify', src, msg, kind or 'inform')
end

RegisterCommand('k9_pnj', function(src, args)
    if src == 0 then return print('[K9] À faire en jeu, à l\'endroit voulu.') end
    if not IsStaff(src) then return Say(src, 'Réservé au staff (permission « lspd_admin »).', 'error') end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local name = table.concat(args or {}, ' '):gsub('[%c<>"\\]', ''):sub(1, 60)
    if name == '' then name = T.defaultName or 'Centre cynophile' end
    local id = MySQL.insert.await('INSERT INTO `elyzea_k9_trainers` (`name`, `x`, `y`, `z`, `h`, `created_by`) VALUES (?, ?, ?, ?, ?, ?)',
        { name, c.x, c.y, c.z - 1.0, h, GetPlayerName(src) })
    if not id then return Say(src, 'Enregistrement impossible.', 'error') end
    Trainers[id] = { id = id, name = name, x = c.x, y = c.y, z = c.z - 1.0, h = h }
    Publish()
    Say(src, ('PNJ « %s » posé (n° %d). Recule d\'un pas pour le voir.'):format(name, id), 'success')
end, false)

RegisterCommand('k9_pnj_retirer', function(src)
    if not IsStaff(src) then return Say(src, 'Réservé au staff (permission « lspd_admin »).', 'error') end
    local c = GetEntityCoords(GetPlayerPed(src))
    local best, bd
    for id, t in pairs(Trainers) do
        local d = #(c - vector3(t.x, t.y, t.z))
        if d <= 5.0 and (not bd or d < bd) then best, bd = id, d end
    end
    if not best then return Say(src, 'Aucun PNJ du centre cynophile à moins de 5 m.', 'error') end
    MySQL.update.await('DELETE FROM `elyzea_k9_trainers` WHERE `id` = ?', { best })
    Trainers[best] = nil
    Publish()
    Say(src, 'PNJ retiré.', 'success')
end, false)
