-- ELYZEA TRAFIC · outils partagés (client + serveur)
U = {}

function U.clamp(v, a, b) v = tonumber(v) or a if v < a then return a end if v > b then return b end return v end
function U.round(v) return math.floor((tonumber(v) or 0) + 0.5) end
function U.int(v, a, b, def)
    v = tonumber(v)
    if not v or v ~= v then return def end
    v = math.floor(v)
    if a and v < a then return def end
    if b and v > b then return def end
    return v
end
function U.dist(a, b)
    if not a or not b then return 1e9 end
    local dx, dy, dz = (a.x or 0) - (b.x or 0), (a.y or 0) - (b.y or 0), (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
function U.dist2d(a, b)
    if not a or not b then return 1e9 end
    local dx, dy = (a.x or 0) - (b.x or 0), (a.y or 0) - (b.y or 0)
    return math.sqrt(dx * dx + dy * dy)
end
function U.copy(t)
    if type(t) ~= 'table' then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = U.copy(v) end
    return o
end
function U.trim(s) return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')) end
function U.count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
function U.contains(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end

-- Quartier d'une position (Config.Zones), sinon Config.DefaultZone
function U.zoneAt(c)
    if c then
        for _, z in ipairs(Config.Zones) do
            if U.dist2d(c, z.center) <= z.radius then return z end
        end
    end
    return Config.DefaultZone
end

function U.propertyDef(id)
    for _, p in ipairs(Config.Properties) do if p.id == id then return p end end
    return nil
end
function U.businessDef(id)
    for _, b in ipairs(Config.Laundering.businesses) do if b.id == id then return b end end
    return nil
end
function U.dealerSpot(id)
    for _, s in ipairs(Config.Dealers.spots) do if s.id == id then return s end end
    return nil
end
