import QtQuick
import QtQuick.Effects
import qs.Commons

// Logo «Surco» de Mi música, pintado con el color del tema.
Item {
  id: logo
  property color color: Commons.Color.foreground
  implicitWidth: Style.space(18)
  implicitHeight: implicitWidth

  Image {
    id: forma
    anchors.fill: parent
    source: Qt.resolvedUrl("logo.svg")
    sourceSize.width: Math.max(1, Math.ceil(width * 2))
    sourceSize.height: Math.max(1, Math.ceil(height * 2))
    fillMode: Image.PreserveAspectFit
    smooth: true
    visible: false
    layer.enabled: true
  }

  Rectangle {
    anchors.fill: forma
    color: logo.color
    layer.enabled: true
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: forma
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }
}
