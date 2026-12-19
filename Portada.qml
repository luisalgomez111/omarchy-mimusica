import QtQuick
import qs.Commons

// Carátula de un disco (o el logo/glifo si no hay imagen).
Rectangle {
  id: portada
  property string archivo: ""
  property string glifo: "󰝚"
  property bool usarLogo: false
  property color fondo: "#333"
  property color colorGlifo: "#888"
  property string familia: Style.font.family

  radius: Style.spacing.labelGap
  color: fondo
  clip: true

  Image {
    id: img
    anchors.fill: parent
    source: portada.archivo ? "file://" + portada.archivo.split("/").map(function(s) { return encodeURIComponent(s) }).join("/") : ""
    sourceSize.width: Math.ceil(portada.width * 2)
    sourceSize.height: Math.ceil(portada.height * 2)
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: true
    smooth: true
    visible: status === Image.Ready
  }

  Logo {
    anchors.centerIn: parent
    visible: img.status !== Image.Ready && portada.usarLogo
    width: Math.max(Style.space(12), Math.min(portada.width, portada.height) * 0.58)
    height: width
    color: portada.colorGlifo
  }

  Text {
    anchors.centerIn: parent
    visible: img.status !== Image.Ready && !portada.usarLogo
    textFormat: Text.PlainText
    text: portada.glifo
    color: portada.colorGlifo
    font.family: portada.familia
    font.pixelSize: Math.max(Style.font.caption, portada.height * 0.45)
  }
}
