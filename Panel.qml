import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import qs.Ui as Ui

// Mi música: reproduce ~/Music con mpv desde la barra.
// mpv corre aparte (sigue sonando si el shell se recarga) y se controla por su
// socket JSON IPC. biblioteca.py lee las etiquetas ID3 y las carátulas; el
// panel organiza por canciones, álbumes, artistas y géneros, y la cola que se
// manda a mpv es la lista que se está viendo.
Ui.Panel {
  id: root
  moduleName: "io.github.luisalgomez111.mimusica"
  ipcTarget: "io.github.luisalgomez111.mimusica"

  readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") + "/mimusica"
  readonly property string socketPath: runDir + "/mpv.sock"
  readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/mimusica"
  readonly property string musicDir: Quickshell.env("HOME") + "/Music"
  readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/mimusica"
  readonly property string scriptPath: decodeURIComponent(Qt.resolvedUrl("biblioteca.py").toString().replace(/^file:\/\//, ""))
  // Campo de búsqueda/nombre: TextEdit plano + portapapeles acotado.

  // ---------- biblioteca ----------
  property var canciones: []      // [{t,a,aa,al,n,d,y,g,p,c,k}]
  property var porRuta: Object.create(null)      // ruta → índice
  property var albumes: []        // grupos: {titulo, sub, c, k, indices, tipo}
  property var artistas: []
  property var generos: []
  property bool cargando: true

  // ---------- navegación ----------
  readonly property var pestanas: ["Canciones", "Álbumes", "Artistas", "Géneros", "Listas"]
  property int pestana: 0
  property var grupo: null        // grupo abierto (detalle) o null
  property string filtro: ""
  property int seleccion: 0
  property var elementos: []      // lo que muestra la lista

  // ---------- listas de reproducción ----------
  readonly property int maxListas: 50
  readonly property int maxPistasLista: 2000
  property var listas: []         // [{id, n, p:[rutas]}]
  property bool listasBloqueadas: false
  property var cacheListas: ({})
  property string avisoLista: ""
  property string dialogo: ""     // "" | "elegir" | "nombre" | "borrar"
  property var pendientesLista: []
  property string idListaEditando: ""
  property bool nombreConPendientes: false
  property string nombreLista: ""
  property string idListaBorrar: ""
  property string nombreListaBorrar: ""
  property int seleccionDialogo: 0

  // ---------- estado de mpv ----------
  property bool pausado: true
  property int mpvPid: 0
  property bool inactivo: true
  property string ruta: ""
  property string archivo: ""
  property real posicion: 0
  property real duracion: 0
  property real volumen: 70
  property bool aleatorio: false
  property int repetir: 0         // 0 no · 1 toda la cola · 2 la canción
  property var pendientes: []

  readonly property bool sonando: !inactivo && ruta !== ""
  readonly property int actual: sonando && porRuta[ruta] !== undefined ? porRuta[ruta] : -1
  readonly property var cancionActual: actual >= 0 ? canciones[actual] : null
  readonly property string titulo: cancionActual ? cancionActual.t : archivo
  readonly property string artista: cancionActual ? cancionActual.a : ""

  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property color barFg: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color dim: Qt.darker(fg, 1.55)
  readonly property color acento: Commons.Color.accent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  function tiempo(s) {
    if (!(s > 0)) return "0:00"
    s = Math.floor(s)
    var m = Math.floor(s / 60), r = s % 60
    return m + ":" + (r < 10 ? "0" : "") + r
  }

  function plural(n, singular, plurales) {
    return n + " " + (n === 1 ? singular : plurales)
  }

  function sinAcentos(t) {
    return String(t).normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase()
  }

  // ---------- carga ----------
  function cargarBiblioteca(texto) {
    var lista
    try { lista = JSON.parse(texto) } catch (e) { lista = []; console.warn("mimusica: biblioteca ilegible") }
    if (!Array.isArray(lista)) lista = []

    var rutas = Object.create(null), alb = Object.create(null)
    var art = Object.create(null), gen = Object.create(null)
    var ordenAlb = [], ordenArt = [], ordenGen = []
    for (var i = 0; i < lista.length; i++) {
      var s = lista[i]
      rutas[s.p] = i
      var ka = s.aa + "\u0001" + s.al
      if (!alb[ka]) { alb[ka] = { tipo: "album", titulo: s.al, artista: s.aa, y: s.y, c: s.c, indices: [] }; ordenAlb.push(ka) }
      alb[ka].indices.push(i)
      if (!alb[ka].c && s.c) alb[ka].c = s.c
      if (!art[s.aa]) { art[s.aa] = { tipo: "artista", titulo: s.aa, c: s.c, indices: [], discos: {} }; ordenArt.push(s.aa) }
      art[s.aa].indices.push(i)
      art[s.aa].discos[s.al] = true
      if (!art[s.aa].c && s.c) art[s.aa].c = s.c
      var g = s.g || "Sin género"
      if (!gen[g]) { gen[g] = { tipo: "genero", titulo: g, c: "", indices: [] }; ordenGen.push(g) }
      gen[g].indices.push(i)
    }

    function contar(n) { return n + (n === 1 ? " canción" : " canciones") }
    var a1 = ordenAlb.map(function(k) {
      var x = alb[k]
      x.sub = x.artista + (x.y ? " · " + x.y : "") + " · " + contar(x.indices.length)
      x.k = sinAcentos(x.titulo + " " + x.artista)
      return x
    })
    var a2 = ordenArt.map(function(k) {
      var x = art[k], nd = Object.keys(x.discos).length
      x.sub = nd + (nd === 1 ? " disco" : " discos") + " · " + contar(x.indices.length)
      x.k = sinAcentos(x.titulo)
      delete x.discos
      return x
    }).sort(function(p, q) { return p.k < q.k ? -1 : p.k > q.k ? 1 : 0 })
    var a3 = ordenGen.map(function(k) {
      var x = gen[k]
      x.sub = contar(x.indices.length)
      x.k = sinAcentos(x.titulo)
      return x
    }).sort(function(p, q) { return q.indices.length - p.indices.length })

    // Re-armar el silencio antes de asignar canciones, porque esa asignación
    // dispara cancionActualChanged → avisar().
    if (esperaBiblioteca) { esperaBiblioteca = false; silencioAviso.restart() }
    canciones = lista
    porRuta = rutas
    albumes = a1
    artistas = a2
    generos = a3
    reconstruirCacheListas()
    cargando = false
    restaurarEstado()
  }

  property bool esperaBiblioteca: false

  Process {
    id: lector
    command: ["/usr/bin/python3", "-I", "-B", root.scriptPath, root.musicDir, root.cacheDir]
    stdout: StdioCollector { onStreamFinished: root.cargarBiblioteca(text) }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("mimusica", text.trim()) }
  }
  Timer {
    id: limiteBiblioteca
    interval: 60000
    running: lector.running
    onTriggered: {
      if (lector.running) {
        lector.running = false
        if (root.cargando) root.cargando = false
        console.warn("mimusica: la lectura de la biblioteca agotó el tiempo")
      }
    }
  }

  function recargarBiblioteca() {
    if (lector.running) return
    cargando = true
    lector.running = true
  }

  // ---------- listas de reproducción: datos ----------
  FileView {
    id: listasArchivo
    path: root.dataDir + "/listas.json"
    blockLoading: true
    atomicWrites: true
    printErrors: false
    onSaveFailed: console.warn("mimusica: no se pudieron guardar las listas")
  }
  Process {
    id: crearDirDatos
    command: ["/bin/sh", "-c",
      'umask 077\nmkdir -p -- "$1" || exit 1\nchmod 700 -- "$1" 2>/dev/null || true\nf="$1/listas.json"\nif [ -e "$f" ]; then chmod 600 -- "$f" 2>/dev/null || true; else : > "$f" && chmod 600 -- "$f" 2>/dev/null || true; fi',
      "mimusica-datos", root.dataDir]
  }

  function idNuevaLista() {
    return "l" + Date.now().toString(36) + Math.random().toString(36).slice(2, 6)
  }

  function tienePropia(obj, clave) {
    return Object.prototype.hasOwnProperty.call(obj, clave)
  }

  function cargarListas() {
    var texto = ""
    try { texto = listasArchivo.text() } catch (e) { texto = "" }
    if (!texto || texto.trim() === "") { listas = []; listasBloqueadas = false; cacheListas = ({}); return }
    var datos
    try { datos = JSON.parse(texto) } catch (e) {
      console.warn("mimusica: listas ilegibles; no se sobrescriben")
      listas = []
      listasBloqueadas = true
      cacheListas = ({})
      return
    }
    if (datos && !Array.isArray(datos) && datos.version !== undefined && datos.version !== 1) {
      console.warn("mimusica: version de listas no soportada; no se sobrescriben")
      listas = []
      listasBloqueadas = true
      cacheListas = ({})
      return
    }
    var origen = Array.isArray(datos) ? datos : (datos && Array.isArray(datos.listas) ? datos.listas : [])
    var res = [], ids = Object.create(null)
    for (var i = 0; i < origen.length && res.length < maxListas; i++) {
      var l = origen[i]
      if (!l || typeof l !== "object" || Array.isArray(l)) continue
      if (typeof l.n !== "string") continue
      var n = l.n.trim().replace(/\s+/g, " ").slice(0, 60)
      if (n === "") continue
      var id = typeof l.id === "string" && l.id !== "" ? l.id.slice(0, 40) : idNuevaLista()
      while (tienePropia(ids, id)) id = idNuevaLista()
      ids[id] = true
      var p = [], vistos = Object.create(null)
      if (Array.isArray(l.p)) {
        for (var j = 0; j < l.p.length && p.length < maxPistasLista; j++) {
          var ruta = l.p[j]
          if (typeof ruta !== "string" || ruta === "" || ruta.length > 1024 || tienePropia(vistos, ruta)) continue
          vistos[ruta] = true
          p.push(ruta)
        }
      }
      res.push({ id: id, n: n, p: p })
    }
    listas = res
    listasBloqueadas = false
    reconstruirCacheListas()
    actualizarLista()
  }

  function guardarListas() {
    if (listasBloqueadas) {
      console.warn("mimusica: listas.json ilegible; no se sobrescribe")
      return
    }
    try {
      listasArchivo.setText(JSON.stringify({ version: 1, listas: listas }))
    } catch (e) {
      console.warn("mimusica: no se pudieron guardar las listas")
    }
  }

  function indiceLista(id) {
    for (var i = 0; i < listas.length; i++) if (listas[i].id === id) return i
    return -1
  }

  function indicesDeListaSinCache(l) {
    var res = []
    for (var i = 0; i < l.p.length; i++) {
      if (!tienePropia(porRuta, l.p[i])) continue
      var idx = porRuta[l.p[i]]
      if (typeof idx === "number") res.push(idx)
    }
    return res
  }

  function portadaDeLista(l) {
    if (!l) return ""
    for (var i = 0; i < l.p.length; i++) {
      if (!tienePropia(porRuta, l.p[i])) continue
      var idx = porRuta[l.p[i]]
      if (typeof idx === "number" && canciones[idx] && canciones[idx].c) return canciones[idx].c
    }
    return ""
  }

  function reconstruirCacheListas() {
    var c = Object.create(null)
    for (var i = 0; i < listas.length; i++) {
      var l = listas[i]
      var idx = indicesDeListaSinCache(l)
      c[l.id] = { idx: idx, n: idx.length, c: portadaDeLista(l) }
    }
    cacheListas = c
  }

  function resumenLista(l) {
    if (!l) return { idx: [], n: 0, c: "" }
    if (tienePropia(cacheListas, l.id)) return cacheListas[l.id]
    // Sin escritura aquí: se evalúa dentro de bindings (no provocar bucles).
    var idx = indicesDeListaSinCache(l)
    return { idx: idx, n: idx.length, c: portadaDeLista(l) }
  }

  function indicesDeLista(id) {
    var k = indiceLista(id)
    if (k < 0) return []
    return resumenLista(listas[k]).idx
  }

  function cantidadDeLista(id) {
    var k = indiceLista(id)
    return k < 0 ? 0 : resumenLista(listas[k]).n
  }

  function grupoDesdeLista(l) {
    if (!l) return null
    var r = resumenLista(l)
    return { tipo: "lista", id: l.id, titulo: l.n, artista: "",
             sub: plural(r.n, "canción", "canciones"), c: r.c, k: sinAcentos(l.n) }
  }

  function refrescarListaActual() {
    reconstruirCacheListas()
    if (grupo && grupo.tipo === "lista") {
      var k = indiceLista(grupo.id)
      grupo = k < 0 ? null : grupoDesdeLista(listas[k])
    }
    // En Canciones/Álbumes/Artistas/Géneros la lista visible no cambia:
    // no se toca la selección ni el desplazamiento.
    if (pestana === 4) actualizarLista(true)
  }

  function rutasDeIndices(indices) {
    var res = [], vistos = Object.create(null)
    for (var i = 0; i < (indices || []).length && res.length < maxPistasLista; i++) {
      var c = canciones[indices[i]]
      if (!c || !c.p) continue
      if (!tienePropia(vistos, c.p)) { vistos[c.p] = true; res.push(c.p) }
    }
    return res
  }

  function abrirLista(id) {
    var k = indiceLista(id)
    if (k < 0) return
    if (!grupo) { posPadre = posicionActual(); filtroPadre = filtro }
    grupo = grupoDesdeLista(listas[k])
    limpiarFiltro()
    actualizarLista()
  }

  function abrirSelectorLista(indices) {
    if (!indices || indices.length === 0) return
    if (listasBloqueadas) { avisoLista = "listas.json ilegible; revisa el archivo"; return }
    pendientesLista = indices.slice()
    seleccionDialogo = 0
    avisoLista = ""
    dialogo = "elegir"
    Qt.callLater(function() { if (root.dialogo === "elegir" && root.opened) buscador.forceActiveFocus() })
  }

  function indicesSeleccion() {
    if (seleccion >= 0 && seleccion < elementos.length && elementos[seleccion].tipo === "cancion")
      return [elementos[seleccion].i]
    return []
  }

  function elegirOpcionDialogo(n) {
    if (dialogo !== "elegir") return
    if (n >= 0 && n < listas.length) {
      agregarYCerrar(listas[n].id)
    } else if (n === listas.length) {
      if (listas.length >= maxListas) { avisoLista = "Máximo " + maxListas + " listas"; return }
      abrirEditorNombre("", true, pendientesLista)
    }
  }

  // Un solo callback del reproductor: al mutar `listas` se reconstruye el
  // ListView del selector y el delegado que llamó deja de existir.
  function agregarYCerrar(id) {
    var pend = (pendientesLista || []).slice()
    var lleno = agregarALista(id, pend)
    var aviso = lleno ? "Máximo " + maxPistasLista + " canciones por lista" : ""
    cerrarDialogo()
    if (aviso !== "") avisoLista = aviso
  }

  function abrirEditorNombre(id, conPendientes, indices) {
    if (listasBloqueadas) {
      avisoLista = "listas.json ilegible; revisa el archivo"
      return
    }
    if (id === "" && listas.length >= maxListas) {
      avisoLista = "Máximo " + maxListas + " listas"
      return
    }
    idListaEditando = id || ""
    nombreConPendientes = !!conPendientes
    if (indices) pendientesLista = indices.slice()
    else if (!nombreConPendientes) pendientesLista = []
    var k = id ? indiceLista(id) : -1
    nombreLista = k >= 0 ? listas[k].n : "Lista " + (listas.length + 1)
    avisoLista = ""
    dialogo = "nombre"
    Qt.callLater(function() {
      if (campoNombre && root.dialogo === "nombre") {
        campoNombre.text = root.nombreLista
        campoNombre.forceActiveFocus()
        campoNombre.selectAll()
      }
    })
  }

  function cerrarDialogo() {
    dialogo = ""
    avisoLista = ""
    pendientesLista = []
    idListaEditando = ""
    nombreConPendientes = false
    nombreLista = ""
    idListaBorrar = ""
    nombreListaBorrar = ""
    if (root.opened) Qt.callLater(function() {
      if (root.opened && root.dialogo === "") buscador.forceActiveFocus()
    })
  }

  function confirmarNombre() {
    if (listasBloqueadas) { avisoLista = "listas.json ilegible; revisa el archivo"; return }
    var n = String(nombreLista || "").trim().replace(/\s+/g, " ").slice(0, 60)
    if (n === "") return
    if (idListaEditando !== "") {
      var k = indiceLista(idListaEditando)
      if (k >= 0) {
        var copia = listas.slice()
        var l = listas[k]
        copia[k] = { id: l.id, n: n, p: l.p.slice() }
        listas = copia
        guardarListas()
        refrescarListaActual()
      }
      cerrarDialogo()
      return
    }
    if (listas.length >= maxListas) { avisoLista = "Máximo " + maxListas + " listas"; return }
    var conPend = nombreConPendientes
    var pend = (pendientesLista || []).slice()
    var truncado = conPend && pend.length > maxPistasLista
    var nueva = { id: idNuevaLista(), n: n, p: conPend ? rutasDeIndices(pend) : [] }
    var copiaN = listas.slice()
    copiaN.push(nueva)
    listas = copiaN
    reconstruirCacheListas()
    guardarListas()
    cerrarDialogo()
    if (truncado) avisoLista = "Máximo " + maxPistasLista + " canciones por lista"
    if (!conPend) {
      // Una lista nueva vacía se abre para que el usuario la vea en Listas.
      pestana = 4
      vistaPrevia = null
      posPadre = null
      filtroPadre = ""
      limpiarFiltro()
      grupo = grupoDesdeLista(nueva)
      actualizarLista()
    } else if (pestana === 4) {
      refrescarListaActual()
    }
  }

  function agregarALista(id, indices) {
    if (listasBloqueadas) { avisoLista = "listas.json ilegible; revisa el archivo"; return false }
    var k = indiceLista(id)
    if (k < 0) return false
    var l = listas[k]
    var p = l.p.slice(), vistos = Object.create(null)
    for (var i = 0; i < p.length; i++) vistos[p[i]] = true
    var nuevas = rutasDeIndices(indices)
    var lleno = false
    for (var j = 0; j < nuevas.length; j++) {
      if (tienePropia(vistos, nuevas[j])) continue
      if (p.length >= maxPistasLista) { lleno = true; break }
      vistos[nuevas[j]] = true
      p.push(nuevas[j])
    }
    if (lleno) console.warn("mimusica: lista llena (" + maxPistasLista + " canciones)")
    if (p.length !== l.p.length) {
      var copia = listas.slice()
      copia[k] = { id: l.id, n: l.n, p: p }
      listas = copia
      guardarListas()
    }
    refrescarListaActual()
    return lleno
  }

  function quitarDeLista(id, ruta) {
    if (listasBloqueadas) { avisoLista = "listas.json ilegible; revisa el archivo"; return }
    var k = indiceLista(id)
    if (k < 0) return
    var l = listas[k]
    var p = l.p.filter(function(x) { return x !== ruta })
    if (p.length === l.p.length) return
    var copia = listas.slice()
    copia[k] = { id: l.id, n: l.n, p: p }
    listas = copia
    guardarListas()
    refrescarListaActual()
  }

  function pedirBorrarLista(id) {
    if (listasBloqueadas) { avisoLista = "listas.json ilegible; revisa el archivo"; return }
    var k = indiceLista(id)
    if (k < 0) return
    idListaBorrar = id
    nombreListaBorrar = listas[k].n
    dialogo = "borrar"
    Qt.callLater(function() { if (root.dialogo === "borrar" && root.opened) buscador.forceActiveFocus() })
  }

  function confirmarBorrarLista() {
    if (listasBloqueadas) { avisoLista = "listas.json ilegible; revisa el archivo"; return }
    var id = idListaBorrar
    if (!id) return
    listas = listas.filter(function(l) { return l.id !== id })
    reconstruirCacheListas()
    guardarListas()
    if (grupo && grupo.tipo === "lista" && grupo.id === id) grupo = null
    cerrarDialogo()
    actualizarLista()
  }

  function indicesVisibles() {
    var res = []
    for (var i = 0; i < elementos.length; i++)
      if (elementos[i].tipo === "cancion") res.push(elementos[i].i)
    return res
  }

  Timer {
    id: avisoTimer
    interval: 3500
    onTriggered: root.avisoLista = ""
  }
  onAvisoListaChanged: if (avisoLista !== "") avisoTimer.restart()

  Component.onCompleted: {
    cargarListas()
    crearDirDatos.running = true
    lector.running = true
  }

  // ---------- lista visible ----------
  function cancionesDe(indices, palabras) {
    var res = []
    for (var i = 0; i < indices.length; i++) {
      var k = canciones[indices[i]].k, ok = true
      for (var j = 0; j < palabras.length; j++) if (k.indexOf(palabras[j]) < 0) { ok = false; break }
      if (ok) res.push({ tipo: "cancion", i: indices[i] })
    }
    return res
  }

  function actualizarLista(conservar) {
    var selAntes = seleccion
    var arribaAntes = conservar ? Math.max(0, lista.indexAt(1, lista.contentY + 1)) : 0
    var palabras = sinAcentos(filtro.trim()).split(/\s+/).filter(function(p) { return p !== "" })
    var res
    if (grupo) {
      var indices = grupo.tipo === "lista" ? indicesDeLista(grupo.id) : grupo.indices
      res = cancionesDe(indices, palabras)
    } else if (pestana === 0) {
      var todos = []
      for (var i = 0; i < canciones.length; i++) todos.push(i)
      res = cancionesDe(todos, palabras)
    } else if (pestana === 4) {
      res = []
      for (var k = 0; k < listas.length; k++) {
        var gl = grupoDesdeLista(listas[k])
        if (!gl) continue
        var ok = true
        for (var j = 0; j < palabras.length; j++) if (gl.k.indexOf(palabras[j]) < 0) { ok = false; break }
        if (ok) res.push(gl)
      }
    } else {
      var grupos = pestana === 1 ? albumes : pestana === 2 ? artistas : generos
      res = grupos.filter(function(g) {
        for (var j = 0; j < palabras.length; j++) if (g.k.indexOf(palabras[j]) < 0) return false
        return true
      })
    }
    elementos = res
    if (conservar && res.length > 0) {
      seleccion = Math.max(0, Math.min(res.length - 1, selAntes))
      posPendiente = { arriba: Math.max(0, Math.min(res.length - 1, arribaAntes)) }
      if (opened) Qt.callLater(aplicarPosicion)
    } else {
      seleccion = 0
      lista.positionViewAtBeginning()
    }
  }

  onFiltroChanged: actualizarLista()

  function limpiarFiltro() {
    buscador.text = ""
    filtro = ""
  }

  function cambiarPestana(n) {
    pestana = (n + pestanas.length) % pestanas.length
    grupo = null
    vistaPrevia = null
    posPadre = null
    filtroPadre = ""
    limpiarFiltro()
    actualizarLista()
  }

  function abrirGrupo(g) {
    // Se recuerda dónde estaba (y el filtro) para «Volver».
    if (!grupo) { posPadre = posicionActual(); filtroPadre = filtro }
    grupo = g
    limpiarFiltro()
    actualizarLista()
  }

  function volver() {
    if (vistaPrevia) {
      var v = vistaPrevia
      vistaPrevia = null
      pestana = v.pestana
      var g = v.grupo
      if (g && g.tipo === "lista") {
        var kl = indiceLista(g.id)
        g = kl < 0 ? null : grupoDesdeLista(listas[kl])
      }
      grupo = g
      posPadre = v.padre
      filtroPadre = v.filtro || ""
      if (filtroPadre !== "") buscador.text = filtroPadre
      else limpiarFiltro()
      actualizarLista()
      if (v.pos) irA(v.pos)
      return
    }
    grupo = null
    var f = filtroPadre
    filtroPadre = ""
    if (f !== "") buscador.text = f
    else limpiarFiltro()
    actualizarLista()
    if (posPadre) { irA(posPadre); posPadre = null }
  }

  function activar(n) {
    if (n < 0 || n >= elementos.length) return
    var e = elementos[n]
    if (e.tipo === "cancion") {
      var cola = []
      var inicio = 0
      for (var i = 0; i < elementos.length; i++) {
        if (elementos[i].tipo !== "cancion") continue
        if (i === n) inicio = cola.length
        cola.push(elementos[i].i)
      }
      reproducirCola(cola, inicio, false)
    } else if (e.tipo === "lista") {
      abrirLista(e.id)
    } else {
      abrirGrupo(e)
    }
  }

  function mover(d) {
    if (elementos.length === 0) return
    seleccion = Math.max(0, Math.min(elementos.length - 1, seleccion + d))
    lista.positionViewAtIndex(seleccion, ListView.Contain)
  }

  // ---------- recordar dónde quedó ----------
  // Pestaña, grupo abierto (artista/disco/género) y posición en la lista se
  // guardan al cerrar el panel en ~/.cache/mimusica/estado.json, y se recuperan
  // al abrirlo y al arrancar el shell. La búsqueda no se guarda.
  property var posPadre: null       // posición en la lista de grupos antes de abrir uno
  property string filtroPadre: ""   // búsqueda activa antes de abrir un grupo
  property var vistaPrevia: null    // vista anterior al saltar al disco que suena
  property var posPendiente: null   // posición a aplicar cuando la lista sea visible

  FileView {
    id: estadoArchivo
    path: root.cacheDir + "/estado.json"
    blockLoading: true
    atomicWrites: true
    printErrors: false
    onSaveFailed: console.warn("mimusica: no se pudo guardar el estado")
  }

  function claveGrupo(g) {
    if (!g) return ""
    if (g.tipo === "lista") return "lista\u0001" + g.id
    return g.tipo + "\u0001" + (g.artista || "") + "\u0001" + g.titulo
  }

  function posicionActual() {
    var arriba = lista.indexAt(1, lista.contentY + 1)
    return { seleccion: seleccion, arriba: arriba < 0 ? 0 : arriba }
  }

  function irA(pos) {
    if (!pos || elementos.length === 0) return
    var max = elementos.length - 1
    seleccion = Math.max(0, Math.min(max, pos.seleccion | 0))
    posPendiente = { arriba: Math.max(0, Math.min(max, pos.arriba | 0)) }
    if (opened) Qt.callLater(aplicarPosicion)
  }

  function aplicarPosicion() {
    if (!posPendiente) return
    lista.positionViewAtIndex(posPendiente.arriba, ListView.Beginning)
    posPendiente = null
  }

  function guardarEstado() {
    if (cargando || filtro !== "") return   // con búsqueda activa se conserva lo anterior
    var pos = posicionActual()
    var e = { pestana: pestana, grupo: claveGrupo(grupo), seleccion: pos.seleccion, arriba: pos.arriba,
              padre: posPadre }
    try { estadoArchivo.setText(JSON.stringify(e)) } catch (x) { console.warn("mimusica: no se pudo guardar el estado") }
  }

  function leerEstado() {
    try { var e = JSON.parse(estadoArchivo.text()); return e && typeof e === "object" ? e : null } catch (x) { return null }
  }

  function restaurarEstado() {
    var e = leerEstado()
    // Tras recargar la biblioteca se respeta lo que se está viendo ahora.
    if (yaRestaurado) e = { pestana: pestana, grupo: claveGrupo(grupo), seleccion: seleccion,
                            arriba: posicionActual().arriba, padre: posPadre }
    yaRestaurado = true
    grupo = null
    if (e) {
      pestana = Math.max(0, Math.min(pestanas.length - 1, e.pestana | 0))
      var grupos = pestana === 1 ? albumes : pestana === 2 ? artistas : pestana === 3 ? generos : []
      if (pestana === 4) {
        for (var k = 0; k < listas.length; k++) {
          var gl = grupoDesdeLista(listas[k])
          if (claveGrupo(gl) === e.grupo) { grupo = gl; break }
        }
      } else {
        for (var i = 0; i < grupos.length; i++) if (claveGrupo(grupos[i]) === e.grupo) { grupo = grupos[i]; break }
      }
      posPadre = grupo ? e.padre || null : null
    }
    actualizarLista()
    if (e && (grupo || !e.grupo)) irA(e)
  }
  property bool yaRestaurado: false

  onOpenedChanged: {
    if (opened) {
      if (filtro !== "") {
        limpiarFiltro()
        var e = leerEstado()
        if (e && e.pestana === pestana && e.grupo === claveGrupo(grupo)) irA(e)
      }
      Qt.callLater(aplicarPosicion)
    } else {
      if (dialogo !== "") cerrarDialogo()
      guardarEstado()
    }
  }

  // ---------- mpv ----------
  function enviar(cmd) {
    if (sock.connected) {
      sock.write(JSON.stringify({ command: cmd }) + "\n")
      sock.flush()
      return
    }
    var p = pendientes.slice()
    p.push(cmd)
    pendientes = p
    arrancarMpv()
  }

  property bool arrancando: false
  function arrancarMpv() {
    if (arrancando) return
    arrancando = true
    Quickshell.execDetached(["sh", "-c",
      "mkdir -p \"$1\" && exec mpv --idle=yes --no-video --no-terminal --force-window=no --volume=" + Math.round(volumen) + " --loop-playlist=" + (repetir === 1 ? "inf" : "no") + " --loop-file=" + (repetir === 2 ? "inf" : "no") + " --input-ipc-server=\"$2\"",
      "mimusica", runDir, socketPath])
    reintento.restart()
  }

  function alConectar() {
    arrancando = false
    reintento.stop()
    reintento.intentos = 0
    var obs = ["pause", "idle-active", "path", "filename/no-ext", "duration", "volume", "loop-playlist", "loop-file", "pid"]
    for (var i = 0; i < obs.length; i++)
      sock.write(JSON.stringify({ command: ["observe_property", i + 1, obs[i]] }) + "\n")
    var p = pendientes
    pendientes = []
    // Si mpv ya sonaba (p. ej. tras recargar el shell), no se avisa de esa canción.
    if (p.length === 0) {
      silencioAviso.restart()
      if (cargando) esperaBiblioteca = true
    }
    for (var j = 0; j < p.length; j++) sock.write(JSON.stringify({ command: p[j] }) + "\n")
    sock.flush()
  }

  function recibir(linea) {
    var m
    try { m = JSON.parse(linea) } catch (e) { return }
    if (m.request_id === 100) { if (typeof m.data === "number") posicion = m.data; return }
    if (m.event !== "property-change") return
    var d = m.data
    switch (m.name) {
    case "pid": mpvPid = Number(d) || 0; break
    case "pause": pausado = !!d; break
    case "idle-active": inactivo = !!d; if (d) { posicion = 0; duracion = 0 } break
    case "path": ruta = typeof d === "string" ? d : ""; posicion = 0; break
    case "filename/no-ext": archivo = typeof d === "string" ? d.slice(0, 300) : ""; break
    case "duration": duracion = typeof d === "number" ? d : 0; break
    case "volume": if (typeof d === "number") volumen = d; break
    case "loop-playlist": bucleLista = d !== false && d !== "no"; break
    case "loop-file": bucleCancion = d !== false && d !== "no"; break
    }
  }

  Socket {
    id: sock
    path: root.socketPath
    parser: SplitParser { onRead: function(linea) { root.recibir(linea) } }
    onConnectedChanged: {
      if (connected) root.alConectar()
      else {
        root.mpvPid = 0; root.inactivo = true; root.ruta = ""; root.archivo = ""
        root.pausado = true; root.posicion = 0; root.duracion = 0
      }
    }
  }

  // Solo se intenta conectar si el socket existe y acepta conexión
  // (un mpv muerto deja el archivo .sock huérfano). Así no se llena el
  // registro de errores cuando mpv está detenido.
  Process {
    id: testSocket
    command: ["/usr/bin/python3", "-I", "-B", "-c",
      "import socket,sys\ns=socket.socket(socket.AF_UNIX)\ns.settimeout(0.3)\ntry:\n s.connect(sys.argv[1])\nexcept OSError:\n sys.exit(1)",
      root.socketPath]
    onExited: function(codigo) {
      if (codigo === 0 && !sock.connected) sock.connected = true
    }
  }

  // Mientras mpv arranca, reintenta la conexión unos segundos.
  Timer {
    id: reintento
    interval: 250
    repeat: true
    property int intentos: 0
    onTriggered: {
      if (sock.connected) { stop(); intentos = 0; return }
      if (++intentos > 40) { stop(); intentos = 0; root.arrancando = false; root.pendientes = []; console.warn("mimusica: mpv no respondió"); return }
      if (!testSocket.running) testSocket.running = true
    }
  }

  // Si mpv quedó abierto de antes (p. ej. tras recargar el shell), se reengancha.
  Timer {
    interval: 5000
    repeat: true
    triggeredOnStart: true
    running: !sock.connected && !reintento.running
    onTriggered: if (!testSocket.running) testSocket.running = true
  }

  // La barra también muestra la posición mientras suena la música.
  Timer {
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: sock.connected && root.sonando && !root.pausado
    onTriggered: sock.write(JSON.stringify({ command: ["get_property", "time-pos"], request_id: 100 }) + "\n")
  }

  // ---------- acciones ----------
  // Manda a mpv la cola (índices de canciones) y empieza por `inicio`.
  function reproducirCola(indices, inicio, mezclar) {
    if (indices.length === 0) return
    var m3u = "#EXTM3U\n"
    for (var i = 0; i < indices.length; i++) m3u += canciones[indices[i]].p.replace(/[\r\n]/g, " ") + "\n"
    enviar(["loadlist", "memory://" + m3u, "replace"])
    if (mezclar) {
      aleatorio = true
      enviar(["playlist-shuffle"])
      enviar(["playlist-play-index", 0])
    } else {
      enviar(["playlist-play-index", inicio])
      if (aleatorio) enviar(["playlist-shuffle"])
    }
    enviar(["set_property", "pause", false])
  }

  function reproducirGrupo(mezclar) {
    if (!grupo) return
    var cola = []
    for (var i = 0; i < elementos.length; i++) {
      if (elementos[i].tipo === "cancion") cola.push(elementos[i].i)
    }
    reproducirCola(cola, 0, mezclar)
  }

  function playPausa() {
    if (sonando) { enviar(["cycle", "pause"]); return }
    var todos = []
    for (var i = 0; i < canciones.length; i++) todos.push(i)
    reproducirCola(todos, 0, aleatorio)   // nada cargado: toda la biblioteca
  }

  function siguiente() { if (sonando) enviar(["playlist-next", "force"]) }
  function anterior() {
    if (!sonando) return
    if (posicion > 5) enviar(["seek", 0, "absolute"])
    else enviar(["playlist-prev", "force"])
  }
  function cambiarAleatorio() {
    aleatorio = !aleatorio
    if (sonando) enviar([aleatorio ? "playlist-shuffle" : "playlist-unshuffle"])
  }
  // Repetir: no → toda la cola → la canción → no.
  property bool bucleLista: false
  property bool bucleCancion: false
  property bool ajustandoRepetir: false
  onBucleListaChanged: if (!ajustandoRepetir) repetir = bucleCancion ? 2 : (bucleLista ? 1 : 0)
  onBucleCancionChanged: if (!ajustandoRepetir) repetir = bucleCancion ? 2 : (bucleLista ? 1 : 0)
  function cambiarRepetir() {
    var n = (repetir + 1) % 3
    ajustandoRepetir = true
    repetir = n
    bucleLista = n === 1
    bucleCancion = n === 2
    ajustandoRepetir = false
    if (sock.connected) {
      enviar(["set_property", "loop-playlist", n === 1 ? "inf" : "no"])
      enviar(["set_property", "loop-file", n === 2 ? "inf" : "no"])
    }
  }

  // Aviso del escritorio al empezar cada canción (no con el panel abierto).
  property string ultimaAvisada: ""
  Timer { id: silencioAviso; interval: 2000 }
  function avisar(c) {
    if (!c || c.p === ultimaAvisada) return
    if (silencioAviso.running || root.opened || root.esperaBiblioteca) return
    ultimaAvisada = c.p
    var titulo = String(c.t).replace(/[\r\n]+/g, " ")
    var cuerpo = String(c.a + (c.al ? "  ·  " + c.al : "")).replace(/[\r\n]+/g, " ")
    Quickshell.execDetached(["notify-send", "-a", "Mi música", "-t", "4000",
      "-h", "string:x-canonical-private-synchronous:mimusica",
      "-i", c.c ? c.c : "audio-x-generic", "--", titulo, cuerpo])
  }

  function detener() { if (sock.connected) enviar(["quit"]) }

  // Ir al disco de lo que suena.
  function irAlDisco() {
    if (!cancionActual) return
    for (var i = 0; i < albumes.length; i++) {
      var a = albumes[i]
      if (a.titulo === cancionActual.al && a.artista === cancionActual.aa) {
        vistaPrevia = { pestana: pestana, grupo: grupo, padre: posPadre,
                        filtro: filtro, pos: posicionActual() }
        pestana = 1
        grupo = a
        limpiarFiltro()
        actualizarLista()
        for (var j = 0; j < elementos.length; j++) if (elementos[j].i === actual) { seleccion = j; lista.positionViewAtIndex(j, ListView.Center); break }
        return
      }
    }
  }

  // Estado estable para el panel: al cambiar de pista mpv pasa un instante por
  // "sin canción"; se espera 800 ms antes de darlo por detenido para que el
  // panel no cambie de forma (ni de tamaño) en ese salto.
  property bool sonandoPanel: false
  onSonandoChanged: {
    if (sonando) { esperaParada.stop(); sonandoPanel = true }
    else esperaParada.restart()
  }
  Timer {
    id: esperaParada
    interval: 800
    onTriggered: root.sonandoPanel = root.sonando
  }
  // Última canción conocida: se mantiene durante el salto entre pistas.
  property var cancionPanel: null
  readonly property var cancionVista: cancionActual ? cancionActual : (sonandoPanel ? cancionPanel : null)
  onCancionActualChanged: if (cancionActual) { cancionPanel = cancionActual; avisar(cancionActual) }
  onSonandoPanelChanged: if (!sonandoPanel) cancionPanel = null

  // ---------- barra ----------
  implicitWidth: fila.implicitWidth + Style.space(14)
  implicitHeight: bar ? bar.barSize : Style.bar.sizeHorizontal

  Row {
    id: fila
    anchors.centerIn: parent
    spacing: Style.space(6)

    Item {
      id: icono
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(Style.space(18), root.height)
      height: width

      Portada {
        anchors.fill: parent
        visible: root.sonandoPanel
        archivo: visible && root.cancionVista ? root.cancionVista.c : ""
        usarLogo: true
        fondo: Style.normalFillFor(root.barFg, root.acento)
        colorGlifo: root.barFg
        familia: root.fontFamily
      }
      Logo {
        anchors.centerIn: parent
        visible: !root.sonandoPanel
        width: Math.min(Style.space(19), root.height)
        height: width
        color: root.barFg
      }
      Rectangle {
        anchors.fill: parent
        radius: Style.spacing.labelGap
        visible: root.sonandoPanel && root.pausado
        color: "#99000000"
        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "󰏤"
          color: "white"
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }
    }

    Ondas {
      id: ondas
      anchors.verticalCenter: parent.verticalCenter
      visible: !(root.bar && root.bar.vertical)
      width: Style.space(51)
      height: Math.min(Style.space(19), root.height * 0.8)
      reproductor: root.sonandoPanel && root.mpvPid > 0 ? root.mpvPid : 0
      acento: root.acento
    }

    Item {
      visible: root.sonandoPanel && !(root.bar && root.bar.vertical)
      width: Style.space(123)
      height: root.height

      Text {
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Style.space(1)
        width: parent.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        readonly property string autor: root.cancionVista ? root.cancionVista.a : root.artista
        text: (root.cancionVista ? root.cancionVista.t : root.titulo) + (autor ? " · " + autor : "")
        color: root.barFg
        opacity: root.pausado ? 0.7 : 1
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }

      Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.space(1)
        width: parent.width
        height: Math.max(1, Style.space(2))
        radius: height / 2
        color: Qt.alpha(root.barFg, 0.18)
        visible: root.sonando && root.duracion > 0

        Rectangle {
          width: parent.width * Math.max(0, Math.min(1, root.posicion / (root.duracion || 1)))
          height: parent.height
          radius: parent.radius
          color: root.pausado ? root.barFg : root.acento
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: function(mouse) {
      if (mouse.button === Qt.LeftButton) root.toggle()
      else if (mouse.button === Qt.MiddleButton) root.siguiente()
      else root.cambiarAleatorio()
    }
    onWheel: function(wheel) {
      if (wheel.angleDelta.y > 0) root.anterior()
      else if (wheel.angleDelta.y < 0) root.siguiente()
    }
    onEntered: if (root.bar && !root.opened) root.bar.showTooltip(root, root.sonando
      ? root.titulo + (root.artista ? " — " + root.artista : "")
      : "Mi música · clic derecho: aleatorio")
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  // ---------- panel ----------
  KeyboardPanel {
    id: panel
    // Anclado al ícono (que no se mueve) y no a todo el widget, que cambia de
    // ancho con el nombre de la canción: así el panel abre siempre en el mismo sitio.
    anchorItem: icono
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: buscador
    contentWidth: panel.fittedContentWidth(Style.space(440))
    contentHeight: panel.fittedContentHeight(columna.implicitHeight)

    Column {
      id: columna
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      spacing: Style.space(10)

      // Lo que suena
      Item {
        width: parent.width
        height: Style.space(112)

        Portada {
          fondo: Style.normalFillFor(root.fg, root.acento)
          colorGlifo: root.cancionVista ? root.dim : root.acento
          usarLogo: true
          familia: root.fontFamily
          id: portadaGrande
          width: Style.space(112)
          height: Style.space(112)
          archivo: root.cancionVista ? root.cancionVista.c : ""
        }

        Column {
          anchors.left: portadaGrande.right
          anchors.leftMargin: Style.space(16)
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: root.sonandoPanel ? (root.cancionVista ? root.cancionVista.t : root.titulo) : "Nada sonando"
            color: root.fg
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            font.bold: true
          }
          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            readonly property string resumen: root.plural(root.canciones.length, "canción", "canciones")
              + " · " + root.plural(root.albumes.length, "disco", "discos")
              + " · " + root.plural(root.artistas.length, "artista", "artistas")
            text: root.sonandoPanel ? (root.cancionVista ? root.cancionVista.a : root.artista)
              : (root.cargando ? "Leyendo tu música…" : resumen)
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }
          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            // Siempre ocupa su línea para que el bloque no se mueva.
            text: root.cancionVista ? "󰀥 " + root.cancionVista.al + (root.cancionVista.y ? " (" + root.cancionVista.y + ")" : "") : ""
            color: discoArea.containsMouse ? root.acento : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            MouseArea {
              id: discoArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.irAlDisco()
            }
          }
        }
      }

      // Espectro en vivo, de graves a agudos.
      Item {
        width: parent.width
        height: Style.space(32)
        Repeater {
          model: 43
          Rectangle {
            required property int index
            readonly property real paso: parent.width / 43
            x: index * paso
            width: Math.max(1, paso * 0.68)
            anchors.verticalCenter: parent.verticalCenter
            height: Math.max(2, parent.height * (ondas.detalle[index] || 0))
            radius: width / 2
            color: root.acento
            Behavior on height {
              NumberAnimation { duration: Style.duration(65); easing.type: Easing.OutCubic }
            }
          }
        }
      }

      // Progreso
      Row {
        width: parent.width
        spacing: Style.space(8)
        // Siempre presente (atenuada si no suena) para que el panel no salte.
        opacity: root.sonandoPanel ? 1 : 0.35
        enabled: root.sonandoPanel

        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: root.tiempo(progreso.dragging ? progreso.liveValue : root.posicion)
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          width: Style.space(36)
        }
        PanelSlider {
          id: progreso
          bar: root.bar
          width: parent.width - Style.space(88)
          anchors.verticalCenter: parent.verticalCenter
          minimum: 0
          maximum: Math.max(1, root.duracion)
          value: root.posicion
          onReleased: function(v) { root.posicion = v; root.enviar(["seek", v, "absolute"]) }
        }
        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: root.tiempo(root.duracion)
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          width: Style.space(36)
          horizontalAlignment: Text.AlignRight
        }
      }

      // Controles y volumen
      Row {
        width: parent.width
        spacing: Style.space(4)
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        Button {
          iconText: "󰒝"
          tooltipText: root.aleatorio ? "Aleatorio activado" : "Aleatorio desactivado"
          foreground: root.fg
          selected: root.aleatorio
          opacity: root.aleatorio ? 1 : 0.5
          onClicked: root.cambiarAleatorio()
        }
        Button {
          iconText: "󰒮"
          tooltipText: "Anterior"
          foreground: root.fg
          enabled: root.sonando
          opacity: enabled ? 1 : 0.4
          onClicked: root.anterior()
        }
        Button {
          iconText: root.sonando && !root.pausado ? "󰏤" : "󰐊"
          tooltipText: root.sonando && !root.pausado ? "Pausar" : "Reproducir"
          foreground: root.fg
          iconSize: Style.font.iconLarge
          onClicked: root.playPausa()
        }
        Button {
          iconText: "󰒭"
          tooltipText: "Siguiente"
          foreground: root.fg
          enabled: root.sonando
          opacity: enabled ? 1 : 0.4
          onClicked: root.siguiente()
        }
        Button {
          iconText: root.repetir === 2 ? "󰑘" : "󰑖"
          tooltipText: root.repetir === 0 ? "Repetir: no" : (root.repetir === 1 ? "Repetir: toda la cola" : "Repetir: esta canción")
          foreground: root.fg
          selected: root.repetir > 0
          opacity: root.repetir > 0 ? 1 : 0.5
          onClicked: root.cambiarRepetir()
        }
        Button {
          iconText: "󰓛"
          tooltipText: "Detener"
          foreground: root.fg
          enabled: root.sonando
          opacity: enabled ? 1 : 0.4
          onClicked: root.detener()
        }

        Item { width: Style.space(6); height: 1 }

        Text {
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          text: root.volumen <= 0 ? "󰝟" : (root.volumen < 50 ? "󰖀" : "󰕾")
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
        PanelSlider {
          bar: root.bar
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(Style.space(60), columna.width - x)
          minimum: 0
          maximum: 100
          integer: true
          value: root.volumen
          onMoved: function(v) { root.volumen = v; if (sock.connected) root.enviar(["set_property", "volume", v]) }
        }
      }

      PanelSeparator { foreground: root.fg }

      // Pestañas
      Row {
        id: filaPestanas
        width: parent.width
        spacing: Style.space(2)
        readonly property real anchoAccion: Style.space(24)
        readonly property real anchoPestana: (width - 2 * anchoAccion - 6 * spacing) / 5

        Repeater {
          model: root.pestanas
          Button {
            required property var modelData
            required property int index
            width: filaPestanas.anchoPestana
            text: modelData
            foreground: root.fg
            selected: root.pestana === index
            opacity: selected ? 1 : 0.6
            fontSize: Style.font.caption
            horizontalPadding: 0
            onClicked: root.cambiarPestana(index)
          }
        }

        Button {
          width: filaPestanas.anchoAccion
          iconText: "󰐕"
          tooltipText: "Nueva lista (Ctrl+N)"
          foreground: root.fg
          opacity: 0.8
          horizontalPadding: 0
          onClicked: root.abrirEditorNombre("", false, null)
        }

        Button {
          width: filaPestanas.anchoAccion
          iconText: "󰑐"
          tooltipText: "Volver a leer ~/Music"
          foreground: root.fg
          opacity: root.cargando ? 0.3 : 0.6
          horizontalPadding: 0
          onClicked: root.recargarBiblioteca()
        }
      }

      // Cabecera del disco / artista / género abierto
      Item {
        width: parent.width
        height: visible ? Style.space(56) : 0
        visible: root.grupo !== null

        Button {
          id: atras
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          iconText: "󰁍"
          tooltipText: "Volver (Esc)"
          foreground: root.fg
          onClicked: root.volver()
        }

        Portada {
          fondo: Style.normalFillFor(root.fg, root.acento)
          colorGlifo: root.dim
          usarLogo: root.grupo && root.grupo.tipo === "lista"
          familia: root.fontFamily
          id: portadaGrupo
          anchors.left: atras.right
          anchors.leftMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(48)
          height: Style.space(48)
          archivo: root.grupo ? root.grupo.c : ""
          glifo: root.grupo && root.grupo.tipo === "artista" ? "󰠃" : root.grupo && root.grupo.tipo === "genero" ? "󰎈" : "󰀥"
        }

        Column {
          anchors.left: portadaGrupo.right
          anchors.leftMargin: Style.space(10)
          anchors.right: botonesGrupo.left
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(1)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: root.grupo ? root.grupo.titulo : ""
            color: root.fg
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Text {
            textFormat: Text.PlainText
            width: parent.width
            elide: Text.ElideRight
            text: root.grupo ? root.grupo.sub : ""
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        Row {
          id: botonesGrupo
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Button {
            iconText: "󰐊"
            tooltipText: "Reproducir todo"
            foreground: root.fg
            onClicked: root.reproducirGrupo(false)
          }
          Button {
            iconText: "󰒝"
            tooltipText: "Reproducir en aleatorio"
            foreground: root.fg
            onClicked: root.reproducirGrupo(true)
          }
          Button {
            visible: root.grupo !== null && root.grupo.tipo !== "lista"
            iconText: "󰐕"
            tooltipText: "Añadir canciones visibles a una lista"
            foreground: root.fg
            enabled: root.elementos.length > 0
            opacity: enabled ? 0.85 : 0.35
            onClicked: root.abrirSelectorLista(root.indicesVisibles())
          }
          Button {
            visible: root.grupo !== null && root.grupo.tipo === "lista"
            iconText: "󰏫"
            tooltipText: "Renombrar lista"
            foreground: root.fg
            onClicked: root.abrirEditorNombre(root.grupo.id, false, null)
          }
          Button {
            visible: root.grupo !== null && root.grupo.tipo === "lista"
            iconText: "󰆴"
            tooltipText: "Borrar lista"
            foreground: root.fg
            onClicked: root.pedirBorrarLista(root.grupo.id)
          }
        }
      }

      // Buscador
      Item {
        width: parent.width
        height: Style.space(28)

        Text {
          id: lupa
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: "󰍉"
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }

        CampoTexto {
          id: buscador
          anchors.left: lupa.right
          anchors.leftMargin: Style.space(8)
          anchors.right: contador.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          foreground: root.fg
          accent: root.acento
          fontFamily: root.fontFamily
          fontSize: Style.font.body
          maximumLength: 120
          mostrarCursor: false
          onTextChanged: root.filtro = text
          Keys.onPressed: function(event) {
            if (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) { event.accepted = true; return }
            var k = event.key
            if (root.dialogo !== "") {
              if (k === Qt.Key_Escape) root.cerrarDialogo()
              else if (root.dialogo === "elegir") {
                if (k === Qt.Key_Down) root.seleccionDialogo = Math.min(root.listas.length, root.seleccionDialogo + 1)
                else if (k === Qt.Key_Up) root.seleccionDialogo = Math.max(0, root.seleccionDialogo - 1)
                else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.elegirOpcionDialogo(root.seleccionDialogo)
              } else if (root.dialogo === "borrar" && (k === Qt.Key_Return || k === Qt.Key_Enter)) {
                root.confirmarBorrarLista()
              }
              event.accepted = true
              return
            }
            if ((event.modifiers & Qt.ControlModifier) && k === Qt.Key_N) {
              root.abrirEditorNombre("", false, null)
              event.accepted = true
              return
            }
            if ((event.modifiers & Qt.ControlModifier) && k === Qt.Key_P) {
              var sel = root.indicesSeleccion()
              if (sel.length > 0) root.abrirSelectorLista(sel)
              event.accepted = true
              return
            }
            if (k === Qt.Key_Escape) { if (root.grupo) root.volver(); else root.close(); event.accepted = true }
            else if (k === Qt.Key_Tab) { root.cambiarPestana(root.pestana + 1); event.accepted = true }
            else if (k === Qt.Key_Backtab) { root.cambiarPestana(root.pestana - 1); event.accepted = true }
            else if (k === Qt.Key_Backspace && buscador.text === "" && root.grupo) { root.volver(); event.accepted = true }
            else if (k === Qt.Key_Down) { root.mover(1); event.accepted = true }
            else if (k === Qt.Key_Up) { root.mover(-1); event.accepted = true }
            else if (k === Qt.Key_PageDown) { root.mover(8); event.accepted = true }
            else if (k === Qt.Key_PageUp) { root.mover(-8); event.accepted = true }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) { root.activar(root.seleccion); event.accepted = true }
          }
        }

        Text {
          textFormat: Text.PlainText
          anchors.fill: buscador
          verticalAlignment: Text.AlignVCenter
          visible: buscador.text === "" && !buscador.preeditText
          text: root.grupo ? "Buscar en " + root.grupo.titulo + "…"
            : ["Buscar canción, artista o disco…", "Buscar disco…", "Buscar artista…", "Buscar género…", "Buscar lista…"][root.pestana]
          elide: Text.ElideRight
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }

        Text {
          id: contador
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.elementos.length
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      // Lista
      Item {
        width: parent.width
        height: Style.space(root.grupo ? 258 : 318)

      ListView {
        id: lista
        anchors.fill: parent
        clip: true
        model: root.elementos
        currentIndex: root.seleccion
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: Style.space(200)

        delegate: BorderSurface {
          id: filaItem
          required property var modelData
          required property int index
          readonly property bool esCancion: modelData.tipo === "cancion"
          readonly property var cancion: esCancion ? root.canciones[modelData.i] : null
          readonly property bool suena: esCancion && modelData.i === root.actual
          readonly property bool marcada: index === root.seleccion
          readonly property bool enDisco: root.grupo !== null && root.grupo.tipo === "album"
          readonly property bool enLista: root.grupo !== null && root.grupo.tipo === "lista"

          width: lista.width
          height: Style.space(enDisco ? 36 : 46)
          radius: Style.spacing.labelGap
          color: marcada ? Style.selectedFillFor(root.fg, root.acento) : "transparent"
          borderSpec: marcada ? Border.controlSpec("normal", root.fg, root.acento) : Border.none()

          // número de pista (dentro de un disco) o carátula
          Text {
            id: pista
            visible: filaItem.enDisco
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.leftMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(26)
            horizontalAlignment: Text.AlignRight
            text: filaItem.suena ? (root.pausado ? "󰏤" : "󰝚") : (filaItem.cancion && filaItem.cancion.n ? filaItem.cancion.n : "·")
            color: filaItem.suena ? root.acento : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Portada {
            fondo: Style.normalFillFor(root.fg, root.acento)
            colorGlifo: root.dim
            usarLogo: filaItem.esCancion || filaItem.modelData.tipo === "lista"
            familia: root.fontFamily
            id: miniatura
            visible: !filaItem.enDisco
            anchors.left: parent.left
            anchors.leftMargin: Style.space(5)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(36)
            height: Style.space(36)
            archivo: filaItem.esCancion ? (filaItem.cancion ? filaItem.cancion.c : "") : (filaItem.modelData.c || "")
            glifo: filaItem.modelData.tipo === "artista" ? "󰠃" : filaItem.modelData.tipo === "genero" ? "󰎈" : "󰝚"

            Rectangle {
              anchors.fill: parent
              radius: parent.radius
              visible: filaItem.suena
              color: Qt.rgba(0, 0, 0, 0.55)
              Text {
                anchors.centerIn: parent
                text: root.pausado ? "󰏤" : "󰝚"
                color: root.acento
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
            }
          }

          Column {
            anchors.left: filaItem.enDisco ? pista.right : miniatura.right
            anchors.leftMargin: Style.space(10)
            anchors.right: accion.left
            anchors.rightMargin: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)

            Text {
              textFormat: Text.PlainText
              width: parent.width
              elide: Text.ElideRight
              text: filaItem.esCancion ? filaItem.cancion.t : filaItem.modelData.titulo
              color: filaItem.suena ? root.acento : root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: filaItem.suena || !filaItem.esCancion
            }
            Text {
              textFormat: Text.PlainText
              width: parent.width
              elide: Text.ElideRight
              visible: text !== ""
              text: {
                if (!filaItem.esCancion) return filaItem.modelData.sub
                var c = filaItem.cancion
                if (filaItem.enDisco) return c.a !== c.aa ? c.a : ""
                if (root.grupo && root.grupo.tipo === "artista") return c.al + (c.y ? " · " + c.y : "")
                return c.a + " · " + c.al
              }
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.seleccion = filaItem.index
            onClicked: root.activar(filaItem.index)
          }

          Item {
            id: accion
            anchors.right: parent.right
            anchors.rightMargin: Style.space(2)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(28)
            height: parent.height
            z: 2

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              visible: !filaItem.esCancion
              text: "󰅂"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            Button {
              anchors.centerIn: parent
              visible: filaItem.esCancion
              iconText: filaItem.enLista ? "󰅖" : "󰐕"
              tooltipText: filaItem.enLista ? "Quitar de la lista" : "Añadir a lista (Ctrl+P)"
              foreground: root.fg
              opacity: filaItem.marcada ? 1 : 0.55
              horizontalPadding: Style.space(3)
              verticalPadding: Style.space(3)
              fontSize: Style.font.bodySmall
              iconSize: Style.font.bodySmall
              onClicked: {
                if (filaItem.enLista) root.quitarDeLista(root.grupo.id, filaItem.cancion.p)
                else root.abrirSelectorLista([filaItem.modelData.i])
              }
            }
          }
        }
      }

      Text {
        anchors.centerIn: parent
        width: Math.max(0, parent.width - Style.space(24))
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        visible: !root.cargando && root.elementos.length === 0
        text: root.listasBloqueadas && root.pestana === 4
          ? "No se pudo leer listas.json · revisa el archivo"
          : root.filtro.trim() !== "" ? "Sin resultados con ese filtro"
          : root.grupo && root.grupo.tipo === "lista"
          ? "Lista vacía · añade canciones con 󰐕 desde Canciones, Álbumes, Artistas o Géneros"
          : root.grupo ? "Sin canciones"
          : root.pestana === 4 ? "Todavía no hay listas · crea una con 󰐕 o Ctrl+N"
          : "Sin resultados"
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        z: 3
      }
      }
    }

    // Aviso breve cuando no hay diálogo abierto (límite alcanzado, archivo roto…)
    Rectangle {
      visible: root.avisoLista !== "" && root.dialogo === ""
      z: 120
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(8)
      width: Math.min(parent.width - Style.space(24), avisoToast.implicitWidth + Style.space(24))
      height: Style.space(28)
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      border.color: root.acento
      border.width: Style.normalBorderWidth

      Text {
        id: avisoToast
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - Style.space(16))
        textFormat: Text.PlainText
        text: root.avisoLista
        elide: Text.ElideRight
        color: root.fg
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }

    // Elegir lista / nombre / confirmar borrado (dentro del panel)
    Rectangle {
      id: overlay
      anchors.fill: parent
      z: 100
      visible: root.dialogo !== ""
      color: Qt.alpha("#000000", 0.55)

      MouseArea {
        anchors.fill: parent
        onClicked: root.cerrarDialogo()
      }

      Rectangle {
        id: tarjetaDialogo
        anchors.centerIn: parent
        width: Math.min(parent.width - Style.space(32), Style.space(340))
        height: colDialogo.implicitHeight + Style.space(28)
        color: Commons.Color.popups.background
        border.color: root.acento
        border.width: Style.normalBorderWidth
        radius: Style.cornerRadius

        MouseArea { anchors.fill: parent; onClicked: {} }

        Column {
          id: colDialogo
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.leftMargin: Style.space(14)
          anchors.rightMargin: Style.space(14)
          anchors.topMargin: Style.space(14)
          spacing: Style.space(8)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.dialogo === "elegir" ? "Añadir a lista"
              : root.dialogo === "nombre" ? (root.idListaEditando !== "" ? "Renombrar lista" : "Nueva lista")
              : "¿Borrar lista?"
            color: root.fg
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Text {
            visible: root.dialogo === "elegir" && root.listas.length === 0
            width: parent.width
            textFormat: Text.PlainText
            text: "Todavía no hay listas."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          ListView {
            visible: root.dialogo === "elegir" && root.listas.length > 0
            width: parent.width
            height: Math.min(root.listas.length * Style.space(30), Style.space(180))
            model: root.listas
            spacing: Style.space(2)
            clip: true
            currentIndex: root.seleccionDialogo < count ? root.seleccionDialogo : -1
            onCurrentIndexChanged: if (root.dialogo === "elegir" && currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: Button {
              required property var modelData
              required property int index
              width: ListView.view.width
              text: modelData.n + "  ·  " + root.plural(root.cantidadDeLista(modelData.id), "canción", "canciones")
              foreground: root.fg
              selected: index === root.seleccionDialogo
              leftAlign: true
              fontSize: Style.font.bodySmall
              horizontalPadding: Style.space(8)
              verticalPadding: Style.space(5)
              onClicked: root.agregarYCerrar(modelData.id)
            }
          }

          Button {
            visible: root.dialogo === "elegir"
            width: parent.width
            iconText: "󰐕"
            text: "Nueva lista…"
            foreground: root.fg
            selected: root.seleccionDialogo === root.listas.length
            enabled: root.listas.length < root.maxListas
            opacity: enabled ? 1 : 0.4
            leftAlign: true
            fontSize: Style.font.bodySmall
            horizontalPadding: Style.space(8)
            verticalPadding: Style.space(5)
            onClicked: root.abrirEditorNombre("", true, root.pendientesLista)
          }

          Text {
            visible: root.avisoLista !== ""
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.avisoLista
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          CampoTexto {
            id: campoNombre
            visible: root.dialogo === "nombre"
            width: parent.width
            conFondo: true
            foreground: root.fg
            accent: root.acento
            fontFamily: root.fontFamily
            fontSize: Style.font.body
            maximumLength: 60
            placeholderText: "Nombre de la lista"
            onTextChanged: if (root.dialogo === "nombre" && text !== root.nombreLista) root.nombreLista = text
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Escape) { root.cerrarDialogo(); event.accepted = true }
              else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.confirmarNombre(); event.accepted = true }
            }
          }

          Text {
            visible: root.dialogo === "borrar"
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: "Se quitará la lista «" + root.nombreListaBorrar + "». Las canciones de ~/Music no se borran."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Item {
            visible: root.dialogo === "nombre" || root.dialogo === "borrar"
            width: parent.width
            height: visible ? filaBotonesDialogo.implicitHeight : 0

            Row {
              id: filaBotonesDialogo
              anchors.right: parent.right
              spacing: Style.space(6)

              Button {
                text: "Cancelar"
                foreground: root.fg
                fontSize: Style.font.bodySmall
                onClicked: root.cerrarDialogo()
              }
              Button {
                visible: root.dialogo === "nombre"
                text: "Guardar"
                foreground: root.fg
                fontSize: Style.font.bodySmall
                enabled: root.nombreLista.trim() !== ""
                opacity: enabled ? 1 : 0.4
                onClicked: root.confirmarNombre()
              }
              Button {
                visible: root.dialogo === "borrar"
                text: "Borrar"
                foreground: root.fg
                fontSize: Style.font.bodySmall
                onClicked: root.confirmarBorrarLista()
              }
            }
          }
        }
      }
    }
  }
}
