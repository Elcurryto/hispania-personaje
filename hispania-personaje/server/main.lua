
local RES = GetCurrentResourceName()
local busy = {}      -- jugadores con un guardado en curso
local spotOf = {}    -- jugador -> número de sitio de creación
local creating = {}  -- jugadores a los que se les ha abierto el creador (solo ellos pueden guardar)
local joinPos = {}   -- jugador -> posición al entrar (sitio de creación si no hay ubicación fija)
local askSpot = {}   -- admins a los que se les ha pedido su posición (/personaje_setspot)

RegisterNetEvent('hispania-personaje:ready')
RegisterNetEvent('hispania-personaje:save')
RegisterNetEvent('hispania-personaje:pos')

-- ---------------------------------------------------------------- utilidades

local function license(src)
    return GetPlayerIdentifierByType(src, 'license')
end

local function bodyIndex()
    local t = {}
    for _, c in ipairs(Config.Body) do t[tostring(c.id)] = c end
    return t
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function cleanName(s)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('^%s+', ''):gsub('%s+$', ''):gsub('%s+', ' ')
    local len = utf8.len(s)
    if not len or len < Config.NameMin or len > Config.NameMax then return nil end
    if s:find('[%c<>&"\'\\%%`;]') then return nil end
    return s
end

local function decode(s)
    if type(s) ~= 'string' or s == '' then return {} end
    local ok, t = pcall(json.decode, s)
    return (ok and type(t) == 'table') and t or {}
end

-- ---------------------------------------------------------------- base de datos

local function initDb()
    local ok, err = pcall(VimpDbQuery, [[
        CREATE TABLE IF NOT EXISTS hispania_personajes (
            license    TEXT PRIMARY KEY,
            firstname  TEXT NOT NULL,
            lastname   TEXT NOT NULL,
            age        INTEGER NOT NULL,
            gender     TEXT NOT NULL,
            model_key  TEXT,
            body       TEXT,
            pieces     TEXT,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP
        )
    ]])
    if not ok then print(('[%s] error creando la tabla: %s'):format(RES, tostring(err))) end

    -- Tablas creadas con la versión 1.0: añade las columnas nuevas (si ya existen, se ignora el error)
    pcall(VimpDbQuery, 'ALTER TABLE hispania_personajes ADD COLUMN model_key TEXT')
    pcall(VimpDbQuery, 'ALTER TABLE hispania_personajes ADD COLUMN pieces TEXT')

    -- Ajustes del recurso (p. ej. la ubicación de creación guardada con /personaje_setspot)
    local ok2, err2 = pcall(VimpDbQuery, [[
        CREATE TABLE IF NOT EXISTS hispania_personaje_ajustes (
            clave TEXT PRIMARY KEY,
            valor TEXT
        )
    ]])
    if not ok2 then print(('[%s] error creando la tabla de ajustes: %s'):format(RES, tostring(err2))) end
end

-- VimpDbQuery devuelve "rows, cols". Por si las filas llegan como listas,
-- las convertimos a tablas con el nombre de columna.
local function normalize(row, cols)
    if row.firstname ~= nil then return row end
    local o = {}
    for i, c in ipairs(cols or {}) do o[c] = row[i] end
    return o
end

local function loadCharacter(lic)
    local ok, rows, cols = pcall(VimpDbQuery,
        'SELECT * FROM hispania_personajes WHERE license = ?', { lic })
    if not ok then
        print(('[%s] error leyendo personaje: %s'):format(RES, tostring(rows)))
        return nil, true
    end
    if type(rows) ~= 'table' or not rows[1] then return nil, false end
    return normalize(rows[1], cols), false
end

-- Ubicación de creación guardada con /personaje_setspot (tiene prioridad sobre Config.Studio.coords)
local function loadStudioSpot()
    local ok, rows = pcall(VimpDbQuery,
        'SELECT valor FROM hispania_personaje_ajustes WHERE clave = ?', { 'studio_spot' })
    if not ok or type(rows) ~= 'table' or not rows[1] then return end
    local r = rows[1]
    local t = decode(r.valor or r[1])
    local x, y, z, h = tonumber(t.x), tonumber(t.y), tonumber(t.z), tonumber(t.h)
    if x and y and z then
        Config.Studio = Config.Studio or {}
        Config.Studio.coords = { x = x, y = y, z = z, h = h or 0.0 }
        print(('[%s] ubicación de creación cargada: %.2f, %.2f, %.2f (h %.1f)'):format(RES, x, y, z, h or 0.0))
    end
end

