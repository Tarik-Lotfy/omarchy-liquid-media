import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

// Song position, lyrics and saved preferences, held once by the service. Every
// monitor has its own bar widget; sharing this keeps them in step and means
// one lyrics lookup and one position poll per song, not one per screen.
Item {
  id: root

  property var service: null
  readonly property var player: service ? service.activePlayer : null
  readonly property string title: player ? (player.trackTitle || "") : ""
  readonly property string artist: player ? (player.trackArtist || "") : ""
  readonly property string album: player && player.trackAlbum ? player.trackAlbum : ""
  readonly property real trackLength: player && player.length > 0 ? player.length : 0

  // ------------------------------------------------------------- viewers
  //
  // Each widget reports whether its popup is open and whether its bar can be
  // seen. Nothing is polled or looked up while nobody is watching.
  property var viewers: ({})
  property int lastViewer: 0
  readonly property bool popupWatched: anyViewer("popup")
  readonly property bool barWatched: anyViewer("bar")
  readonly property bool tracking: !!player && !!player.isPlaying && (popupWatched || barWatched)
  readonly property bool wantsLyrics: popupWatched || (barLyrics && barWatched)

  function anyViewer(field) {
    for (var id in viewers) if (viewers[id][field]) return true
    return false
  }
  function newViewer() {
    lastViewer += 1
    return String(lastViewer)
  }
  function setViewer(id, popup, bar) {
    var next = ({})
    for (var key in viewers) next[key] = viewers[key]
    if (popup || bar) next[id] = { popup: popup, bar: bar }
    else delete next[id]
    viewers = next
  }

  onTrackingChanged: {
    if (tracking) resyncPosition()
    else lyricTimer.stop()
  }
  onPopupWatchedChanged: if (popupWatched) resyncPosition()
  onWantsLyricsChanged: {
    if (wantsLyrics) requestLyrics()
    refreshLyricIndex()
  }
  onPlayerChanged: resyncPosition()
  onTitleChanged: scheduleLyricsRefresh()
  onArtistChanged: scheduleLyricsRefresh()
  onAlbumChanged: scheduleLyricsRefresh()
  // The length often arrives after the title, and picks between versions.
  onTrackLengthChanged: scheduleLyricsRefresh()

  // --------------------------------------------------------- preferences
  //
  // On disk, because omarchy-restart-shell replaces the whole process. One
  // file per plugin id, so a personal clone keeps its own.
  readonly property string pluginId: "io.github.tarik-lotfy.liquid-media"
  readonly property string prefsFile: {
    var configHome = String(Quickshell.env("XDG_CONFIG_HOME") || "")
    if (configHome === "") configHome = String(Quickshell.env("HOME") || "") + "/.config"
    return configHome + "/omarchy/" + root.pluginId + ".conf"
  }
  Settings {
    id: prefs
    location: "file://" + root.prefsFile
    property bool expanded: false
    property bool barLyrics: false
    property string lyricOffsets: "{}"
    // Flush immediately so an abrupt shell restart cannot lose the choice.
    onExpandedChanged: prefs.sync()
    onBarLyricsChanged: prefs.sync()
    onLyricOffsetsChanged: prefs.sync()
  }
  readonly property bool expanded: prefs.expanded
  readonly property bool barLyrics: prefs.barLyrics
  function setExpanded(value) { prefs.expanded = !!value }
  function setBarLyrics(value) { prefs.barLyrics = !!value }

  // Seconds the lyrics are shifted for this song: positive shows them later.
  // Songs are stored as hashes, so the file does not list what was played.
  readonly property real offsetStep: 0.25
  readonly property real offsetLimit: 10
  readonly property int offsetSongLimit: 200
  readonly property string offsetKey: title === "" ? "" : String(Qt.md5(title + "\u001f" + artist))
  readonly property var offsets: parseOffsets(prefs.lyricOffsets)
  readonly property real lyricsOffset: {
    var value = offsetKey !== "" ? Number(offsets[offsetKey]) : 0
    return isFinite(value) ? Math.max(-offsetLimit, Math.min(offsetLimit, value)) : 0
  }
  onLyricsOffsetChanged: refreshLyricIndex()

  function parseOffsets(raw) {
    try {
      var parsed = JSON.parse(raw || "{}")
      return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({})
    } catch (e) {
      return ({})
    }
  }

  function setLyricsOffset(value) {
    if (offsetKey === "") return
    var next = Math.max(-offsetLimit, Math.min(offsetLimit, Math.round(Number(value) / offsetStep) * offsetStep))
    if (!isFinite(next)) return
    var kept = ({})
    var keys = Object.keys(offsets).filter(function(key) { return key !== offsetKey })
    keys.slice(-(offsetSongLimit - 1)).forEach(function(key) { kept[key] = offsets[key] })
    if (next !== 0) kept[offsetKey] = next
    prefs.lyricOffsets = JSON.stringify(kept)
  }
  function nudgeLyrics(steps) { setLyricsOffset(lyricsOffset + steps * offsetStep) }

  // ------------------------------------------------------------ position
  //
  // MPRIS players such as Spotify never emit Position updates while playing,
  // so player.position goes stale. Keep a local clock anchored to the
  // player's real position and resync it from D-Bus.
  property real trackPosition: 0
  property real anchorPosition: 0
  property double anchorMs: 0

  function trackKey() {
    return [title, artist, album, Math.round(trackLength)].join("\u001f")
  }

  function livePosition() {
    if (!player) return 0
    var value = anchorPosition
    if (player.isPlaying && anchorMs > 0) value += (Date.now() - anchorMs) / 1000
    if (trackLength > 0 && value > trackLength) value = trackLength
    return isFinite(value) && value > 0 ? value : 0
  }

  function updatePosition() {
    trackPosition = livePosition()
  }

  function anchorPositionNow(value) {
    var seconds = Number(value)
    if (!isFinite(seconds) || seconds < 0) seconds = 0
    anchorPosition = seconds
    anchorMs = Date.now()
    updatePosition()
    refreshLyricIndex()
  }

  function resyncPosition() {
    if (!player) {
      anchorPositionNow(0)
      return
    }
    // Prefer the player's real Position over MPRIS PropertiesChanged: some
    // players (Spotify) report Position once and then never update it, so the
    // cached value can be minutes behind. Fall back to it only when polling
    // is not available.
    if (player.positionSupported && player.dbusName) {
      pollPosition()
      return
    }
    anchorPositionNow(player.position)
  }

  function pollPosition() {
    if (!player || !player.positionSupported || positionProc.running) return
    positionProc.command = ["busctl", "--user", "get-property",
      String(player.dbusName), "/org/mpris/MediaPlayer2",
      "org.mpris.MediaPlayer2.Player", "Position"]
    positionProc.running = true
  }
  function seekTo(seconds) {
    if (!player || !player.canSeek) return false
    var target = Math.max(0, Number(seconds) || 0)
    if (trackLength > 0) target = Math.min(target, trackLength)
    player.position = target
    anchorPositionNow(target)
    return true
  }

  function seekToLyric(index) {
    var line = lyricsSynced ? lyricsLines[index] : null
    return line ? seekTo(line.t + lyricsOffset) : false
  }

  // --------------------------------------------------------------- cover
  //
  // Qt's Image reads a whole reply into memory before decoding it, however
  // large. So remote covers never reach an Image by their own address: curl
  // fetches them with a hard byte limit, and only the finished file is shown.
  // The files are a few fixed slots in the session's private runtime
  // directory, so they cannot pile up and are gone after logout.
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

  readonly property int coverBytesLimit: 4194304
  readonly property int coverSlotLimit: 8
  readonly property string coverDir: {
    var runtime = String(Quickshell.env("XDG_RUNTIME_DIR") || "")
    return runtime.charAt(0) === "/" ? runtime + "/omarchy-liquid-media" : ""
  }
  readonly property string coverSource: trustedArtUrl(player && player.trackArtUrl ? player.trackArtUrl : "")
  readonly property bool coverWatched: popupWatched || barWatched
  // What the widgets show: always a local file, or "" for none.
  property string coverUrl: ""
  property string coverFetching: ""
  property string coverFailed: ""
  property int coverSlot: 0
  // Finished downloads, oldest first: { source, url, slot }.
  property var covers: []

  onCoverSourceChanged: {
    coverFailed = ""
    showCover()
  }
  onCoverWatchedChanged: if (coverWatched) showCover()

  function showCover() {
    if (coverSource.indexOf("https://") !== 0) {
      coverStale.stop()
      coverUrl = coverSource
      return
    }
    for (var i = 0; i < covers.length; i++) {
      if (covers[i].source !== coverSource) continue
      coverStale.stop()
      coverUrl = covers[i].url
      return
    }
    // Keep the last cover up briefly, so a quick download does not flash.
    if (coverUrl !== "" && !coverStale.running) coverStale.start()
    if (!coverWatched || coverDir === "" || coverFailed === coverSource) return
    if (coverProc.running) {
      // An older song's cover: drop it. onExited starts this one.
      if (coverFetching !== coverSource) {
        coverProc.dropped = true
        coverProc.running = false
      }
      return
    }

    coverFetching = coverSource
    coverProc.dropped = false
    coverProc.slot = coverSlot
    coverSlot = (coverSlot + 1) % coverSlotLimit
    // The slot is about to be overwritten, so forget what it held.
    covers = covers.filter(function(entry) { return entry.slot !== coverProc.slot })
    coverProc.command = ["curl", "-fsS", "--proto", "=https", "--globoff", "--max-time", "10",
      "--max-filesize", String(coverBytesLimit), "--create-dirs", "--remove-on-error",
      "-H", "User-Agent: OmarchyMediaWidget/1.0",
      "--output", coverDir + "/cover-" + coverProc.slot, "--url", coverFetching]
    coverProc.running = true
  }

  Process {
    id: coverProc
    property int slot: 0
    property bool dropped: false
    onExited: function(exitCode) {
      var source = root.coverFetching
      root.coverFetching = ""
      if (exitCode === 0 && !dropped) {
        // The fragment tells Qt's pixmap cache that a reused slot is a new image.
        root.covers = root.covers.concat([{ source: source, slot: slot,
          url: "file://" + root.coverDir + "/cover-" + slot + "#" + Qt.md5(source) }])
      } else if (!dropped && source === root.coverSource) {
        root.coverFailed = source
        root.coverUrl = ""
      }
      Qt.callLater(root.showCover)
    }
  }

  Timer {
    id: coverStale
    interval: 1200
    onTriggered: root.coverUrl = ""
  }

  // -------------------------------------------------------------- lyrics
  // Lyrics are fetched from LRCLIB (free, no API key) when the popup opens.
  // When LRCLIB has nothing, fall back to Genius (plain lyrics only).
  property var lyricsLines: []
  property string lyricsPlain: ""
  property bool lyricsSynced: false
  property bool lyricsLoading: false
  property bool lyricsInstrumental: false
  property string lyricsError: ""
  property string lyricsKey: ""
  property string lyricsSource: ""
  property string pendingLyricsKey: ""
  property string queuedLyricsKey: ""
  property string geniusKey: ""
  property var lyricsCache: ({})
  // Lyrics responses are untrusted. Bound what we keep so a hostile or broken
  // response cannot grow shell memory: a fixed number of cached tracks, a
  // fixed number of lyric rows, and a fixed plain-text length.
  readonly property int lyricsCacheLimit: 32
  readonly property int lyricsLineLimit: 300
  readonly property int lyricsPlainLimit: 20000
  readonly property int lyricsBytesLimit: 1048576
  readonly property int geniusSearchBytesLimit: 262144
  readonly property int geniusPageBytesLimit: 3145728
  property var lyricsCacheOrder: []
  property int currentLyricIndex: -1

  // The line being sung, "" between lines, and how long it lasts.
  readonly property string currentLine: lyricsSynced && currentLyricIndex >= 0 && lyricsLines[currentLyricIndex]
    ? lyricsLines[currentLyricIndex].text : ""
  readonly property real currentLineSeconds: {
    if (!lyricsSynced || currentLyricIndex < 0) return 0
    var line = lyricsLines[currentLyricIndex], next = lyricsLines[currentLyricIndex + 1]
    return line && next ? Math.max(0, next.t - line.t) : 5
  }

  function lyricsUrl() {
    // Album names on streaming services often differ from LRCLIB's releases,
    // so search by track + artist only and disambiguate by duration below.
    var url = "https://lrclib.net/api/search?track_name=" + encodeURIComponent(title)
    if (artist !== "") url += "&artist_name=" + encodeURIComponent(artist)
    return url
  }

  function scheduleLyricsRefresh() {
    // Never leave the previous song's words up while the next lookup waits.
    if (lyricsKey !== "" && lyricsKey !== trackKey()) dropLyrics()
    if (wantsLyrics) lyricsDebounce.restart()
  }

  function requestLyrics() {
    if (!wantsLyrics || title === "") return

    var key = trackKey()

    // One lookup at a time. If the track changes mid-flight, remember the
    // newest key and pick it up when the current curl exits.
    if (lyricsProc.running) {
      queuedLyricsKey = key
      return
    }

    if (key === lyricsKey && (lyricsLoading || lyricsLines.length > 0 || lyricsPlain !== "" || lyricsInstrumental))
      return

    queuedLyricsKey = ""
    dropLyrics()
    lyricsKey = key
    var cached = lyricsCache[key]
    if (cached) {
      applyCache(cached)
      return
    }

    lyricsLoading = true
    pendingLyricsKey = key

    lyricsProc.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "8",
      "--max-filesize", String(lyricsBytesLimit),
      "-H", "User-Agent: OmarchyMediaWidget/1.0", lyricsUrl()]
    lyricsStart.restart()
  }

  function dropLyrics() {
    lyricsLoading = false
    lyricsKey = ""
    lyricsSynced = false
    lyricsInstrumental = false
    lyricsLines = []
    lyricsPlain = ""
    lyricsError = ""
    lyricsSource = ""
    currentLyricIndex = -1
    lyricTimer.stop()
  }

  // Insertion-ordered cache with a hard cap, so a long listening session
  // cannot keep every track's lyrics in memory forever.
  function cacheLyrics(key, entry) {
    if (!key) return
    if (!lyricsCache[key]) lyricsCacheOrder.push(key)
    lyricsCache[key] = entry
    while (lyricsCacheOrder.length > lyricsCacheLimit) {
      var oldest = lyricsCacheOrder.shift()
      delete lyricsCache[oldest]
    }
  }

  function applyCache(entry) {
    lyricsLoading = false
    lyricsSynced = entry.synced === true
    lyricsInstrumental = entry.instrumental === true
    lyricsLines = (entry.lines || []).slice(0, lyricsLineLimit)
    lyricsPlain = String(entry.plain || "").slice(0, lyricsPlainLimit)
    lyricsError = entry.error || ""
    lyricsSource = entry.source || ""
    refreshLyricIndex()
  }

  function pickLyrics(data) {
    if (!data) return null
    var list = Array.isArray(data) ? data : [data]
    var count = Math.min(list.length, 50)
    var synced = null
    var syncedScore = Infinity
    var plain = null
    var plainScore = Infinity
    var instrumental = null

    for (var i = 0; i < count; i++) {
      var item = list[i]
      if (!item) continue

      if (item.instrumental === true && !instrumental) instrumental = item

      var duration = parseFloat(item.duration)
      var score = (trackLength > 0 && isFinite(duration))
        ? Math.abs(duration - trackLength) : 999

      if (item.syncedLyrics && score < syncedScore) {
        synced = item
        syncedScore = score
      }
      if (item.plainLyrics && score < plainScore) {
        plain = item
        plainScore = score
      }
    }

    return synced || plain || instrumental
  }

  function parseLrc(text) {
    var lines = []
    var rows = String(text || "").slice(0, lyricsBytesLimit).split("\n")
    // Cap both the rows we scan and the lines we keep.
    var rowLimit = Math.min(rows.length, 2000)
    var stamp = /\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]/g

    for (var i = 0; i < rowLimit && lines.length < lyricsLineLimit; i++) {
      var row = rows[i]
      var times = []
      var match
      stamp.lastIndex = 0
      while ((match = stamp.exec(row)) !== null) {
        var minutes = parseInt(match[1], 10)
        var seconds = parseFloat(String(match[2]).replace(":", "."))
        if (isFinite(minutes) && isFinite(seconds)) times.push(minutes * 60 + seconds)
      }
      if (times.length === 0) continue

      var content = row.replace(/\[[^\]]*\]/g, "").trim()
      for (var j = 0; j < times.length && lines.length < lyricsLineLimit; j++) {
        lines.push({ t: times[j], text: content })
      }
    }

    lines.sort(function(a, b) { return a.t - b.t })
    return lines
  }

  function applyLyrics(data) {
    if (!lyricsLoading) return

    var candidate = pickLyrics(data)
    if (!candidate) {
      // LRCLIB has nothing for this track: try Genius before giving up.
      if (pendingLyricsKey === trackKey()) {
        requestGeniusLyrics()
      } else {
        lyricsLoading = false
      }
      return
    }

    lyricsLoading = false

    if (candidate.instrumental === true) {
      cacheLyrics(pendingLyricsKey, { instrumental: true })
      if (pendingLyricsKey === trackKey()) applyCache({ instrumental: true })
      return
    }

    var entry = { synced: false, lines: [], plain: "", error: "", source: "LRCLIB" }
    if (candidate.syncedLyrics) {
      entry.lines = parseLrc(candidate.syncedLyrics)
      entry.synced = entry.lines.length > 0
    }
    if (!entry.synced && candidate.plainLyrics) {
      entry.plain = String(candidate.plainLyrics).trim().slice(0, lyricsPlainLimit)
    }

    if (!entry.synced && entry.plain === "") {
      entry.error = "No lyrics found"
    }

    cacheLyrics(pendingLyricsKey, entry)
    if (pendingLyricsKey === trackKey()) applyCache(entry)
  }

  // Genius has no public lyrics API, so fetch the song page and pull the
  // lyrics out of its data-lyrics-container blocks. Results are plain text,
  // never synced.
  function requestGeniusLyrics() {
    if (!lyricsLoading || title === "") return

    // One lookup at a time. If a Genius fetch is still finishing for the
    // previous track, don't feed its result to this one.
    if (geniusSearchProc.running || geniusPageProc.running) {
      lyricsLoading = false
      if (pendingLyricsKey === trackKey()) lyricsError = "No lyrics found"
      return
    }

    geniusKey = pendingLyricsKey
    lyricsSource = ""

    geniusSearchProc.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "8",
      "--max-filesize", String(geniusSearchBytesLimit),
      "-H", "User-Agent: OmarchyMediaWidget/1.0", "-H", "Accept: application/json",
      "https://genius.com/api/search/song?q=" + encodeURIComponent(title + " " + artist)]
    geniusSearchProc.running = true
  }

  // Genius search results are untrusted input. Return a URL rebuilt from
  // validated components rather than the supplied string: curl may parse
  // userinfo, backslashes, encoded host characters or odd ports differently
  // than a prefix check does. Only plain https URLs on genius.com or one of
  // its subdomains, on the default port, are accepted. Redirects are not
  // followed, so this is the exact destination curl will request.
  function trustedGeniusUrl(value) {
    var url = String(value || "")
    if (/[\s\\<>^`{|}"'@]/.test(url) || /[\x00-\x1f\x7f]/.test(url)) return ""
    var match = /^https:\/\/([a-z0-9][a-z0-9.-]*)(?::(\d{1,5}))?([/?#][^\s]*)?$/i.exec(url)
    if (!match) return ""

    var host = match[1].toLowerCase()
    if (host.charAt(host.length - 1) === ".") return ""
    if (host !== "genius.com" && !host.endsWith(".genius.com")) return ""
    if (match[2] && Number(match[2]) !== 443) return ""

    var rest = match[3] || ""
    if (/%0a|%0d|%00/i.test(rest)) return ""
    return "https://" + host + (match[2] ? ":" + match[2] : "") + rest
  }

  function geniusTokens(value) {
    return String(value || "").toLowerCase()
      .split(/[\s\-_,.;:!?()[\]{}"'\/&+]+/)
      .filter(function(token) { return token.length > 0 })
  }

  function geniusArtistMatches(name) {
    var wanted = geniusTokens(artist)
    var found = geniusTokens(name)
    if (wanted.length === 0 || found.length === 0) return false

    var hits = 0
    for (var i = 0; i < wanted.length; i++) {
      if (found.indexOf(wanted[i]) >= 0) hits++
    }
    return hits / Math.min(wanted.length, found.length) >= 0.5
  }

  function pickGeniusHit(data) {
    var sections = data && data.response ? data.response.sections : null
    if (!sections) return null

    var best = null
    var bestScore = -1
    for (var s = 0; s < sections.length; s++) {
      var hits = sections[s] ? sections[s].hits : null
      if (!hits) continue

      for (var i = 0; i < hits.length; i++) {
        var hit = hits[i] ? hits[i].result : null
        if (!hit || !hit.url) continue
        if (!geniusArtistMatches(hit.artist_names || (hit.primary_artist ? hit.primary_artist.name : "")))
          continue

        var score = 0
        if (String(hit.full_title || "").toLowerCase().indexOf(title.toLowerCase()) >= 0) score += 2
        if (hit.lyrics_state === "complete") score += 1

        if (score > bestScore) {
          best = hit
          bestScore = score
        }
      }
    }

    return best
  }

  function handleGeniusSearch(raw) {
    if (!lyricsLoading || geniusKey !== pendingLyricsKey) return

    var data = null
    var body = String(raw || "").trim().slice(0, geniusSearchBytesLimit)
    if (body !== "") {
      try { data = JSON.parse(body) } catch (e) { data = null }
    }

    var hit = pickGeniusHit(data)
    var pageUrl = hit ? trustedGeniusUrl(hit.url) : ""
    if (pageUrl === "") {
      geniusNoLyrics()
      return
    }

    geniusPageProc.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "12",
      "--max-filesize", String(geniusPageBytesLimit),
      "-H", "User-Agent: OmarchyMediaWidget/1.0", pageUrl]
    geniusPageProc.running = true
  }

  function matchingDivEnd(html, start) {
    var tags = /<div\b|<\/div>/gi
    tags.lastIndex = start
    var depth = 0
    var match
    while ((match = tags.exec(html)) !== null) {
      if (match[0].charAt(1) === "/") {
        depth -= 1
        if (depth <= 0) return tags.lastIndex
      } else {
        depth += 1
      }
    }
    return -1
  }

  function stripExcludedDivs(chunk) {
    var marker = 'data-exclude-from-selection="true"'
    var at
    while ((at = chunk.indexOf(marker)) >= 0) {
      var start = chunk.lastIndexOf("<div", at)
      if (start < 0) break
      var end = matchingDivEnd(chunk, start)
      if (end < 0) break
      chunk = chunk.slice(0, start) + chunk.slice(end)
    }
    return chunk
  }

  function decodeEntities(value) {
    return String(value)
      .replace(/&#x([0-9a-f]+);/gi, function(_, hex) { return String.fromCharCode(parseInt(hex, 16)) })
      .replace(/&#([0-9]+);/g, function(_, dec) { return String.fromCharCode(parseInt(dec, 10)) })
      .replace(/&nbsp;/g, " ")
      .replace(/&quot;/g, '"')
      .replace(/&apos;/g, "'")
      .replace(/&lt;/g, "<")
      .replace(/&gt;/g, ">")
      .replace(/&amp;/g, "&")
  }

  function parseGeniusLyrics(page) {
    if (!page) return ""
    page = String(page).slice(0, geniusPageBytesLimit)

    var marker = 'data-lyrics-container="true"'
    var chunks = []
    var index = 0
    // Bound the number of blocks we walk through as well as the lines kept.
    while (chunks.length < 64) {
      var at = page.indexOf(marker, index)
      if (at < 0) break
      var start = page.lastIndexOf("<div", at)
      if (start < 0) break
      var end = matchingDivEnd(page, start)
      if (end < 0) break
      chunks.push(page.slice(start, end))
      index = end
    }

    var lines = []
    for (var i = 0; i < chunks.length && lines.length < lyricsLineLimit; i++) {
      var chunk = stripExcludedDivs(chunks[i])
      chunk = chunk.replace(/<br\s*\/?>/gi, "\n")
      chunk = chunk.replace(/<[^>]*>/g, "")
      chunk = decodeEntities(chunk)

      var rows = chunk.split("\n")
      for (var j = 0; j < rows.length && lines.length < lyricsLineLimit; j++) {
        var line = rows[j].replace(/[ \t]+/g, " ").trim()
        if (line === "You might also like") continue
        if (line === "" && (lines.length === 0 || lines[lines.length - 1] === "")) continue
        lines.push(line)
      }
    }

    while (lines.length > 0 && lines[lines.length - 1] === "") lines.pop()
    return lines.join("\n").slice(0, lyricsPlainLimit)
  }

  function handleGeniusPage(raw) {
    if (!lyricsLoading || geniusKey !== pendingLyricsKey) return

    var plain = parseGeniusLyrics(String(raw || "").slice(0, geniusPageBytesLimit))
    if (plain === "") {
      geniusNoLyrics()
      return
    }

    var entry = { synced: false, lines: [], plain: plain, error: "", source: "Genius" }
    lyricsLoading = false
    cacheLyrics(geniusKey, entry)
    if (geniusKey === trackKey()) applyCache(entry)
  }

  function geniusNoLyrics() {
    if (!lyricsLoading || geniusKey !== pendingLyricsKey) return
    lyricsLoading = false

    // Remember the miss for this track so reopening the popup does not hit
    // LRCLIB/Genius again until the track changes.
    var entry = { synced: false, lines: [], plain: "", error: "No lyrics found", source: "", instrumental: false }
    if (geniusKey !== "") cacheLyrics(geniusKey, entry)
    if (geniusKey === trackKey()) applyCache(entry)
  }
  function refreshLyricIndex() {
    lyricTimer.stop()
    if (!lyricsSynced || lyricsLines.length === 0) {
      currentLyricIndex = -1
      return
    }

    var position = livePosition() - lyricsOffset
    var index = -1
    for (var i = 0; i < lyricsLines.length; i++) {
      if (lyricsLines[i].t <= position + 0.05) index = i
      else break
    }
    currentLyricIndex = index

    // Sleep until the next line is due rather than checking all the time.
    var next = lyricsLines[index + 1]
    if (next && tracking && wantsLyrics) {
      lyricTimer.interval = Math.round(Math.max(20, Math.min(5000, (next.t - position) * 1000)))
      lyricTimer.start()
    }
  }

  Timer {
    id: lyricTimer
    onTriggered: root.refreshLyricIndex()
  }

  Timer {
    id: lyricsDebounce
    interval: 500
    onTriggered: root.requestLyrics()
  }

  Timer {
    id: lyricsStart
    interval: 10
    onTriggered: if (root.lyricsLoading && !lyricsProc.running) lyricsProc.running = true
  }

  Timer {
    interval: 500
    repeat: true
    running: root.tracking
    onTriggered: root.updatePosition()
  }

  Timer {
    interval: 5000
    repeat: true
    running: root.tracking
    onTriggered: root.pollPosition()
  }

  Connections {
    target: root.player

    function onPositionChanged() {
      if (root.player) root.anchorPositionNow(root.player.position)
    }
    function onIsPlayingChanged() { root.resyncPosition() }
    function onTrackTitleChanged() { root.resyncPosition() }
    function onLengthChanged() { root.resyncPosition() }
  }

  Process {
    id: positionProc
    command: ["true"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var fields = String(text).trim().split(/\s+/)
        var micros = parseFloat(fields[fields.length - 1])
        if (isFinite(micros) && micros >= 0) root.anchorPositionNow(micros / 1000000)
      }
    }
  }

  Process {
    id: lyricsProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (!root.lyricsLoading) return
        var raw = String(text || "").slice(0, root.lyricsBytesLimit).trim()
        var data = null
        if (raw !== "") {
          try { data = JSON.parse(raw) } catch (e) { data = null }
        }
        root.applyLyrics(data)
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0 && root.lyricsLoading) {
        if (root.pendingLyricsKey === root.trackKey()) root.applyLyrics(null)
        else root.lyricsLoading = false
      }
      if (root.queuedLyricsKey !== "") {
        root.queuedLyricsKey = ""
        Qt.callLater(root.requestLyrics)
      }
    }
  }

  Process {
    id: geniusSearchProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.handleGeniusSearch(String(text || ""))
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.geniusNoLyrics()
    }
  }

  Process {
    id: geniusPageProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.handleGeniusPage(String(text || ""))
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.geniusNoLyrics()
    }
  }
}
