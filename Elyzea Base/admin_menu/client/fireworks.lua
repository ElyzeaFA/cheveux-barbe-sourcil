-- =========================================================
--  FEUX D'ARTIFICE - CLIENT
--  Chaque joueur joue le spectacle chez lui : particules du jeu (fusées, bouquets,
--  points lumineux qui dessinent un symbole ou du texte dans le ciel) et bruit
--  des explosions, avec le retard et le volume de la distance (le son voyage à 343 m/s).
--  Aucune entité réseau, aucune explosion réelle.
-- =========================================================
local SPEED_OF_SOUND = 343.0
local current = nil          -- id du spectacle en cours (nil = aucun)
local assetsReady = {}

-- Effets du jeu (dossier de particules, nom)
local RAW = {
    burst  = { 'proj_indep_firework_v2', 'scr_firework_indep_burst_rwb' },
    ring   = { 'proj_indep_firework_v2', 'scr_firework_indep_ring_burst_rwb' },
    spiral = { 'proj_indep_firework_v2', 'scr_firework_indep_spiral_burst_rwb' },
    rep    = { 'proj_indep_firework_v2', 'scr_firework_indep_repeat_burst_rwb' },
    star   = { 'scr_indep_fireworks', 'scr_indep_firework_starburst' },
    trail  = { 'scr_indep_fireworks', 'scr_indep_firework_trailburst' },
    shot   = { 'scr_indep_fireworks', 'scr_indep_firework_shotburst' },
    xburst = { 'proj_xmas_firework', 'scr_firework_xmas_burst_rgw' },
    xrep   = { 'proj_xmas_firework', 'scr_firework_xmas_repeat_burst_rgw' },
    fount  = { 'scr_indep_fireworks', 'scr_indep_firework_fountain' },
}
local LAUNCH = { 'scr_indep_fireworks', 'scr_indep_firework_trail_spawn', 1.4 }
-- Tous les bouquets sont agrandis : plus gros, visibles de beaucoup plus loin
local BOOST = 2.4
-- Point lumineux des symboles, du texte, des paillettes et de la traînée des fusées
local DOT = { 'scr_indep_fireworks', 'scr_indep_firework_starburst', 0.42 }
local DOT_SPACING = 3.4      -- mètres entre deux points à la taille 1
local RAINBOW = { '#ff3b3b', '#ff9f1c', '#ffd166', '#22c55e', '#00e5ff', '#3b82f6', '#a855f7' }

local function Asset(name)
    if assetsReady[name] then return true end
    RequestNamedPtfxAsset(name)
    local t = GetGameTimer() + 4000
    while not HasNamedPtfxAssetLoaded(name) and GetGameTimer() < t do Wait(20) end
    assetsReady[name] = HasNamedPtfxAssetLoaded(name)
    return assetsReady[name]
end

