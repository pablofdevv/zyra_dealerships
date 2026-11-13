fx_version 'cerulean'
game 'gta5'

name 'zyra_dealerships'
author 'Zyra'
description 'Dealership system for FiveM'
version '1.0.0'

lua54 'yes'

shared_scripts {
    '@ox_lib/init.lua',
    'init.lua',
    'config/*.lua',
}

client_scripts {
    'client/*.lua',
    'custom/client/**/*.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/classes/*.lua',
    'server/*.lua',
    'custom/server/*.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/*.css',
    'html/js/*.js',
    'html/assets/**/*',
    'locales/*.json'
}

-- Escrow
escrow_ignore {
    'config/*.lua',
    'locales/*.json',
    'custom/**/*.lua',
}

dependency '/assetpacks'