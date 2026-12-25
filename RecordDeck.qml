import QtQuick
import QtQuick.Effects
import qs.Commons

// The cover as the label of a spinning record, with a tonearm that travels
// inward as the song plays. Drag the arm to seek; click the record to play or
// pause. Drawn on a 148 x 140 grid that scales with the height.
Item {
  id: root

  property string source: ""
  property int decodeSize: 384
  property bool playing: false
  // Whether anyone can see it: nothing turns otherwise.
  property bool active: true
  property real progress: 0
  property bool seekable: false
  property color ink: "white"
  property color accent: "white"
  property string fontFamily: Style.font.family

  signal toggled()
  signal seeking(real progress)
  signal seeked(real progress)

  readonly property real unit: height / 140
  implicitWidth: 148 * unit

  // Geometry, in grid units.
  readonly property point center: Qt.point(66, 70)
  readonly property point pivot: Qt.point(136, 16)
  readonly property real armLength: 83
  readonly property real outerGroove: 58
  readonly property real innerGroove: 41
  readonly property real labelRadius: 36

  property bool dragging: false
  property real dragProgress: 0
  readonly property real shownProgress: Math.max(0, Math.min(1, dragging ? dragProgress : progress))
  readonly property real armAngle: angleFor(outerGroove - (outerGroove - innerGroove) * shownProgress)

  // The arm's rotation, 0 hanging straight down, that puts the needle at
  // `radius` from the record's centre.
  function angleFor(radius) {
    var dx = center.x - pivot.x, dy = center.y - pivot.y
    var reach = Math.sqrt(dx * dx + dy * dy)
    var cosine = (armLength * armLength + reach * reach - radius * radius) / (2 * armLength * reach)
    var towards = Math.atan2(dy, dx) - Math.acos(Math.max(-1, Math.min(1, cosine)))
    return towards * 180 / Math.PI - 90
  }

  function progressAt(x, y) {
    var dx = x / unit - center.x, dy = y / unit - center.y
    var radius = Math.sqrt(dx * dx + dy * dy)
    return Math.max(0, Math.min(1, (outerGroove - radius) / (outerGroove - innerGroove)))
  }

  // How far a point is from the arm, in grid units.
  function distanceToArm(x, y) {
    var angle = (armAngle + 90) * Math.PI / 180
    var ax = Math.cos(angle), ay = Math.sin(angle)
    var px = x / unit - pivot.x, py = y / unit - pivot.y
    var along = Math.max(0, Math.min(armLength + 6, px * ax + py * ay))
    return Math.sqrt(Math.pow(px - along * ax, 2) + Math.pow(py - along * ay, 2))
  }

  function onRecord(x, y) {
    return Math.sqrt(Math.pow(x / unit - center.x, 2) + Math.pow(y / unit - center.y, 2)) <= 64
  }

  Item {
    id: record
    width: 128 * root.unit
    height: width
    x: root.center.x * root.unit - width / 2
    y: root.center.y * root.unit - height / 2

    // One turn in seven seconds, at 25 steps a second. Slow enough to look
    // smooth, and it adds far less load than redrawing on every frame.
    Timer {
      interval: 40
      repeat: true
      running: root.active && root.playing && !root.dragging && !Style.reduceMotion
      onTriggered: record.rotation = (record.rotation + 360 * interval / 7000) % 360
    }

    Rectangle {
      anchors.fill: parent
      radius: width / 2
      antialiasing: true
      color: "#131313"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.14)
    }

    Repeater {
      model: [60, 56.5, 53, 49.5, 46, 42.5]
      Rectangle {
        required property real modelData
        anchors.centerIn: parent
        width: modelData * 2 * root.unit
        height: width
        radius: width / 2
        antialiasing: true
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.09)
      }
    }

    Rectangle {
      id: label
      readonly property real bleed: Math.max(2, width * 0.06)
      anchors.centerIn: parent
      width: root.labelRadius * 2 * root.unit
      height: width
      radius: width / 2
      antialiasing: true
      color: cover.visible ? "#131313" : root.accent

      Text {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -parent.height * 0.24
        visible: cover.status !== Image.Ready
        textFormat: Text.PlainText
        text: "󰝚"
        color: "#131313"
        font.family: root.fontFamily
        font.pixelSize: parent.height * 0.26
      }

      Image {
        id: cover
        // A little larger than the label: many covers have a dark border, which
        // would merge with the vinyl and make the label look square.
        anchors.fill: parent
        anchors.margins: -label.bleed
        source: root.source
        // The bar's decode, shared through Qt's pixmap cache.
        sourceSize: Qt.size(root.decodeSize, root.decodeSize)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        mipmap: true
        visible: status === Image.Ready
        layer.enabled: visible
        layer.smooth: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: labelMask
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1
        }
      }

      Item {
        id: labelMask
        anchors.fill: cover
        visible: false
        layer.enabled: true
        layer.smooth: true
        Rectangle {
          // Clear of the layer's edge, which would shave the circle flat.
          anchors.fill: parent
          anchors.margins: label.bleed + 0.5
          radius: width / 2
          antialiasing: true
        }
      }
    }

    // Spindle hole.
    Rectangle {
      anchors.centerIn: parent
      width: 5 * root.unit
      height: width
      radius: width / 2
      color: "#131313"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.5)
    }
  }

  // The arm hangs from its pivot and turns about it.
  Item {
    id: arm
    x: root.pivot.x * root.unit
    y: root.pivot.y * root.unit
    width: 0
    height: 0
    rotation: root.armAngle
    Behavior on rotation {
      enabled: !root.dragging
      NumberAnimation { duration: Style.duration(280); easing.type: Easing.OutCubic }
    }

    readonly property color metal: mouse.overArm || root.dragging ? root.accent : root.ink

    Rectangle {
      x: -width / 2
      y: -10 * root.unit
      width: 7 * root.unit
      height: 7 * root.unit
      radius: 1.5 * root.unit
      antialiasing: true
      color: arm.metal
    }
    Rectangle {
      x: -width / 2
      y: -6 * root.unit
      width: 2.6 * root.unit
      height: (root.armLength + 2) * root.unit
      radius: width / 2
      antialiasing: true
      color: arm.metal
    }
    // Headshell, turned in towards the groove as a real one is.
    Rectangle {
      x: -width / 2
      y: (root.armLength - 9) * root.unit
      width: 6.5 * root.unit
      height: 13 * root.unit
      radius: 1.5 * root.unit
      rotation: 18
      antialiasing: true
      color: arm.metal
    }
  }
  Rectangle {
    x: root.pivot.x * root.unit - width / 2
    y: root.pivot.y * root.unit - height / 2
    width: 13 * root.unit
    height: width
    radius: width / 2
    antialiasing: true
    color: "#131313"
    border.width: Math.max(1, 2 * root.unit)
    border.color: root.ink
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    preventStealing: true
    property bool overArm: false
    property bool overRecord: false
    cursorShape: root.dragging ? Qt.ClosedHandCursor
      : (overArm ? Qt.OpenHandCursor : (overRecord ? Qt.PointingHandCursor : Qt.ArrowCursor))

    function look(event) {
      overArm = root.seekable && root.distanceToArm(event.x, event.y) < 7
      overRecord = root.onRecord(event.x, event.y)
    }
    function follow(event) {
      root.dragProgress = root.progressAt(event.x, event.y)
      root.seeking(root.dragProgress)
    }

    onPositionChanged: function(event) {
      if (root.dragging) follow(event)
      else look(event)
    }
    onExited: { overArm = false; overRecord = false }
    onPressed: function(event) {
      look(event)
      if (!overArm) return
      root.dragProgress = root.progress
      root.dragging = true
    }
    onReleased: function(event) {
      if (root.dragging) {
        root.seeked(root.dragProgress)
        root.dragging = false
      } else if (overRecord && root.onRecord(event.x, event.y)) {
        root.toggled()
      }
    }
    onCanceled: {
      if (root.dragging) root.seeked(root.progress)
      root.dragging = false
    }
  }
}
