import QtQuick
import Quickshell.Io
import qs.Commons

Item {
  id: onda
  required property int reproductor
  required property color acento
  property var bandas: []
  property var detalle: []
  property bool confirmado: false
  onReproductorChanged: {
    bandas = []
    detalle = []
    confirmado = false
    if (lector.running) lector.running = false
    if (reproductor > 0) inicio.restart()
  }
  Component.onCompleted: {
    console.log("mimusica: espectro en vivo cargado")
    if (reproductor > 0) inicio.restart()
  }
  Component.onDestruction: if (lector.running) lector.running = false
  Timer {
    id: inicio
    interval: 200
    onTriggered: {
      if (onda.reproductor <= 0) return
      if (lector.running) { restart(); return }
      var ruta = decodeURIComponent(Qt.resolvedUrl("espectro.py").toString().replace(/^file:\/\//, ""))
      lector.command = ["/usr/bin/python3", "-I", "-B", ruta, String(onda.reproductor)]
      lector.running = true
    }
  }
  Timer {
    id: reintento
    interval: 2500
    onTriggered: if (onda.reproductor > 0 && !lector.running) inicio.restart()
  }
  Process {
    id: lector
    onExited: if (onda.reproductor > 0) reintento.restart()
    stdout: SplitParser {
      onRead: function(linea) {
        if (onda.reproductor <= 0 || !linea) return
        try {
          const datos = JSON.parse(linea)
          if (!Array.isArray(datos) || !Array.isArray(datos[0]) || !Array.isArray(datos[1])) return
          onda.bandas = datos[0]
          onda.detalle = datos[1]
          if (!onda.confirmado && onda.bandas.length > 0 && Math.max(...onda.bandas) > 0) {
            console.log("mimusica: señal de audio recibida")
            onda.confirmado = true
          }
        } catch (e) {
          console.log("mimusica: espectro JSON ilegible")
        }
      }
    }
    stderr: SplitParser { onRead: function(linea) { if (linea) console.log("mimusica: espectro " + linea) } }
  }
  Item {
    anchors.fill: parent
    Repeater {
      model: 13
      Rectangle {
        required property int index
        readonly property real paso: onda.width / 13
        width: Math.max(1, Math.round(paso * 0.68))
        x: Math.round(index * paso + (paso - width) / 2)
        height: Math.max(width, Math.round(onda.height * (onda.bandas[index] || 0)))
        anchors.verticalCenter: parent.verticalCenter
        radius: width / 2
        color: onda.acento
        Behavior on height {
          NumberAnimation { duration: Style.duration(65); easing.type: Easing.OutCubic }
        }
      }
    }
  }
}
