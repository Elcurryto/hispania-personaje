-- hispania-personaje · cliente (1.2)

local RES = GetCurrentResourceName()

local uiOpen = false
local currentModel = nil     -- modelo aplicado en la vista previa
local currentOutfit = nil    -- clave de la ropa aplicada en la vista previa
local previewBusy = false
local previewPending = nil
local refreshBody = function() end -- se define más abajo (controles de cuerpo del ped actual)
local camDebug = false

local Studio = Config.Studio or {}
local cam = nil
local camState = nil          -- vista actual (se mueve suavemente hacia la pedida)
local camBase = nil           -- { x, y, z, h } del personaje en el estudio
local origin = nil            -- dónde estaba el jugador antes de abrir
local moved = false           -- si se le llevó al sitio de creación
local zoom, rot = 1.0, 0.0
local tweenId = 0
local studioGen = 0           -- versión del estudio: los hilos viejos terminan solos

-- Bloqueo del personaje: mientras locked = true no se puede mover, ni hacer nada.
-- Empieza activo al cargar el recurso y se suelta cuando el servidor responde
-- (personaje aplicado) o tras Studio.lockTimeout si el servidor no contesta.
-- IMPORTANTE: empieza en false. Si se bloqueaba al cargar el recurso, al entrar al servidor de cero
-- el bloqueo peleaba con el propio spawn del juego (congelaba y devolvia al ped a su sitio cada frame)
-- y la carga se quedaba colgada. Ahora se activa solo cuando el jugador ya esta en el mundo.
local locked = false
local waitingServer = true

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function has(name) return type(_G[name]) == 'function' end

-- Funciones que usa el estudio. /personaje_diag las lista con OK / FALTA.
local NEEDED_CAM = { 'CreateCam', 'SetCamCoord', 'PointCamAtCoord', 'RenderScriptCams' }
local DIAG = {
    'CreateCam', 'SetCamCoord', 'PointCamAtCoord', 'SetCamFov', 'SetCamActive', 'RenderScriptCams',
    'DestroyCam', 'DoesCamExist', 'IsCamRendering', 'GetRenderingCam',
    'InvalidateIdleCam', 'InvalidateVehicleIdleCam', 'SetCinematicButtonActive',
    'SetCinematicModeActive', 'IsCinematicCamRendering', 'DisableControlAction',
    'DisableAllControlActions', 'EnableAllControlActions', 'SetPlayerControl',
    'DrawLightWithRange', 'NetworkOverrideClockTime', 'NetworkClearClockTimeOverride',
    'RequestCollisionAtCoord', 'HasCollisionLoadedAroundEntity', 'FreezeEntityPosition',
    'SetEntityHeading', 'SetEntityCoords', 'SetEntityInvincible', 'ClearPedTasksImmediately',
    'DoScreenFadeOut', 'DoScreenFadeIn', 'DisplayRadar', 'HideHudAndRadarThisFrame',
    'SetPedDensityMultiplierThisFrame', 'SetVehicleDensityMultiplierThisFrame',
    'ClearAreaOfPeds', 'ClearAreaOfVehicles', 'SetControlValueNextFrame', 'TaskStandStill', 'IsPedWalking', 'GetEntitySpeed',
}

