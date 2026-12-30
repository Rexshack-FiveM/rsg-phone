fx_version 'cerulean'
game 'gta5'
name 'rsg-phone'
author 'RexShack'
version '1.23.1'
repository 'https://github.com/Rexshack-FiveM/rsg-phone'
description 'RSG phone for FiveM for GTA V Enhanced: calls, messages, mail, bank, chirp, services, notes, calendar, camera, find friends and more'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua' }
client_scripts { 'client/main.lua', 'client/apps.lua', 'client/lens.lua', 'client/friends.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua', 'server/apps.lua',
    'server/social.lua',
    'server/linked.lua',
    'server/friends.lua',
    'server/camera.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'rsg-inventory', 'oxmysql' }
