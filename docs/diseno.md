# Mi música — diseño (Elefante)

Estado a 2026-12-18, tras la auditoría Pez Dorado de la variante «directo» y
con la tanda de mejoras (carátula grande, listas de reproducción y logo)
diseñada antes de codificar más abajo.

## Mejoras 2026-12-18 (tanda 2)

### 1. Carátula más grande

- La carátula del panel «Lo que suena» pasa de 64 a **112 unidades
  `Style.space`** (misma `Portada`, radio del tema) y el bloque de
  título/artista/álbum se centra verticalmente a su derecha con más aire.
- En la barra la carátula sigue limitada al alto de la barra; cuando no suena
  música (o la canción no tiene carátula) el hueco muestra el **logo** del
  widget. La lista mantiene sus miniaturas.
- El panel crece en alto lo justo para la carátula nueva; el tope de pantalla
  de `KeyboardPanel.fittedContentHeight` sigue aplicando. Sin scroll exterior.

### 2. Listas de reproducción

- **Datos** en `~/.local/share/mimusica/listas.json` (no en caché), con
  `{version:1, listas:[{id, n, p:[rutas]}]}`. `id` estable; `n` nombre
  recortado a 60 caracteres; `p` rutas de canciones (se resuelven contra la
  biblioteca por `porRuta` con `hasOwnProperty` y tipo numérico). Límites:
  **50 listas** y **2000 pistas por lista** (también aplicados al crear/añadir
  y al cargar, con deduplicación por ruta). Se exige `n` string, se ignoran
  arrays y rutas largas (>1024). Si el JSON está corrupto o la versión no es 1
  se bloquea la escritura (`listasBloqueadas`) para no perder el archivo.
  Directorio `0700` y archivo `0600` creados/preparados al arrancar;
  `FileView` con `atomicWrites: true` y `onSaveFailed` avisa al registro.
- **Pestaña nueva «Listas»** (5.ª) junto a Canciones/Álbumes/Artistas/Géneros,
  con botones de pestaña compactos para que quepan. Lista las playlists con
  nombre, número de canciones y carátula de la primera canción existente.
  Abrir una lista muestra sus canciones como un grupo más (con «Volver»,
  buscador, reproducir todo/aleatorio). El estado recuerda la lista abierta
  por `id` en `estado.json`.
- **Crear / renombrar / borrar**: botón «Nueva lista» (siempre en la fila de
  pestañas, icono `+`, atajo `Ctrl+N`) y botones en la cabecera de la lista
  abierta. Editor de nombre en un formulario emergente dentro del panel
  (Enter guarda, Esc cancela); borrado con confirmación (Enter/Esc y botones).
  Sin diálogos nativos. Una lista nueva vacía se abre en la pestaña Listas.
- **Añadir canciones**: botón `+` en cada fila de canción (discreto, siempre
  visible) y botón en la cabecera de álbum/artista/género que añade las
  canciones visibles (respeta el buscador); atajo `Ctrl+P` añade la canción
  seleccionada. Abre un selector dentro del panel con las listas existentes y
  «Nueva lista…»; si se elige nueva, el nombre se pide y las canciones
  pendientes se añaden al confirmar. Selector navegable con ↑/↓/Enter/Esc.
  No se duplican canciones dentro de una lista (por ruta).
- **Quitar canciones**: botón `✕` en cada fila dentro de una lista abierta.
  Reproducir una lista manda a mpv la cola visible de la lista, igual que ya
  ocurre con discos/artistas/géneros. Si no hay canciones/resultados/listas
  se muestra un mensaje explicativo en el hueco de la lista.
- **Límites**: 50 listas y 2000 pistas por lista, nombres 1..60 caracteres;
  contenido de listas vacío permitido y con mensaje «Lista vacía…». Los
  resúmenes (índice resuelto, cantidad y portada) se cachean por lista y se
  reconstruyen al cambiar listas o biblioteca. No se borran archivos de música.

### 3. Logo del widget

- Generado con Codex (3 propuestas), elegida **«Surco»**: disco circular con surco y
  triángulo de reproducción calado, 24×24, monocromo. Se guarda como
  `logo.svg`; la comparativa histórica queda en el respaldo local
  (`docs/logo-preview.png`) y el logo en `docs/logo.png` / `preview.png`.