local function Rgb(c)
    if c == 'multi' then
        local pal = { { 1, .25, .25 }, { .25, .55, 1 }, { 1, .85, .3 }, { .3, 1, .45 }, { 1, .35, .85 }, { 1, 1, 1 } }
        local p = pal[math.random(#pal)]
        return p[1], p[2], p[3]
    end
    local r, g, b = tostring(c):match('#(%x%x)(%x%x)(%x%x)')
    if not r then return 1, .85, .3 end
    return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

local function Fx(def, x, y, z, scale, c)
    if not Asset(def[1]) then return end
    UseParticleFxAssetNextCall(def[1])
    local r, g, b = Rgb(c)
    SetParticleFxNonLoopedColour(r, g, b)
    StartParticleFxNonLoopedAtCoord(def[2], x + 0.0, y + 0.0, z + 0.0, 0.0, 0.0, 0.0, (def[3] or 1.0) * (scale or 1.0), false, false, false)
end

-- Bruit à la position (x, y, z) : retard et volume selon la distance du joueur
local function Sound(kind, x, y, z, loud)
    local d = #(GetEntityCoords(PlayerPedId()) - vector3(x, y, z))
    local maxD = kind == 'whistle' and 350.0 or (kind == 'big' and 1800.0 or 1400.0)
    if d > maxD then return end
    local vol = (1.0 - d / maxD) ^ 1.4 * (loud or 1.0)
    if vol < 0.02 then return end
    SendNUIMessage({ action = 'fwSound', kind = kind, vol = math.min(1.0, vol), delay = math.floor(d / SPEED_OF_SOUND * 1000), dist = math.floor(d) })
end

-- Éclair de lumière : le ciel et le sol s'éclairent de la couleur du bouquet (bien visible de nuit)
local function Flash(x, y, z, c, size, ms)
    local r, g, b = Rgb(c)
    r, g, b = math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)
    ms = ms or 500
    CreateThread(function()
        local t0 = GetGameTimer()
        while GetGameTimer() - t0 < ms do
            local k = 1.0 - (GetGameTimer() - t0) / ms
            DrawLightWithRange(x + 0.0, y + 0.0, z + 0.0, r, g, b, 140.0 * size, 25.0 * k)
            Wait(0)
        end
    end)
end

-- ---------------------------------------------------------
-- Police de caractères 5 × 7 (écriture dans le ciel)
-- ---------------------------------------------------------
local FONT = {
    A = { '01110', '10001', '10001', '11111', '10001', '10001', '10001' }, B = { '11110', '10001', '10001', '11110', '10001', '10001', '11110' },
    C = { '01111', '10000', '10000', '10000', '10000', '10000', '01111' }, D = { '11110', '10001', '10001', '10001', '10001', '10001', '11110' },
    E = { '11111', '10000', '10000', '11110', '10000', '10000', '11111' }, F = { '11111', '10000', '10000', '11110', '10000', '10000', '10000' },
    G = { '01111', '10000', '10000', '10011', '10001', '10001', '01111' }, H = { '10001', '10001', '10001', '11111', '10001', '10001', '10001' },
    I = { '11111', '00100', '00100', '00100', '00100', '00100', '11111' }, J = { '00111', '00010', '00010', '00010', '10010', '10010', '01100' },
    K = { '10001', '10010', '10100', '11000', '10100', '10010', '10001' }, L = { '10000', '10000', '10000', '10000', '10000', '10000', '11111' },
    M = { '10001', '11011', '10101', '10101', '10001', '10001', '10001' }, N = { '10001', '11001', '10101', '10011', '10001', '10001', '10001' },
    O = { '01110', '10001', '10001', '10001', '10001', '10001', '01110' }, P = { '11110', '10001', '10001', '11110', '10000', '10000', '10000' },
    Q = { '01110', '10001', '10001', '10001', '10101', '10010', '01101' }, R = { '11110', '10001', '10001', '11110', '10100', '10010', '10001' },
    S = { '01111', '10000', '10000', '01110', '00001', '00001', '11110' }, T = { '11111', '00100', '00100', '00100', '00100', '00100', '00100' },
    U = { '10001', '10001', '10001', '10001', '10001', '10001', '01110' }, V = { '10001', '10001', '10001', '10001', '10001', '01010', '00100' },
    W = { '10001', '10001', '10001', '10101', '10101', '11011', '10001' }, X = { '10001', '10001', '01010', '00100', '01010', '10001', '10001' },
    Y = { '10001', '10001', '01010', '00100', '00100', '00100', '00100' }, Z = { '11111', '00001', '00010', '00100', '01000', '10000', '11111' },
    ['0'] = { '01110', '10001', '10011', '10101', '11001', '10001', '01110' }, ['1'] = { '00100', '01100', '00100', '00100', '00100', '00100', '01110' },
    ['2'] = { '01110', '10001', '00001', '00010', '00100', '01000', '11111' }, ['3'] = { '11110', '00001', '00001', '01110', '00001', '00001', '11110' },
    ['4'] = { '00010', '00110', '01010', '10010', '11111', '00010', '00010' }, ['5'] = { '11111', '10000', '11110', '00001', '00001', '10001', '01110' },
    ['6'] = { '01110', '10000', '10000', '11110', '10001', '10001', '01110' }, ['7'] = { '11111', '00001', '00010', '00100', '01000', '01000', '01000' },
    ['8'] = { '01110', '10001', '10001', '01110', '10001', '10001', '01110' }, ['9'] = { '01110', '10001', '10001', '01111', '00001', '00001', '01110' },
    ['!'] = { '00100', '00100', '00100', '00100', '00100', '00000', '00100' }, ['?'] = { '01110', '10001', '00001', '00010', '00100', '00000', '00100' },
    ['.'] = { '00000', '00000', '00000', '00000', '00000', '00000', '00100' }, [','] = { '00000', '00000', '00000', '00000', '00000', '00100', '01000' },
    ['-'] = { '00000', '00000', '00000', '11111', '00000', '00000', '00000' }, ["'"] = { '00100', '00100', '01000', '00000', '00000', '00000', '00000' },
    ['+'] = { '00000', '00100', '00100', '11111', '00100', '00100', '00000' }, [':'] = { '00000', '00100', '00000', '00000', '00000', '00100', '00000' },
    ['&'] = { '01100', '10010', '10100', '01000', '10101', '10010', '01101' },
    ['*'] = { '00000', '01010', '11111', '11111', '01110', '00100', '00000' },   -- ♥
}
-- Points du texte, centrés : liste de { u, v, col } en « pixels » (col = colonne, pour l'écriture lettre par lettre)
local function TextPoints(text)
    local pts, col = {}, 0
    for ch in tostring(text):gmatch('.') do
        if ch == ' ' then col = col + 4
        else
            local g = FONT[ch]
            if g then
                for row = 1, 7 do
                    for c = 1, 5 do
                        if g[row]:sub(c, c) == '1' then pts[#pts + 1] = { u = col + c - 1, v = 7 - row, col = col + c - 1 } end
                    end
                end
                col = col + 6
            end
        end
    end
    local mx = 0
    for _, p in ipairs(pts) do if p.u > mx then mx = p.u end end
    local w = mx + 1
    for _, p in ipairs(pts) do p.u = p.u - mx / 2 end
    return pts, w
end

-- ---------------------------------------------------------
-- Symboles : contours en points (unité ≈ 1 « pixel »)
-- ---------------------------------------------------------
local function Ring(cx, cy, r, n, out, a0, a1)
    a0, a1 = a0 or 0, a1 or math.pi * 2
    for i = 0, n - 1 do
        local a = a0 + (a1 - a0) * i / (a1 == math.pi * 2 and n or (n - 1))
        out[#out + 1] = { u = cx + math.cos(a) * r, v = cy + math.sin(a) * r }
    end
end
local function Poly(pts, per, out)
    for i = 1, #pts do
        local a, b = pts[i], pts[i % #pts + 1]
        for k = 0, per - 1 do out[#out + 1] = { u = a[1] + (b[1] - a[1]) * k / per, v = a[2] + (b[2] - a[2]) * k / per } end
    end
end
local SHAPES = {
    coeur = function(o)
        for i = 0, 47 do
            local t = i / 48 * math.pi * 2
            o[#o + 1] = { u = 16 * math.sin(t) ^ 3 / 2.2, v = (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) / 2.2 }
        end
    end,
    etoile = function(o)
        local p = {}
        for i = 0, 9 do local r = (i % 2 == 0) and 9 or 3.8 local a = math.pi / 2 + i * math.pi / 5 p[#p + 1] = { math.cos(a) * r, math.sin(a) * r } end
        Poly(p, 5, o)
    end,
    cercle = function(o) Ring(0, 0, 8, 40, o) end,
    smiley = function(o)
        Ring(0, 0, 9, 40, o)
        Ring(-3.2, 3, 0.9, 5, o) Ring(3.2, 3, 0.9, 5, o)
        Ring(0, 0.5, 5.5, 11, o, math.pi * 1.15, math.pi * 1.85)
    end,
    losange = function(o) Poly({ { 0, 9 }, { 7, 0 }, { 0, -9 }, { -7, 0 } }, 9, o) end,
    fleur = function(o)
        for i = 0, 59 do local a = i / 60 * math.pi * 2 local r = 8 * math.abs(math.cos(2.5 * a)) + 1.5 o[#o + 1] = { u = math.cos(a) * r, v = math.sin(a) * r } end
    end,
    eclair = function(o) Poly({ { 1, 10 }, { -5, 0 }, { 0, 0 }, { -2, -10 }, { 5, 2 }, { 0, 2 } }, 5, o) end,
    couronne = function(o) Poly({ { -9, -5 }, { 9, -5 }, { 9, 5 }, { 4.5, 0 }, { 0, 7 }, { -4.5, 0 }, { -9, 5 } }, 5, o) end,
    fleche = function(o) Poly({ { -10, -1.5 }, { 3, -1.5 }, { 3, -5 }, { 10, 0 }, { 3, 5 }, { 3, 1.5 }, { -10, 1.5 } }, 4, o) end,
    note = function(o)
        Ring(-4, -6, 2.4, 12, o) Ring(5, -4, 2.4, 12, o)
        Poly({ { -1.6, -6 }, { -1.6, 7 }, { 7.4, 9 }, { 7.4, -4 } }, 7, o)
    end,
}

-- Monde : origine o = { x, y, z, h } ; u vers la droite (vu depuis l'endroit d'où l'on tire), v vers le haut
local function World(o, u, v, height)
    local r = math.rad(o.h or 0.0)
    local rx, ry = math.cos(r), math.sin(r)
    return o.x + rx * u, o.y + ry * u, o.z + height + v
end

-- ---------------------------------------------------------
-- Étapes
-- ---------------------------------------------------------
-- Une explosion : B = { x, y, z (centre), o (cap), s (étape), id } ; recettes en couches
local function Other(c) return c == 'multi' and 'multi' or RAINBOW[math.random(#RAINBOW)] end
local function Ctx(id, o, s, x, y, z)
    local r = math.rad(o.h or 0.0)
    local rx, ry = math.cos(r), math.sin(r)
    local size = s.size or 1
    local B = { size = size, other = Other(s.color) }
    -- couche : effet, décalage dans le plan (u à droite, v en haut, en mètres à la taille 1), échelle, couleur, retard
    function B.l(name, du, dv, mul, c, delay)
        local px, py, pz = x + rx * du * size, y + ry * du * size, z + dv * size
        local function go() if current == id then Fx(RAW[name], px, py, pz, size * BOOST * (mul or 1), c or s.color) end end
        if delay and delay > 0 then SetTimeout(delay, go) else go() end
    end
    -- paillettes : n petits éclats répartis dans le bouquet pendant « ms », qui retombent (fall < 0)
    function B.glitter(n, radius, ms, c, fall)
        for i = 1, n do
            local t = math.random(150, ms)
            local a, rr = math.random() * math.pi * 2, math.sqrt(math.random()) * 26 * radius
            local du, dv = math.cos(a) * rr, math.sin(a) * rr + (fall or 0) * 18 * t / ms
            local dw = (math.random() * 2 - 1) * 10
            SetTimeout(t, function()
                if current ~= id then return end
                Fx(DOT, x + (rx * du - ry * dw) * size, y + (ry * du + rx * dw) * size, z + dv * size, 0.55 * size, c or s.color)
            end)
        end
    end
    function B.sound(kind, delay, loud)
        SetTimeout(delay or 0, function() if current == id then Sound(kind, x, y, z, loud or 0.8) end end)
    end
    return B
end

-- Recettes : chaque feu est fait de plusieurs couches d'effets superposées
local RECIPES = {
    bouquet      = function(B) B.l('burst', 0, 0, 1.2) B.l('star', 0, 0, 0.7, nil, 150) end,
    etoile       = function(B) B.l('star', 0, 0, 1.5) B.l('star', 0, 0, 0.8, '#ffffff', 250) end,
    pluie        = function(B) B.l('trail', 0, 0, 1.4) B.glitter(18, 1.0, 2400, '#ffd166', -1.2) end,
    traine       = function(B) B.l('shot', 0, 0, 1.4) B.l('shot', 0, 0, 0.9, B.other, 300) end,
    anneau       = function(B) B.l('ring', 0, 0, 1.4) B.l('burst', 0, 0, 0.5, nil, 100) end,
    spirale      = function(B) B.l('spiral', 0, 0, 1.4) B.l('star', 0, 0, 0.5, '#ffffff', 200) end,
    rafale       = function(B) B.l('rep', 0, 0, 1.4) end,
    palmier      = function(B) B.l('xburst', 0, 0, 1.5) B.glitter(14, 0.9, 1800, nil, -1) end,
    crepitant    = function(B) B.l('xrep', 0, 0, 1.3) B.glitter(30, 1.2, 2000, '#ffffff', 0) B.sound('crackle', 300, 0.9) end,
    -- nouveaux feux
    chrysantheme = function(B) B.l('star', 0, 0, 1.8) B.l('ring', 0, 0, 1.2, B.other, 120) B.glitter(34, 1.3, 2200, '#ffffff', -0.3) end,
    pivoine      = function(B) B.l('burst', 0, 0, 1.7) B.l('xburst', 0, 0, 1.1, B.other, 200) B.l('star', 0, 0, 0.6, '#ffffff', 400) end,
    saule        = function(B) B.l('trail', 0, 0, 1.9, '#ffd166') B.glitter(45, 1.1, 3500, '#ffd166', -2.2) end,
    double_anneau = function(B) B.l('ring', 0, 0, 1.7) B.l('ring', 0, 0, 1.0, B.other, 250) end,
    crossette    = function(B)
        B.l('star', 0, 0, 1.0)
        for i = 0, 3 do local a = i * math.pi / 2 + math.pi / 4 B.l('burst', math.cos(a) * 20, math.sin(a) * 20, 0.9, B.other, 550) end
        B.sound('pop', 550, 0.9)
    end,
    scintillant  = function(B) B.l('star', 0, 0, 0.9, '#ffffff') B.glitter(60, 1.6, 2800, '#ffffff', -0.2) B.sound('crackle', 200, 1.0) end,
    cascade      = function(B)
        for i = 0, 4 do B.l('burst', (i - 2) * 11, -i * 10, 1.0, i % 2 == 0 and nil or B.other, i * 300) end
        B.sound('pop', 600, 0.8) B.sound('pop', 1200, 0.8)
    end,
    arc_en_ciel  = function(B)
        for i, col in ipairs(RAINBOW) do local a = (i - 1) / #RAINBOW * math.pi * 2 B.l('star', math.cos(a) * 24, math.sin(a) * 24, 1.0, col, (i - 1) * 90) end
        B.l('ring', 0, 0, 1.6, '#ffffff', 750)
    end,
    tourbillon   = function(B)
        for i = 0, 13 do local a = i / 14 * math.pi * 4 local r = 4 + i * 1.7 B.l('star', math.cos(a) * r, math.sin(a) * r, 0.5, nil, i * 70) end
        B.l('spiral', 0, 0, 1.4, B.other, 1000)
    end,
    bombe        = function(B)
        B.l('burst', 0, 0, 2.4) B.l('star', 0, 0, 2.0, B.other, 150) B.l('ring', 0, 0, 1.8, '#ffffff', 300)
        B.glitter(50, 2.0, 3000, '#ffd166', -0.8) B.sound('crackle', 500, 1.0)
    end,
    comete       = function(B) B.l('star', 0, 0, 0.9) B.glitter(20, 0.6, 1500, nil, -1.5) end,
}
local BIG = { bombe = true, chrysantheme = true, pivoine = true, double_anneau = true, saule = true }

local function Explode(id, o, s, x, y, z, style)
    local f = RECIPES[style] or RECIPES.bouquet
    f(Ctx(id, o, s, x, y, z))
    local size = s.size or 1
    Flash(x, y, z, s.color, size * (BIG[style] and 1.5 or 1.0), BIG[style] and 800 or 500)
    Sound(BIG[style] and 'big' or 'boom', x, y, z, 0.75 + 0.25 * size)
    if style ~= 'comete' then Sound('crackle', x, y, z, 0.6) end
end

-- Fusée : départ au sol, traînée d'étincelles qui monte, puis explosion
local function Rocket(id, o, s, offU, offFwd, style)
    local r = math.rad(o.h or 0.0)
    local bx, by = o.x + math.cos(r) * offU - math.sin(r) * (offFwd or 0), o.y + math.sin(r) * offU + math.cos(r) * (offFwd or 0)
    Fx(LAUNCH, bx, by, o.z + 0.5, 1.0, s.color)
    Sound('whistle', bx, by, o.z + 0.5, 0.8)
    local flight = 900 + s.height * 7
    local comet = style == 'comete'
    local stepMs = comet and 60 or 110
    for t = stepMs, flight - stepMs, stepMs do
        SetTimeout(t, function()
            if current ~= id then return end
            local k = t / flight
            Fx(DOT, bx, by, o.z + 1 + s.height * (1 - (1 - k) ^ 1.6), comet and 0.9 or 0.35, comet and s.color or '#ffd9a0')
        end)
    end
    SetTimeout(flight, function()
        if current ~= id then return end
        Explode(id, o, s, bx, by, o.z + s.height, style)
    end)
end

local function DrawPoints(id, o, s, pts, sweepMs)
    local scale = s.size or 1
    local sp = DOT_SPACING * scale
    -- fusée qui monte, puis le dessin apparaît (et reste allumé un moment : chaque point brille 3 fois)
    local cx, cy = World(o, (s.x or 0), 0, 0)
    Fx(LAUNCH, cx, cy, o.z + 0.5, 1.0, s.color)
    Sound('whistle', cx, cy, o.z + 0.5, 0.9)
    SetTimeout(900 + s.height * 7, function()
        if current ~= id then return end
        local x0, y0, z0 = World(o, (s.x or 0), 0, s.height)
        Sound('big', x0, y0, z0, 1.0)
        Sound('crackle', x0, y0, z0, 0.8)
        Flash(x0, y0, z0, s.color, scale * 1.6, 1500)
        local reps = #pts > 200 and 2 or 3
        for i, p in ipairs(pts) do
            local delay = sweepMs and (p.col or 0) * sweepMs or 0
            local x, y, z = World(o, (s.x or 0) + p.u * sp, p.v * sp, s.height)
            for k = 0, reps - 1 do
                local d = delay + k * 700
                local function pop()
                    if current ~= id then return end
                    Fx(DOT, x, y, z, scale, s.color)
                end
                if d > 0 then SetTimeout(d, pop) else pop() end
            end
            if i % 40 == 0 then Wait(0) end
        end
    end)
end

local function Play(id, o, s)
    if s.kind == 'burst' then
        Rocket(id, o, s, s.x or 0, 0, s.style)
    elseif s.kind == 'volley' then
        for i = 1, s.count or 1 do
            local u = (s.x or 0) + (math.random() * 2 - 1) * (s.spread or 40) / 2
            local f = (math.random() * 2 - 1) * (s.spread or 40) / 4
            local st = { color = s.color, size = s.size, height = s.height + math.random(-12, 12) }
            SetTimeout((i - 1) * math.random(250, 550), function() if current == id then Rocket(id, o, st, u, f, s.style) end end)
        end
    elseif s.kind == 'fountain' then
        for i = 1, s.count or 1 do
            local u = (s.x or 0) + ((s.count or 1) > 1 and ((i - 1) / ((s.count or 1) - 1) - 0.5) * (s.spread or 40) or 0)
            local x, y = World(o, u, 0, 0)
            for k = 0, 9 do
                SetTimeout(k * 700, function()
                    if current ~= id then return end
                    Fx(RAW.fount, x, y, o.z + 0.3, (s.size or 1) * BOOST * 0.8, s.color)
                    if k % 2 == 0 then Sound('crackle', x, y, o.z, 0.5) end
                end)
            end
        end
    elseif s.kind == 'symbol' then
        local pts = {}
        local f = SHAPES[s.symbol] or SHAPES.coeur
        f(pts)
        DrawPoints(id, o, s, pts, nil)
    elseif s.kind == 'text' then
        local pts = TextPoints(s.text or '')
        DrawPoints(id, o, s, pts, s.write ~= false and 35 or nil)
    end
end

RegisterNetEvent('adminmenu:fw:play', function(show)
    if type(show) ~= 'table' or type(show.o) ~= 'table' or type(show.steps) ~= 'table' then return end
    local o = show.o
    -- Trop loin : rien à voir ni à entendre
    if #(GetEntityCoords(PlayerPedId()) - vector3(o.x, o.y, o.z)) > (show.range or 1500) + 300 then return end
    current = show.id
    local id = show.id
    CreateThread(function()
        local start = GetGameTimer()
        for _, s in ipairs(show.steps) do
            local at = start + math.floor((tonumber(s.t) or 0) * 1000)
            while GetGameTimer() < at do
                if current ~= id then return end
                Wait(math.min(250, at - GetGameTimer()))
            end
            if current ~= id then return end
            Play(id, o, s)
        end
    end)
end)

RegisterNetEvent('adminmenu:fw:stop', function() current = nil end)

-- Pour les tests hors jeu
AdminFwClient = { TextPoints = TextPoints, SHAPES = SHAPES, RECIPES = RECIPES, RAW = RAW, World = World, Play = Play }
