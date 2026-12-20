
Creador de personaje al entrar para HispaniaRP (VI:MP). Un personaje por licencia, guardado en la base SQLite del servidor (`VimpDbQuery`).

## Instalación

1. Copia la carpeta `hispania-personaje` a `resources/` (incluye `pieces.lua` y `people.lua`).
2. En `server.cfg`:

```cfg
ensure hispania-personaje
add_ace group.admin command.resetpersonaje allow
add_ace group.admin command.personaje_setspot allow
```

## Qué hay integrado

- `people.lua` → `Config.Models`: los 1018 modelos se generan solos (separados por género, con buscador en la interfaz). Desactívalo con `Config.UsePeopleCatalog = false`.
- `pieces.lua` → `Config.Slots`: cada categoría (pelo, barba, tatuajes, camisetas, pantalones, calzado, gafas…) es un control con ‹ › y barra: `Ninguno` o pieza `n / total`. Solo salen las piezas del género elegido (`m`/`f`/`a`). Comenta una línea de `Config.Slots` para ocultar una categoría.
- Cuerpo: con `Config.BodyAuto = true`, al abrir el creador se piden al juego todos los controles del ped (`GetPedBodyControls`) y se crea un slider por cada uno, además de `neck_fat`.
- `catalog.lua` es código compartido cliente/servidor que lee ambos catálogos.

## Flujo en dos pasos

1. **Documento de identidad:** nombre, apellidos, sexo y edad (se valida antes de continuar).
2. **Creador:** aspecto, ropa, cuerpo y cámara. Botón «Atrás» para volver al documento. Si el servidor rechaza un dato del documento, vuelve al paso 1.

## Novedades 1.5

- **Menú nuevo:** paneles oscuros con acento verde, categorías arriba con flechas ‹ › (también con la rueda del ratón), lista de pasos y progreso a la derecha, barra de cámara abajo y botón Aleatorio.
- **`Config.UseModels`:** `true` = el jugador elige entre los peds (pestaña "Aspecto base"); `false` = solo personaje online con piezas y cuerpo. Con `false` puedes fijar un modelo base por género en `Config.BaseModels`.
- **Botón "Mover un poco"** y `Config.Studio.nudgeEvery` (ms, 0 = desactivado): giran al personaje 0,6° un instante para que el juego no lo vea inactivo (cámara cinematográfica).
- Menos tirones: ya no se cancela la animación cada segundo ni se llama a las funciones cinematográficas en cada frame.

## Ubicación de creación, bloqueo y cámara (1.2)

- **Ubicación estándar:** colócate en un sitio despejado, mirando hacia donde quieras que mire el personaje, y escribe `/personaje_setspot`. Se guarda en la base de datos y se usa al momento, sin reiniciar. Necesita `add_ace group.admin command.personaje_setspot allow`. También puedes fijarla a mano en `Config.Studio.coords`. Si hay varios jugadores creando a la vez, cada uno recibe un sitio de la cuadrícula (`spacing`, `columns`). `Config.Studio.exit` es dónde aparece el personaje al terminar (nil = donde estaba).
- **Personaje inmovilizado:** desde que carga el recurso hasta que se aplica el personaje, el jugador queda congelado, sin controles, invencible y sin poder cambiar de cámara. Si el servidor no responde en `lockTimeout` ms, se desbloquea solo para no dejarlo atascado.
- **Sin cámara cinematográfica:** cada frame se cancela la cámara de inactividad y la cinematográfica, y además cada clic, tecla o movimiento de ratón del menú envía un aviso de actividad al juego (`activity`).
- **Entorno limpio:** `hideWorld` quita peatones y coches alrededor, `hideHud` oculta HUD y radar, `fade` hace fundido a negro al entrar y salir. `isolate = true` pone a cada jugador en su propio routing bucket (solo si existe `SetPlayerRoutingBucket`).
- **Cámara:** cuerpo entero y de frente con vistas Cuerpo / Cara / Torso / Piernas / Pies. En el menú: arrastrar con el ratón gira al personaje y la rueda acerca o aleja. Cambia sola según lo que toques.
- **Seguridad:** el servidor solo acepta un guardado de quien tiene el creador abierto.
- `/personaje_diag` (consola F8) lista qué funciones de cámara, luz, bloqueo y fundido existen en tu VI:MP (OK / FALTA).

## Entrada al servidor

El bloqueo y el personaje se aplican cuando el jugador ya está en el mundo, no durante la carga. `Config.Studio.joinDelay`
(ms, por defecto 15000) es la espera mínima tras entrar antes de aplicar el modelo y la ropa; si la pantalla de carga
de VI:MP tarda más, súbelo (por ejemplo 30000). Con 0 se aplica en cuanto el personaje está quieto.

## Sliders de cuerpo

Los ids legibles se traducen solos (`Config.BodyWords`) y los que solo son un número o hash sin nombre se ocultan (`Config.BodyHideUnnamed`). Para ponerles nombre: `/personaje_controles` y añade `Config.BodyLabels['id'] = 'Nombre'`.

## Base de datos

La tabla guarda `model_key` (clave de 64 bits) y `pieces` (JSON categoría → hash), no índices, así que regenerar `people.lua`/`pieces.lua` no rompe personajes ya creados. Si venías de la 1.0, las columnas nuevas se añaden solas al iniciar el recurso.

## Puntos a comprobar en la primera prueba

- Los sliders automáticos usan rango -1..1 (`Config.BodyAutoMin/Max`). Si algún control necesita otro rango, añádelo a `Config.Body` con su `min`/`max`.
- Las piezas se aplican con variante `0` (los catálogos no traen variantes). Asumo que `SetPlayerOutfit` reemplaza el conjunto completo; si al quitar una pieza sigue puesta, avísame.
- Hay máximo 64 piezas por conjunto. No hay reglas de incompatibilidad (p. ej. vestido + pantalón).
- Si `GetPedBodyControls` devuelve ids numéricos en lugar de nombres, el guardado los acepta como texto; revisa la consola F8 con `/personaje_controles`.
<img width="1920" height="1080" alt="image2" src="https://github.com/user-attachments/assets/f1000091-075c-444b-8ed8-bd9dbc9ba82e" />
<img width="1920" height="1080" alt="image" src="https://github.com/user-attachments/assets/00771c3a-9558-4301-8727-d16d44417a6d" />
