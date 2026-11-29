-- =====================================================================
--  ELYZEA K9 - CLIENT : menu ALT (elyzea_police, fournisseur « k9: »)
--  ALT sur son chien : ordres rapides ; ALT sur le chien d'un autre : sa médaille.
-- =====================================================================
-- Fournisseur du menu ALT de la police (même ressource) : appelé directement par client/alt.lua (direct = 'K9Alt')
K9Alt = {}
local function Export(name, fn) K9Alt[name] = fn end
local function info(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    if K9C.dog and K9C.dog.ped == ent then return { mine = true, title = ('Mon chien · %s'):format(K9C.dog.name) } end
    local st = Entity(ent).state.k9
    if type(st) == 'table' then return { mine = false, title = ('Chien K9 · %s'):format(st.name or '?'), data = st } end
end

Export('AltTarget', function(ent) local t = info(ent) return t and t.title or nil end)
Export('AltNearby', function()
    local d = K9C.dog
    if d and DoesEntityExist(d.ped) and #(GetEntityCoords(d.ped) - GetEntityCoords(PlayerPedId())) <= 3.0 then return d.ped, ('Mon chien · %s'):format(d.name) end
end)
Export('AltOptions', function(ctx)
    local t = info(ctx and ctx.entity)
    if not t then return {} end
    if not t.mine then return { { id = 'info', label = 'Lire la médaille', icon = 'info' } } end
    local inVeh = K9C.dog and K9C.dog.veh
    return {
        inVeh and { id = 'unload', label = 'Faire descendre', icon = 'out' } or { id = 'load', label = 'Monter dans le véhicule', icon = 'in' },
        { id = 'follow', label = 'Au pied', icon = 'follow' },
        { id = 'stay', label = 'Reste', icon = 'stay' },
        { id = 'sit', label = 'Assis', icon = 'sit' },
        { id = 'lie', label = 'Couché', icon = 'lie' },
        { id = 'defend', label = 'Défends-moi', icon = 'shield' },
        { id = 'reward', label = 'Récompenser', icon = 'heart' },
        { id = 'target', label = 'Mode ciblage', icon = 'target' },
        { id = 'menu', label = 'Ouvrir le menu du chien', icon = 'menu' },
        { id = 'store', label = 'Renvoyer au chenil', icon = 'out' },
    }
end)
Export('AltSelect', function(id, ctx)
    local t = info(ctx and ctx.entity) or (K9C.dog and info(K9C.dog.ped))
    if not t then return end
    CreateThread(function()
        if not t.mine then
            local st = t.data or {}
            return K9C.Notify(('Médaille : « %s » — %s.'):format(st.name or '?', st.side == 'police' and 'chien de la police' or 'chien'), 'inform')
        end
        if id == 'load' then K9C.LoadVehicle()
        elseif id == 'unload' then K9C.UnloadVehicle()
        elseif id == 'reward' then K9C.Reward()
        elseif id == 'target' then K9C.StartTarget()
        elseif id == 'menu' then K9C.OpenMenu()
        elseif id == 'store' then K9C.StoreDog()
        else K9C.Order(id) end
    end)
end)
