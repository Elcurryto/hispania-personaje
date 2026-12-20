fx_version 'cerulean'
game 'gta5'

name 'hispania-personaje'
author 'HispaniaRP'
version '1.3.0'
description 'Creador de personaje al entrar al servidor (VI:MP)'

shared_scripts {
    'pieces.lua',   -- catálogo de piezas (HispaniaPieces)
    'people.lua',   -- catálogo de modelos (HispaniaPeople)
    'config.lua',
    'catalog.lua',
}

server_scripts {
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/logo.png',
}
