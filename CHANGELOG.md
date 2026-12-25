# Changelog

All notable changes to this plugin are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [2.0.0] - 2026-12-25

### Added

- Colours from the cover: the play button, sliders, toggles and current lyric
  take the album art's strongest colour, adjusted so it stays readable. Covers
  close to grey use the theme's accent.
- Click a synced lyric line to jump to it.
- Live lyrics in the bar: an optional mode that shows the current line in place
  of the title.
- Lyrics timing: move a song's lyrics earlier or later in quarter seconds. The
  setting is remembered per song.
- IPC commands `barLyrics`, `lyricsEarlier`, `lyricsLater` and `lyricsReset`.

### Changed

- The media service is synced with Omarchy 4.6.3: better player selection when
  nothing is playing, track notifications that wait for the new song, and
  translated labels in those notifications.
- Media keys and `omarchy-shell liquid-media` calls are answered inside the
  shell instead of starting a helper process each time.
- The cover is now the label of a spinning record. Its arm travels inward as the
  song plays: drag it to seek, or click the record to play or pause.
- Plain icons and thin line sliders replace the old buttons and sliders.
- The glass is tinted just enough for text to read on bright covers, and lyrics
  fade out at the edges.
- The line being sung is larger and brighter, the lines around it are dimmer, and
  the popup lets less of the window behind it show through.
- Synced lyrics change line when the line is due, not up to half a second late.
- Widgets on several monitors share one lyrics lookup, position and settings.
- The title marquee and position polling stop while playback is paused or the
  bar is hidden, covered by a fullscreen window, or locked.
- Animations respect Omarchy's setting to turn animations off.
- Requires Omarchy 4.6.3 or newer.

### Security

- Remote covers are downloaded by `curl` with a 4 MB limit and shown from a local
  copy, so a player cannot make the shell load an endless image. Redirects are
  not followed, and at most eight covers are kept, in the session's private
  runtime directory.

### Fixed

- Lyrics are looked up again when a song's length arrives late, instead of being
  dropped.
- The previous song's lyrics no longer stay up while the next are searched.
- Lyrics and small text are readable on light themes and bright covers.
- Cover art from Chromium-based browsers is no longer blocked.
- A cover that is missing or rejected shows the music note instead of an empty
  box.
- With several monitors, only one widget answers the `liquid-media` IPC target.
- Expanding or collapsing the popup keeps the current lyric line in the middle.
- The popup no longer catches clicks while it fades out.

## [1.1.0] - 2026-11-12

### Added

- Compact and expanded popup modes, with the choice saved across shell restarts.
- Shuffle and repeat controls, disabled automatically when the player does not
  expose the matching MPRIS properties.
- Multi-player source switching: an `N/M` badge in compact mode and a full
  source list in expanded mode.
- Album thumbnail and a hairline progress line in the bar widget.
- Elapsed/total time in the bar tooltip.
- `liquid-media` IPC target with `open`, `close`, `toggle`, `expand`,
  `collapse`, `toggleSize`, `shuffle`, `loop`, `source`, and `status`.
- CI manifest validation and a bug-report issue template.

### Changed

- Right-click on the bar widget now toggles play/pause instead of opening the
  popup.
- The bar widget is about two thirds of its previous width, with a thumbnail
  and a seamless looping title marquee.
- The expanded layout uses larger art, lyrics, and transport controls.
- Round buttons center their glyph by painted ink instead of the font line box.
- The close button moved to the top-right of the popup title row.

### Security

- Bound lyrics input and state: response size, scanned and kept rows, plain
  text length, and the in-memory cache are all capped.
- Genius lyric pages are only fetched from a reparsed `https` URL on
  `genius.com` or its subdomains, with redirects no longer followed.
- MPRIS artwork URLs are sanitized and decoded at a bounded size, so untrusted
  metadata cannot trigger arbitrary outbound requests or huge image buffers.

### Fixed

- Popup size now survives a full shell restart by using a disk-backed settings
  file instead of in-memory `PersistentProperties`.
- Popup height and offsets stay correct when the bar window spans the screen.
- The bar progress line keeps advancing while the popup is closed instead of
  freezing until it opens.
- The blurred album-art glass no longer reloads on every popup open: the cover
  stays in Qt's pixmap cache instead of being downloaded again each time the
  overlay surface is remapped.
- Reopening the popup jumps straight to the current lyric line instead of
  starting at the top and catching up on the next line change.
- Closing the popup keeps the lyrics visible through the fade instead of
  flashing the "No lyrics found" placeholder.

## [1.0.2] - 2026-11-05

### Fixed

- Popup vertical offset when the bar window spans the whole screen.

## [1.0.1] - 2026-11-05

### Fixed

- Popup height when the bar window is full-screen.

## [1.0.0] - 2026-11-03

### Added

- Initial release: liquid-glass media popup with album art, synchronized
  LRCLIB lyrics, Genius fallback, seek bar, transport controls, per-song
  volume, and multi-source switching.
