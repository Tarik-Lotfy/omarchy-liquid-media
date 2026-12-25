import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "CoverColors.js" as CoverColors

BarWidget {
  id: root
  moduleName: "io.github.tarik-lotfy.liquid-media"

  readonly property var mediaService: bar?.shell?.firstPartyServiceFor("omarchy.media")
  readonly property var activePlayer: mediaService ? mediaService.activePlayer : null
  readonly property var sourcePlayers: mediaService ? mediaService.sourcePlayers : []

  // Position, lyrics and preferences, shared with the widgets on other monitors.
  readonly property var np: mediaService && mediaService.nowPlaying ? mediaService.nowPlaying : null
  readonly property real trackLength: np ? np.trackLength : 0
  readonly property real trackPosition: np ? np.trackPosition : 0
  readonly property bool expanded: !!np && np.expanded
  readonly property bool barLyrics: !!np && np.barLyrics
  readonly property real lyricsOffset: np ? np.lyricsOffset : 0
  readonly property int currentLyricIndex: np ? np.currentLyricIndex : -1
  readonly property bool lyricsLoading: !!np && np.lyricsLoading
  readonly property bool lyricsSynced: !!np && np.lyricsSynced
  readonly property bool lyricsInstrumental: !!np && np.lyricsInstrumental
  readonly property string lyricsError: np ? np.lyricsError : ""
  readonly property string lyricsSource: np ? np.lyricsSource : ""
  readonly property string lyricsPlain: np && popup.visible ? np.lyricsPlain : ""
  // Lines are only laid out while the popup is on screen, fade included.
  readonly property var lyricsLines: np && popup.visible ? np.lyricsLines : []

  property string viewerId: ""
  property var viewerOf: null
  function reportViewer() {
    if (viewerOf !== np) {
      if (viewerOf && viewerId !== "") viewerOf.setViewer(viewerId, false, false)
      viewerOf = np
      viewerId = np ? np.newViewer() : ""
    }
    if (np) np.setViewer(viewerId, popupOpen, onScreen)
  }
  onNpChanged: reportViewer()
  onOnScreenChanged: reportViewer()
  Component.onCompleted: reportViewer()
  Component.onDestruction: if (viewerOf && viewerId !== "") viewerOf.setViewer(viewerId, false, false)

  readonly property bool hasMedia: activePlayer !== null && (activePlayer.trackTitle || activePlayer.trackArtist)
  // Shared by the bar thumbnail and the popup art. A single bounded decode can
  // then be reused by both images instead of downloading/decoding separately.
  readonly property int artDecodeSize: 384
  readonly property bool isPlaying: !!activePlayer && !!activePlayer.isPlaying
  readonly property string playIcon: activePlayer && activePlayer.isPlaying ? "󰏤" : "󰐊"
  readonly property string title: activePlayer ? (activePlayer.trackTitle || "") : ""
  readonly property string artist: activePlayer ? (activePlayer.trackArtist || "") : ""
  readonly property string album: activePlayer && activePlayer.trackAlbum ? activePlayer.trackAlbum : ""

  // MPRIS metadata is untrusted. Only load covers from https hosts (no
  // userinfo, backslashes or control characters) or from a file under the
  // user's home directory, and reject path traversal in local files.
  function trustedArtUrl(value) {
    var url = String(value || "")
    if (/[\s\\<>^`{|}"'@]/.test(url) || /[\x00-\x1f\x7f]/.test(url)) return ""

    var match = /^https:\/\/([a-z0-9][a-z0-9.-]*)(?::(\d{1,5}))?([/?#][^\s]*)?$/i.exec(url)
    if (match) {
      var host = match[1].toLowerCase()
      if (host === "localhost" || host === "localhost.localdomain") return ""
      if (/^\d{1,3}(?:\.\d{1,3}){3}$/.test(host)) return ""
      if (host.indexOf(".") < 0) return ""
      return "https://" + host + (match[2] ? ":" + match[2] : "") + (match[3] || "")
    }

    // Chromium-based browsers hand over covers as hidden temporary files such
    // as /tmp/.org.chromium.Chromium.AbC123. Accept only that shape, not /tmp.
    if (/^file:\/\/\/tmp\/\.(?:org|com)\.[A-Za-z0-9]+(?:\.[A-Za-z0-9_-]+)+$/.test(url)) return url

    var home = String(Quickshell.env("HOME") || "")
    var prefix = "file://" + home + "/"
    if (home !== "" && url.indexOf(prefix) === 0) {
      var rest = url.slice(prefix.length)
      if (rest !== "" && rest.indexOf("..") < 0 && !/%2e%2e/i.test(rest)) return url
    }
    return ""
  }

  readonly property string artUrl: trustedArtUrl(activePlayer && activePlayer.trackArtUrl ? activePlayer.trackArtUrl : "")
  readonly property real trackProgress: trackLength > 0
    ? Math.max(0, Math.min(1, trackPosition / trackLength)) : 0

  // ---- colours taken from the cover, kept readable over it
  readonly property color glassBase: Commons.Color.popups.background
  readonly property color ink: bar ? bar.foreground : Commons.Color.foreground
  readonly property bool lightInk: CoverColors.luminance(ink) > CoverColors.luminance(glassBase)
  // Lyrics are pure white on a dark glass and the theme's text on a light one.
  readonly property color lyricInk: lightInk ? "#ffffff" : ink
  readonly property real softAlpha: 0.88
  readonly property color softInk: Qt.rgba(ink.r, ink.g, ink.b, softAlpha)
  readonly property var cover: sampler.cover
  readonly property real scrim: CoverColors.scrimFor(cover, glassBase, ink, popup.artOpacity, softAlpha)
  readonly property color accentTarget: {
    var c = CoverColors.accentFor(cover, glassBase, ink, popup.artOpacity, scrim, Commons.Color.accent)
    return Qt.rgba(c.r, c.g, c.b, 1)
  }
  // The line being sung has to be found at a glance, so it gets a much
  // stronger version of the accent.
  readonly property color lyricAccent: {
    var c = CoverColors.accentFor(cover, glassBase, ink, popup.artOpacity, scrim, Commons.Color.accent, 8)
    return Qt.rgba(c.r, c.g, c.b, 1)
  }
  property color accent: accentTarget
  Behavior on accent { ColorAnimation { duration: Style.duration(280); easing.type: Easing.OutCubic } }
  CoverSampler {
    id: sampler
    source: root.artUrl
    decodeSize: root.artDecodeSize
    brightness: popup.artBrightness
  }

  readonly property bool hasMultipleSources: sourcePlayers.length > 1
  readonly property int activeSourceIndex: {
    if (!mediaService || !activePlayer) return -1
    var key = mediaService.playerKey(activePlayer)
    for (var i = 0; i < sourcePlayers.length; i++) {
      if (mediaService.playerKey(sourcePlayers[i]) === key) return i
    }
    return -1
  }
  readonly property bool shuffleSupported: !!(mediaService && mediaService.shuffleSupported)
  readonly property bool shuffleOn: !!(mediaService && mediaService.shuffleOn)
  readonly property bool loopSupported: !!(mediaService && mediaService.loopSupported)
  readonly property string loopLabel: mediaService ? mediaService.loopLabel : "off"

  // The player's own PipeWire playback stream is what lets us change the
  // volume of Spotify without touching the system output. Some players also
  // expose an MPRIS volume, which we fall back to.
  readonly property var playerStream: mediaService && mediaService.playerPlaybackStream
    ? mediaService.playerPlaybackStream(activePlayer) : null
  readonly property bool hasStreamVolume: !!(playerStream && playerStream.audio)
  readonly property bool hasMprisVolume: !!(activePlayer && activePlayer.volumeSupported)
  readonly property bool canControlVolume: hasStreamVolume || hasMprisVolume
  readonly property real volumeValue: hasStreamVolume ? playerStream.audio.volume
    : (hasMprisVolume ? activePlayer.volume : 0)
  readonly property bool volumeMuted: hasStreamVolume ? playerStream.audio.muted
    : (hasMprisVolume && activePlayer ? activePlayer.volume <= 0.001 : false)

  property bool popupOpen: false
  // Nobody can see the widget while the bar is hidden, covered by a fullscreen
  // window or behind the lock screen, so the clocks and the marquee stop then.
  readonly property bool onScreen: visible && !!bar && !bar.barHidden && !bar.sessionLocked && !underFullscreen
  property real maxLabelWidth: 104

  // Lyrics take the title's place in the bar once a synced song has them.
  readonly property bool lyricsInBar: barLyrics && lyricsSynced && !vertical
  property real lyricLabelWidth: 240

  property bool lyricsScrolled: false
  property double lyricsSettleAt: 0

  // Seeking keeps the progress slider from fighting live position updates
  // while the pointer is down.
  property bool seeking: false
  property real seekValue: 0

  function close() { popupOpen = false }

  function toggleExpanded() {
    if (np) np.setExpanded(!expanded)
  }

  function toggleBarLyrics() {
    if (np) np.setBarLyrics(!barLyrics)
  }

  function cycleSource() {
    if (mediaService) mediaService.switchSource(1, false, false)
  }

  function playPause() {
    if (mediaService) mediaService.runAction("playPause", false, mediaService.playerKey(activePlayer))
  }

  function toggleShuffle() {
    if (mediaService) mediaService.toggleShuffle()
  }

  function cycleLoop() {
    if (mediaService) mediaService.cycleLoop()
  }

  function formatTime(seconds) {
    var value = Number(seconds)
    if (!isFinite(value) || value <= 0) return "0:00"
    var minutes = Math.floor(value / 60)
    var secs = Math.floor(value % 60)
    return minutes + ":" + (secs < 10 ? "0" : "") + secs
  }

  function placeLyrics() {
    lyricsScrolled = false
    lyricsSettleAt = Date.now() + 300
    Qt.callLater(root.positionLyrics)
  }

  function positionLyrics() {
    if (!popupOpen || !lyricsSynced) return
    if (lyricsFlick.dragging) return

    // Row positions are worked out just before a frame is drawn. Ask for them
    // now, or a list that was only just filled still has every row at the top.
    lyricsColumn.forceLayout()

    // Before the first line is sung, wait on it.
    var item = lyricsRepeater.itemAt(Math.max(0, currentLyricIndex))
    // The popup maps and the lyric delegates are laid out a frame or two after
    // open, when the cached lines are reapplied. Jumping while the flickable or
    // the target row still has no size clamps to the top, and the panel would
    // only catch up on the next line change. Retry until the layout is real.
    if (!item || item.height <= 0 || lyricsFlick.height <= 0 || lyricsFlick.contentHeight <= 0) {
      lyricsPlaceRetry.arm()
      return
    }

    var target = item.y + item.height / 2 - lyricsFlick.height / 2
    var maxY = Math.max(0, lyricsFlick.contentHeight - lyricsFlick.height)
    target = Math.max(0, Math.min(target, maxY))

    // Jump straight to the current line when the panel opens, changes size or
    // gets a new track, and keep aiming until its layout has settled. Animate
    // between lines afterwards.
    if (!lyricsScrolled) {
      lyricsScrollAnim.stop()
      lyricsFlick.contentY = target
      if (Date.now() >= lyricsSettleAt) {
        lyricsScrolled = true
        lyricsPlaceRetry.stop()
      } else {
        lyricsPlaceRetry.arm()
      }
      return
    }

    if (Math.abs(lyricsFlick.contentY - target) < 1) return
    lyricsScrollAnim.stop()
    lyricsScrollAnim.from = lyricsFlick.contentY
    lyricsScrollAnim.to = target
    lyricsScrollAnim.start()
  }

  function setVolume(value) {
    var next = Math.max(0, Math.min(1.5, Number(value) || 0))
    if (hasStreamVolume) playerStream.audio.volume = next
    else if (hasMprisVolume && activePlayer) activePlayer.volume = Math.min(1, next)
  }

  function toggleMute() {
    if (hasStreamVolume) {
      playerStream.audio.muted = !playerStream.audio.muted
    } else if (hasMprisVolume && activePlayer) {
      activePlayer.volume = activePlayer.volume > 0.001 ? 0 : 0.5
    }
  }

  onPopupOpenChanged: {
    reportViewer()
    placeLyrics()
  }
  onLyricsLinesChanged: placeLyrics()
  onCurrentLyricIndexChanged: Qt.callLater(root.positionLyrics)
  onExpandedChanged: placeLyrics()

  // Small scripting surface for keybindings and for opening the player
  // without simulating a mouse click on the bar.
  // ShellIpc rather than IpcHandler: there is one widget per monitor, and only
  // one of them may answer for the target.
  ShellIpc {
    target: "liquid-media"

    function open(): string { root.popupOpen = true; return "ok" }
    function close(): string { root.popupOpen = false; return "ok" }
    function toggle(): string {
      root.popupOpen = !root.popupOpen
      return root.popupOpen ? "open" : "closed"
    }
    function expand(): string { if (root.np) root.np.setExpanded(true); return "expanded" }
    function collapse(): string { if (root.np) root.np.setExpanded(false); return "compact" }
    function toggleSize(): string {
      root.toggleExpanded()
      return root.expanded ? "expanded" : "compact"
    }
    function shuffle(): string {
      root.toggleShuffle()
      return root.shuffleOn ? "on" : "off"
    }
    function loop(): string {
      root.cycleLoop()
      return root.loopLabel
    }
    function barLyrics(): string {
      root.toggleBarLyrics()
      return root.barLyrics ? "on" : "off"
    }
    function lyricsEarlier(): string {
      if (root.np) root.np.nudgeLyrics(-1)
      return String(root.lyricsOffset)
    }
    function lyricsLater(): string {
      if (root.np) root.np.nudgeLyrics(1)
      return String(root.lyricsOffset)
    }
    function lyricsReset(): string {
      if (root.np) root.np.setLyricsOffset(0)
      return String(root.lyricsOffset)
    }
    function source(): string {
      root.cycleSource()
      return String(root.activeSourceIndex)
    }
    function status(): string {
      return JSON.stringify({
        open: root.popupOpen,
        expanded: root.expanded,
        barLyrics: root.barLyrics,
        lyricsOffset: root.lyricsOffset,
        title: root.title,
        artist: root.artist,
        source: root.activeSourceIndex,
        sources: root.sourcePlayers.length,
        shuffle: root.shuffleOn,
        loop: root.loopLabel
      })
    }
  }

  visible: hasMedia
  implicitWidth: hasMedia ? row.implicitWidth + Style.space(14) : 0
  implicitHeight: barSize

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(6)

    Text {
      id: glyph
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: root.playIcon
      color: activePlayer && activePlayer.isPlaying ? root.bar.barForeground : Qt.darker(root.bar.barForeground, 1.5)
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
      Behavior on color {
        enabled: !root.bar || root.bar.foregroundAnimationEnabled
        ColorAnimation { duration: Style.duration(160) }
      }
    }

    Rectangle {
      id: barArt
      width: root.artUrl !== "" && !root.bar.vertical ? Style.space(16) : 0
      height: width
      radius: Math.max(1, Style.space(3))
      color: Style.normalFillFor(root.bar.foreground, root.accent)
      visible: width > 0
      anchors.verticalCenter: parent.verticalCenter
      clip: true

      Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.artDecodeSize, root.artDecodeSize)
        asynchronous: true
        source: root.artUrl
      }
    }

    Item {
      id: scrollClip
      // A lyric line gets a fixed width, so neighbours stay put as lines change.
      width: root.lyricsInBar ? root.lyricLabelWidth : Math.min(root.maxLabelWidth, labelText.implicitWidth)
      height: glyph.height
      clip: true
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.bar.vertical && root.title !== ""

      // Space between the label and its repeat. The duplicate copy lets the
      // marquee wrap without a visible jump or a blank stretch.
      readonly property real marqueeGap: Style.space(24)

      Item {
        id: marqueeTrack
        visible: !lyricText.visible
        width: labelText.implicitWidth * 2 + scrollClip.marqueeGap
        height: parent.height
        x: 0

        Text {
          id: labelText
          textFormat: Text.PlainText
          text: root.title + (root.artist ? "  ·  " + root.artist : "")
          color: root.bar.barForeground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.body
          anchors.verticalCenter: parent.verticalCenter

          property bool needsScroll: implicitWidth > scrollClip.width
        }

        Text {
          textFormat: Text.PlainText
          text: labelText.text
          color: labelText.color
          font.family: labelText.font.family
          font.pixelSize: labelText.font.pixelSize
          anchors.verticalCenter: parent.verticalCenter
          x: labelText.implicitWidth + scrollClip.marqueeGap
          visible: labelText.needsScroll
        }

        NumberAnimation on x {
          id: scrollAnim
          running: labelText.needsScroll && marqueeTrack.visible && root.isPlaying && root.onScreen && !root.popupOpen && !root.bar.vertical && !Style.reduceMotion
          loops: Animation.Infinite
          // ~20 px/s, slow enough to read a long title without rushing.
          duration: Math.max(8000, (labelText.implicitWidth + scrollClip.marqueeGap) * 50)
          // Start visible instead of off the right edge, so the song name is
          // readable the moment the popup closes (or the track changes).
          from: 0
          to: -(labelText.implicitWidth + scrollClip.marqueeGap)
          easing.type: Easing.Linear

          // When scrolling stops (popup opens, or the title gets short enough
          // to fit), snap back to the start instead of staying mid-scroll.
          onRunningChanged: if (!running) marqueeTrack.x = 0
        }
      }

      // The line being sung. One that does not fit glides to its end once, in
      // the time it is sung. Between lines the title shows.
      Text {
        id: lyricText
        visible: root.lyricsInBar && text !== ""
        textFormat: Text.PlainText
        text: root.lyricsInBar && root.np ? root.np.currentLine : ""
        color: root.bar.barForeground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        anchors.verticalCenter: parent.verticalCenter
        width: Style.reduceMotion ? scrollClip.width : implicitWidth
        elide: Style.reduceMotion ? Text.ElideRight : Text.ElideNone

        readonly property real overflow: Math.max(0, implicitWidth - scrollClip.width)

        onTextChanged: function() {
          lyricEnter.stop()
          x = 0
          if (lyricText.text !== "" && !Style.reduceMotion) lyricEnter.start()
          else opacity = 1
        }

        SequentialAnimation {
          id: lyricEnter
          NumberAnimation { target: lyricText; property: "opacity"; from: 0; to: 1; duration: Style.duration(160); easing.type: Easing.OutCubic }
          PauseAnimation { duration: 400 }
          NumberAnimation {
            target: lyricText
            property: "x"
            to: -lyricText.overflow
            duration: Math.max(500, Math.min(6000, (root.np ? root.np.currentLineSeconds : 3) * 1000 - 1200))
          }
        }
      }
    }
  }

  // A hairline progress bar makes the widget readable at a glance without
  // taking any vertical room away from the label. While the popup is open it
  // shifts to the accent color instead of the bar's open-panel underline,
  // which would otherwise collide with it.
  Rectangle {
    id: barProgressTrack
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Math.max(0, Math.round(Style.space(1)))
    anchors.horizontalCenter: parent.horizontalCenter
    width: row.width
    height: Math.max(1, Math.round(Style.space(1)))
    radius: height / 2
    color: root.popupOpen ? root.accent : root.bar.barForeground
    opacity: root.popupOpen ? 0.34 : 0.16
    visible: root.hasMedia && (root.trackLength > 0 || root.popupOpen) && !root.bar.vertical
    Behavior on color { ColorAnimation { duration: Style.duration(160) } }
    Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
  }

  Rectangle {
    anchors.left: barProgressTrack.left
    anchors.bottom: barProgressTrack.bottom
    width: barProgressTrack.width * (root.trackLength > 0 ? root.trackProgress : (root.popupOpen ? 1 : 0))
    height: barProgressTrack.height
    radius: height / 2
    color: root.popupOpen ? root.accent : root.bar.barForeground
    opacity: root.popupOpen ? 1.0 : 0.72
    visible: barProgressTrack.visible
    Behavior on color { ColorAnimation { duration: Style.duration(160) } }
    Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root.activePlayer ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: function(mouse) {
      if (!root.activePlayer) return
      if (mouse.button === Qt.MiddleButton) {
        if (root.mediaService) root.mediaService.runAction("next", false)
      } else if (mouse.button === Qt.RightButton) {
        if (root.mediaService) root.mediaService.runAction("playPause", false)
      } else {
        root.popupOpen = !root.popupOpen
      }
    }
    onWheel: function(wheel) {
      if (!root.activePlayer) return
      if (wheel.angleDelta.y > 0 && root.mediaService) root.mediaService.runAction("previous", false)
      else if (wheel.angleDelta.y < 0 && root.mediaService) root.mediaService.runAction("next", false)
    }
    onEntered: if (root.bar) root.bar.showTooltip(root, root.hasMedia
      ? (root.title + (root.artist ? " — " + root.artist : "")
         + (root.trackLength > 0 ? "  ·  " + root.formatTime(root.trackPosition) + " / " + root.formatTime(root.trackLength) : ""))
      : "")
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  // Re-runs the "jump to the current line" until the reopened popup has laid
  // out its lyric rows. Bounded so a malformed entry cannot retry forever.
  Timer {
    id: lyricsPlaceRetry
    interval: 16
    repeat: true
    property double deadline: 0
    function arm() {
      deadline = Date.now() + 1500
      if (!running) start()
    }
    onTriggered: {
      if (!root.popupOpen || root.lyricsScrolled || Date.now() > deadline) {
        stop()
        return
      }
      root.positionLyrics()
    }
  }

  MediaPopup {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    artUrl: root.artUrl
    scrim: root.scrim
    contentWidth: popup.fittedContentWidth(Style.space(root.expanded ? 600 : 460))
    contentHeight: popup.fittedContentHeight(wideRoot.implicitHeight, Style.space(520))

    Column {
      id: wideRoot
      width: parent.width
      height: implicitHeight
      spacing: Style.space(8)

      Row {
        id: mainRow
        width: parent.width
        height: mainRow.wideTopHeight + Style.space(8) + mainRow.wideBottomHeight
        spacing: Style.space(10)

        readonly property real wideTopHeight: root.expanded ? Style.space(260) : Style.space(140)
        readonly property real wideBottomHeight: root.expanded ? Style.space(58) : Style.space(40)
        readonly property real artSize: Math.min(wideTopHeight,
          Math.max(Style.space(96), width * (root.expanded ? 0.42 : 0.4)))

        Column {
          id: leftStack
          width: parent.width - volumeColumn.width - Style.space(10)
          spacing: Style.space(8)

          Row {
            id: wideTopRow
            width: parent.width
            height: mainRow.wideTopHeight
            spacing: Style.space(12)

            RecordDeck {
              id: wideArt
              width: implicitWidth
              height: mainRow.artSize
              source: root.artUrl
              decodeSize: root.artDecodeSize
              playing: root.isPlaying
              active: popup.visible
              progress: root.seeking && root.trackLength > 0 ? root.seekValue / root.trackLength : root.trackProgress
              seekable: !!root.activePlayer && root.activePlayer.canSeek && root.trackLength > 0
              ink: root.ink
              accent: root.accent
              fontFamily: root.bar.fontFamily
              onToggled: root.playPause()
              onSeeking: function(p) {
                root.seeking = true
                root.seekValue = p * root.trackLength
              }
              onSeeked: function(p) {
                if (root.np) root.np.seekTo(p * root.trackLength)
                root.seeking = false
              }
            }

            Column {
              id: lyricColumn
              width: parent.width - wideArt.width - parent.spacing
              height: parent.height
              spacing: Style.space(4)

              Column {
                id: wideSongInfo
                width: parent.width
                spacing: Style.space(2)

                Row {
                  id: wideTitleRow
                  width: parent.width
                  spacing: Style.space(6)

                  Text {
                    id: wideTitleText
                    width: Math.max(0, parent.width
                      - (wideSourceBadge.visible ? wideSourceBadge.width + parent.spacing : 0)
                      - wideCloseButton.width - parent.spacing)
                    textFormat: Text.PlainText
                    text: root.title || "Nothing playing"
                    color: root.bar.foreground
                    font.family: root.bar.fontFamily
                    font.pixelSize: root.expanded ? Style.font.heading : Style.font.title
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  IconButton {
                    id: wideSourceBadge
                    visible: root.hasMultipleSources
                    width: Style.space(root.expanded ? 44 : 34)
                    height: Style.space(18)
                    y: (wideTitleRow.height - height) / 2
                    label: (root.activeSourceIndex >= 0 ? root.activeSourceIndex + 1 : "?")
                      + "/" + root.sourcePlayers.length
                    iconSize: Style.font.caption
                    fontFamily: root.bar.fontFamily
                    ink: root.ink
                    accent: root.accent
                    tooltipText: "Switch source"
                    onClicked: root.cycleSource()
                  }

                  IconButton {
                    id: wideCloseButton
                    width: Style.space(root.expanded ? 22 : 18)
                    height: width
                    y: (wideTitleRow.height - height) / 2
                    quiet: true
                    icon: "󰅖"
                    iconSize: root.expanded ? Style.font.icon : Style.font.bodySmall
                    fontFamily: root.bar.fontFamily
                    ink: root.ink
                    accent: root.accent
                    tooltipText: "Close player"
                    onClicked: root.close()
                  }
                }

                Row {
                  id: wideMetaRow
                  width: parent.width
                  spacing: Style.space(6)

                  Text {
                    width: Math.max(0, parent.width - wideLyricsTiming.width - parent.spacing)
                    textFormat: Text.PlainText
                    text: {
                      if (root.artist === "") return root.album
                      if (root.album === "") return root.artist
                      return root.artist + "  ·  " + root.album
                    }
                    color: root.softInk
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    elide: Text.ElideRight
                  }

                  Row {
                    id: wideLyricsTiming
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(2)

                    IconButton {
                      visible: root.lyricsSynced
                      width: Style.space(16)
                      height: width
                      quiet: true
                      icon: "󰍴"
                      iconSize: Style.font.caption
                      fontFamily: root.bar.fontFamily
                      ink: root.ink
                      accent: root.accent
                      tooltipText: "Lyrics earlier"
                      onClicked: if (root.np) root.np.nudgeLyrics(-1)
                    }

                    Text {
                      textFormat: Text.PlainText
                      anchors.verticalCenter: parent.verticalCenter
                      text: {
                        if (root.lyricsLoading) return "searching…"
                        if (root.lyricsInstrumental) return "instrumental"
                        if (root.lyricsError !== "") return "not found"
                        if (root.lyricsSynced) return root.lyricsOffset === 0 ? "synced"
                          : (root.lyricsOffset > 0 ? "+" : "−") + Math.abs(root.lyricsOffset).toFixed(2) + "s"
                        if (root.lyricsPlain !== "") return root.lyricsSource === "Genius" ? "Genius" : "plain"
                        return ""
                      }
                      color: root.lyricsSynced && root.lyricsOffset !== 0 ? root.accent : root.softInk
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.caption

                      MouseArea {
                        id: timingMouse
                        anchors.fill: parent
                        enabled: root.lyricsSynced && root.lyricsOffset !== 0
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.np) root.np.setLyricsOffset(0)
                      }
                      PanelToolTip {
                        visible: timingMouse.containsMouse
                        text: "Reset lyrics timing"
                      }
                    }

                    IconButton {
                      visible: root.lyricsSynced
                      width: Style.space(16)
                      height: width
                      quiet: true
                      icon: "󰐕"
                      iconSize: Style.font.caption
                      fontFamily: root.bar.fontFamily
                      ink: root.ink
                      accent: root.accent
                      tooltipText: "Lyrics later"
                      onClicked: if (root.np) root.np.nudgeLyrics(1)
                    }
                  }
                }
              }

              Item {
                id: wideLyricsArea
                width: parent.width
                height: Math.max(0, lyricColumn.height - wideSongInfo.height - lyricColumn.spacing)

                Item {
                  id: wideLyricsBox
                  width: parent.width
                  height: parent.height
                  anchors.verticalCenter: parent.verticalCenter

                  Text {
                    anchors.centerIn: parent
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: root.lyricsLoading || root.lyricsInstrumental || (root.lyricsError !== "")
                      || (!root.lyricsSynced && root.lyricsPlain === "" && !root.lyricsLoading)
                    text: {
                      if (root.lyricsLoading) return "Searching lyrics…"
                      if (root.lyricsInstrumental) return "♪  Instrumental  ♪"
                      if (root.lyricsError !== "") return root.lyricsError
                      if (root.title === "") return "Nothing playing"
                      return "No lyrics found"
                    }
                    color: root.softInk
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }

                  // Lines fade out at the edges instead of being cut in half.
                  Item {
                    id: lyricsFade
                    anchors.fill: parent
                    visible: false
                    layer.enabled: lyricsFlick.visible
                    Rectangle {
                      anchors.fill: parent
                      gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 0.16; color: "white" }
                        GradientStop { position: 0.84; color: "white" }
                        GradientStop { position: 1; color: "transparent" }
                      }
                    }
                  }

                  Flickable {
                    id: lyricsFlick
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                      maskEnabled: true
                      maskSource: lyricsFade
                      maskThresholdMin: 0.5
                      maskSpreadAtMin: 1
                    }
                    width: parent.width
                    height: parent.height
                    visible: root.lyricsSynced && root.lyricsLines.length > 0
                    clip: true
                    contentWidth: width
                    contentHeight: lyricsColumn.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    onDraggingChanged: {
                      if (!dragging) return
                      lyricsScrollAnim.stop()
                      // Scrolling by hand wins over the opening jump.
                      root.lyricsScrolled = true
                    }
                    // The panel can finish laying out after the first jump
                    // attempt; retry as soon as real sizes are available.
                    onHeightChanged: if (!root.lyricsScrolled) root.positionLyrics()
                    onContentHeightChanged: if (!root.lyricsScrolled) root.positionLyrics()

                    Column {
                      id: lyricsColumn
                      width: lyricsFlick.width
                      // Room for the first and last lines to reach the middle,
                      // clear of the faded edges.
                      topPadding: Math.max(0, lyricsFlick.height / 2 - Style.space(12))
                      bottomPadding: topPadding
                      spacing: Style.space(3)

                      Repeater {
                        id: lyricsRepeater
                        model: root.lyricsLines

                        delegate: Text {
                          required property var modelData
                          required property int index

                          width: lyricsColumn.width
                          textFormat: Text.PlainText
                          text: modelData.text !== "" ? modelData.text : "♪"
                          wrapMode: Text.Wrap
                          horizontalAlignment: Text.AlignHCenter

                          readonly property int distance: root.currentLyricIndex < 0
                            ? 99 : Math.abs(index - root.currentLyricIndex)

                          color: index === root.currentLyricIndex ? root.lyricAccent : root.lyricInk
                          opacity: root.currentLyricIndex < 0
                            ? 0.8
                            : (distance === 0 ? 1.0 : (lyricMouse.containsMouse ? 1.0 : (distance === 1 ? 0.55 : (distance === 2 ? 0.42 : 0.32))))

                          font.family: root.bar.fontFamily
                          font.pixelSize: index === root.currentLyricIndex
                            ? (root.expanded ? Style.font.heading : Style.font.title)
                            : (root.expanded ? Style.font.body : Style.font.bodySmall)
                          font.bold: index === root.currentLyricIndex

                          MouseArea {
                            id: lyricMouse
                            anchors.fill: parent
                            enabled: !!root.activePlayer && root.activePlayer.canSeek
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.np) root.np.seekToLyric(parent.index)
                          }

                          Behavior on opacity { NumberAnimation { duration: Style.duration(lyricMouse.containsMouse ? 120 : 380); easing.type: Easing.OutCubic } }
                        }
                      }
                    }
                  }

                  NumberAnimation {
                    id: lyricsScrollAnim
                    target: lyricsFlick
                    property: "contentY"
                    duration: Style.duration(520)
                    easing.type: Easing.InOutCubic
                  }

                  Flickable {
                    width: parent.width
                    height: parent.height
                    visible: !root.lyricsSynced && root.lyricsPlain !== ""
                    clip: true
                    contentWidth: width
                    contentHeight: plainLyrics.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    Text {
                      id: plainLyrics
                      width: parent.width
                      textFormat: Text.PlainText
                      text: root.lyricsPlain
                      wrapMode: Text.Wrap
                      color: root.lyricInk
                      opacity: 0.95
                      font.family: root.bar.fontFamily
                      font.pixelSize: root.expanded ? Style.font.body : Style.font.bodySmall
                      lineHeight: 1.25
                      horizontalAlignment: Text.AlignHCenter
                    }
                  }
                }
              }
            }
          }

          Item {
            id: wideBottom
            width: parent.width
            height: mainRow.wideBottomHeight

            // Transport sits centered under the album art.
            Item {
              id: wideTransportSlot
              width: Math.max(wideArt.width, wideTransport.implicitWidth)
              height: parent.height
              anchors.left: parent.left

              Row {
                id: wideTransport
                anchors.centerIn: parent
                spacing: root.expanded ? Style.space(8) : Style.space(3)

                readonly property real sideSize: root.expanded ? Style.space(30) : Style.space(22)
                readonly property real skipSize: root.expanded ? Style.space(36) : Style.space(26)
                readonly property real playSize: root.expanded ? Style.space(44) : Style.space(32)
                readonly property real sideIconSize: root.expanded ? Style.font.iconLarge : Style.font.iconSmall
                readonly property real skipIconSize: root.expanded ? Style.font.display : Style.font.iconLarge
                readonly property real playIconSize: root.expanded ? Style.font.displayLarge : Style.font.iconLarge

                IconButton {
                  width: wideTransport.sideSize
                  height: width
                  y: (wideTransport.height - height) / 2
                  quiet: true
                  on: root.shuffleOn
                  enabled: root.shuffleSupported
                  icon: "󰒝"
                  iconSize: wideTransport.sideIconSize
                  fontFamily: root.bar.fontFamily
                  ink: root.ink
                  accent: root.accent
                  tooltipText: root.shuffleOn ? "Shuffle on" : "Shuffle off"
                  onClicked: root.toggleShuffle()
                }

                IconButton {
                  width: wideTransport.skipSize
                  height: width
                  y: (wideTransport.height - height) / 2
                  enabled: !!root.activePlayer && root.activePlayer.canGoPrevious
                  icon: "󰒮"
                  iconSize: wideTransport.skipIconSize
                  fontFamily: root.bar.fontFamily
                  ink: root.ink
                  accent: root.accent
                  tooltipText: "Previous"
                  onClicked: if (root.mediaService) root.mediaService.runAction("previous", false, root.mediaService.playerKey(root.activePlayer))
                }

                IconButton {
                  width: wideTransport.playSize
                  height: width
                  y: (wideTransport.height - height) / 2
                  on: true
                  enabled: !!root.activePlayer && (root.activePlayer.canTogglePlaying || root.activePlayer.canPlay || root.activePlayer.canPause)
                  icon: root.playIcon
                  iconSize: wideTransport.playIconSize
                  fontFamily: root.bar.fontFamily
                  ink: root.ink
                  accent: root.accent
                  tooltipText: root.isPlaying ? "Pause" : "Play"
                  onClicked: root.playPause()
                }

                IconButton {
                  width: wideTransport.skipSize
                  height: width
                  y: (wideTransport.height - height) / 2
                  enabled: !!root.activePlayer && root.activePlayer.canGoNext
                  icon: "󰒭"
                  iconSize: wideTransport.skipIconSize
                  fontFamily: root.bar.fontFamily
                  ink: root.ink
                  accent: root.accent
                  tooltipText: "Next"
                  onClicked: if (root.mediaService) root.mediaService.runAction("next", false, root.mediaService.playerKey(root.activePlayer))
                }

                IconButton {
                  width: wideTransport.sideSize
                  height: width
                  y: (wideTransport.height - height) / 2
                  quiet: true
                  on: root.loopLabel !== "off"
                  enabled: root.loopSupported
                  icon: root.loopLabel === "one" ? "󰑘" : "󰑖"
                  iconSize: wideTransport.sideIconSize
                  fontFamily: root.bar.fontFamily
                  ink: root.ink
                  accent: root.accent
                  tooltipText: root.loopLabel === "one" ? "Repeat one" : (root.loopLabel === "all" ? "Repeat all" : "Repeat off")
                  onClicked: root.cycleLoop()
                }
              }
            }

            // Expand/collapse stays pinned to the bottom-right corner so it
            // does not take space away from the lyrics. Close lives in the
            // title row at the top-right of the popup.
            Row {
              id: wideBottomActions
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              readonly property real controlSize: root.expanded ? Style.space(24) : Style.space(20)

              IconButton {
                visible: !root.bar.vertical
                width: wideBottomActions.controlSize
                height: width
                quiet: true
                on: root.barLyrics
                icon: "󰨗"
                iconSize: root.expanded ? Style.font.icon : Style.font.bodySmall
                fontFamily: root.bar.fontFamily
                ink: root.ink
                accent: root.accent
                tooltipText: root.barLyrics ? "Show the title in the bar" : "Show lyrics in the bar"
                onClicked: root.toggleBarLyrics()
              }

              IconButton {
                width: wideBottomActions.controlSize
                height: width
                quiet: true
                icon: root.expanded ? "󰅃" : "󰅀"
                iconSize: root.expanded ? Style.font.icon : Style.font.bodySmall
                fontFamily: root.bar.fontFamily
                ink: root.ink
                accent: root.accent
                tooltipText: root.expanded ? "Collapse player" : "Expand player"
                onClicked: root.toggleExpanded()
              }
            }

            // Song progress sits centered under the lyrics column.
            Item {
              id: wideSeekSlot
              anchors.left: wideTransportSlot.right
              anchors.leftMargin: wideTopRow.spacing
              anchors.right: wideBottomActions.left
              anchors.rightMargin: Style.space(6)
              anchors.top: parent.top
              anchors.bottom: parent.bottom

              Text {
                id: wideElapsed
                textFormat: Text.PlainText
                text: root.formatTime(root.seeking ? root.seekValue : root.trackPosition)
                color: root.softInk
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: wideTotal
                textFormat: Text.PlainText
                text: root.formatTime(root.trackLength)
                color: root.softInk
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
              }

              LineSlider {
                ink: root.ink
                accent: root.accent
                anchors.left: wideElapsed.right
                anchors.leftMargin: Style.space(8)
                anchors.right: wideTotal.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter

                minimum: 0
                maximum: Math.max(1, root.trackLength)
                step: 5
                value: root.seeking ? root.seekValue : root.trackPosition
                enabled: !!root.activePlayer && root.activePlayer.canSeek && root.trackLength > 0

                onMoved: function(v) {
                  root.seeking = true
                  root.seekValue = v
                }
                onReleased: function(v) {
                  if (root.np) root.np.seekTo(v)
                  root.seeking = false
                }
              }
            }
          }
        }

        Column {
          id: volumeColumn
          width: root.expanded ? Style.space(40) : Style.space(34)
          height: parent.height
          spacing: Style.space(4)

          LineSlider {
            anchors.horizontalCenter: parent.horizontalCenter
            height: parent.height - wideVolumePct.height - wideMute.height - parent.spacing * 2
            vertical: true
            enabled: root.canControlVolume
            minimum: 0
            maximum: root.hasStreamVolume ? 1.5 : 1
            mark: root.hasStreamVolume ? 1 : NaN
            step: 0.05
            value: root.volumeValue
            muted: root.volumeMuted
            ink: root.ink
            accent: root.accent
            onMoved: function(v) { root.setVolume(v) }
          }

          IconButton {
            id: wideMute
            anchors.horizontalCenter: parent.horizontalCenter
            width: Style.space(root.expanded ? 26 : 22)
            height: width
            enabled: root.canControlVolume
            icon: root.volumeMuted ? "󰝟" : "󰕾"
            iconSize: root.expanded ? Style.font.icon : Style.font.iconSmall
            fontFamily: root.bar.fontFamily
            ink: root.ink
            accent: root.accent
            tooltipText: root.volumeMuted ? "Unmute" : "Mute"
            onClicked: root.toggleMute()
          }

          Text {
            id: wideVolumePct
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: root.canControlVolume ? Math.round(root.volumeValue * 100) + "%" : "—"
            color: root.softInk
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            opacity: root.canControlVolume ? 1.0 : 0.5
          }
        }
      }

      PanelSeparator {
        width: parent.width
        visible: root.expanded && root.sourcePlayers.length > 1
        foreground: root.bar.foreground
      }

      Column {
        id: wideSourceList
        visible: root.expanded && root.sourcePlayers.length > 1
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: root.sourcePlayers

          BorderSurface {
            id: wideSourceRow
            required property var modelData

            readonly property var player: modelData
            readonly property bool selected: root.activePlayer && player
              && root.mediaService.playerKey(root.activePlayer) === root.mediaService.playerKey(player)
            readonly property string sourceTitle: player ? (player.trackTitle || player.identity || player.desktopEntry || "Media source") : "Media source"
            readonly property string sourceDetail: player && player.trackArtist ? player.trackArtist : (player && player.identity ? player.identity : "")

            width: wideSourceList.width
            height: wideSourceInner.implicitHeight + Style.space(10)
            radius: Style.spacing.labelGap
            color: selected ? Style.selectedFillFor(root.bar.foreground, root.accent) : "transparent"
            borderSpec: selected ? Border.controlSpec("normal", root.bar.foreground, root.accent) : Border.none()

            Row {
              id: wideSourceInner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: wideSourceRow.borderLeft + Style.space(8)
              anchors.rightMargin: wideSourceRow.borderRight + Style.space(8)
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: wideSourceRow.player && wideSourceRow.player.isPlaying ? "󰏤" : "󰐊"
                color: root.bar.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
                width: Style.space(18)
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter
              }

              Column {
                width: parent.width - Style.space(26)
                spacing: Style.space(1)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                  textFormat: Text.PlainText
                  text: wideSourceRow.sourceTitle
                  color: root.bar.foreground
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: wideSourceRow.selected
                  elide: Text.ElideRight
                  width: parent.width
                }

                Text {
                  textFormat: Text.PlainText
                  text: wideSourceRow.sourceDetail
                  color: root.softInk
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  width: parent.width
                  visible: text !== ""
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: if (root.mediaService) root.mediaService.selectPlayer(root.mediaService.playerKey(wideSourceRow.player))
            }
          }
        }
      }
    }
  }
}
