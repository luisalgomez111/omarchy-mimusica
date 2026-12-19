# Mi música — plugin de barra para Omarchy

<p align="left"><img src="docs/logo.png" width="72" height="72" alt="Logo de Mi música"></p>

<p align="left"><img src="docs/barra.png" width="230" alt="Barra de Mi música con el logo"></p>

Reproductor de tu música local (`~/Music`) directamente desde la barra de Omarchy, usando **mpv**.

![Panel de Mi música](docs/captura.png)

![Listas de reproducción](docs/listas.png)

## Qué hace

- Lee la biblioteca de `~/Music` (mp3, flac, m4a, ogg, opus, wav, aac, wma) con un lector de etiquetas ID3 propio, sin dependencias de Python.
- Pestañas **Canciones, Álbumes, Artistas, Géneros y Listas**, con buscador.
- Carátula grande de lo que suena y línea de progreso en la barra.
- Espectro en vivo de la salida de mpv en la barra y en el panel.
- Carátulas por disco, guardadas en `~/.cache/mimusica/portadas/`.
- **Listas de reproducción** propias guardadas en `~/.local/share/mimusica/listas.json`: crear con `+` o `Ctrl+N`, añadir canciones con `+` en cada fila, desde la cabecera de un disco/artista/género o con `Ctrl+P`, y quitar con `✕` dentro de la lista.
- Controles: aleatorio, anterior, reproducir/pausa, siguiente, repetir (cola o canción), detener y volumen.
- Aviso del escritorio con carátula al empezar cada canción.
- Logo propio del widget («Surco») en la barra y como relleno cuando falta carátula.
- Recuerda la pestaña, el artista, disco o lista abierta y la posición en la lista entre aperturas y reinicios.
- El panel abre siempre en el mismo sitio, aunque cambie el nombre de la canción.
- Quita de la lista las canciones repetidas (sin borrar archivos).
- Sigue el tema de Omarchy.

## Requisitos

- Omarchy con la barra (Omarchy shell)
- `mpv`
- `python3` con `numpy` (para el espectro)
- `pactl` y `parec` (paquete `libpulse`)
- `notify-send` (paquete `libnotify`)
- `wl-paste` (paquete `wl-clipboard`) para pegar texto en el buscador o al nombrar listas

## Instalación

```bash
omarchy plugin add https://github.com/luisalgomez111/omarchy-mimusica --enable
```

Para actualizar: `omarchy plugin update io.github.luisalgomez111.mimusica`
Para quitarlo: `omarchy plugin remove io.github.luisalgomez111.mimusica`

Abrir el panel por atajo o script: `omarchy shell io.github.luisalgomez111.mimusica toggle`

---

# My Music — Omarchy bar plugin

<p align="left"><img src="docs/logo.png" width="72" height="72" alt="Mi música logo"></p>

<p align="left"><img src="docs/barra.png" width="230" alt="Mi música bar with logo"></p>

Play your local music (`~/Music`) straight from the Omarchy bar, powered by **mpv**.

- Songs, Albums, Artists, Genres and Playlists tabs with search
- Large now-playing cover and progress line in the bar
- Live output spectrum in the bar and panel
- Album art cached in `~/.cache/mimusica/`
- Built-in **playlists** stored in `~/.local/share/mimusica/listas.json`: create with `+` or `Ctrl+N`, add songs with a row `+`, a group header, or `Ctrl+P`, and remove with `✕` inside a playlist
- Shuffle, previous, play/pause, next, repeat (queue or track), stop and volume
- Desktop notification with album art when a new track starts
- Own widget logo («Surco») in the bar and as fallback when no cover exists
- Remembers the tab, open artist/album/playlist and list position across openings and restarts
- The panel always opens in the same place, whatever the track title length
- Built-in dependency-free ID3 reader; duplicates hidden from the list (files are never deleted)
- Follows the Omarchy theme

**Requirements:** `mpv`, `python3` with `numpy`, `pactl`/`parec` (`libpulse`), `notify-send` (`libnotify`), and `wl-paste` (`wl-clipboard`) for pasting into the search and playlist name fields.

**Install:**

```bash
omarchy plugin add https://github.com/luisalgomez111/omarchy-mimusica --enable
```

The interface is in Spanish.

## Licencia / License

GPL-3.0
