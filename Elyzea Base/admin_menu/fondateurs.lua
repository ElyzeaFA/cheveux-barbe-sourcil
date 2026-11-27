-- =========================================================
--  FONDATEURS PERMANENTS (serveur uniquement)
--  Ces licences sont TOUJOURS Fondateur, avec toutes les permissions du menu,
--  même si config.lua ou le dossier data/ (admins.json, owners.json) est
--  remplacé, vidé ou perdu pendant une mise à jour.
--  Ta licence : console du serveur (txAdmin › Live Console) › tape « status ».
--  Un Fondateur listé ici ne peut pas être retiré en jeu (seulement dans ce fichier).
-- =========================================================
local PERMANENTS = {
    'license:b6c4700eaf13d50dce04bbf4d59606fca4b2d956',   -- Zero
}

Config.Owners = Config.Owners or {}
local known = {}
for _, o in ipairs(Config.Owners) do known[o] = true end
for _, lic in ipairs(PERMANENTS) do
    if type(lic) == 'string' and lic:match('^license:%x+$') and not known[lic] then
        Config.Owners[#Config.Owners + 1] = lic
        known[lic] = true
    end
end
