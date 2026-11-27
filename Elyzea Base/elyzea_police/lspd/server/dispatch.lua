-- =====================================================================
--  LSPD ELYZEA - dispatch (§10.5) : appels et alertes d'elyzea_police,
--  statut des unités, attribution d'une intervention (notification sur le
--  téléphone de service + itinéraire GPS).
-- =====================================================================
local function Tool(ctx) return Rules.ToolLevel(ctx, 'dispatch', L.SectionTools()) end

L.A.dispatch = { fn = function(_, _, ctx)
    if Tool(ctx) < 1 then return { error = 'Accès au dispatch refusé.' } end
    local al = L.Police('GetAlerts', ctx.emp.job) or {}
    local units = L.Police('GetOnDutyUnits') or {}
    local assigned = MySQL.query.await('SELECT `alert_id`, `title`, `agent_name`, `by_name`, `notes`, UNIX_TIMESTAMP(`created_at`) AS t FROM `lspd_assignments` ORDER BY `id` DESC LIMIT 40') or {}
    return { general = al.general or {}, agent = al.agent or {}, units = units, assigned = assigned, level = Tool(ctx) }
end }

L.A.dispatchAssign = { fn = function(_, d, ctx)
    if Tool(ctx) < 2 then return { error = 'Attribution réservée aux agents habilités au dispatch.' } end
    local e = L.Emp(L.Clean(d.cid, 50))
    if not e then return { error = 'Agent introuvable.' } end
    local title = L.Clean(d.title, 140)
    if #title < 3 then return { error = 'Intitulé de l\'intervention ?' } end
    local alertId = L.Clean(d.alert, 30)
    MySQL.insert.await('INSERT INTO `lspd_assignments` (`alert_id`, `title`, `citizenid`, `agent_name`, `by_name`, `notes`) VALUES (?, ?, ?, ?, ?, ?)',
        { alertId ~= '' and alertId or nil, title, e.cid, e.name, ctx.name, L.Clean(d.notes, 300) })
    L.NotifyAgent(e.cid, 'dispatch', L.Setting('messages').assign:format(title, ctx.name) .. (L.Clean(d.notes, 300) ~= '' and ('\n' .. L.Clean(d.notes, 300)) or ''))
    local src = L.SrcOf(e.cid)
    local x, y = tonumber(d.x), tonumber(d.y)
    if src and x and y then TriggerClientEvent('elyzea_lspd:client:waypoint', src, x, y, title) end
    L.Audit(ctx, 'Dispatch : attribution', 'agent', e.cid, title, false)
    return { ok = true, message = ('%s est affecté(e) à « %s ».'):format(e.name, title) }
end }