- Componente `Logo.qml` lo pinta con el color del tema (máscara `MultiEffect`,
  como hace la bandeja de Omarchy), por lo que sigue el color de barra o panel
  en temas claros y oscuros. Verificado en barra sin reproducción y en
  `Portada` como relleno cuando falta carátula (filas, cabecera, panel).
- Dónde aparece: icono de la barra cuando no suena nada o está en reposo; en
  el hueco de carátula de la barra/panel cuando una canción no tiene imagen
  (en sustitución del glifo genérico). No sustituye carátulas reales.

### Riesgos/decisiones abiertas de esta tanda

- No tocar el repo remoto mientras siga la revisión de la tienda; los cambios
  van a la copia instalada y al respaldo local, y se documentan aquí.
- Las listas guardan rutas: si un archivo desaparece de `~/Music`, la lista
  conserva la ruta (no se muestra hasta que vuelva) y no se borra la entrada.
- El overlay de diálogos es propio (Rectangle/TextField) para no depender de
  ventanas nativas; teclado: Enter/Esc en el campo de nombre, ↑/↓/Enter/Esc
  en el selector, Esc/Enter en borrado. Revisar con Pez Dorado.
- Probado en vivo en la copia instalada: barra con logo y espectro, panel con
  carátula grande, crear lista con Ctrl+N, añadir canción con Ctrl+P al
  selector, abrir la lista en la pestaña Listas y ver canción y botón quitar.
  Los datos de prueba (`listas.json`, estado) se borraron/restauraron después.
- No se implementa reordenar canciones dentro de una lista ni listas
  inteligentes; las listas son manuales y el orden es el de inserción.
Este documento describe el reproductor tal como está instalado; se actualiza
**antes** de cada cambio de alcance.

## Propósito

Reproductor de la biblioteca local (`~/Music`) en la barra de Omarchy. mpv
suena aparte del shell y se controla por su socket JSON IPC; el panel muestra
carátula, espectro en vivo, progreso, controles y la biblioteca organizada en
Canciones, Álbumes, Artistas y Géneros. La barra muestra carátula, espectro,
título y una línea de progreso.

## Estado real (importante)

