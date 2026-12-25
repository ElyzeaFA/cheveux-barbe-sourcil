-- =====================================================================
--  Banc de test hors jeu : natives FiveM, elyzea_core, elyzea_inventory,
--  elyzea_police simulés. La base (MySQL) est fournie par tests/sim.py (SQLite).
-- =====================================================================
math.randomseed(42)
SIM = { now = 0, threads = {}, timers = {}, events = {}, client = {}, notes = {}, alerts = {}, players = {}, usable = {}, police = {} }

-- ---------------------------------------------------------------- vecteurs
local V = {}
V.__index = V
V.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__add = function(a, b) return vector3(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end

-- ---------------------------------------------------------------- fils et temps simulés
local BASE_TIME = 1767225600
local realTime = os.time
os.time = function(t) if t then return realTime(t) end return BASE_TIME + math.floor(SIM.now / 1000) end
function GetGameTimer() return SIM.now end
function CreateThread(fn)
    local co = coroutine.create(fn)
    SIM.threads[#SIM.threads + 1] = { co = co, wake = SIM.now }
end
Citizen = { CreateThread = CreateThread }
function Wait(ms) coroutine.yield(ms or 0) end
function SetTimeout(ms, fn) CreateThread(function() Wait(ms) fn() end) end
-- Fait avancer l'horloge simulée en exécutant les fils dans l'ordre
function SIM.run(ms)
    local target = SIM.now + (ms or 0)
    while true do
        local best
        for _, t in ipairs(SIM.threads) do
            if coroutine.status(t.co) ~= 'dead' and (not best or t.wake < best.wake) then best = t end
        end
        if not best or best.wake > target then break end
        if best.wake > SIM.now then SIM.now = best.wake end
        local ok, d = coroutine.resume(best.co)
        if not ok then error('fil : ' .. tostring(d)) end
        best.wake = SIM.now + math.max(1, tonumber(d) or 0)
    end
    SIM.now = target
end

-- ---------------------------------------------------------------- événements
function RegisterNetEvent(name, fn) if fn then AddEventHandler(name, fn) end end
function AddEventHandler(name, fn) SIM.events[name] = SIM.events[name] or {} table.insert(SIM.events[name], fn) end
function TriggerEvent(name, ...) for _, fn in ipairs(SIM.events[name] or {}) do fn(...) end end
function TriggerClientEvent(name, target, ...)
    local list = SIM.client[name] or {}
    list[#list + 1] = { target = target, args = { ... } }
    SIM.client[name] = list
end
-- Appel client → serveur (source = src)
function SIM.fire(src, name, ...)
    for _, fn in ipairs(SIM.events[name] or {}) do
        source = src
        fn(...)
    end
    source = nil
end
-- Rappel trafic:cb : renvoie les 2 valeurs de réponse
function SIM.call(src, name, ...)
    SIM.now = SIM.now + 200            -- anti-spam de 150 ms
    local before = #(SIM.client['trafic:cbr'] or {})
    SIM.fire(src, 'trafic:cb', name, 1, ...)
    local list = SIM.client['trafic:cbr'] or {}
    assert(#list == before + 1, 'pas de réponse pour ' .. name)
    local r = list[#list].args
    return r[2], r[3]
end
function RegisterCommand() end
function GetCurrentResourceName() return 'elyzea_trafic' end
function GetResourceState(res) if res == 'elyzea_police' or res == 'elyzea_illegal' then return 'started' end return 'missing' end
function IsPlayerAceAllowed() return false end
function GetPlayerName(src) return 'Joueur' .. src end
function StopResource() return true end
function joaat(s) local h = 0 for i = 1, #tostring(s) do h = (h * 31 + tostring(s):byte(i)) % 4294967296 end return h end
GetHashKey = joaat
function GetSelectedPedWeapon(ped) local p = SIM.players[ped - 1000] return p and (p.weapon or joaat('WEAPON_UNARMED')) or 0 end

-- ---------------------------------------------------------------- joueurs
function SIM.addPlayer(src, cid, x, y, z)
    SIM.players[src] = { cid = cid, pos = vector3(x, y, z), money = { cash = 50000, bank = 200000 }, inv = {}, health = 200, state = {} }
end
function SIM.move(src, x, y, z) SIM.players[src].pos = vector3(x, y, z) end
function GetPlayerPed(src) return SIM.players[tonumber(src)] and (1000 + src) or 0 end
function GetEntityCoords(ped) local p = SIM.players[ped - 1000] return p and p.pos end
function GetEntityHealth(ped) local p = SIM.players[ped - 1000] return p and p.health or 0 end
function Player(src) return { state = SIM.players[src] and SIM.players[src].state or {} } end
function GetPlayers() local o = {} for s in pairs(SIM.players) do o[#o + 1] = tostring(s) end return o end

-- ---------------------------------------------------------------- inventaire (comme elyzea_inventory)
SIM.items = {}
SIM.stashes = {}
local function deepEq(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= 'table' then return a == b end
    for k, v in pairs(a) do if not deepEq(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function matches(meta, want)
    if not want then return true end
    meta = meta or {}
    for k, v in pairs(want) do if not deepEq(meta[k], v) then return false end end
    return true
end
local function invOf(target)
    if type(target) == 'string' then SIM.stashes[target] = SIM.stashes[target] or {} return SIM.stashes[target] end
    return SIM.players[target] and SIM.players[target].inv
end
local function copy(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local Inv = {}
function Inv:Items(name) return SIM.items[name] end
function Inv:GetItemCount(target, name, meta)
    local n = 0
    for _, it in pairs(invOf(target) or {}) do if it.name == name and matches(it.metadata, meta) then n = n + it.count end end
    return n
end
function Inv:Search(target, _, name, meta)
    local out = {}
    local slots = {}
    for slot in pairs(invOf(target) or {}) do slots[#slots + 1] = slot end
    table.sort(slots)
    for _, slot in ipairs(slots) do
        local it = invOf(target)[slot]
        if it.name == name and matches(it.metadata, meta) then
            out[#out + 1] = { name = it.name, count = it.count, slot = slot, metadata = copy(it.metadata),
                              label = (it.metadata and it.metadata.label) or (SIM.items[name] or {}).label }
        end
    end
    return out
end
function Inv:GetSlot(target, slot)
    local it = (invOf(target) or {})[slot]
    if not it then return nil end
    return { name = it.name, count = it.count, slot = slot, metadata = copy(it.metadata), label = (it.metadata and it.metadata.label) or SIM.items[it.name].label }
end
function Inv:AddItem(target, name, count, meta)
    if not SIM.items[name] then return false end
    local inv = invOf(target)
    if not inv then return false end
    count = math.floor(count)
    for _, it in pairs(inv) do
        if it.name == name and deepEq(it.metadata or {}, meta or {}) then it.count = it.count + count return true end
    end
    local slot = 1
    while inv[slot] do slot = slot + 1 end
    inv[slot] = { name = name, count = count, metadata = copy(meta) or {} }
    return true
end
function Inv:RemoveItem(target, name, count, meta, slot)
    local inv = invOf(target)
    if not inv then return false end
    if slot then
        local it = inv[slot]
        if not it or it.name ~= name or it.count < count or not matches(it.metadata, meta) then return false end
        it.count = it.count - count
        if it.count <= 0 then inv[slot] = nil end
        return true
    end
    if Inv:GetItemCount(target, name, meta) < count then return false end
    local left = count
    for s, it in pairs(inv) do
        if left <= 0 then break end
        if it.name == name and matches(it.metadata, meta) then
            local n = math.min(left, it.count)
            it.count, left = it.count - n, left - n
            if it.count <= 0 then inv[s] = nil end
        end
    end
    return true
end
function Inv:CanCarryItems() return not SIM.full end
function Inv:CanCarryItem() return not SIM.full end
function Inv:RegisterUsableItem(name, cb) SIM.usable[name] = cb end
function Inv:RegisterStash() end
function Inv:RegisterStashAccess(prefix, cb) SIM.stashAccess = cb end
function Inv:GetStashItems(id)
    local out = {}
    for slot, it in pairs(invOf(id)) do out[#out + 1] = { name = it.name, count = it.count, slot = slot, metadata = copy(it.metadata) } end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end
function Inv:RegisterShop() end
function Inv:OpenInventory() return true end

local Core = {}
function Core:GetCitizenId(src) return SIM.players[src] and SIM.players[src].cid end
function Core:GetCharName(src) return 'Perso ' .. src end
function Core:GetSourceByCitizenId(cid) for s, p in pairs(SIM.players) do if p.cid == cid then return s end end end
function Core:GetMoney(src, kind) return SIM.players[src].money[kind] or 0 end
function Core:AddMoney(src, kind, n) local m = SIM.players[src].money m[kind] = (m[kind] or 0) + n return true end
function Core:RemoveMoney(src, kind, n) local m = SIM.players[src].money if (m[kind] or 0) < n then return false end m[kind] = m[kind] - n return true end
function Core:Notify(src, msg, kind) SIM.notes[#SIM.notes + 1] = { src = src, msg = msg, kind = kind } end
function Core:IsLoggedIn() return true end

local Police = {}
function Police:IsPolice(src) return SIM.police[src] == true end
function Police:GetOnDutyCount() local n = 0 for _ in pairs(SIM.police) do n = n + 1 end return n end
function Police:SendAlert(kind, pos, title, desc) SIM.alerts[#SIM.alerts + 1] = { kind = kind, pos = pos, title = title, desc = desc } end

-- groupes illégaux (elyzea_illegal) : SIM.groups[src] = { id, label, perms = { trafic_dealers = true } }
SIM.groups = {}
local Illegal = {}
function Illegal:GetPlayerGroup(src) local g = SIM.groups[src] return g and { id = g.id, label = g.label } end
function Illegal:HasGroupPermission(src, perm) local g = SIM.groups[src] return g ~= nil and (g.perms or {})[perm] == true end
function Illegal:GetGroupInfo(id) for _, g in pairs(SIM.groups) do if g.id == id then return { id = id, label = g.label } end end end
function Illegal:GetGroupOnline(id) local o = {} for s, g in pairs(SIM.groups) do if g.id == id and SIM.players[s] then o[#o + 1] = { src = s } end end return o end

exports = setmetatable({ elyzea_core = Core, elyzea_inventory = Inv, elyzea_police = Police, elyzea_illegal = Illegal, elyzea_ems = { RecordConsumption = function() end } },
    { __call = function() end })

-- ---------------------------------------------------------------- objets connus (comme elyzea_inventory/shared/items.lua)
for _, n in ipairs({ 'weed_raw', 'meth_raw', 'coke_raw', 'weed_product', 'meth_product', 'coke_product', 'burner_phone', 'trafic_mixer',
    'trafic_oven', 'trafic_press', 'trafic_shelf', 'coca_seed', 'trafic_acid', 'energy_drink', 'gasoline', 'iodine', 'mouthwash', 'battery',
    'weed_seed', 'plant_pot', 'grow_lamp', 'fertilizer', 'water', 'cola', 'painkiller', 'donut', 'coca_leaf', 'meth_chemicals', 'black_money' }) do
    SIM.items[n] = { label = n }
end
