-- =========================================================
--  FEUX D'ARTIFICE - SERVEUR (permission « fireworks_manage »)
--  Onglet « Feux d'artifice » : tir rapide ou spectacle programmé (étapes minutées),
--  à l'endroit choisi (devant soi, sur soi, lieu enregistré, au-dessus d'un joueur),
--  bouquets de styles différents, symboles (cœur, étoile…), texte écrit dans le ciel.
--  Le serveur valide tout puis envoie le spectacle aux joueurs ; chaque joueur le joue
--  chez lui (particules du jeu + bruit des explosions selon sa distance) : aucune entité
--  réseau, aucune explosion réelle (ni dégâts, ni anti-cheat).
--  Sauvegarde : data/fireworks.json (spectacles et lieux).
-- =========================================================
local AM = AdminMenu
local FW = Storage.load('fireworks', { shows = {}, spots = {}, seq = 0 })
FW.shows, FW.spots, FW.seq = FW.shows or {}, FW.spots or {}, tonumber(FW.seq) or 0

local STYLES = { 'bouquet', 'etoile', 'pluie', 'traine', 'anneau', 'spirale', 'rafale', 'palmier', 'crepitant', 'fontaine',
    -- feux créés pour Elyzea (plusieurs couches d'effets)
    'chrysantheme', 'pivoine', 'saule', 'double_anneau', 'crossette', 'scintillant', 'cascade', 'arc_en_ciel', 'tourbillon', 'bombe', 'comete' }
local SYMBOLS = { 'coeur', 'etoile', 'cercle', 'smiley', 'losange', 'fleur', 'eclair', 'couronne', 'fleche', 'note' }
local KINDS = { burst = true, volley = true, symbol = true, text = true, fountain = true }
local LIMITS = { steps = 80, duration = 900, text = 24, minH = 25, maxH = 350, range = 1500, maxSize = 4 }
local set = function(list) local s = {} for _, k in ipairs(list) do s[k] = true end return s end
local STYLE_OK, SYMBOL_OK = set(STYLES), set(SYMBOLS)

-- Spectacles tout prêts (toujours disponibles, non supprimables)
local PRESETS = {
    { id = 'preset_classique', name = 'Spectacle classique (1 min)', preset = true, steps = {
        { t = 0, kind = 'volley', style = 'bouquet', color = 'multi', height = 90, size = 1, count = 3, spread = 40 },
        { t = 4, kind = 'burst', style = 'anneau', color = '#ff3b3b', height = 110, size = 1.2 },
        { t = 6, kind = 'burst', style = 'anneau', color = '#3b82f6', height = 110, size = 1.2, x = -30 },
        { t = 6, kind = 'burst', style = 'anneau', color = '#ffffff', height = 110, size = 1.2, x = 30 },
        { t = 10, kind = 'volley', style = 'pluie', color = '#ffd166', height = 100, size = 1, count = 5, spread = 60 },
        { t = 16, kind = 'symbol', symbol = 'etoile', color = '#ffd166', height = 120, size = 1 },
        { t = 22, kind = 'volley', style = 'spirale', color = 'multi', height = 95, size = 1, count = 4, spread = 50 },
        { t = 28, kind = 'fountain', style = 'fontaine', color = '#ffd166', height = 0, size = 1, count = 5, spread = 40 },
        { t = 32, kind = 'volley', style = 'palmier', color = '#22c55e', height = 105, size = 1.1, count = 3, spread = 45 },
        { t = 40, kind = 'symbol', symbol = 'coeur', color = '#ff4d8d', height = 120, size = 1 },
        { t = 48, kind = 'volley', style = 'rafale', color = 'multi', height = 100, size = 1.2, count = 8, spread = 80 },
        { t = 52, kind = 'volley', style = 'crepitant', color = '#ffffff', height = 115, size = 1.3, count = 10, spread = 90 },
    } },
    { id = 'preset_amour', name = 'Déclaration d\'amour', preset = true, steps = {
        { t = 0, kind = 'volley', style = 'bouquet', color = '#ff4d8d', height = 90, size = 1, count = 3, spread = 30 },
        { t = 4, kind = 'symbol', symbol = 'coeur', color = '#ff2d55', height = 140, size = 1.4 },
        { t = 10, kind = 'text', text = 'JE T\'AIME', color = '#ff4d8d', height = 150, size = 1.2 },
        { t = 18, kind = 'volley', style = 'pluie', color = '#ffd166', height = 100, size = 1, count = 5, spread = 60 },
    } },
    { id = 'preset_final', name = 'Grand final (45 s)', preset = true, steps = {
        { t = 0, kind = 'burst', style = 'comete', color = '#00e5ff', height = 160, size = 1.3 },
        { t = 3, kind = 'volley', style = 'chrysantheme', color = 'multi', height = 140, size = 1.3, count = 4, spread = 90 },
        { t = 8, kind = 'burst', style = 'arc_en_ciel', color = 'multi', height = 170, size = 1.4 },
        { t = 12, kind = 'volley', style = 'saule', color = '#ffd166', height = 160, size = 1.4, count = 5, spread = 120 },
        { t = 18, kind = 'burst', style = 'tourbillon', color = '#a855f7', height = 150, size = 1.4 },
        { t = 22, kind = 'volley', style = 'crossette', color = 'multi', height = 140, size = 1.2, count = 6, spread = 110 },
        { t = 27, kind = 'volley', style = 'double_anneau', color = 'multi', height = 160, size = 1.4, count = 4, spread = 100 },
        { t = 31, kind = 'volley', style = 'scintillant', color = '#ffffff', height = 170, size = 1.4, count = 6, spread = 130 },
        { t = 35, kind = 'volley', style = 'pivoine', color = 'multi', height = 150, size = 1.5, count = 10, spread = 150 },
        { t = 38, kind = 'burst', style = 'bombe', color = '#ffd166', height = 200, size = 2.2 },
        { t = 39.5, kind = 'burst', style = 'bombe', color = '#ff3b3b', height = 190, size = 2, x = -60 },
        { t = 39.5, kind = 'burst', style = 'bombe', color = '#3b82f6', height = 190, size = 2, x = 60 },
    } },
    { id = 'preset_nouvel_an', name = 'Bonne année', preset = true, steps = {
        { t = 0, kind = 'volley', style = 'cascade', color = 'multi', height = 140, size = 1.2, count = 3, spread = 80 },
        { t = 5, kind = 'text', text = 'BONNE ANNEE', color = '#ffd166', height = 160, size = 1.2 },
        { t = 14, kind = 'volley', style = 'chrysantheme', color = 'multi', height = 150, size = 1.4, count = 6, spread = 120 },
        { t = 20, kind = 'burst', style = 'bombe', color = 'multi', height = 200, size = 2.2 },
    } },
}

local function save() Storage.saveLater('fireworks', FW, 500) end
local function clean(s, max) return (tostring(s or ''):gsub('[%c<>"\\]', ''):gsub('^%s+', ''):gsub('%s+$', '')):sub(1, max or 40) end
local function num(v, mn, mx, def)
    v = tonumber(v)
    if not v or v ~= v then return def end
    return math.max(mn, math.min(mx, v))
end
local function color(c)
    c = tostring(c or ''):lower()
    if c == 'multi' then return 'multi' end
    if c:match('^#%x%x%x%x%x%x$') then return c end
    return '#ffd166'
end
-- Texte écrit dans le ciel : lettres, chiffres, quelques signes ; accents retirés, ♥ accepté
local ACC = { ['à'] = 'A', ['â'] = 'A', ['ä'] = 'A', ['é'] = 'E', ['è'] = 'E', ['ê'] = 'E', ['ë'] = 'E', ['î'] = 'I', ['ï'] = 'I', ['ô'] = 'O', ['ö'] = 'O',
    ['ù'] = 'U', ['û'] = 'U', ['ü'] = 'U', ['ç'] = 'C', ['À'] = 'A', ['É'] = 'E', ['È'] = 'E', ['Ê'] = 'E', ['Ç'] = 'C', ['Ô'] = 'O', ['Î'] = 'I', ['Û'] = 'U', ['♥'] = '*', ['❤'] = '*' }
local function skyText(s)
    s = tostring(s or '')
    for k, v in pairs(ACC) do s = s:gsub(k, v) end
    s = s:upper():gsub('[^A-Z0-9 %!%?%.%,%-%\'%+%*%&:]', '')
    return s:sub(1, LIMITS.text)
end

-- Étape validée (tout ce qui vient de l'interface est revérifié ici)
local function step(s)
    if type(s) ~= 'table' or not KINDS[s.kind] then return nil end
    local out = { t = num(s.t, 0, LIMITS.duration, 0), kind = s.kind, color = color(s.color), size = num(s.size, 0.4, LIMITS.maxSize, 1), x = num(s.x, -150, 150, 0) }
    out.height = s.kind == 'fountain' and 0 or num(s.height, LIMITS.minH, LIMITS.maxH, 100)
    if s.kind == 'burst' or s.kind == 'volley' or s.kind == 'fountain' then
        out.style = STYLE_OK[s.style] and s.style or (s.kind == 'fountain' and 'fontaine' or 'bouquet')
        out.count = (s.kind == 'burst') and 1 or math.floor(num(s.count, 1, 20, 5))
        out.spread = num(s.spread, 0, 150, 40)
    elseif s.kind == 'symbol' then
        out.symbol = SYMBOL_OK[s.symbol] and s.symbol or 'coeur'
    elseif s.kind == 'text' then
        out.text = skyText(s.text)
        if out.text:gsub('%s', '') == '' then return nil end
        out.write = s.write ~= false   -- les lettres apparaissent l'une après l'autre
    end
    return out
end
local function steps(list)
    local out = {}
    for _, s in ipairs(type(list) == 'table' and list or {}) do
        local v = step(s)
        if v then out[#out + 1] = v end
        if #out >= LIMITS.steps then break end
    end
    table.sort(out, function(a, b) return a.t < b.t end)
    return out
end
local function findShow(id)
    for _, p in ipairs(PRESETS) do if p.id == id then return p end end
    for _, s in ipairs(FW.shows) do if s.id == id then return s end end
end

-- Origine et cap du tir
local function origin(src, d)
    local ped = GetPlayerPed(src)
    if ped == 0 then return nil, 'Personnage introuvable.' end
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local where = tostring(d.where or 'front')
    if where == 'me' then return { x = c.x, y = c.y, z = c.z - 1.0, h = h } end
    if where == 'spot' then
        for _, s in ipairs(FW.spots) do if s.id == tonumber(d.spot) then return { x = s.x, y = s.y, z = s.z, h = s.h } end end
        return nil, 'Lieu enregistré introuvable.'
    end
    if where == 'player' then
        local t = tonumber(d.target)
        local tp = t and GetPlayerName(t) and GetPlayerPed(t) or 0
        if tp == 0 then return nil, 'Joueur introuvable (ID serveur).' end
        local tc = GetEntityCoords(tp)
        -- texte tourné vers le staff qui lance
        local hh = math.deg(math.atan(-(tc.x - c.x), tc.y - c.y)) % 360
        return { x = tc.x, y = tc.y, z = tc.z - 1.0, h = hh }
    end
    -- Devant moi : à X m dans la direction où je regarde (le texte se lit depuis ma place)
    local dist = num(d.distance, 30, 400, 120)
    local r = math.rad(h)
    return { x = c.x - math.sin(r) * dist, y = c.y + math.cos(r) * dist, z = c.z - 1.0, h = h }
end

local seqShow = 0
local playing = nil   -- { id, name, by, until }
AM.Actions.fireworks = { perm = 'fireworks_manage', fn = function(src, d)
    local name = tostring(d.name or '')
    local data = type(d.data) == 'table' and d.data or {}
    if name == 'launch' then
        if not AM.rateLimit(src, 'fireworks', 1, 2500) then return AM.notify(src, 'Doucement : un tir toutes les 2 secondes.', 'error') end
        local list, label
        if data.showId then
            local s = findShow(tostring(data.showId))
            if not s then return AM.notify(src, 'Spectacle introuvable.', 'error') end
            list, label = steps(s.steps), s.name
        else
            list, label = steps(data.steps), clean(data.label, 60)
        end
        if #list == 0 then return AM.notify(src, 'Rien à tirer : ajoute au moins une étape valable.', 'error') end
        local o, why = origin(src, data)
        if not o then return AM.notify(src, why, 'error') end
        seqShow = seqShow + 1
        local dur = list[#list].t + 8
        playing = { id = seqShow, name = label ~= '' and label or 'Tir', by = AM.pname(src), ends = os.time() + math.ceil(dur) }
        TriggerClientEvent('adminmenu:fw:play', -1, { id = seqShow, o = o, steps = list, range = LIMITS.range })
        AM.notify(src, ('🎆 %s : c\'est parti (%d étape(s), %d s).'):format(playing.name, #list, math.ceil(dur)), 'success')
        AM.addLog(src, 'Feux d\'artifice', ('%s · %d étape(s) · %.0f, %.0f, %.0f'):format(playing.name, #list, o.x, o.y, o.z))
        return
    end
    if name == 'stop' then
        TriggerClientEvent('adminmenu:fw:stop', -1)
        playing = nil
        return AM.notify(src, 'Feux d\'artifice arrêtés pour tout le monde.', 'success')
    end
    if name == 'show_save' then
        local list = steps(data.steps)
        local nm = clean(data.label, 60)
        if nm == '' then return AM.notify(src, 'Donne un nom au spectacle.', 'error') end
        if #list == 0 then return AM.notify(src, 'Le spectacle est vide.', 'error') end
        local s = data.id and findShow(tostring(data.id))
        if s and s.preset then s = nil end
        if s then s.name, s.steps, s.by = nm, list, AM.pname(src)
        else
            FW.seq = FW.seq + 1
            s = { id = 'show_' .. FW.seq, name = nm, steps = list, by = AM.pname(src) }
            FW.shows[#FW.shows + 1] = s
        end
        save()
        AM.sendData(src)
        return AM.notify(src, ('Spectacle « %s » enregistré (%d étape(s)).'):format(nm, #list), 'success')
    end
    if name == 'show_delete' then
        for i, s in ipairs(FW.shows) do if s.id == tostring(data.id) then table.remove(FW.shows, i) save() AM.sendData(src) return AM.notify(src, 'Spectacle supprimé.', 'success') end end
        return AM.notify(src, 'Spectacle introuvable (les spectacles tout prêts ne se suppriment pas).', 'error')
    end
    if name == 'spot_save' then
        local nm = clean(data.label, 40)
        if nm == '' then return AM.notify(src, 'Donne un nom au lieu.', 'error') end
        local ped = GetPlayerPed(src)
        local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
        FW.seq = FW.seq + 1
        FW.spots[#FW.spots + 1] = { id = FW.seq, name = nm, x = c.x, y = c.y, z = c.z - 1.0, h = h }
        save()
        AM.sendData(src)
        return AM.notify(src, ('Lieu « %s » enregistré (tourné comme toi : le texte se lira depuis cette direction).'):format(nm), 'success')
    end
    if name == 'spot_delete' then
        for i, s in ipairs(FW.spots) do if s.id == tonumber(data.id) then table.remove(FW.spots, i) save() AM.sendData(src) return AM.notify(src, 'Lieu supprimé.', 'success') end end
        return
    end
end }

table.insert(AM.DataHooks, function(src, data)
    if not AM.hasPerm(src, 'fireworks_manage') then return end
    local shows = {}
    for _, p in ipairs(PRESETS) do shows[#shows + 1] = p end
    for _, s in ipairs(FW.shows) do shows[#shows + 1] = s end
    data.fireworks = { shows = shows, spots = FW.spots, styles = STYLES, symbols = SYMBOLS, limits = LIMITS,
        playing = playing and playing.ends > os.time() and playing or nil }
end)

-- Pour les tests hors jeu
AdminFireworks = { step = step, steps = steps, skyText = skyText, origin = origin, data = FW }
