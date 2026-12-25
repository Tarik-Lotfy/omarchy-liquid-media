import QtQuick
import qs.Ui
import qs.Commons

// A bare icon, or a short label, with no plate behind it. It brightens to the
// accent under the pointer; `on` marks a toggle by keeping the accent.
Item {
  id: root

  property string icon: ""
  property string label: ""
  property real iconSize: Style.font.icon
  property string fontFamily: Style.font.family
  property string tooltipText: ""
  property color ink: "white"
  property color accent: "white"
  property bool on: false
  // Secondary controls sit back until hovered or on.
  property bool quiet: false

  signal clicked()

  readonly property bool hot: mouse.containsMouse && enabled
  readonly property color glyphColor: on || hot ? accent : ink

  opacity: !enabled ? 0.3 : (quiet && !on && !hot ? 0.7 : 1)
  scale: mouse.pressed ? 0.9 : 1
  Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

  OpticalIcon {
    visible: root.icon !== ""
    text: root.icon
    font.family: root.fontFamily
    font.pixelSize: root.iconSize
    color: root.glyphColor
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
  }

  Text {
    visible: root.label !== ""
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: root.label
    font.family: root.fontFamily
    font.pixelSize: root.iconSize
    color: root.glyphColor
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }

  PanelToolTip {
    visible: root.tooltipText !== "" && mouse.containsMouse
    text: root.tooltipText
  }
}