-- Construye lo que el cliente necesita para aplicar el personaje
local function buildApply(row)
    local items, variants = Catalog.fromChosen(decode(row.pieces))
    local key = type(row.model_key) == 'string' and row.model_key ~= '' and row.model_key or nil
    return {
        name   = (Config.NameFormat):format(row.firstname, row.lastname),
        model  = key and ('0x' .. key) or nil,
        body   = decode(row.body),
        outfit = { items = items, variants = variants },
    }
end

local function setDisplayName(src, name)
    SetPlayerDisplayName(src, name:sub(1, 32))
end

-- ---------------------------------------------------------------- aislamiento (opcional)

local function setBucket(src, n)
    local S = Config.Studio or {}
    if not S.isolate or type(SetPlayerRoutingBucket) ~= 'function' then return end
    pcall(SetPlayerRoutingBucket, src, n)
end

-- ---------------------------------------------------------------- sitios de creación

local function spotPosition(i)
    local S = Config.Studio or {}
    local n = (S.spots and #S.spots) or 0
    if i <= n then return S.spots[i] end
    local b = S.coords
    if not b then return nil end
    local k = i - n - 1
    local sp, cols = S.spacing or 12.0, math.max(1, S.columns or 4)
    return { x = b.x + (k % cols) * sp, y = b.y + (k // cols) * sp, z = b.z, h = b.h or 0.0 }
end

-- Da al jugador el primer sitio libre (o el que ya tenía)
local function allocSpot(src)
    -- sin ubicación fija: se crea donde apareció el jugador al entrar (igual con /resetpersonaje)
    if not spotPosition(1) then return joinPos[src] end
    if not spotOf[src] then
        local used = {}
        for _, i in pairs(spotOf) do used[i] = true end
        local i = 1
        while used[i] do i = i + 1 end
        spotOf[src] = i
    end
    return spotPosition(spotOf[src])
end

local function freeSpot(src) spotOf[src] = nil end

-- Datos de configuración que ve el creador (solo lo necesario)
local function uiConfig(src)
    local models = {}
    for i, m in ipairs(Config.Models) do models[i] = { label = m.label, gender = m.gender } end
    return {
        minAge = Config.MinAge, maxAge = Config.MaxAge,
        nameMin = Config.NameMin, nameMax = Config.NameMax,
        models = models,
        slots = Catalog.slotInfo(),
        body = Config.Body,
        spot = allocSpot(src),
    }
end

local function openCreator(src)
    creating[src] = true
    setBucket(src, 1000 + src)
    TriggerClientEvent('hispania-personaje:open', src, uiConfig(src))
end

-- ---------------------------------------------------------------- entrada

AddEventHandler('hispania-personaje:ready', function(x, y, z, h)
    local src = source
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if x and y and z and not joinPos[src] then
        joinPos[src] = { x = x, y = y, z = z, h = tonumber(h) or 0.0 }
    end
    local lic = license(src)
    if not lic then return end

    local row, failed = loadCharacter(lic)
    if failed then return end

    if row then
        local data = buildApply(row)
        setDisplayName(src, data.name)
        TriggerClientEvent('hispania-personaje:apply', src, data, false)
    else
        openCreator(src)
    end
end)

-- ---------------------------------------------------------------- guardado

AddEventHandler('hispania-personaje:save', function(form)
    local src = source
    if busy[src] or type(form) ~= 'table' then return end
    if not creating[src] then return end -- solo guarda quien tiene el creador abierto
    local lic = license(src)
    if not lic then return end

    -- step: 1 = datos del documento, 2 = creador
    local function reject(msg, step)
        TriggerClientEvent('hispania-personaje:error', src, msg, step or 2)
    end

    -- un personaje por licencia: si ya existe, no se sobrescribe
    local existing, failed = loadCharacter(lic)
    if failed then return reject('No se pudo guardar. Inténtalo de nuevo.') end
    if existing then creating[src] = nil return end

    local first, last = cleanName(form.first), cleanName(form.last)
    if not first then return reject('El nombre no es válido.', 1) end
    if not last then return reject('Los apellidos no son válidos.', 1) end

    local age = math.floor(tonumber(form.age) or -1)
    if age < Config.MinAge or age > Config.MaxAge then
        return reject(('La edad debe estar entre %d y %d.'):format(Config.MinAge, Config.MaxAge), 1)
    end

    local gender = form.gender
    if gender ~= 'male' and gender ~= 'female' then return reject('Elige un género.', 1) end

    -- modelo (opcional si no hay lista)
    local modelKey
    if #Config.Models > 0 then
        local m = Config.Models[math.floor(tonumber(form.model) or 0)]
        if not m or m.gender ~= gender then return reject('Elige un aspecto.') end
        modelKey = m.model:gsub('^0x', '')
    else
        -- sin selector de peds (Config.UseModels = false): modelo base por género, si se ha puesto
        local bm = Config.BaseModels and Config.BaseModels[gender]
        if type(bm) == 'string' and bm ~= '' then modelKey = (bm:gsub('^0x', '')) end
    end

    -- piezas: solo categorías de Config.Slots, índices dentro de la lista del género
    local _, _, chosen = Catalog.resolve(form.pieces, gender)

    -- cuerpo: ids de Config.Body (con su rango) y, si BodyAuto, ids con formato válido
    local body, index, extra = {}, bodyIndex(), 0
    if type(form.body) == 'table' then
        for rawId, rawV in pairs(form.body) do
            local id, v = tostring(rawId), tonumber(rawV)
            if v then
                local c = index[id]
                if c then
                    body[id] = clamp(v, c.min, c.max)
                elseif Config.BodyAuto and #id <= 48 and id:match('^[%w_:%-]+$') and extra < 160 then
                    extra = extra + 1
                    body[id] = clamp(v, Config.BodyAutoMin, Config.BodyAutoMax)
                end
            end
        end
    end

    busy[src] = true
    local ok, err = pcall(VimpDbQuery, [[
        INSERT INTO hispania_personajes
            (license, firstname, lastname, age, gender, model_key, body, pieces)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ]], { lic, first, last, age, gender, modelKey, json.encode(body), json.encode(chosen) })
    busy[src] = nil

    if not ok then
        print(('[%s] error guardando personaje: %s'):format(RES, tostring(err)))
        return reject('No se pudo guardar. Inténtalo de nuevo.')
    end

    local data = buildApply({
        firstname = first, lastname = last,
        model_key = modelKey, body = json.encode(body), pieces = json.encode(chosen),
    })
    setDisplayName(src, data.name)
    freeSpot(src)
    creating[src] = nil
    setBucket(src, 0)
    TriggerClientEvent('hispania-personaje:apply', src, data, true)
    -- aviso local para otros recursos (p. ej. hispania-kit): el personaje acaba de crearse
    TriggerEvent('hispania-personaje:created', src)
end)

-- ---------------------------------------------------------------- admin

local function say(src, msg)
    if src == 0 then print(msg) else TriggerClientEvent('chat:addMessage', src, { args = { 'personaje', msg } }) end
end

-- /resetpersonaje <id>  (ACE: command.resetpersonaje)
-- Borra el personaje del jugador y le vuelve a abrir el creador.
RegisterCommand('resetpersonaje', function(src, args)
    local target = tonumber(args[1])
    if not target or not DoesPlayerExist(target) then return say(src, 'Uso: /resetpersonaje <id de jugador>') end
    local lic = license(target)
    if not lic then return say(src, 'El jugador no tiene licencia.') end
    local ok, err = pcall(VimpDbQuery, 'DELETE FROM hispania_personajes WHERE license = ?', { lic })
    if not ok then return say(src, 'Error: ' .. tostring(err)) end
    SetPlayerDisplayName(target, '')
    openCreator(target)
    say(src, ('Personaje del jugador %d reiniciado.'):format(target))
end, true)

-- /personaje_setspot  (ACE: command.personaje_setspot)
-- Guarda tu posición y hacia dónde miras como ubicación de creación. Se usa al momento.
RegisterCommand('personaje_setspot', function(src)
    if src == 0 then return say(src, 'Ejecútalo dentro del juego, en el sitio que quieras guardar.') end
    askSpot[src] = true
    TriggerClientEvent('hispania-personaje:getpos', src)
end, true)

AddEventHandler('hispania-personaje:pos', function(x, y, z, h)
    local src = source
    if not askSpot[src] then return end
    askSpot[src] = nil
    x, y, z, h = tonumber(x), tonumber(y), tonumber(z), tonumber(h) or 0.0
    if not (x and y and z) then return say(src, 'No se pudo leer tu posición.') end

    local value = json.encode({ x = x, y = y, z = z, h = h })
    local ok, err = pcall(VimpDbQuery,
        'INSERT OR REPLACE INTO hispania_personaje_ajustes (clave, valor) VALUES (?, ?)',
        { 'studio_spot', value })
    if not ok then return say(src, 'No se pudo guardar: ' .. tostring(err)) end

    Config.Studio = Config.Studio or {}
    Config.Studio.coords = { x = x, y = y, z = z, h = h }
    say(src, ('Ubicación de creación guardada: %.2f, %.2f, %.2f (rumbo %.0f).'):format(x, y, z, h))
    print(('[%s] ubicación de creación: coords = { x = %.2f, y = %.2f, z = %.2f, h = %.2f }'):format(RES, x, y, z, h))
end)

AddEventHandler('playerDropped', function()
    local src = source
    busy[src] = nil
    creating[src] = nil
    askSpot[src] = nil
    joinPos[src] = nil
    freeSpot(src)
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= RES then return end
    initDb()
    loadStudioSpot()
end)