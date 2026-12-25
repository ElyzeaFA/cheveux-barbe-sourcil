fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'elyzea_trafic'
author 'Elyzea FA'
description 'Trafic de drogue complet : culture, laboratoires, station de mélange (effets et qualité par objet), téléphone jetable (commandes, négociation, livraisons), dealers PNJ, employés, blanchiment, indice de chaleur'
version '1.0.0'

-- Base de données : la lib de la base (compatible oxmysql).
-- Avec oxmysql à la place : remplacer '@elyzea_core/lib/MySQL.lua' par '@oxmysql/lib/MySQL.lua'.
dependencies { 'elyzea_core', 'elyzea_inventory' }

shared_scripts {
    'config/config.lua',
    'config/recipes.lua',
    'config/stations.lua',
    'shared/utils.lua',
    'modules/mixing.lua',
}

server_scripts {
    '@elyzea_core/lib/MySQL.lua',
    'bridge/server.lua',
    'server/main.lua',
    'server/heat.lua',
    'server/properties.lua',
    'server/stations.lua',
    'server/lab.lua',
    'server/consume.lua',
    'modules/phone.lua',
    'server/dealers.lua',
    'server/employees.lua',
    'server/laundering.lua',
    'server/admin.lua',
    'server/old_resources.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/ui.lua',
    'client/placement.lua',
    'client/stations.lua',
    'client/effects.lua',
    'client/phone.lua',
    'client/delivery.lua',
    'client/dealers.lua',
    'client/places.lua',
}

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}
