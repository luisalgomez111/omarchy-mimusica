import QtQuick
import Quickshell.Io
import qs.Commons

// Campo de una línea con TextEdit plano: su comprobación de portapapeles
// solo mira formatos (no lee el contenido en cada cambio). Pegar pasa por
// portapapeles.py, con límite de 64 KiB y 1.5 s.
FocusScope {
  id: root
  property alias text: editor.text
  property string placeholderText: ""
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property int fontSize: Style.font.body
  property int maximumLength: 120
  property bool conFondo: false
  property bool mostrarCursor: true
  property real horizontalPadding: conFondo ? Style.spacing.controlPaddingX : 0
  property real verticalPadding: conFondo ? Style.spacing.inputPaddingY : 0
  property string pasteError: ""
  readonly property alias preeditText: editor.preeditText
  readonly property alias length: editor.length
  readonly property bool seleccion: editor.selectedText.length > 0
  readonly property real _lineHeight: Math.max(fontSize * 1.35, editor.cursorRectangle.height)
  readonly property real _padIzq: horizontalPadding + (conFondo ? 1 : 0)
  readonly property real _padDer: horizontalPadding + (conFondo ? 1 : 0)
  readonly property real _padArr: verticalPadding + (conFondo ? 1 : 0)
  readonly property real _padAba: verticalPadding + (conFondo ? 1 : 0)
  property real _scrollX: 0
  property bool _sanitizando: false
  property var _pegado: null
  readonly property bool pasteBusy: pasteProc.running || _pegado !== null

  implicitWidth: Math.max(editor.contentWidth, placeholder.implicitWidth) + _padIzq + _padDer
  implicitHeight: Math.max(_lineHeight, placeholder.implicitHeight) + _padArr + _padAba

  function selectAll() { editor.selectAll() }
  function deselect() { editor.deselect() }
  function insert(pos, valor) { editor.insert(pos, valor) }
  function remove(inicio, fin) { editor.remove(inicio, fin) }
  function cut() { editor.cut() }
  function copy() { editor.copy() }
  function cancelPaste() { cancelarPegado() }

  function sanitizar() {
    if (_sanitizando) return
    _sanitizando = true
    var valor = editor.text, patron = /[\t\r\n\x00\u2028\u2029]/g, hallados = [], m
    while ((m = patron.exec(valor)) !== null) hallados.push(m)
    for (var i = hallados.length - 1; i >= 0; i--) {
      var at = hallados[i].index
      editor.remove(at, at + 1)
      if (hallados[i][0] !== "\u0000") editor.insert(at, " ")
    }
    var sobra = editor.length - maximumLength
    if (sobra > 0) {
      var corte = Math.max(0, Math.min(editor.cursorPosition, editor.length) - sobra)
      editor.remove(corte, corte + sobra)
    }
    _sanitizando = false
  }

  function asegurarCursorVisible() {
    var r = editor.cursorRectangle
    var x = _scrollX
    if (r.x + r.width > x + viewport.width) x = r.x + r.width - viewport.width
    if (r.x < x) x = r.x
    _scrollX = Math.max(0, Math.min(x, editor.contentWidth + r.width - viewport.width))
  }

  function cancelarPegado() {
    _pegado = null
    _scrollX = Math.max(0, _scrollX)
    if (pasteProc.running) pasteProc.running = false
    else pegWatchdog.stop()
  }

  function pedirPegado(primario) {
    if (pasteBusy || !editor.activeFocus) return
    pasteError = ""
    _pegado = { texto: editor.text, cursor: editor.cursorPosition,
                inicio: editor.selectionStart, fin: editor.selectionEnd }
    var script = decodeURIComponent(Qt.resolvedUrl("portapapeles.py").toString().replace(/^file:\/\//, ""))
    pasteProc.command = ["/usr/bin/python3", "-I", "-B", script]
    if (primario) pasteProc.command = pasteProc.command.concat(["--primary"])
    pegWatchdog.restart()
    pasteProc.running = true
  }

  function aplicarPegado(codigo, salida) {
    var guardado = _pegado
    _pegado = null
    if (!guardado || !editor.activeFocus) return
    if (editor.text !== guardado.texto || editor.cursorPosition !== guardado.cursor ||
        editor.selectionStart !== guardado.inicio || editor.selectionEnd !== guardado.fin) return
    var r
    try { r = JSON.parse(salida) } catch (e) {
      pasteError = "No se pudo leer el portapapeles."
      return
    }
    if (codigo !== 0 || r.ok !== true || typeof r.text !== "string") {
      pasteError = r.error || "No se pudo leer el portapapeles."
      return
    }
    var valor = r.text.replace(/\r\n?/g, "\n").replace(/[\n\u2028\u2029]/g, " ")
    if (valor.indexOf("\u0000") >= 0) { pasteError = "Texto no admitido."; return }
    if (editor.text.length - (guardado.fin - guardado.inicio) + valor.length > maximumLength) {
      pasteError = "El texto pegado es demasiado largo."
      return
    }
    if (valor.length > 0) {
      editor.select(guardado.inicio, guardado.fin)
      if (guardado.inicio === guardado.fin) editor.insert(guardado.inicio, valor)
      else editor.cursorSelection.text = valor
      editor.cursorPosition = guardado.inicio + valor.length
    }
  }

  onMaximumLengthChanged: sanitizar()
  onActiveFocusChanged: if (!activeFocus && _pegado !== null) cancelarPegado()

  Item {
    id: fondo
    visible: root.conFondo
    anchors.fill: parent
    z: -1
    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: Style.controlFill(editor.activeFocus, hover.hovered, root.foreground, root.accent)
      border.width: Math.max(1, Style.normalBorderWidth)
      border.color: editor.activeFocus ? root.accent : Qt.alpha(root.foreground, 0.35)
    }
  }

  HoverHandler { id: hover }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.IBeamCursor
    onPressed: function(mouse) { editor.forceActiveFocus() }
  }

  Item {
    id: viewport
    x: root._padIzq
    y: root._padArr
    width: Math.max(0, root.width - root._padIzq - root._padDer)
    height: Math.max(0, root.height - root._padArr - root._padAba)
    clip: true
    onWidthChanged: root.asegurarCursorVisible()

    Text {
      id: placeholder
      textFormat: Text.PlainText
      anchors.fill: parent
      text: root.placeholderText
      font.family: root.fontFamily
      font.pixelSize: root.fontSize
      color: Qt.darker(root.foreground, 1.6)
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
      visible: !editor.length && !editor.preeditText
    }

    TextEdit {
      id: editor
      focus: true
      activeFocusOnTab: true
      x: -root._scrollX
      y: Math.round((viewport.height - root._lineHeight) / 2)
      width: Math.max(viewport.width, implicitWidth)
      height: Math.max(viewport.height, implicitHeight)
      textFormat: TextEdit.PlainText
      wrapMode: TextEdit.NoWrap
      selectByMouse: true
      cursorVisible: root.mostrarCursor
      color: root.foreground
      selectionColor: Style.selectionFillFor(root.foreground, root.accent)
      selectedTextColor: root.foreground
      font.family: root.fontFamily
      font.pixelSize: root.fontSize
      onTextChanged: {
        if (cursorPosition === 0 && !canUndo && !canRedo) cursorPosition = length
        root.sanitizar()
      }
      onCursorRectangleChanged: root.asegurarCursorVisible()
      onContentWidthChanged: root.asegurarCursorVisible()

      Keys.priority: Keys.BeforeItem
      Keys.forwardTo: [pasteKeys, root]
      Keys.onShortcutOverride: function(event) {
        if (event.matches(StandardKey.Paste)) event.accepted = true
      }
    }
  }

  Item {
    id: pasteKeys
    Keys.onPressed: function(event) {
      if (event.matches(StandardKey.Paste)) {
        event.accepted = true
        root.pedirPegado(false)
      }
    }
  }

  // Consume el botón central para que Qt no pegue con el portapapeles nativo.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.MiddleButton
    onPressed: function(mouse) { editor.forceActiveFocus() }
    onClicked: root.pedirPegado(true)
  }

  Process {
    id: pasteProc
    stdout: StdioCollector { id: pasteOut; waitForEnd: true }
    onExited: function(codigo) {
      pegWatchdog.stop()
      pegKill.stop()
      root.aplicarPegado(codigo, pasteOut.text)
    }
  }
  Timer {
    id: pegWatchdog
    interval: 3000
    onTriggered: {
      var iniciado = pasteProc.running
      root.cancelarPegado()
      if (iniciado) pegKill.restart()
    }
  }
  Timer {
    id: pegKill
    interval: 1000
    onTriggered: if (pasteProc.running) pasteProc.signal(9)
  }
}
