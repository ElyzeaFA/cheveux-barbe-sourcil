-- =====================================================================
--  ELYZEA TRAFIC · station de mélange : calculs (partagés)
--  Le serveur fait foi : le client n'utilise ces fonctions que pour
--  l'aperçu dans l'interface. Toutes les entrées sont revérifiées.
-- =====================================================================
Mixing = {}

-- Palier de qualité
function Mixing.Tier(q)
    q = U.clamp(U.round(q), 1, 100)
    local best = Recipes.QualityTiers[1]
    for _, t in ipairs(Recipes.QualityTiers) do if q >= t.min then best = t end end
    return best
end

-- Effets valides seulement, sans doublon, dans l'ordre, au plus MaxEffects
function Mixing.CleanEffects(list)
    local out, seen = {}, {}
    if type(list) ~= 'table' then return out end
    for _, e in ipairs(list) do
        if type(e) == 'string' and Recipes.Effects[e] and not seen[e] and #out < Recipes.MaxEffects then
            out[#out + 1] = e
            seen[e] = true
        end
    end
    return out
end

-- Prix unitaire : prix_base × multiplicateur_qualité × (1 + nb_effets × 0,25)
function Mixing.Value(productId, quality, effects)
    local p = Recipes.Products[productId]
    if not p then return 0 end
    local tier = Mixing.Tier(quality)
    local n = #Mixing.CleanEffects(effects)
    return math.max(1, math.floor(p.basePrice * tier.mult * (1 + n * Recipes.EffectBonus) + 0.5))
end

-- Ajoute un ingrédient : mutations d'abord (dans l'ordre), puis l'effet propre
-- Renvoie la nouvelle liste et la liste des mutations appliquées ({ from, to })
function Mixing.Combine(effects, ingredientId)
    local cur = Mixing.CleanEffects(effects)
    local ing = Recipes.Ingredients[ingredientId]
    if not ing then return cur, {} end
    local applied = {}
    for _, m in ipairs(ing.mutations or {}) do
        local from, to = m[1], m[2]
        local idx
        for i, e in ipairs(cur) do if e == from then idx = i break end end
        if idx and not U.contains(cur, to) then
            cur[idx] = to
            applied[#applied + 1] = { from = from, to = to }
        end
    end
    if ing.effect and not U.contains(cur, ing.effect) and #cur < Recipes.MaxEffects then
        cur[#cur + 1] = ing.effect
    end
    return Mixing.CleanEffects(cur), applied
end

function Mixing.Quality(baseQuality, ingredientId)
    local ing = ingredientId and Recipes.Ingredients[ingredientId]
    return U.clamp(U.round((tonumber(baseQuality) or Recipes.Mixer.defaultQuality) + (ing and ing.quality or 0)), 1, 100)
end

-- Identifiant d'une variété : produit + effets triés (deux mélanges identiques = même variété)
function Mixing.StrainKey(productId, effects)
    local e = Mixing.CleanEffects(effects)
    local s = {}
    for i, v in ipairs(e) do s[i] = v end
    table.sort(s)
    return productId .. ':' .. table.concat(s, ',')
end

-- Nom de variété saisi par le joueur : 3 à 24 caractères, lettres (accents compris), chiffres, espace, - ' . #
function Mixing.CleanName(name)
    name = U.trim(name)
    name = name:gsub('[%c<>"`\\{}%[%]|$;]', ''):gsub('%s+', ' ')
    -- découpe propre en UTF-8 (24 caractères max)
    local out, n = {}, 0
    for ch in name:gmatch(utf8.charpattern) do
        n = n + 1
        if n > 24 then break end
        out[#out + 1] = ch
    end
    name = U.trim(table.concat(out))
    if #name < 3 then return nil end
    return name
end

-- Description lisible des effets
function Mixing.EffectsText(effects)
    local parts = {}
    for _, e in ipairs(Mixing.CleanEffects(effects)) do
        local d = Recipes.Effects[e]
        parts[#parts + 1] = d.icon .. ' ' .. d.label
    end
    return #parts > 0 and table.concat(parts, ', ') or 'aucun effet'
end

-- Métadonnées de l'objet fini (identiques pour un même lot : les objets s'empilent)
function Mixing.BuildMeta(productId, strainName, effects, quality)
    local p = Recipes.Products[productId]
    effects = Mixing.CleanEffects(effects)
    quality = U.clamp(U.round(quality), 1, 100)
    local tier = Mixing.Tier(quality)
    local value = Mixing.Value(productId, quality, effects)
    return {
        product = productId,
        strainName = strainName,
        strainKey = Mixing.StrainKey(productId, effects),
        effects = effects,
        quality = quality,
        tier = tier.label,
        baseValue = value,
        label = ('%s · %s (%s %d %%)'):format(strainName, p.label, tier.label, quality),
        description = ('Effets : %s. Valeur : %d $ l\'unité. Clic droit › Utiliser pour consommer.'):format(Mixing.EffectsText(effects), value),
    }
end

-- Aperçu complet d'un mélange (client : interface ; serveur : calcul réel)
-- base = { product, effects, quality } ; renvoie { effects, mutations, quality, tier, value }
function Mixing.Preview(base, ingredientId)
    local effects, mutations = Mixing.Combine(base.effects or {}, ingredientId)
    local quality = Mixing.Quality(base.quality, ingredientId)
    return { effects = effects, mutations = mutations, quality = quality, tier = Mixing.Tier(quality).label,
             value = Mixing.Value(base.product, quality, effects) }
end

-- Produit d'un objet d'inventaire (brut ou fini) ; nil si l'objet ne se mélange pas
function Mixing.ProductOfItem(name)
    for id, p in pairs(Recipes.Products) do
        if p.raw == name or p.item == name then return id, p.item == name end
    end
    return nil
end
