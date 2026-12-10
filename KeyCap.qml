import QtQuick
import QtQuick.Shapes
import qs.Commons

// One physical key. Position and rotation come from the layout file, the
// rest from Model.buildLayer().
Item {
  id: cap

  property var info: ({})
  property var geom: ({ x: 0, y: 0, w: 1, h: 1, r: 0, rx: 0, ry: 0 })
  property real unit: 60
  property real originX: 0
  property real originY: 0
  property var comboColors: ({})
  property color foreground: "white"
  property color background: "black"
  property string fontFamily: ""
  property int previewMask: -1
  property string modTint: ""
  // Trainer mode: no bind colours, so the board gives nothing away.
  property bool plain: false
  property bool selected: false
  property bool faded: false
  property bool hovered: mouse.containsMouse

  signal hoverChanged(bool inside)
  signal picked()

  readonly property real gap: Math.max(3, unit * 0.07)
  readonly property var combos: info.combos || []
  readonly property bool previewing: previewMask >= 0
  readonly property bool previewHit: previewing && combos.indexOf(previewMask) >= 0
  readonly property bool modLit: modTint.length > 0
  readonly property string primary: {
    if (modLit) return modTint
    if (plain) return selected && combos.length ? (comboColors[combos[0]] || "") : ""
    if (previewing) return previewHit ? (comboColors[previewMask] || "") : ""
    return combos.length ? (comboColors[combos[0]] || "") : ""
  }
  readonly property bool isKey: info.kind === "key"
  readonly property bool isFree: !!info.free && !previewing && !modLit && !plain
  readonly property bool lit: selected || modLit
  readonly property real dim: modLit ? 1 : (faded || (previewing && !previewHit) ? 0.22 : (info.dimmed ? 0.45 : 1))

  x: (geom.x - originX) * unit + gap / 2
  y: (geom.y - originY) * unit + gap / 2
  width: geom.w * unit - gap
  height: geom.h * unit - gap
  z: lit ? 2 : (hovered ? 1 : 0)
  opacity: dim
  scale: lit ? 1.08 : 1

  transform: Rotation {
    origin.x: (cap.geom.rx - cap.geom.x) * cap.unit - cap.gap / 2
    origin.y: (cap.geom.ry - cap.geom.y) * cap.unit - cap.gap / 2
    angle: cap.geom.r || 0
  }

  Behavior on opacity { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
  Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

  // Glow behind the selected key.
  Rectangle {
    anchors.fill: parent
    anchors.margins: -cap.gap * 0.9
    radius: face.radius + cap.gap
    color: "transparent"
    border.width: Math.max(2, cap.gap * 0.6)
    border.color: Util.alpha(cap.primary || cap.foreground, 0.35)
    visible: cap.lit
  }

  Rectangle {
    id: face
    anchors.fill: parent
    radius: Math.max(4, cap.unit * 0.14)
    color: {
      if (cap.primary) return Util.alpha(cap.primary, cap.lit ? 0.34 : 0.18)
      if (cap.isFree) return "transparent"
      return Util.alpha(cap.foreground, cap.hovered ? 0.09 : 0.045)
    }
    border.width: cap.isFree ? 0 : (cap.lit ? 2 : 1)
    border.color: cap.primary ? Util.alpha(cap.primary, cap.lit ? 1 : 0.75)
                              : Util.alpha(cap.foreground, cap.hovered ? 0.35 : 0.14)
    Behavior on color { ColorAnimation { duration: Style.duration(110) } }
    Behavior on border.color { ColorAnimation { duration: Style.duration(110) } }
  }

  // Free keys get a dashed outline so they read as "open slot".
  Shape {
    anchors.fill: parent
    visible: cap.isFree
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: Util.alpha(cap.foreground, cap.hovered ? 0.7 : 0.42)
      strokeWidth: 1.25
      strokeStyle: ShapePath.DashLine
      dashPattern: [3, 3]
      fillColor: "transparent"
      PathRectangle {
        x: 0.6; y: 0.6
        width: cap.width - 1.2; height: cap.height - 1.2
        radius: face.radius
      }
    }
  }

  Text {
    id: label
    textFormat: Text.PlainText
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.verticalCenter: parent.verticalCenter
    anchors.verticalCenterOffset: hold.visible ? -cap.unit * 0.07 : (stripes.visible ? -cap.unit * 0.03 : 0)
    width: parent.width - cap.unit * 0.14
    horizontalAlignment: Text.AlignHCenter
    elide: Text.ElideRight
    text: String(cap.info.label || "").replace(/_/g, " ")
    wrapMode: cap.isKey ? Text.NoWrap : Text.Wrap
    maximumLineCount: 2
    lineHeight: 0.9
    font.family: cap.fontFamily
    font.pixelSize: cap.isKey ? (text.length > 3 ? cap.unit * 0.2 : cap.unit * 0.28)
                              : cap.unit * (text.length > 6 ? 0.15 : 0.18)
    font.bold: (cap.isKey && !!cap.primary) || cap.modLit
    font.italic: !cap.isKey && cap.info.kind !== "none"
    fontSizeMode: cap.isKey ? Text.HorizontalFit : Text.FixedSize
    minimumPixelSize: Math.max(7, cap.unit * 0.12)
    color: cap.primary ? cap.primary : Util.alpha(cap.foreground, cap.isKey ? (cap.isFree ? 0.75 : 0.9) : 0.5)
  }

  Text {
    id: hold
    textFormat: Text.PlainText
    visible: text.length > 0
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: stripes.visible ? stripes.top : parent.bottom
    anchors.bottomMargin: cap.unit * 0.06
    width: parent.width - cap.unit * 0.12
    horizontalAlignment: Text.AlignHCenter
    elide: Text.ElideRight
    text: String(cap.info.hold || "").replace(/_/g, " ")
    font.family: cap.fontFamily
    font.pixelSize: Math.max(7, cap.unit * 0.13)
    color: Util.alpha(cap.foreground, 0.45)
  }

  Row {
    id: stripes
    visible: cap.combos.length > 0 && !cap.previewing && !cap.plain
    anchors.bottom: parent.bottom
    anchors.bottomMargin: cap.unit * 0.08
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: Math.max(1.5, cap.unit * 0.035)
    readonly property real span: cap.width - cap.unit * 0.24
    Repeater {
      model: cap.combos
      Rectangle {
        required property var modelData
        width: Math.min(cap.unit * 0.16, (stripes.span - stripes.spacing * (cap.combos.length - 1)) / cap.combos.length)
        height: Math.max(2.5, cap.unit * 0.055)
        radius: height / 2
        color: cap.comboColors[modelData] || cap.foreground
      }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    onContainsMouseChanged: cap.hoverChanged(containsMouse)
    cursorShape: cap.isKey ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: cap.picked()
  }
}