- **Repo** `~/Work/omarchy-mimusica`: versión **1.2.0**, estructura plana
  (`Panel.qml`, `CampoTexto.qml`, `Logo.qml`, `Ondas.qml`, `Portada.qml`,
  `logo.svg`, `biblioteca.py`, `espectro.py`, `portapapeles.py`, `manifest.json`,
  `README.md`, `LICENSE`, `preview.png`, `docs/`). Incluye las mejoras de la
  tanda 2 y las correcciones exigidas por la revisión anterior de la tienda
  (issue #15376 cerrada sin aprobar).
- **Instalado** `~/.config/omarchy/plugins/io.github.luisalgomez111.mimusica`:
  espejo de la raíz del repo (misma versión 1.2.0), sin copia `directo/`.
- **Respaldo local** en `~/Work/omarchy-mimusica-directo`; el histórico de la
  variante directo queda en el registro Pez Dorado.
- **Issue #15376 (bloqueada el 2026-12-03)**:
  - Medio: `FilterInput`/campos editables `TextInput` leen el portapapeles
    completo en cada cambio (QTBUG-149610). Sustituidos todos los campos por
    `CampoTexto.qml` con `TextEdit` plano (comprobación de formatos) y pegado
    acotado con `portapapeles.py` (`wl-paste`, 64 KiB, 1.5 s, watchdog 3 s).
  - Bajo: mapas JS con claves heredadas en metadatos → `Object.create(null)`
    y `hasOwnProperty` en `porRuta`, álbumes, artistas, géneros y listas.
  - Bajo: `biblioteca.py` abre con `O_NONBLOCK`, exige descriptor regular
    (`fstat`/`S_ISREG`), limita la lectura a 40 s y el QML tiene watchdog de
    60 s sobre el proceso lector.
- `Panel.qml` = versión 1.1.0 + cambios de abajo (ver Registro Pez Dorado).

### Cambios respecto de 1.1.0

1. Estructura plana en la raíz del repo; `Panel.qml` es la entrada del
   manifest; `biblioteca.py` se invoca desde `Panel.qml`.
2. Imports calificados `Ui.Panel` y `Commons.Color`.
3. Observa `pid` de mpv (`mpvPid`); se limpia y se resetean posición/duración
   al cortarse el socket.
4. La barra pide `time-pos` cada segundo aunque el panel esté cerrado (para
   la línea de progreso de la barra).
5. `Portada.qml` extraído a componente (carátula o glifo); carátula en ícono
   de barra, filas, cabecera de grupo y panel.
6. Barra: ícono con carátula y superposición de pausa, `Ondas` (13 barras,
   espectro con `espectro.py`), texto título·artista de 123 unidades
   `Style.space` y línea de progreso debajo.
7. Panel: espectro en vivo de 43 barras (`ondas.detalle`) entre la cabecera
   «Lo que suena» y la barra de progreso; lista acortada (258/318 en vez de
   300/360).
8. `espectro.py`: lee la salida de mpv con `parec` sobre el monitor del sink
   de PipeWire/PulseAudio y emite JSON por línea: `[13 bandas, 43 bandas]`
   normalizadas 0..1. No escribe audio a disco.
9. `Ondas` se mantiene encendido mientras `sonandoPanel` (con `mpvPid > 0`),
   para no reiniciar el lector en pausas ni saltos de pista; se apaga al
   detenerse la reproducción.
10. Conexión al socket solo si una prueba AF_UNIX confirma que el socket
    existe y acepta conexión (un mpv muerto deja `.sock` huérfano); sin
    intentos ciegos cada 5 s ni WARN repetidos cuando mpv está detenido.

## Decisiones y motivos

- **mpv como proceso separado + socket IPC**: la música sigue si el shell se
  recarga; el widget se reengancha cuando existe el socket.
- **Cola = lista visible**: `reproducirCola()` manda a mpv un `memory://`
  `.m3u` con las rutas visibles y luego `playlist-play-index`; aleatorio usa
  `playlist-shuffle`. «Reproducir todo» de un grupo respeta el filtro visible.
- **`biblioteca.py` sin dependencias**: lee etiquetas ID3 y portadas, cachea
  en `~/.cache/mimusica/etiquetas.json`; `-I -B` evita contaminación del
  entorno Python del sistema. Solo lee etiquetas/portadas de `.mp3`; para el
  resto de extensiones usa nombre de archivo/carpeta (limitación conocida).
- **Espectro por monitor de salida**: se elige el `monitor_source` del sink
  donde está el stream de mpv (nunca el micrófono). En PipeWire el
  sink-input de mpv no siempre trae `application.process.id`; se resuelve
  primero por ese campo y, si falta, por el `client` del sink-input contra
  `pactl list clients` (`index` → `application.process.id`). No se usa
  `properties["client.id"]` (es el object.id de PipeWire, no el índice).
- **`parec` sin `--monitor-stream`**: con el stream en pausa/corked esa
  opción no entrega datos; se captura el monitor del sink completo y se lee
  con `select` no bloqueante (timeout 0.5 s), revalidando el destino cada 4 s.
  El monitor del sink incluye cualquier audio que suene en el mismo sink; solo
  se emiten magnitudes normalizadas, no PCM.
- **FFT/bandas**: 1024 muestras a 24 kHz, ventana Hann; `BINS` son 14 bordes
  logarítmicos (2..480 bins) que producen **13 bandas** (se muestran todas,
  sin descartar ninguna); `EDGES` tiene 51 puntos que al deduplicar quedan en
  44 bordes → **43 bandas**. Escala dB `(-66..-10)` a 0..1.
- **Robustez del lector**: `pactl` con timeout y errores capturados; backoff
  de 0.3 a 5 s si `parec` no entrega datos; `PR_SET_PDEATHSIG=SIGTERM` en
  `parec` y cierre `terminate → wait(1s) → kill` para no dejar huérfanos;
  mensajes de estado suprimidos, solo errores limitados a uno cada 10 s.
- **Panel estable**: se conserva la última canción 800 ms en los saltos de
  pista (`sonandoPanel`, `cancionPanel`); el aviso de escritorio se silencia
  al conectar si mpv ya sonaba y se re-arma al cargar la biblioteca.
- **Estado de navegación recordado** en `~/.cache/mimusica/estado.json`
  (pestaña, grupo, selección, posición; no la búsqueda). «Volver» restaura
  también el filtro y la posición anteriores; «Ir al disco» guarda la vista
  previa completa. Escritura atómica (`atomicWrites`) y aviso si falla.

## Modelo de datos

- `canciones`: lista de `{t,a,aa,al,n,d,y,g,p,c,k}` (título, artista, artista
  de álbum, álbum, pista, disco, año, género, ruta, carátula, clave de
  búsqueda normalizada). Lo produce `biblioteca.py`.
- `porRuta`: mapa ruta → índice.
- `albumes`, `artistas`, `generos`: grupos `{tipo,titulo,sub,c,k,indices,...}`.
- `elementos`: lista visible (`{tipo:"cancion",i}` o grupo).
- Estado mpv: `pausado`, `inactivo`, `ruta`, `archivo`, `posicion`,
  `duracion`, `volumen`, `repetir` (0/1/2), `aleatorio`, `mpvPid`.

## Contratos

### mpv

Arranque: `mpv --idle=yes --no-video --no-terminal --force-window=no
--volume=<v> --loop-playlist=<inf|no> --loop-file=<inf|no>
--input-ipc-server=$XDG_RUNTIME_DIR/mimusica/mpv.sock`.

Observables: `pause`, `idle-active`, `path`, `filename/no-ext`, `duration`,
`volume`, `loop-playlist`, `loop-file`, `pid`. Petición `get_property
time-pos` con `request_id: 100`. Comandos usados: `loadlist
memory://<m3u> replace`, `playlist-play-index`, `playlist-shuffle`,
`playlist-unshuffle`, `playlist-next/prev force`, `seek`, `cycle pause`,
`set_property pause|volume|loop-playlist|loop-file`, `quit`.

### `biblioteca.py <música> <caché>`

Imprime JSON a stdout; avisos a stderr. Caché en `<caché>/etiquetas.json` y
`<caché>/portadas/`. Extensiones: mp3, flac, m4a, ogg, opus, wav, aac, wma
(solo mp3 con lectura de etiquetas ID3/portada).

### `espectro.py <pid_mpv>`

Lanzado por `Ondas.qml` con `/usr/bin/python3 -I -B` cuando hay reproducción
activa. Resuelve el sink-input de mpv por `application.process.id` directo o
por `client` → `pactl list clients`; toma el `monitor_source` de su sink;
captura con `parec --raw --format=s16le --rate=24000 --channels=2
--latency-msec=40 --process-time-msec=20 --device=<monitor_source>`. Cada
línea de stdout: `[[13],[43]]` con valores 0..1 redondeados a 3 decimales.
Cada 4 s revalida contra `pactl` que siga habiendo stream del pid en el mismo
sink; si no, reinicia. `Ondas.qml` reinicia el proceso cada 2,5 s si sale y
hay reproducción activa.

### Interfaz (`Ondas.qml`, `Portada.qml`)

- `Ondas`: propiedades `reproductor` (pid), `acento`, `bandas` (13),
  `detalle` (43), `confirmado`; barras centradas verticalmente con `x`
  explícito; `JSON.parse` protegido; ruta de script decodificada.
- `Portada`: propiedades `archivo`, `glifo`, `fondo`, `colorGlifo`,
  `familia`; imagen `file://` codificada con `encodeURI`, caché y glifo si
  falla.

### Manifest

`entryPoints.barWidget: "Panel.qml"`, `version: "1.2.0"`; `id:
io.github.luisalgomez111.mimusica`; `allowMultiple: false`; sección
izquierda. La tienda publica el snapshot 1.1.0 hasta que se apruebe la
re-verificación del commit 1.2.0.

## Operación

- Dependencias externas: `mpv`, `python3` + `numpy`, `pactl` y `parec`
  (`/usr/bin/*`), `notify-send`, `wl-paste` (`wl-clipboard`), PipeWire/
  PulseAudio con monitores de sink.
- Rutas: socket `$XDG_RUNTIME_DIR/mimusica/mpv.sock`; caché
  `~/.cache/mimusica/`; listas `~/.local/share/mimusica/listas.json`; música
  `~/Music`.
- Registro: `journalctl --user -b | grep -i mimusica`.
- Capturas: `preview.png` (composición con logo), `docs/captura.png`,
  `docs/listas.png`, `docs/barra.png` y `docs/logo.png`.
- Respaldo de trabajo: `~/Work/omarchy-mimusica-directo`.

## Riesgos abiertos y pendientes

- **Re-verificación de tienda**: al subir 1.2.0 hay que abrir una solicitud
  `verify-plugin.yml` («Verify and publish a newer upstream commit») con el
  SHA exacto del commit de HEAD; el snapshot publicado sigue siendo 1.1.0
  hasta que un mantenedor aplique `approved-and-verified`.
- **Dependencias del espectro**: `numpy` del sistema y rutas fijas
  `/usr/bin/pactl`, `/usr/bin/parec`; si faltan, el espectro no arranca
  (errores limitados en el registro). Declaradas en el README.
- **`biblioteca.py`**: solo lee etiquetas/portadas de MP3 aunque anuncia más
  formatos; la caché no revalida que la carátula exista ni poda huérfanas;
  errores de entorno/caché corrupta pueden mostrar traza en stderr. Ya exige
  descriptores regulares y tiene límites de tiempo/lifecycle.
- **Privacidad del monitor**: el espectro del sink incluye notificaciones u
  otras apps del mismo sink; solo se emiten magnitudes normalizadas, no audio.
- **M3U**: se sanea salto de línea en rutas (no se reescriben nombres reales
  con saltos de línea); rutas `file://` decodificadas/codificadas en scripts y
  portadas.
- **Accesibilidad/estilo**: tooltips añadidos a controles principales; faltan
  `Accessible.name`/etiquetas de sliders y foco visible del buscador.
- El aviso `Module path ".../plugins/..." is outside of the config folder` es
  genérico de Quickshell para todos los plugins instalados.
- `omarchy plugin update` no funciona sobre la copia instalada (no es git);
  el repo y el respaldo local son la fuente para reconstruirla.

## Pez Dorado — registro de revisiones

### 2026-12-18 — variante directo instalada (v1.0.0 local)

Tres revisores nuevos sin contexto, solo lectura, con enfoques separados:
código QML, datos/audio/operación e interfaz/empaquetado, sobre
`~/.config/omarchy/plugins/io.github.luisalgomez111.mimusica/directo/` y este
diseño. Dictaminaron sin arreglar.

- **Bloqueante**: el espectro nunca encontraba el stream de mpv porque
  `espectro.py` buscaba solo `application.process.id` en `sink-inputs`, campo
  ausente en PipeWire (el PID está en `pactl list clients` vía `client`).
  **Corregido** y verificado en vivo: monitor seleccionado, 67 líneas JSON en
  3 s, «señal de audio recibida».
- **Altos corregidos**:
  - `parec --monitor-stream` sin datos con stream corked y lectura bloqueante:
    ahora monitor del sink + `select` no bloqueante + revalidación cada 4 s.
  - Errores de `pactl`/`parec` sin captura ni backoff: try/except, aviso
    limitado, backoff.
  - `Ondas` descentrado verticalmente (Row): barras con anclaje vertical y
    `x` explícito.
  - «Reproducir todo» de grupo ignoraba el buscador: cola desde `elementos`.
  - Reconexión ciega cada 5 s y spam de socket: solo si una prueba AF_UNIX
    confirma el socket; `connected` inicial false.
  - Versión/manifest no actualizable y divergencia con el repo: versión local
    1.2.0, respaldo completo fuera del repo, repo remoto intacto; pendiente
    integrar al cerrar revisión.
- **Medios/bajos corregidos en la misma tanda**: reinicio del espectro en
  pausas/saltos (binding a `sonandoPanel`/`mpvPid`), aviso marcado antes de
  suprimirlo y silencio al cargar biblioteca, `playPausa` fuerza aleatorio,
  «Volver» y «Ir al disco» pierden pestaña/filtro/posición, carrera de
  `repetir`, `JSON.parse` sin try/catch, huérfano `parec` (PDEATHSIG y cierre
  controlado), `notify-send` con `--`, tooltip de clic derecho falso, tiempos
  viejos al desconectar, plurales, decodificación de rutas `file://`, overlay
  de pausa con radio, tooltips de transporte.
- **Riesgos/medios remanentes** anotados arriba (README/preview/estructura al
  integrar, caché y formatos de `biblioteca.py`, accesibilidad, monitor del
  sink). Quedan explícitos para la próxima tanda.

### 2026-12-18 — segunda pasada (verificación de correcciones)

Revisor nuevo sin contexto, solo lectura, sobre la copia corregida, el
respaldo y este diseño: **APROBADO con observaciones**, sin bloqueantes ni
altos. Confirmó en vivo el espectro (13/43 bandas, sin huérfanos `parec`), el
socket sin WARN, la navegación/avisos y la coincidencia diseño-código.

Observaciones de esa pasada (corregidas a continuación):
- Medio: carrera del silencio de aviso si la biblioteca tardaba >2 s en
  cargar; ahora el silencio se re-arma **antes** de asignar `canciones` y
  `avisar()` también comprueba `esperaBiblioteca`.
- Bajo: `Portada.qml` codifica la ruta por segmentos con `encodeURIComponent`
  (cubre `#` y `?` además de espacios/acentos).
- Bajo: `espectro.py` ignora elementos no-dict o estructuras inesperadas de
  `pactl` en `monitor()`/`monitor_source()` sin lanzar excepción.
- Pendientes no bloqueantes: los riesgos abiertos enumerados arriba.

### 2026-12-18 — tanda 2 (carátula grande, listas y logo)

Dos revisores nuevos sin contexto, solo lectura: uno de código/UI QML y otro
de datos/persistencia/seguridad/operación, sobre la copia instalada, el
respaldo y este diseño. Dictaminaron sin arreglar.

- **Verificación global**: sin bloqueantes ni altos al cierre. La primera
  pasada de datos paró un **alto** real en el selector de listas
  (`ReferenceError: root is not defined` al añadir a una lista existente:
  el delegado se destruía al reconstruir el modelo y luego resolvía `root`);
  se corrigió con una única llamada `root.agregarYCerrar(id)`. Se corrigió
  también el bucle de binding que introdujo la caché de resúmenes (ahora se
  reconstruye fuera de los bindings).
- **Medios/altos de datos corregidos**: escritura atómica (`atomicWrites`) y
  `onSaveFailed` en `listas.json` y `estado.json`; bloqueo de sobrescritura
  (`listasBloqueadas`) si el JSON está corrupto o la versión no es 1; límites
  50 listas/2000 pistas aplicados al cargar, crear y añadir, con
  deduplicación por ruta; validación estricta de tipos/versión; claves
  prototipo protegidas con `hasOwnProperty`; permisos `0700`/`0600`
  preparados por `crearDirDatos`; caché de índice/número/portada por lista,
  reconstruida al mutar listas o recargar biblioteca; avisos visibles cuando
  se alcanza un límite o el archivo está bloqueado; `espectro.py` con
  comprobación de `ppid` tras `PDEATHSIG` también en los `pactl`.
- **Medios/bajos de QML corregidos**: `refrescarListaActual` ya no resetea
  selección/scroll en pestañas ajenas a Listas (y en Listas conserva
  posición con `actualizarLista(true)`); con `listasBloqueadas` se impide
  crear/renombrar/borrar; el selector desplaza la selección de teclado
  (`currentIndex` + `positionViewAtIndex`); `avisoLista` se muestra como
  toast fuera de diálogo; mensaje «Sin resultados con ese filtro» en listas
  filtradas; «Volver» recalcula un grupo lista desde `listas`; aviso visible
  al truncar por el límite; el directorio existente se ajusta a `0700`.
- **Pruebas en vivo** tras las correcciones: Ctrl+N crea lista y abre su
  vista, Ctrl+P añade la canción seleccionada a una lista existente sin
  errores ni bucles de binding, `listas.json` queda `0600` y el directorio
  `0700`, journal limpio (salvo el aviso genérico del qmlscanner y un
  `PeerClosedError` ocasional al reiniciar el shell con mpv abierto).
  Datos de prueba eliminados y `estado.json` restaurado; repo intacto
  (`73c6390`, solo `docs/diseno.md` sin commitear).
