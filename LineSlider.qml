import QtQuick
import qs.Commons

// A thin line with a dot on it, lying down or, with `vertical`, standing up
// and filling from the bottom. The whole item takes the pointer, not just the
// line.
Item {
  id: root

  property real value: 0
  property real minimum: 0
  property real maximum: 1
  property real step: 1
  property bool vertical: false
  property color ink: "white"
  property color accent: "white"
  // A tick beside the line, such as 100% on a volume that goes to 150%.
  property real mark: NaN
  property bool muted: false

  signal moved(real value)
  signal released(real value)

  property bool dragging: false
  property real liveValue: value
  onValueChanged: if (!dragging) liveValue = value

  readonly property real range: Math.max(0.0001, maximum - minimum)
  readonly property real progress: Math.max(0, Math.min(1, (liveValue - minimum) / range))
  readonly property bool hot: enabled && (mouse.containsMouse || dragging)
  readonly property real thickness: Math.max(2, Style.space(hot ? 3 : 2))
  readonly property real dot: Style.space(hot ? 12 : 8)
  // The dot's centre travels between its two ends, so it is never cut off.
  readonly property real inset: Style.space(6)
  readonly property real travel: Math.max(1, (vertical ? height : width) - inset * 2)

  implicitHeight: vertical ? Style.space(100) : Style.space(22)
  implicitWidth: vertical ? Style.space(22) : Style.space(100)
  opacity: enabled ? 1 : 0.45

  Rectangle {
    id: line
    x: root.vertical ? (root.width - width) / 2 : root.inset
    y: root.vertical ? root.inset : (root.height - height) / 2
    width: root.vertical ? root.thickness : root.travel
    height: root.vertical ? root.travel : root.thickness
    radius: root.thickness / 2
    color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.28)
  }

  Rectangle {
    x: line.x
    y: root.vertical ? line.y + line.height - height : line.y
    width: root.vertical ? line.width : root.travel * root.progress
    height: root.vertical ? root.travel * root.progress : line.height
    radius: line.radius
    color: root.accent
    opacity: root.muted ? 0.35 : 1
  }

  Rectangle {
    visible: root.vertical && isFinite(root.mark)
    x: line.x + line.width + Style.space(3)
    y: root.inset + root.travel * (1 - (root.mark - root.minimum) / root.range)
    width: Style.space(4)
    height: 1
    color: root.ink
    opacity: 0.6
  }

  Rectangle {
    x: root.vertical ? (root.width - width) / 2 : root.inset + root.travel * root.progress - width / 2
    y: root.vertical ? root.inset + root.travel * (1 - root.progress) - height / 2 : (root.height - height) / 2
    width: root.dot
    height: width
    radius: width / 2
    color: root.muted ? root.ink : root.accent
    Behavior on width { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    preventStealing: true

    function move(event) {
      var fraction = ((root.vertical ? event.y : event.x) - root.inset) / root.travel
      if (root.vertical) fraction = 1 - fraction
      root.liveValue = root.minimum + Math.max(0, Math.min(1, fraction)) * root.range
      root.moved(root.liveValue)
    }

    onPressed: function(event) { root.dragging = true; move(event) }
    onPositionChanged: function(event) { if (root.dragging) move(event) }
    onReleased: {
      root.dragging = false
      root.released(root.liveValue)
      root.liveValue = root.value
    }
    onCanceled: {
      root.dragging = false
      root.released(root.value)
      root.liveValue = root.value
    }
    onWheel: function(event) {
      if (event.angleDelta.y === 0) return
      var next = root.value + (event.angleDelta.y > 0 ? root.step : -root.step)
      next = Math.max(root.minimum, Math.min(root.maximum, next))
      root.moved(next)
      root.released(next)
    }
  }
}
