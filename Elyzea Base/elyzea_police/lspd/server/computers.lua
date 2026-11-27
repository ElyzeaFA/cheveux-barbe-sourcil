-- =====================================================================
--  LSPD ELYZEA - ordinateurs (points d'accès à la base centrale, §2.1)
--  · Points créés depuis /lspd_admin (table lspd_computers)
--  · + PC posés avec l'éditeur d'admin_menu (props au rôle « police_pc »)
--  Un ordinateur n'est lié à aucun compte : seulement un accès à la base.
-- =====================================================================
L.computers = {}   -- [id texte] = { id, name, x, y, z, radius, enabled, sections, minLevel, requireDuty, description, source }

local function Publish()
    local pub = {}
    for _, c in pairs(L.computers) do
        if c.enabled then pub[#pub + 1] = { id = c.id, name = c.name, x = c.x, y = c.y, z = c.z, radius = c.radius } end
    end
    table.sort(pub, function(a, b) return a.id < b.id end)
    GlobalState.lspdComputers = pub
end
L.PublishComputers = Publish

local function EditorProps()
    if not LspdConfig.Computers.useEditorProps or GetResourceState('admin_menu') ~= 'started' then return {} end
    local ok, list = pcall(function() return exports.admin_menu:GetPropsByRole('police_pc') end)
    return ok and type(list) == 'table' and list or {}
end

function L.LoadComputers()
    L.computers = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `lspd_computers`') or {}) do
        local id = 'db:' .. r.id
        L.computers[id] = { id = id, dbId = r.id, name = r.name, x = r.x + 0.0, y = r.y + 0.0, z = r.z + 0.0, radius = tonumber(r.radius) or LspdConfig.Computers.defaultRadius,
            enabled = r.enabled == 1 or r.enabled == true, sections = L.Decode(r.sections, {}), minLevel = tonumber(r.min_level) or 0,
            requireDuty = r.require_duty == 1 or r.require_duty == true, description = r.description, source = 'admin' }
    end
    -- Réglages des PC de l'éditeur (nom, sections…) gardés dans les réglages
    local over = L.Setting('editorComputers') or {}
    for _, p in ipairs(EditorProps()) do
        local id = 'prop:' .. tostring(p.id)
        local o = over[id] or {}
        L.computers[id] = { id = id, name = o.name or ('PC Police #' .. tostring(p.id)), x = p.x + 0.0, y = p.y + 0.0, z = p.z + 0.0,
            radius = tonumber(o.radius) or LspdConfig.Computers.defaultRadius, enabled = o.enabled ~= false, sections = o.sections or {}, minLevel = tonumber(o.minLevel) or 0,
            requireDuty = o.requireDuty == true, description = o.description or 'Posé avec l\'éditeur de map', source = 'editor' }
    end
    Publish()
end

AddEventHandler('adminmenu:propsChanged', function() SetTimeout(300, function() if L.ready then L.LoadComputers() end end) end)
AddEventHandler('onResourceStart', function(res) if res == 'admin_menu' and L.ready then SetTimeout(3000, L.LoadComputers) end end)

function L.ComputerList()
    local list = {}
    for _, c in pairs(L.computers) do list[#list + 1] = c end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- Accès d'un agent à un ordinateur (vérifié à l'ouverture ET à chaque requête)
function L.ComputerAccess(src, id, ctx)
    local c = L.computers[tostring(id or '')]
    if not c then return false, 'Ordinateur inconnu.' end
    if not c.enabled then return false, 'Cet ordinateur est hors service.' end
    local pos = L.Coords(src)
    if not pos or #(pos - vector3(c.x, c.y, c.z)) > (c.radius or 1.6) + 1.0 then return false, 'Trop loin de l\'ordinateur.' end
    if ctx then
        if (c.minLevel or 0) > 0 and (ctx.level or 0) < c.minLevel and not ctx.caps.global then return false, 'Votre grade ne donne pas accès à cet ordinateur.' end
        if c.sections and #c.sections > 0 and not ctx.caps.global and not L.Has(c.sections, ctx.section) then
            return false, 'Ordinateur réservé à : ' .. table.concat(c.sections, ', ') .. '.'
        end
        if c.requireDuty then
            local ok, duty = pcall(function() return PoliceLspd.IsOnDuty(src) end)
            if not (ok and duty == true) then return false, 'Prenez votre service pour utiliser cet ordinateur.' end
        end
    end
    return true, c
end
