fx_version 'cerulean'
game 'gta5'

name 'vn_creator'
author 'Valerian'
description 'Character creator with direct first-time onboarding and SQL skin persistence'
version '1.6.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/img/*.png',
    'html/fonts/*.woff2',
    'html/fonts/OFL.txt'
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
    'skinchanger'
}
