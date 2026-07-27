fx_version 'cerulean'
game 'gta5'

name 'Pulsar Doors'
description 'SQL-backed door locking'
author 'Artmines - maintained for Pulsar Framework'
url 'https://pulsarframe.work'
version 'v1.0.0'

version_check 'yes'
github 'https://github.com/PulsarFW/pulsar_doors'

client_script '@pulsar_core/components/cl_error.lua'
shared_script '@pulsar_core/core/sh_pulsar.lua'
client_script '@pulsar_pwnzor/client/check.lua'

client_scripts({
	'config.lua',
	'shared/elevatorConfig.lua',
	'client/*.lua',
})

server_scripts({
	'config.lua',
	'shared/elevatorConfig.lua',
	'server/*.lua',
})

lua54 'yes'