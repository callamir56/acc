fx_version 'cerulean'
game 'gta5'

name 'vn_identity_custom'
author 'Valerian'
description 'Identity registration synced with ESX, vn_creator and vn-hud'
version '1.2.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/img/*.png',
    'html/img/registration-characters.png',
    'html/img/persian-vice-logo.png'
}

shared_script 'config.lua'

client_script 'client/main.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

dependencies {
    'oxmysql',
    'es_extended',
    'esx_skin'
}

