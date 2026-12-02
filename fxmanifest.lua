fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_fxv2_oal 'yes'
name 'vanta-truckrobbery'
author 'Vanta Core (based on qb-truckrobbery by Kakarot)'
description 'Armored truck robbery for Vanta Core: the truck, its guards and the cash are owned by the server'
version '2.0.0'
repository 'https://github.com/Vanta-Core-FiveM/vanta-truckrobbery'

-- Resources that look for qb-truckrobbery keep working.
provide 'qb-truckrobbery'

shared_scripts {
    '@vanta-core/shared/locale.lua',
    'locales/en.lua',
    'config.lua',
}

client_scripts {
    'lib/client.lua',
    'lib/spots.lua',
    'client/main.lua',
}

server_script 'server/main.lua'

dependency 'vanta-core'
