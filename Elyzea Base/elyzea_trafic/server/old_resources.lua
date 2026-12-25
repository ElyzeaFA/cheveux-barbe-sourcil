-- =====================================================================
--  ELYZEA TRAFIC · anciennes ressources de drogue remplacées
--  Le trafic (culture, labos, vente, consommation) est maintenant DANS
--  elyzea_trafic. Si les anciennes ressources sont encore sur le serveur,
--  elles feraient doublon : on les arrête au démarrage et on prévient.
--  À faire une fois : supprimer leurs dossiers et leurs lignes « ensure ».
--  Leurs tables (drogues_*, labs_*) ne sont PAS supprimées.
-- =====================================================================
local OLD = {
    elyzea_drogues = 'ancien système de drogues (filières, culture, vente, effets)',
    elyzea_labs = 'anciens laboratoires des groupes',
}

local function scan()
    local stopped = {}
    for name, label in pairs(OLD) do
        local st = GetResourceState(name)
        if st == 'started' or st == 'starting' then
            local ok = pcall(StopResource, name)
            stopped[#stopped + 1] = ('%s (%s)%s'):format(name, label, ok and '' or ' : arrêt impossible, à retirer à la main')
        end
    end
    if #stopped > 0 then
        print('^3[elyzea_trafic] Anciennes ressources arrêtées (remplacées par elyzea_trafic) :^7')
        for _, s in ipairs(stopped) do print('^3  - ' .. s .. '^7') end
        print('^3  Supprime leurs dossiers et leurs lignes « ensure » du server.cfg pour ne plus voir ce message.^7')
    end
end

CreateThread(function()
    Wait(3000)
    scan()
end)
AddEventHandler('onResourceStart', function(name)
    if OLD[name] then SetTimeout(500, scan) end
end)
