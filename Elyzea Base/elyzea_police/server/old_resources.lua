-- =====================================================================
--  ELYZEA POLICE - anciennes ressources remplacées
--  Le PC de la police, le LSPD et le K9 sont maintenant DANS elyzea_police.
--  Si les anciennes ressources sont encore sur le serveur, elles ouvrent leur propre
--  interface en plus de l'ordinateur (ancienne fenêtre LSPD, ancien « PC Police / NOIR X »,
--  ancien K9) : on les arrête au démarrage et on prévient dans la console.
--  À faire une fois : supprimer leurs dossiers et leurs lignes « ensure » du server.cfg.
-- =====================================================================
local OLD = {
    elyzea_lspd = 'ancien système LSPD (fenêtre « LSPD · Système d\'information »)',
    elyzea_k9 = 'ancien K9 (chiens)',
    noirx_police_laptop_prop = 'ancien PC Police / NOIR X',
}

local function Scan()
    local stopped, warn = {}, {}
    for i = 0, GetNumResources() - 1 do
        local name = GetResourceByFindIndex(i)
        if name and name ~= GetCurrentResourceName() then
            local st = GetResourceState(name)
            if st == 'started' or st == 'starting' then
                local low = name:lower()
                if OLD[name] or OLD[low] then
                    local ok = pcall(StopResource, name)
                    stopped[#stopped + 1] = ('%s (%s)%s'):format(name, OLD[name] or OLD[low], ok and '' or ' : arrêt impossible, à retirer à la main')
                elseif low:find('laptop', 1, true) and not low:find('heist', 1, true) then
                    -- autre « laptop » de police (ex. LapTop X) : signalé, pas arrêté d'office
                    local desc = (GetResourceMetadata(name, 'description', 0) or ''):lower()
                    if desc:find('police', 1, true) or desc:find('lspd', 1, true) or low:find('police', 1, true) then
                        local ok = pcall(StopResource, name)
                        stopped[#stopped + 1] = ('%s (ordinateur de police en double)%s'):format(name, ok and '' or ' : arrêt impossible, à retirer à la main')
                    else
                        warn[#warn + 1] = name
                    end
                end
            end
        end
    end
    if #stopped > 0 then
        print('^3[elyzea_police] Anciennes ressources arrêtées (le PC, le LSPD et le K9 sont dans elyzea_police) :^7')
        for _, s in ipairs(stopped) do print('^3  - ' .. s .. '^7') end
        print('^3  Supprime leurs dossiers et leurs lignes « ensure » du server.cfg pour ne plus voir ce message.^7')
    end
    if #warn > 0 then
        print('^3[elyzea_police] Ressource(s) « laptop » détectée(s), à vérifier si c\'est un ancien PC de police : ' .. table.concat(warn, ', ') .. '^7')
    end
end

CreateThread(function()
    Wait(3000)
    Scan()
end)
-- Une ancienne ressource relancée à la main plus tard : arrêtée aussi
AddEventHandler('onResourceStart', function(name)
    if OLD[name] or OLD[(name or ''):lower()] then SetTimeout(500, Scan) end
end)
