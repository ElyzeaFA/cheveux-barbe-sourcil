-- =====================================================================
--  ELYZEA TRAFIC · socle client : rappels serveur, état du monde, outils
-- =====================================================================
TC = {}
W = { properties = {}, businesses = {}, stations = {}, dealers = {}, ready = false }

-- ---------------------------------------------------------------- rappels
local pending, nextReq = {}, 1
RegisterNetEvent('trafic:cbr', function(reqId, a, b)
    local p = pending[reqId]
    if p then pending[reqId] = nil p:resolve({ a, b }) end
end)
-- local ok, data = TC.Call('nom', ...)  (attend la réponse, 10 s max)
function TC.Call(name, ...)
    local id = nextReq
    nextReq = nextReq + 1
    local p = promise.new()
    pending[id] = p
    TriggerServerEvent('trafic:cb', name, id, ...)
    SetTimeout(10000, function() if pending[id] then pending[id] = nil p:resolve({ nil, 'Pas de réponse du serveur.' }) end end)
    local r = Citizen.Await(p)
    return r[1], r[2]
end
-- Appel + notification du message éventuel ; renvoie ok, données
function TC.Do(name, ...)
    local ok, res = TC.Call(name, ...)
    if type(res) == 'string' then Bridge.Notify(res, ok and 'success' or 'error')
    elseif not ok then Bridge.Notify('Action impossible.', 'error') end
    return ok, res
end

-- ---------------------------------------------------------------- outils
function TC.LoadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end
function TC.LoadDict(dict)
    RequestAnimDict(dict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
    return HasAnimDictLoaded(dict)
end
function TC.Face(x, y, z)
    TaskTurnPedToFaceCoord(PlayerPedId(), x, y, z, 700)
    Wait(700)
end
-- Animations nommées des étapes (labo, mélange…)
TC.Anims = {
    work = { dict = 'anim@amb@business@coc@coc_unpack_cut_left@', clip = 'coke_cut_v1_coccutter', flag = 1 },
    pour = { dict = 'anim@amb@business@meth@meth_monitoring_cooking@cooking@', clip = 'chemical_pour_short_cooker', flag = 1 },
    idle = { dict = 'missheistdockssetup1clipboard@base', clip = 'base', flag = 49 },
    plant = { scenario = 'WORLD_HUMAN_GARDENER_PLANT' },
    mix = { dict = 'anim@amb@clubhouse@bar@drink@idle_a', clip = 'idle_a_bartender', flag = 1 },
    pickup = { dict = 'random@domestic', clip = 'pickup_low', flag = 0 },
}

-- ---------------------------------------------------------------- monde
local function index(list)
    local out = {}
    for _, e in ipairs(list or {}) do out[e.id] = e end
    return out
end
RegisterNetEvent('trafic:world', function(data)
    W.properties = index(data.properties)
    W.businesses = index(data.businesses)
    if TC.OnStations then TC.OnStations(index(data.stations)) else W.stations = index(data.stations) end
    if TC.OnDealers then TC.OnDealers(index(data.dealers)) else W.dealers = index(data.dealers) end
    W.ready = true
    if TC.OnPlaces then TC.OnPlaces() end
end)
RegisterNetEvent('trafic:ownership', function(props, biz)
    W.properties = index(props)
    W.businesses = index(biz)
    if TC.OnPlaces then TC.OnPlaces() end
end)
RegisterNetEvent('trafic:station', function(id, st)
    if TC.OnStation then TC.OnStation(id, st) end
end)
RegisterNetEvent('trafic:dealer', function(id, d)
    if TC.OnDealer then TC.OnDealer(id, d) end
end)

local function hello() TriggerServerEvent('trafic:hello') end
RegisterNetEvent('trafic:resync', hello)
Bridge.OnPlayerLoaded(function() SetTimeout(2000, hello) end)
CreateThread(function()
    Wait(1500)
    if Bridge.IsLoggedIn() then hello() end
end)

-- Position et direction pour remplir la config
RegisterCommand('trafic_pos', function()
    local ped = PlayerPedId()
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local line = ('vector3(%.1f, %.1f, %.1f), heading = %.1f'):format(c.x, c.y, c.z, h)
    print('[elyzea_trafic] ' .. line)
    Bridge.Notify(line, 'inform')
end, false)
