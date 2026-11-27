fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'elyzea_police'
author 'Elyzea FA'
description 'Métier Police Elyzea : interactions ALT, menu F6, service, alertes (générales et agent), amendes, tablette (tableau de bord, rapports, carte, agents, direction, employés, grades et permissions) et système informatique LSPD (ordinateurs, comptes, sections, dossiers, personnel, preuves, GMU, terrain, /lspd_admin)'
version '2.0.0'

shared_scripts {
    '@elyzea_core/lib/ely.lua',
    'config.lua',
    'shared/perms.lua',
    -- Système informatique LSPD
    'lspd/config.lua',
    'lspd/shared/sha256.lua',
    'lspd/shared/rules.lua',
}

server_scripts {
    '@elyzea_core/lib/MySQL.lua',
    'server/main.lua',
    'server/agencies.lua',
    'server/service.lua',
    'server/interactions.lua',
    'server/alerts.lua',
    'server/reports.lua',
    'server/direction.lua',
    'server/finance.lua',
    'server/commission.lua',
    'server/records.lua',
    'server/citizen.lua',
    'server/phone.lua',
    'server/api.lua',
    'server/lspd.lua',        -- pont vers le système informatique LSPD (dossier lspd/)
    -- Système informatique LSPD
    'lspd/data/gmu_seed.lua',
    'lspd/server/main.lua',
    'lspd/server/computers.lua',
    'lspd/server/accounts.lua',
    'lspd/server/personnel.lua',
    'lspd/server/dossiers.lua',
    'lspd/server/citizens.lua',
    'lspd/server/evidence.lua',
    'lspd/server/gmu.lua',
    'lspd/server/sections.lua',
    'lspd/server/reports.lua',
    'lspd/server/field.lua',
    'lspd/server/dispatch.lua',
    'lspd/server/admin.lua',
    'lspd/server/api.lua',
}

client_scripts {
    'client/main.lua',
    'client/interactions.lua',
    'client/alt.lua',
    'client/citizen.lua',
    'client/alerts.lua',
    'client/f6.lua',
    'client/tablet.lua',
    'client/phone.lua',
    -- Système informatique LSPD
    'lspd/client/main.lua',
    'lspd/client/field.lua',
}

ui_page 'html/index.html'

files {
    'html/brand.css',
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/tablet.js',
    'html/map.js',
    'html/img/*',      -- image facultative de la carte (html/img/map.jpg)
    'html/lspd_bridge.js',
    'html/lspd/index.html',
    'html/lspd/style.css',
    'html/lspd/js/*.js',
}

dependencies { 'elyzea_core' }
