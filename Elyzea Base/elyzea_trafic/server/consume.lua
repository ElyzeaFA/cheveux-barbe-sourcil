-- =====================================================================
--  ELYZEA TRAFIC · consommation des produits finis et fournisseurs
--  Les effets viennent des métadonnées de l'objet (lues par le serveur).
-- =====================================================================
local lastUse = {}

table.insert(T.OnReady, function()
    for pid, p in pairs(Recipes.Products) do
        Bridge.RegisterUsableItem(p.item, function(src, item)
            if not T.CanAct(src) then return false end
            local now = os.time()
            if lastUse[src] and now - lastUse[src] < 8 then
                T.Notify(src, 'Attends un peu avant d\'en reprendre.', 'error')
                return false
            end
            lastUse[src] = now
            local m = item and item.metadata or {}
            local effects = Mixing.CleanEffects(m.effects)
            local quality = U.clamp(tonumber(m.quality) or 50, 1, 100)
            TriggerClientEvent('trafic:consume', src, pid, effects, quality)
            Bridge.RecordConsumption(src, p.substance)
            return true
        end)
    end
    -- téléphone jetable
    Bridge.RegisterUsableItem(Config.Phone.item, function(src)
        TriggerClientEvent('trafic:openPhone', src)
        return false
    end)
    -- fournisseurs (boutiques de l'inventaire)
    for _, sp in ipairs(Config.Suppliers) do
        local list = {}
        for _, e in ipairs(sp.items) do if Bridge.ItemExists(e[1]) then list[#list + 1] = e end end
        Bridge.RegisterShop(sp.id, sp.label, list)
    end
end)

T.Callback('supplier:open', function(src, id)
    for _, sp in ipairs(Config.Suppliers) do
        if sp.id == id then
            if not T.Near(src, sp.coords, 4.0) then return false, 'Trop loin.' end
            return Bridge.OpenShop(src, sp.id)
        end
    end
    return false
end)

AddEventHandler('playerDropped', function() lastUse[source] = nil end)
