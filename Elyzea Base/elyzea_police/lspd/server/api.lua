-- =====================================================================
--  LSPD ELYZEA - exports pour les autres ressources
-- =====================================================================
-- Session ouverte et déverrouillée sur un ordinateur ?
exports('IsLoggedIn', function(src) local s = L.sessions[tonumber(src) or -1] return s ~= nil and not s.locked end)

-- Contexte d'accès d'un agent (grade, tier, section, capacités) ou nil
exports('GetAgentContext', function(cid) local c = L.Ctx(cid) return c and L.PublicCtx(c) or nil end)

-- Niveau d'accès (0 à 4) d'un agent à un dossier
exports('DossierLevel', function(cid, id)
    local c = L.Ctx(cid)
    local d = c and L.LoadDossier(id)
    return d and Rules.Dossier(c, d) or 0
end)

-- Preuve enregistrée par un script (ex. douille liée au tireur réel, échantillon de drogue)
-- hidden = { source = citizenid réel, substance = 'cocaine' } : jamais montré aux joueurs
exports('AddEvidence', function(d, hidden) return L.SystemEvidence(d, hidden) end)

-- Notification à un agent (téléphone de service + centre de notifications)
exports('NotifyAgent', function(cid, body, kind) return L.NotifyAgent(cid, kind or 'info', tostring(body or '')) end)

-- XP d'une action configurée (LspdConfig.XP.actions)
exports('AddXp', function(cid, key, spec, reason) return L.AddXp(cid, key, spec, reason) end)

-- Validité d'un insigne / d'une carte (numéro de série)
exports('IsBadgeValid', function(serial)
    local r = MySQL.single.await('SELECT `status`, `citizenid` FROM `lspd_badges` WHERE `serial` = ?', { tostring(serial or '') })
    return r ~= nil and r.status == 'valide' and L.Emp(r.citizenid) ~= nil
end)
