fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'elyzea_lspd'
author 'Elyzea FA'
description 'LSPD Elyzea : système informatique, administratif et opérationnel (ordinateurs, comptes, sections, dossiers confidentiels et Top Secret, personnel, preuves, GMU, mini-jeux, badges)'
version '1.0.0'

shared_scripts {
    '@elyzea_core/lib/ely.lua',
    'config.lua',
    'shared/sha256.lua',
    'shared/rules.lua',
}

server_scripts {
    '@elyzea_core/lib/MySQL.lua',
    'data/gmu_seed.lua',
    'server/main.lua',
    'server/computers.lua',
    'server/accounts.lua',
    'server/personnel.lua',
    'server/dossiers.lua',
    'server/citizens.lua',
    'server/evidence.lua',
    'server/gmu.lua',
    'server/sections.lua',
    'server/reports.lua',
    'server/field.lua',
    'server/dispatch.lua',
    'server/admin.lua',
    'server/api.lua',
}

client_scripts {
    'client/main.lua',
    'client/field.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/js/*.js',
}

dependencies { 'elyzea_core', 'elyzea_police' }
