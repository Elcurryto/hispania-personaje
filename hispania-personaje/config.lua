Config = {}

-- Edad permitida del personaje
Config.MinAge = 18
Config.MaxAge = 80

-- Longitud permitida de nombre y apellidos (en caracteres)
Config.NameMin = 2
Config.NameMax = 16

-- ¿Se puede elegir el aspecto base (peds)?
--   true  = el jugador elige entre los peds (people.lua o Config.Models): sale la pestaña "Aspecto base".
--   false = no hay selector de peds: se usa el personaje online y solo se personalizan piezas y cuerpo.
Config.UseModels = true
-- Con UseModels = false: modelo base por género (opcional). nil = se deja el modelo que ya tenga el jugador.
Config.BaseModels = { male = nil, female = nil }   -- ej.: male = '0x0000000000000000'

-- Modelos: si es true, se generan automáticamente desde people.lua
-- (HispaniaPeople, 1018 personas). Si es false, rellena Config.Models a mano:
-- { label = 'Jason', gender = 'male', model = '0x0000000000000000' }
Config.UsePeopleCatalog = true
Config.Models = {
}

-- Piezas que el jugador puede elegir (catálogo pieces.lua). 'key' es la categoría
-- de HispaniaPieces; 'group' agrupa los controles en la interfaz.
-- Comenta o borra una línea para ocultar esa categoría.
Config.Slots = {
    -- Aspecto
    { key = 'hair',         label = 'Pelo',            group = 'Aspecto', view = 'face' },
    { key = 'hair_colour',  label = 'Color de pelo',   group = 'Aspecto', view = 'face' },
    { key = 'beard',        label = 'Barba',           group = 'Aspecto', view = 'face' },
    { key = 'beard_colour', label = 'Color de barba',  group = 'Aspecto', view = 'face' },
    { key = 'brows',        label = 'Cejas',           group = 'Aspecto', view = 'face' },
    { key = 'makeup',       label = 'Maquillaje',      group = 'Aspecto', view = 'face' },
    { key = 'nails',        label = 'Uñas',            group = 'Aspecto', view = 'torso' },
    { key = 'piercings',    label = 'Piercings',       group = 'Aspecto', view = 'face' },
    { key = 'grills',       label = 'Dientes de oro',  group = 'Aspecto', view = 'face' },
    { key = 'ink',          label = 'Tatuaje',         group = 'Aspecto', view = 'torso' },
    -- Ropa
    { key = 'tshirts',      label = 'Camiseta',        group = 'Ropa', view = 'torso' },
    { key = 'shirts',       label = 'Camisa',          group = 'Ropa', view = 'torso' },
    { key = 'jumpers',      label = 'Jersey',          group = 'Ropa', view = 'torso' },
    { key = 'hoodies',      label = 'Sudadera',        group = 'Ropa', view = 'torso' },
    { key = 'jackets',      label = 'Chaqueta',        group = 'Ropa', view = 'torso' },
    { key = 'vests',        label = 'Chaleco',         group = 'Ropa', view = 'torso' },
    { key = 'bras',         label = 'Sujetador',       group = 'Ropa', view = 'torso' },
    { key = 'bodysuits',    label = 'Body',            group = 'Ropa', view = 'torso' },
    { key = 'dresses',      label = 'Vestido',         group = 'Ropa', view = 'torso' },
    { key = 'coveralls',    label = 'Mono',            group = 'Ropa', view = 'torso' },
    { key = 'trousers',     label = 'Pantalón',        group = 'Ropa', view = 'legs' },
    { key = 'shorts',       label = 'Pantalón corto',  group = 'Ropa', view = 'legs' },
    { key = 'skirts',       label = 'Falda',           group = 'Ropa', view = 'legs' },
    { key = 'leggings',     label = 'Mallas',          group = 'Ropa', view = 'legs' },
    { key = 'underwear',    label = 'Ropa interior',   group = 'Ropa', view = 'legs' },
    { key = 'socks',        label = 'Calcetines',      group = 'Ropa', view = 'feet' },
    { key = 'shoes',        label = 'Calzado',         group = 'Ropa', view = 'feet' },
    { key = 'armour',       label = 'Armadura',        group = 'Ropa', view = 'torso' },
    { key = 'costumes',     label = 'Disfraz',         group = 'Ropa', view = 'torso' },
    -- Accesorios
    { key = 'hats',         label = 'Gorro / sombrero', group = 'Accesorios', view = 'face' },
    { key = 'helmets',      label = 'Casco',           group = 'Accesorios', view = 'face' },
    { key = 'glasses',      label = 'Gafas',           group = 'Accesorios', view = 'face' },
    { key = 'masks',        label = 'Máscara',         group = 'Accesorios', view = 'face' },
    { key = 'headphones',   label = 'Auriculares',     group = 'Accesorios', view = 'face' },
    { key = 'watches',      label = 'Reloj',           group = 'Accesorios', view = 'torso' },
    { key = 'bracelets',    label = 'Pulsera',         group = 'Accesorios', view = 'torso' },
    { key = 'necklaces',    label = 'Collar',          group = 'Accesorios', view = 'face' },
    { key = 'rings',        label = 'Anillo',          group = 'Accesorios', view = 'torso' },
    { key = 'bags',         label = 'Bolso / mochila', group = 'Accesorios', view = 'torso' },
}

-- Sliders de cuerpo (SetPedBodyShape). 'id' es el nombre o el id hex del control.
Config.Body = {
    { id = 'neck_fat', label = 'Cuello', min = -1.0, max = 1.0, step = 0.05 },
}

