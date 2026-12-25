import QtQuick
import "CoverColors.js" as CoverColors

// Reads the colours of the current cover. It reuses the bar's bounded decode
// through Qt's pixmap cache, so a cover is neither downloaded twice nor
// decoded at full size, and nothing is written to disk. Needs a window, so it
// lives in the bar widget.
Item {
  id: root

  property string source: ""
  property int decodeSize: 384
  property real brightness: 0
  // CoverColors.analyze() of the cover, or null while there is none.
  property var cover: null

  readonly property int side: 24
  // Holding the grab result keeps its URL loadable.
  property var grabbed: null

  width: side
  height: side
  opacity: 0
  enabled: false

  onSourceChanged: if (source === "") cover = null

  function sample() {
    var wanted = source
    image.grabToImage(function(result) {
      if (!result || wanted !== root.source) return
      if (root.grabbed) canvas.unloadImage(root.grabbed.url)
      root.grabbed = result
      canvas.loadImage(result.url)
      canvas.read()
    }, Qt.size(side, side))
  }

  Image {
    id: image
    anchors.fill: parent
    source: root.source
    sourceSize: Qt.size(root.decodeSize, root.decodeSize)
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    onStatusChanged: {
      if (status === Image.Ready) Qt.callLater(root.sample)
      else if (status === Image.Error) root.cover = null
    }
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    renderStrategy: Canvas.Immediate
    onImageLoaded: read()
    onAvailableChanged: read()

    function read() {
      if (available && root.grabbed && isImageLoaded(root.grabbed.url)) requestPaint()
    }

    onPaint: {
      if (!root.grabbed || !isImageLoaded(root.grabbed.url)) return
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, root.side, root.side)
      ctx.drawImage(root.grabbed.url, 0, 0, root.side, root.side)
      root.cover = CoverColors.analyze(ctx.getImageData(0, 0, root.side, root.side).data, root.brightness)
    }
  }
}
