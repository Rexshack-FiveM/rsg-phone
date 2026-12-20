fx_version 'cerulean'
game 'gta5'
name 'rsg-phone'
author 'RexShack'
version '1.3.0'
repository 'https://github.com/Rexshack-FiveM/rsg-phone'
description 'RSG phone for FiveM for GTA V Enhanced: calls, messages, mail, bank, chirp, services, camera and gallery'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua' }
client_script 'client/main.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'rsg-inventory', 'oxmysql' }