local function missingCam()
    local miss = {}
    for _, n in ipairs(NEEDED_CAM) do if not has(n) then miss[#miss + 1] = n end end
    return miss
end

-- ---------------------------------------------------------------- bloqueo del personaje

local lockAt = nil -- sitio donde debe quedarse el ped mientras está bloqueado

local function setLocked(v)
    if locked == v then return end
    locked = v
    local ped = PlayerPedId()
    if v then
        if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
        if TaskStandStill then TaskStandStill(ped, -1) end
    else
        lockAt = nil
        FreezeEntityPosition(ped, false)
        -- TaskStandStill(ped, -1) no caduca nunca: si no se quita, el ped sigue "quieto" aunque ya no esté bloqueado
        if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
        if SetEntityInvincible then SetEntityInvincible(ped, false) end
        if SetPlayerControl then SetPlayerControl(PlayerId(), true, 0) end
        if SetCinematicButtonActive then SetCinematicButtonActive(true) end
    end
end

-- Si falta InvalidateIdleCam, se intenta con la llamada directa a la native
local lastStill = 0
local lastCin = 0
local stepping = false -- el personaje está dando el paso del botón "Mover un poco"
local idleNative = (type(Citizen) == 'table' and Citizen.InvokeNative) or nil

CreateThread(function()
    Wait(3000)
    local miss = {}
    for _, n in ipairs({ 'InvalidateIdleCam', 'InvalidateVehicleIdleCam', 'SetCinematicModeActive',
        'SetCinematicButtonActive', 'DisableAllControlActions' }) do
        if not has(n) then miss[#miss + 1] = n end
    end
    if #miss > 0 then
        print(('[%s] AVISO: faltan funciones anti-cámara cinematográfica: %s'):format(RES, table.concat(miss, ', ')))
    end
end)

-- Un único hilo hace todo lo "de cada frame" mientras hay bloqueo
CreateThread(function()
    while true do
        if locked and PlayerPedId() ~= 0 then
            local ped = PlayerPedId()
            local now = GetGameTimer()
            if not stepping then
            if FreezeEntityPosition then FreezeEntityPosition(ped, true) end

            -- si anda o corre (o se desplaza), se le para y se le devuelve a su sitio
            local c = GetEntityCoords(ped)
            if not lockAt then lockAt = { x = c.x, y = c.y, z = c.z } end
            local dx, dy, dz = c.x - lockAt.x, c.y - lockAt.y, c.z - lockAt.z
            if dx * dx + dy * dy + dz * dz > 0.25 then
                SetEntityCoords(ped, lockAt.x, lockAt.y, lockAt.z, false, false, false, false)
            end
            local walking = (IsPedWalking and IsPedWalking(ped)) or (IsPedRunning and IsPedRunning(ped))
                or (IsPedSprinting and IsPedSprinting(ped)) or (GetEntitySpeed and GetEntitySpeed(ped) > 0.3)
            if walking and now - lastStill > 400 then
                lastStill = now
                if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
                if TaskStandStill then TaskStandStill(ped, -1) end
            end
            end -- not stepping
            if SetEntityInvincible then SetEntityInvincible(ped, true) end
            if SetPlayerControl then SetPlayerControl(PlayerId(), false, 0) end
            if DisableAllControlActions then
                DisableAllControlActions(0)
                DisableAllControlActions(1)
                DisableAllControlActions(2)
            elseif DisableControlAction then
                for c = 0, 350 do DisableControlAction(0, c, true) end
            end
            -- nunca cámara de inactividad ni cinematográfica
            if InvalidateIdleCam then
                InvalidateIdleCam()
            elseif idleNative then
                pcall(idleNative, 0xF4F2C0D4EE209E20)
            end
            if InvalidateVehicleIdleCam then InvalidateVehicleIdleCam() end
            if now - lastCin > 500 then
                lastCin = now
                if SetCinematicButtonActive then SetCinematicButtonActive(false) end
                if SetCinematicModeActive then SetCinematicModeActive(false) end
                if IsCinematicIdleCamRendering and IsCinematicIdleCamRendering() and StopCinematicShot then
                    StopCinematicShot(true)
                end
            end
            -- sin peatones ni tráfico alrededor
            if Studio.hideWorld then
                if SetPedDensityMultiplierThisFrame then SetPedDensityMultiplierThisFrame(0.0) end
                if SetScenarioPedDensityMultiplierThisFrame then SetScenarioPedDensityMultiplierThisFrame(0.0, 0.0) end
                if SetVehicleDensityMultiplierThisFrame then SetVehicleDensityMultiplierThisFrame(0.0) end
                if SetRandomVehicleDensityMultiplierThisFrame then SetRandomVehicleDensityMultiplierThisFrame(0.0) end
                if SetParkedVehicleDensityMultiplierThisFrame then SetParkedVehicleDensityMultiplierThisFrame(0.0) end
            end
            if uiOpen and Studio.hideHud and HideHudAndRadarThisFrame then HideHudAndRadarThisFrame() end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

-- ---------------------------------------------------------------- estudio (cámara, luz, posición)

-- Coloca la cámara según la vista, la distancia (zoom) y el centro del personaje
local function applyCam(st)
    if not cam or not camBase then return end
    local hr = math.rad(camBase.h)
    local d = st.dist * zoom
    SetCamCoord(cam, camBase.x - math.sin(hr) * d, camBase.y + math.cos(hr) * d, camBase.z + st.camZ)
    PointCamAtCoord(cam, camBase.x, camBase.y, camBase.z + st.tz)
    if SetCamFov then SetCamFov(cam, st.fov) end
end

local function goView(name)
    local target = Studio.views and Studio.views[name]
    if not target or not cam or not camState then return end
    tweenId = tweenId + 1
    local id = tweenId
    local from = { dist = camState.dist, camZ = camState.camZ, tz = camState.tz, fov = camState.fov }
    local dur = math.max(1, Studio.tween or 450)
    CreateThread(function()
        local t0 = GetGameTimer()
        while id == tweenId do
            local k = math.min(1.0, (GetGameTimer() - t0) / dur)
            local e = k * k * (3 - 2 * k)
            for key, to in pairs(target) do camState[key] = from[key] + (to - from[key]) * e end
            applyCam(camState)
            if k >= 1.0 then break end
            Wait(0)
        end
    end)
end

-- Deja al ped (el actual: el modelo cambia de ped) en su sitio y mirando a cámara
local function holdPed()
    if not camBase then return end
    local ped = PlayerPedId()
    if moved then SetEntityCoords(ped, camBase.x, camBase.y, camBase.z, false, false, false, false) end
    SetEntityHeading(ped, camBase.h + rot)
end

-- "Mover un poco": giro mínimo del personaje + avisos de actividad, para que el juego
-- no lo vea inactivo (cámara cinematográfica). Se ve casi nada: 0,6 grados un instante.
local nudgeSign = 1
local function nudge()
    if InvalidateIdleCam then InvalidateIdleCam() end
    if InvalidateVehicleIdleCam then InvalidateVehicleIdleCam() end
    if SetCinematicModeActive then SetCinematicModeActive(false) end
    if SetControlValueNextFrame then
        pcall(SetControlValueNextFrame, 0, 1, 0.3 * nudgeSign)
    end
    if uiOpen and camBase then
        nudgeSign = -nudgeSign
        SetEntityHeading(PlayerPedId(), camBase.h + rot + 0.6 * nudgeSign)
        CreateThread(function()
            Wait(120)
            if uiOpen and camBase then SetEntityHeading(PlayerPedId(), camBase.h + rot) end
        end)
    end
end

-- Botón "Mover un poco": el personaje da UN paso hacia la cámara y vuelve andando.
-- Es movimiento de verdad, así que el juego no lo ve inactivo (cámara cinematográfica).
-- Ya no se teletransporta al final con la altura guardada (eso lo dejaba elevado):
-- si al volver queda a más de 25 cm, se recoloca en X/Y conservando su altura actual.
local function stepForward()
    if stepping or not uiOpen or not camBase then return end
    stepping = true
    nudge() -- además, avisos de actividad
    CreateThread(function()
        local ped = PlayerPedId()
        local h0 = camBase.h + rot
        local hr = math.rad(h0)
        local tx, ty = camBase.x - math.sin(hr) * 0.5, camBase.y + math.cos(hr) * 0.5
        if FreezeEntityPosition then FreezeEntityPosition(ped, false) end
        if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
        local z = GetEntityCoords(ped).z
        if TaskGoStraightToCoord then
            TaskGoStraightToCoord(ped, tx, ty, z, 1.0, 1000, h0, 0.1)
        elseif TaskGoToCoordAnyMeans then
            TaskGoToCoordAnyMeans(ped, tx, ty, z, 1.0, 0, false, 786603, 0.0)
        else
            SetEntityCoords(ped, tx, ty, z, false, false, false, false)
        end
        Wait(900)
        if uiOpen and camBase then
            ped = PlayerPedId()
            if TaskGoStraightToCoord then
                TaskGoStraightToCoord(ped, camBase.x, camBase.y, GetEntityCoords(ped).z, 1.0, 1000, h0, 0.1)
            end
            Wait(1100)
        end
        if uiOpen and camBase then
            ped = PlayerPedId()
            local p = GetEntityCoords(ped)
            local dx, dy = p.x - camBase.x, p.y - camBase.y
            if ClearPedTasksImmediately then ClearPedTasksImmediately(ped) end
            if dx * dx + dy * dy > 0.0625 then
                SetEntityCoords(ped, camBase.x, camBase.y, p.z, false, false, false, false)
            end
            SetEntityHeading(ped, camBase.h + rot)
            if TaskStandStill then TaskStandStill(ped, -1) end
        end
        stepping = false
    end)
end

local function fadeOut(ms)
    if Studio.fade and DoScreenFadeOut then DoScreenFadeOut(ms or 250); Wait((ms or 250) + 60) end
end
local function fadeIn(ms)
    if Studio.fade and DoScreenFadeIn then DoScreenFadeIn(ms or 500) end
end

local function waitCollision(ped, x, y, z)
    if not HasCollisionLoadedAroundEntity then return end
    local t0 = GetGameTimer()
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() - t0 < 3000 do
        if RequestCollisionAtCoord then RequestCollisionAtCoord(x, y, z) end
        Wait(50)
    end
end

local function startStudio(spot)
    studioGen = studioGen + 1
    local gen = studioGen
    setLocked(true)
    fadeOut(250)
    if gen ~= studioGen then return end

    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    origin = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
    moved = spot ~= nil
    if spot then lockAt = { x = spot.x, y = spot.y, z = spot.z } end -- antes de moverlo, para que el bloqueo no lo devuelva

    if spot then
        if RequestCollisionAtCoord then RequestCollisionAtCoord(spot.x, spot.y, spot.z) end
        SetEntityCoords(ped, spot.x, spot.y, spot.z, false, false, false, false)
        SetEntityHeading(ped, spot.h or 0.0)
        waitCollision(ped, spot.x, spot.y, spot.z)
        camBase = { x = spot.x, y = spot.y, z = spot.z, h = spot.h or 0.0 }
    else
        waitCollision(ped, c.x, c.y, c.z)
        local c2 = GetEntityCoords(ped)
        camBase = { x = c2.x, y = c2.y, z = c2.z, h = GetEntityHeading(ped) }
    end
    if gen ~= studioGen then return end
    zoom, rot = 1.0, 0.0
    holdPed()

    -- limpia el entorno una vez (los peatones/coches nuevos los frena hideWorld)
    if Studio.hideWorld then
        if ClearAreaOfPeds then ClearAreaOfPeds(camBase.x, camBase.y, camBase.z, 60.0, 1) end
        if ClearAreaOfVehicles then
            ClearAreaOfVehicles(camBase.x, camBase.y, camBase.z, 60.0, false, false, false, false, false)
        end
    end
    if Studio.hideHud and DisplayRadar then DisplayRadar(false) end

    -- cámara propia (se crea y se activa UNA vez; no se vuelve a activar salvo que se pierda)
    local full = Studio.views and Studio.views.full
    local miss = missingCam()
    if full and #miss == 0 then
        camState = { dist = full.dist, camZ = full.camZ, tz = full.tz, fov = full.fov }
        cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        applyCam(camState)
        if SetCamActive then SetCamActive(cam, true) end
        RenderScriptCams(true, false, 0, true, true)
    else
        print(('[%s] cámara no disponible, faltan: %s (usa /personaje_diag)'):format(RES, table.concat(miss, ', ')))
    end

    -- hora fija y focos de luz estables
    CreateThread(function()
        local hr = math.rad(camBase.h)
        local fx, fy = -math.sin(hr), math.cos(hr)
        while uiOpen and gen == studioGen and camBase do
            if Studio.hour and NetworkOverrideClockTime then NetworkOverrideClockTime(Studio.hour, 0, 0) end
            if Studio.light and DrawLightWithRange then
                DrawLightWithRange(camBase.x + fx * 2.2, camBase.y + fy * 2.2, camBase.z + 1.3, 255, 244, 228, 8.0, 1.6)
                DrawLightWithRange(camBase.x + fx * 0.8, camBase.y + fy * 0.8, camBase.z + 2.4, 255, 244, 228, 6.0, 0.9)
            end
            Wait(0)
        end
    end)

    -- vigilante (cada 0,5 s): reactiva la cámara si el juego nos la quita
    local lostCount = 0
    CreateThread(function()
        while uiOpen and camBase and gen == studioGen do
            if RequestCollisionAtCoord then RequestCollisionAtCoord(camBase.x, camBase.y, camBase.z) end
            if cam and camState then
                local lost = false
                if DoesCamExist and not DoesCamExist(cam) then
                    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
                    lost = true
                elseif IsCamRendering then
                    lost = not IsCamRendering(cam)
                elseif GetRenderingCam then
                    lost = GetRenderingCam() ~= cam
                end
                -- solo actúa si se pierde dos comprobaciones seguidas (si no, provocaba tirones)
                lostCount = lost and (lostCount + 1) or 0
                if lostCount >= 2 then
                    lostCount = 0
                    if SetCamActive then SetCamActive(cam, true) end
                    RenderScriptCams(true, false, 0, true, true)
                    applyCam(camState)
                end
            end
            Wait(500)
        end
    end)

    -- mueve el personaje un pelín cada cierto tiempo (Config.Studio.nudgeEvery, 0 = no)
    local every = tonumber(Studio.nudgeEvery) or 15000
    if every > 0 then
        CreateThread(function()
            while uiOpen and camBase and gen == studioGen do
                Wait(every)
                if uiOpen and camBase and gen == studioGen then nudge() end
            end
        end)
    end

    fadeIn(500)
end

local function stopStudio()
    studioGen = studioGen + 1
    tweenId = tweenId + 1
    if cam then
        RenderScriptCams(false, false, 0, true, true)
        if DestroyCam then DestroyCam(cam, false) end
        cam = nil
    end
    local ped = PlayerPedId()
    local dest = Studio.exit
    if not dest and moved and origin then dest = origin end
    if dest then
        lockAt = { x = dest.x, y = dest.y, z = dest.z }
        SetEntityCoords(ped, dest.x, dest.y, dest.z, false, false, false, false)
        SetEntityHeading(ped, dest.h or 0.0)
    end
    if DisplayRadar then DisplayRadar(true) end
    if NetworkClearClockTimeOverride then NetworkClearClockTimeOverride() end
    camBase, camState, origin, moved = nil, nil, nil, false
end

-- Emergencia: libera al propio jugador si se queda inmóvil (no actúa con el creador abierto)
RegisterCommand('personaje_desbloquear', function()
    if uiOpen then return end
    waitingServer = false
    setLocked(false)
    print(('[%s] jugador desbloqueado a mano'):format(RES))
end, false)

RegisterCommand('personaje_camdebug', function()
    camDebug = not camDebug
    print(('[%s] depuración de cámara: %s (mueve zoom/giro y mira esta consola)'):format(RES, camDebug and 'ACTIVA' or 'apagada'))
end, false)

RegisterCommand('personaje_diag', function()
    print(('[%s] funciones disponibles para el creador:'):format(RES))
    for _, n in ipairs(DIAG) do print(('  %-34s %s'):format(n, has(n) and 'OK' or 'FALTA')) end
end, false)

-- ---------------------------------------------------------------- modelo, cuerpo, ropa

local function waitModelChange()
    Wait(100)
    local t0 = GetGameTimer()
    while GetGameTimer() - t0 < 8000 do
        local s = GetPlayerModelChangeState()
        if s == 2 then return true end
        if s == -1 then return false end
        Wait(100)
    end
    return false
end

local function setModel(hex)
    if not hex or hex == currentModel then return true end
    if not SetPlayerModel(PlayerId(), hex) then return false end
    if waitModelChange() then
        currentModel = hex
        currentOutfit = nil -- el cambio de modelo quita la ropa
        if ClearPedTasksImmediately then ClearPedTasksImmediately(PlayerPedId()) end
        if TaskStandStill then TaskStandStill(PlayerPedId(), -1) end
        if uiOpen and camBase then holdPed() end
        return true
    end
    return false
end

local function setBody(body)
    if type(body) ~= 'table' then return end
    local ok, reason = SetPedBodyShape(PlayerPedId(), body)
    if ok == false then print(('[%s] SetPedBodyShape: %s'):format(RES, tostring(reason))) end
end

local function setOutfit(items, variants, key)
    if key == currentOutfit then return end
    if #items == 0 and currentOutfit == nil then return end -- nada que quitar
    local ok, reason = SetPlayerOutfit(items, variants)
    if ok then
        currentOutfit = key
    else
        print(('[%s] SetPlayerOutfit: %s'):format(RES, tostring(reason)))
    end
end

-- ---------------------------------------------------------------- vista previa (con cola)

-- La UI envía índices; modelo y piezas se resuelven con Config/Catalog (shared)
local function runPreview(d)
    local m = Config.Models[tonumber(d.model) or 0]
    local hex = m and m.model
    if not hex and #Config.Models == 0 then -- sin selector de peds: modelo base por género (si hay)
        local bm = Config.BaseModels and Config.BaseModels[d.gender]
        if type(bm) == 'string' and bm ~= '' then hex = bm end
    end
    local before = currentModel
    if hex then setModel(hex) end
    if currentModel ~= before then refreshBody() end
    setBody(d.body)
    if d.gender == 'male' or d.gender == 'female' then
        local items, variants = Catalog.resolve(d.pieces, d.gender)
        setOutfit(items, variants, table.concat(items, ','))
    end
end

local function queuePreview(d)
    previewPending = d
    if previewBusy then return end
    previewBusy = true
    CreateThread(function()
        while previewPending do
            local d2 = previewPending
            previewPending = nil
            local ok, err = pcall(runPreview, d2)
            if not ok then print(('[%s] error en la vista previa: %s'):format(RES, tostring(err))) end
        end
        previewBusy = false
    end)
end

-- ---------------------------------------------------------------- controles de cuerpo

-- Nombre visible de un control: Config.BodyLabels, o traducción palabra a palabra.
-- Devuelve nil si el id es solo un número/hash sin nombre.
local function bodyLabel(id)
    local given = Config.BodyLabels and Config.BodyLabels[id]
    if given then return given end
    if id:match('^%d+$') or id:match('^0[xX]%x+$') or (#id >= 8 and id:match('^%x+$')) then return nil end
    local words = {}
    for w in id:gmatch('[^_%s]+') do
        local lw = w:lower()
        words[#words + 1] = (Config.BodyWords and Config.BodyWords[lw]) or lw
    end
    local text = table.concat(words, ' ')
    return text:sub(1, 1):upper() .. text:sub(2)
end

-- Añade a la lista de sliders los controles que tenga el ped (los sin nombre se ocultan)
local function withDiscoveredBody(base, quiet)
    local out, known = {}, {}
    for _, c in ipairs(base or {}) do
        out[#out + 1] = c
        known[tostring(c.id)] = true
    end
    if not Config.BodyAuto then return out end

    local list, reason = GetPedBodyControls(PlayerPedId())
    if type(list) ~= 'table' then
        if not quiet then print(('[%s] sin controles de cuerpo: %s'):format(RES, tostring(reason))) end
        return out
    end
    local hidden, unnamed = 0, 0
    for _, c in ipairs(list) do
        local id = tostring(c.id or c[1] or '')
        if id ~= '' and not known[id] then
            known[id] = true
            local label = bodyLabel(id)
            if not label and not Config.BodyHideUnnamed then
                unnamed = unnamed + 1
                label = ('Ajuste %02d'):format(unnamed)
            end
            if label then
                out[#out + 1] = {
                    id = id, label = label,
                    min = Config.BodyAutoMin, max = Config.BodyAutoMax, step = 0.05,
                }
            else
                hidden = hidden + 1
            end
        end
    end
    if hidden > 0 and not quiet then
        print(('[%s] %d controles de cuerpo sin nombre ocultos (ver /personaje_controles y Config.BodyLabels)'):format(RES, hidden))
    end
    return out
end

local bodySig = ''
local function bodySignature(list)
    local t = {}
    for _, c in ipairs(list or {}) do t[#t + 1] = tostring(c.id) end
    return table.concat(t, '|')
end

-- Al cambiar de modelo los controles de cuerpo pueden cambiar: se avisa al menú
refreshBody = function()
    if not uiOpen then return end
    local list = withDiscoveredBody(Config.Body, true)
    local sig = bodySignature(list)
    if sig ~= bodySig then
        bodySig = sig
        SendNUIMessage({ action = 'body', body = list })
    end
end

-- ---------------------------------------------------------------- abrir / cerrar UI

local function closeUi()
    uiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    stopStudio()
end

RegisterNetEvent('hispania-personaje:open')
AddEventHandler('hispania-personaje:open', function(serverCfg)
    waitingServer = false
    if uiOpen then stopStudio() end -- ya estaba abierto (p. ej. /resetpersonaje en pleno creador)
    serverCfg.body = withDiscoveredBody(serverCfg.body)
    bodySig = bodySignature(serverCfg.body)
    uiOpen = true
    currentModel, currentOutfit = nil, nil
    CreateThread(function()
        startStudio(serverCfg.spot)
        if not uiOpen then return end
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', config = serverCfg })
        SendNUIMessage({ action = 'cam', ok = cam ~= nil })
    end)
end)

RegisterNetEvent('hispania-personaje:error')
AddEventHandler('hispania-personaje:error', function(msg, step)
    SendNUIMessage({ action = 'error', message = msg, step = step })
end)

-- Aplica un personaje guardado (al entrar) o recién creado
RegisterNetEvent('hispania-personaje:apply')
AddEventHandler('hispania-personaje:apply', function(data)
    waitingServer = false
    CreateThread(function()
        setLocked(true) -- sigue bloqueado mientras se aplica
        if uiOpen then
            fadeOut(250)
            closeUi()
        end
        -- espera a que acabe cualquier vista previa en curso (máx. 5 s, para no quedarse colgado)
        local w0 = GetGameTimer()
        while previewBusy and GetGameTimer() - w0 < 5000 do Wait(100) end
        previewBusy = false

        -- cada paso va protegido: si uno falla, se imprime el error y se sigue hasta desbloquear
        local function step(name, fn)
            local ok, err = pcall(fn)
            if not ok then print(('[%s] error aplicando personaje (%s): %s'):format(RES, name, tostring(err))) end
        end
        step('modelo', function() if data.model then setModel(data.model) end end)
        step('cuerpo', function() setBody(data.body) end)
        step('ropa', function()
            if data.outfit and data.outfit.items and #data.outfit.items > 0 then
                currentOutfit = nil
                setOutfit(data.outfit.items, data.outfit.variants or {}, 'saved')
            end
        end)
        Wait(300)
        pcall(fadeIn, 500)
        setLocked(false)
    end)
end)

-- ---------------------------------------------------------------- callbacks NUI

RegisterNUICallback('preview', function(data, cb)
    if uiOpen and type(data) == 'table' then queuePreview(data) end
    cb('ok')
end)

RegisterNUICallback('camera', function(data, cb)
    if uiOpen and camBase and type(data) == 'table' then
        if data.zoom then zoom = clamp(tonumber(data.zoom) or 1.0, 0.35, 2.2) end
        if data.rot then
            rot = (tonumber(data.rot) or 0.0) % 360.0
            SetEntityHeading(PlayerPedId(), camBase.h + rot)
        end
        if type(data.view) == 'string' and Studio.views and Studio.views[data.view] then
            goView(data.view)
        elseif data.zoom and camState then
            applyCam(camState)
        end
        if camDebug then
            local pos = (cam and GetCamCoord) and GetCamCoord(cam) or nil
            print(('[%s] camara: zoom=%.2f rot=%.0f cam=%s pos=%s'):format(RES, zoom, rot, tostring(cam),
                pos and ('%.2f, %.2f, %.2f'):format(pos.x, pos.y, pos.z) or 'n/d'))
        end
    end
    cb('ok')
end)

-- Cada clic / movimiento de ratón / tecla del menú cuenta como actividad del jugador
RegisterNUICallback('activity', function(_, cb)
    if uiOpen then
        if InvalidateIdleCam then InvalidateIdleCam() end
        if InvalidateVehicleIdleCam then InvalidateVehicleIdleCam() end
    end
    cb('ok')
end)

-- Botón "Mover un poco" del menú
RegisterNUICallback('nudge', function(_, cb)
    if uiOpen then stepForward() end
    cb('ok')
end)

RegisterNUICallback('save', function(data, cb)
    if uiOpen and type(data) == 'table' then
        TriggerServerEvent('hispania-personaje:save', data)
    end
    cb('ok')
end)

-- ---------------------------------------------------------------- arranque

-- Espera a que el jugador este de verdad en el mundo: sesion iniciada, ped valido y posicion estable
-- (no en 0,0 ni moviendose por el spawn). Tope de 45 s para no quedarse esperando para siempre.
local function waitUntilSettled()
    local t0 = GetGameTimer()
    local last, still = nil, 0
    while GetGameTimer() - t0 < 45000 do
        local ped = PlayerPedId()
        if NetworkIsSessionStarted() and ped ~= 0 then
            local c = GetEntityCoords(ped)
            local atOrigin = math.abs(c.x) < 1.0 and math.abs(c.y) < 1.0
            if not atOrigin and last then
                local dx, dy, dz = c.x - last.x, c.y - last.y, c.z - last.z
                if dx * dx + dy * dy + dz * dz < 0.25 then still = still + 1 else still = 0 end
            else
                still = 0
            end
            last = { x = c.x, y = c.y, z = c.z }
            if still >= 4 then return end -- unos 2 s quieto en el mismo sitio
        end
        Wait(500)
    end
end

CreateThread(function()
    local t0 = GetGameTimer()
    waitUntilSettled()
    -- Al entrar de cero, aplicar el modelo y la ropa mientras la pantalla de carga de VI:MP sigue
    -- delante la deja colgada ("ENTERING WORLD"). Esperamos a que termine de cargar:
    -- 1) si existe, la funcion que dice si la pantalla de carga sigue activa; 2) una pausa fija.
    if has('GetIsLoadingScreenActive') then
        while GetIsLoadingScreenActive() and GetGameTimer() - t0 < 90000 do Wait(500) end
    end
    local delay = Studio.joinDelay or 15000
    local left = delay - (GetGameTimer() - t0)
    if left > 0 then Wait(left) end
    local ped0 = PlayerPedId()
    local c0 = GetEntityCoords(ped0)
    lockAt = nil
    setLocked(true) -- aqui empieza el bloqueo (ya no durante la carga)
    TriggerServerEvent('hispania-personaje:ready', c0.x, c0.y, c0.z, GetEntityHeading(ped0))
    -- seguridad: si el servidor no contesta, no dejar al jugador congelado para siempre
    Wait(Studio.lockTimeout or 20000)
    if waitingServer then
        waitingServer = false
        print(('[%s] el servidor no respondió; se desbloquea al jugador'):format(RES))
        setLocked(false)
    end
end)

-- Admin: posición actual (para /personaje_setspot en el servidor)
RegisterNetEvent('hispania-personaje:getpos')
AddEventHandler('hispania-personaje:getpos', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    TriggerServerEvent('hispania-personaje:pos', c.x, c.y, c.z, GetEntityHeading(ped))
end)

-- Herramienta para el administrador: lista los controles de cuerpo del ped.
-- Salida en la consola F8 / vimp.log.
RegisterCommand('personaje_controles', function()
    local list, reason = GetPedBodyControls(PlayerPedId())
    if not list then
        print(('[%s] sin controles: %s'):format(RES, tostring(reason)))
        return
    end
    print(('[%s] %d controles de cuerpo:'):format(RES, #list))
    for _, c in ipairs(list) do
        print(('  id=%s valor=%s'):format(tostring(c.id or c[1]), tostring(c.value or c[2])))
    end
end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    locked = false
    uiOpen = false
    SetNuiFocus(false, false)
    stopStudio()
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    if SetEntityInvincible then SetEntityInvincible(ped, false) end
    if SetPlayerControl then SetPlayerControl(PlayerId(), true, 0) end
    if DoScreenFadeIn then DoScreenFadeIn(0) end
    if SetCinematicButtonActive then SetCinematicButtonActive(true) end
end)