-- Nombres de los sliders de cuerpo. Los ids legibles (p. ej. 'neck_fat') se traducen
-- solos con Config.BodyWords; los que sean solo un número/hash y no tengan nombre aquí
-- se ocultan (Config.BodyHideUnnamed). Rellena Config.BodyLabels con lo que salga
-- en /personaje_controles:  BodyLabels['id'] = 'Nombre visible'
Config.BodyLabels = {
    neck_fat = 'Cuello',
}
Config.BodyHideUnnamed = false -- false = los controles sin nombre salen como "Ajuste 01", "Ajuste 02"…
Config.BodyWords = {
    neck='cuello', fat='grosor', arm='brazo', arms='brazos', leg='pierna', legs='piernas',
    chest='pecho', breast='pecho', waist='cintura', hip='cadera', hips='caderas',
    shoulder='hombro', shoulders='hombros', belly='vientre', stomach='estómago',
    thigh='muslo', thighs='muslos', calf='gemelo', calves='gemelos', biceps='bíceps',
    triceps='tríceps', forearm='antebrazo', forearms='antebrazos', hand='mano',
    hands='manos', foot='pie', feet='pies', head='cabeza', face='cara', jaw='mandíbula',
    butt='glúteos', glutes='glúteos', back='espalda', muscle='músculo', muscles='músculos',
    size='tamaño', width='ancho', length='largo', height='altura', upper='superior',
    lower='inferior', left='izquierdo', right='derecho', wrist='muñeca', ankle='tobillo',
    torso='torso', abs='abdominales', traps='trapecios', body='cuerpo', weight='peso',
}

-- Si es true, al abrir el creador el cliente pregunta al juego por TODOS los
-- controles de cuerpo del ped (GetPedBodyControls) y añade un slider por cada
-- uno que no esté ya en Config.Body. Rango por defecto de esos sliders:
Config.BodyAuto = true
Config.BodyAutoMin = -1.0
Config.BodyAutoMax = 1.0

-- Nombre que verán los demás jugadores (SetPlayerDisplayName, máx. 32 bytes)
Config.NameFormat = '%s %s' -- nombre, apellidos

-- Estudio del creador: cámara, luz y posición mientras se crea el personaje.
--
-- UBICACIÓN ESTÁNDAR: lo más fácil es ponerte donde quieras (un sitio despejado, mirando
-- hacia donde quieres que mire el personaje) y escribir en el juego:  /personaje_setspot
-- Se guarda en la base de datos y se usa al momento, sin tocar este archivo ni reiniciar.
-- (Necesita el permiso: add_ace group.admin command.personaje_setspot allow)
-- También puedes fijarla a mano con coords = { x = 0.0, y = 0.0, z = 0.0, h = 0.0 }
-- (la que guardes con /personaje_setspot tiene prioridad sobre esta).
-- Con coords = nil (y sin /personaje_setspot) se crea donde aparezca el jugador.
--
-- Cada jugador que crea a la vez recibe un sitio propio: una cuadrícula que empieza en ese
-- punto, separada 'spacing' metros ('columns' sitios por fila). 'spots' (opcional) es una
-- lista fija de { x, y, z, h } que se usa antes que la cuadrícula.
-- exit = { x, y, z, h } es donde aparece el personaje al TERMINAR (nil = donde estaba antes).
--
-- hour fuerza la hora del día (nil = no tocar). light añade focos frente al personaje.
-- hideWorld quita peatones y coches alrededor mientras se crea. hideHud oculta HUD y radar.
-- fade hace fundido a negro al entrar/salir del creador (oculta teletransportes y cambios de modelo).
-- isolate pone a cada jugador en su propio "mundo" (routing bucket) para que nadie vea a nadie
-- creando; solo funciona si VI:MP tiene SetPlayerRoutingBucket (si no, se ignora).
-- lockTimeout: si el servidor no responde en estos ms al entrar, se desbloquea al jugador.
-- Cada vista: dist = distancia de la cámara, camZ/tz = altura de la cámara y del punto al
-- que mira (respecto al centro del ped), fov = ángulo.
Config.Studio = {
    coords = nil,       -- ej.: { x = 0.0, y = 0.0, z = 0.0, h = 0.0 }
    spots = nil,
    exit = nil,         -- ej.: { x = 0.0, y = 0.0, z = 0.0, h = 0.0 }
    spacing = 12.0,
    columns = 4,
    hour = 12,
    light = true,
    hideWorld = true,
    hideHud = true,
    fade = true,
    isolate = false,
    lockTimeout = 20000,
    joinDelay = 15000,  -- ms que espera tras entrar antes de aplicar el personaje (la pantalla de carga debe haber terminado). 0 = sin espera
    nudgeEvery = 15000, -- ms entre "mover un poco" automáticos contra la cámara cinematográfica (0 = no)
    tween = 450,        -- ms que tarda la cámara en moverse entre vistas
    views = {
        full  = { dist = 3.6, camZ = 0.15,  tz = -0.05, fov = 45.0 },
        face  = { dist = 1.0, camZ = 0.65,  tz = 0.65,  fov = 40.0 },
        torso = { dist = 1.8, camZ = 0.30,  tz = 0.25,  fov = 45.0 },
        legs  = { dist = 2.0, camZ = -0.35, tz = -0.40, fov = 45.0 },
        feet  = { dist = 1.6, camZ = -0.75, tz = -0.80, fov = 45.0 },
    },
}
