-- =====================================================================
--  ELYZEA TRAFIC · commandes staff (permission « trafic_manage »)
--   /trafic_info                      résumé dans la console / le chat
--   /trafic_heat <id> <0-100>         fixe la chaleur d'un joueur
--   /trafic_clients <id> <nombre>     donne des clients PNJ à un joueur
--   /trafic_tick                      lance tout de suite pousse, dealers et employés (tests)
-- =====================================================================
local function reply(src, msg)
    if src == 0 then print('[elyzea_trafic] ' .. msg) else T.Notify(src, msg, 'inform') end
end

local function guard(src)
    if not Bridge.IsAdmin(src) then reply(src, 'Permission « trafic_manage » requise.') return false end
    if not T.ready then reply(src, 'Pas encore prêt.') return false end
    return true
end

RegisterCommand('trafic_info', function(src)
    if not guard(src) then return end
    local clients = 0
    for _, l in pairs(T.clients) do clients = clients + U.count(l) end
    reply(src, ('%d propriété(s)/commerce(s), %d poste(s), %d dealer(s), %d client(s) PNJ.'):format(U.count(T.properties), U.count(T.stations), U.count(T.dealers), clients))
end, false)

RegisterCommand('trafic_heat', function(src, args)
    if not guard(src) then return end
    local target, v = tonumber(args[1]), tonumber(args[2])
    local id = target and Bridge.GetIdentifier(target)
    if not id or not v then return reply(src, 'Usage : /trafic_heat <id> <0-100>') end
    local p = T.PlayerData(id)
    p.heat = U.clamp(v, 0, Config.Heat.max)
    T.SavePlayer(id)
    reply(src, ('Chaleur de %s : %d.'):format(Bridge.GetName(target), math.floor(p.heat)))
end, false)

RegisterCommand('trafic_clients', function(src, args)
    if not guard(src) then return end
    local target, n = tonumber(args[1]), U.int(args[2], 1, 20)
    local id = target and Bridge.GetIdentifier(target)
    if not id or not n then return reply(src, 'Usage : /trafic_clients <id> <1-20>') end
    local made = 0
    for _ = 1, n do if T.NewClient(id) then made = made + 1 end end
    reply(src, ('%d client(s) ajouté(s) à %s.'):format(made, Bridge.GetName(target)))
end, false)

RegisterCommand('trafic_tick', function(src)
    if not guard(src) then return end
    T.GrowTick()
    T.DealerTick()
    T.EmployeeTick()
    reply(src, 'Pousse, dealers et employés calculés.')
end, false)
