fx_version 'cerulean'
version '1.2.0'
games { 'gta5', 'gta5enhanced' }
lua54 'yes'
author 'DPS, based on poledance by Bostra'
description 'dps_poledance'

dependency 'ox_lib'
dependency 'ox_target'
dependency 'ox_inventory'
dependency 'oxmysql'

files { 'config/config.lua' }
shared_scripts { '@ox_lib/init.lua', 'config/config.lua' }
client_scripts { 'client/client.lua', 'client/dancers.lua', 'client/setup.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/server.lua', 'server/dancers.lua' }
