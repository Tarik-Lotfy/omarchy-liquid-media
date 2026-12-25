# Liquid Media

[![Validate plugin](https://github.com/Tarik-Lotfy/omarchy-liquid-media/actions/workflows/validate.yml/badge.svg)](https://github.com/Tarik-Lotfy/omarchy-liquid-media/actions/workflows/validate.yml)
[![Latest release](https://img.shields.io/github/v/release/Tarik-Lotfy/omarchy-liquid-media)](https://github.com/Tarik-Lotfy/omarchy-liquid-media/releases)
[![License](https://img.shields.io/github/license/Tarik-Lotfy/omarchy-liquid-media)](LICENSE)

A record player for the Omarchy bar. Your album cover spins on a turntable while
the music plays, next to synced lyrics that follow the song. It replaces the
built-in media widget and works with any MPRIS player, such as Spotify or a
browser.

![The expanded player: a spinning record with the album cover, beside synced lyrics](preview.png)

## Features

**Record player**

- The cover is the label of a record that spins while music plays.
- The arm moves inward as the song goes on. Drag it to seek.
- Click the record to play or pause.
- The controls take their colour from the cover, adjusted to stay readable on
  bright covers and light themes.

**Lyrics**

- Synced lyrics from [LRCLIB](https://lrclib.net), with plain
  [Genius](https://genius.com) lyrics as a fallback.
- The line being sung stands out and stays in the middle.
- Click any synced line to jump to it.
- Lyrics out of step? Move them earlier or later. Each song remembers its own
  setting.
- Show the current line in the bar in place of the title.

**Playback**

- Previous, play/pause, next, shuffle, and repeat.
- A seek line with elapsed and total time.
- Volume for the player alone, separate from the system volume.
- Switch between players when more than one is open.

**Bar widget**

- Cover thumbnail, scrolling title, and a thin progress line.
- Several monitors stay in step and share one lyrics lookup.
- Nothing scrolls or polls while the bar is hidden or the music is paused.

## Compact and expanded

| Compact | Expanded |
| --- | --- |
| <img src="preview-compact.png" alt="Compact player" width="440"> | <img src="preview.png" alt="Expanded player" width="440"> |

The arrow at the end of the seek line switches between the two sizes, and the
choice is remembered. The expanded player also lists every open player.

## Requirements

- Omarchy 4.6.3 or newer.
- `curl` and `jq` (both ship with Omarchy).
- PipeWire for per-song volume control.
- Network access for lyric lookups.

No API keys are required.

## Install

```bash
omarchy plugin add https://github.com/Tarik-Lotfy/omarchy-liquid-media.git --enable
```

This turns off the built-in media widget and takes its place. To choose where it
sits on the bar:

```bash
omarchy bar move io.github.tarik-lotfy.liquid-media --section right
```

To update later, then restart the shell so the new version loads:

```bash
omarchy plugin update io.github.tarik-lotfy.liquid-media
omarchy restart shell
```

## Usage

| Action | Result |
| --- | --- |
| Left-click | Open or close the popup |
| Right-click | Play or pause |
| Middle-click | Next track |
| Scroll up / down | Previous / next track |
| Hover | Track, artist, and elapsed/total time |

Inside the popup:

| Control | Result |
| --- | --- |
| Click the record | Play or pause |
| Drag the arm, or the seek line | Seek |
| Click a synced lyric | Jump to that line |
| `−` / `+` beside "synced" | Lyrics a quarter second earlier or later |
| Click the time between them | Reset this song's lyrics timing |
| Lyrics button, beside the arrow | Show lyrics or the title in the bar |
| Speaker under the volume line | Mute |
| `1/2` badge | Switch to the next player |

The popup stays open while you work in other windows. Close it with the `×` or
by clicking the widget again.

## Scripting

The plugin exposes an IPC target for keybindings and scripts:

| Command | Result |
| --- | --- |
| `omarchy-shell liquid-media toggle` | Open or close |
| `omarchy-shell liquid-media open` | Open |
| `omarchy-shell liquid-media close` | Close |
| `omarchy-shell liquid-media toggleSize` | Compact or expanded |
| `omarchy-shell liquid-media expand` | Expanded layout |
| `omarchy-shell liquid-media collapse` | Compact layout |
| `omarchy-shell liquid-media shuffle` | Toggle shuffle |
| `omarchy-shell liquid-media loop` | Off → all → one → off |
| `omarchy-shell liquid-media barLyrics` | Lyrics or title in the bar |
| `omarchy-shell liquid-media lyricsEarlier` | Lyrics 0.25 s earlier for this song |
| `omarchy-shell liquid-media lyricsLater` | Lyrics 0.25 s later for this song |
| `omarchy-shell liquid-media lyricsReset` | Reset this song's lyrics timing |
| `omarchy-shell liquid-media source` | Switch to the next player |
| `omarchy-shell liquid-media status` | JSON state for scripts |

Example key binding, in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + M", "Liquid Media", "omarchy-shell liquid-media toggle")
```

## Troubleshooting

- **The popup does not appear.** Confirm the plugin is enabled with
  `omarchy plugin list` and that a player is visible on D-Bus:
  `busctl --user list | grep org.mpris.MediaPlayer2`.
- **No lyrics.** Lyrics need network access. Instrumental or very new tracks may
  not be indexed yet; the popup falls back to plain Genius text, then to a
  "no lyrics" message.
- **Shuffle or repeat is greyed out.** The active player does not expose those
  MPRIS properties. Switch players with the `N/M` badge.
- **Volume does nothing.** Per-song volume needs the player's PipeWire stream. If
  the stream is not visible, the plugin falls back to the player's MPRIS volume.
- **An update does not show, or the popup is in the wrong place.** Restart the
  shell with `omarchy restart shell`.
- **The record does not spin.** It stops while the music is paused, and when
  animations are turned off in Omarchy.

## Privacy

Lyric lookup sends the current track title and artist to `lrclib.net`. If LRCLIB
has no match, the title and artist are sent to `genius.com`. Lookups happen while
the popup is open. With lyrics in the bar turned on, they happen for every song
that plays. Covers are downloaded from the address the player gives, such as
Spotify's image server, up to 4 MB each. The last few are kept in the session's
temporary folder and are gone after you log out.

No listening history is stored by this plugin; the lyrics cache lives in memory
for the current shell session only. Lyrics timing you set is saved under a hash
of the title and artist, not their names.

## Notes

- Spotify does not publish MPRIS position updates while playing, so the
  widget keeps its own clock and checks it against the player every few seconds.
- Per-song volume uses the player's PipeWire playback stream, so it does not
  change the system output volume.
- The plugin is a modified copy of Omarchy's built-in `omarchy.media` plugin.
  See [LICENSE](LICENSE) for MIT attribution.

## Remove

```bash
omarchy plugin remove io.github.tarik-lotfy.liquid-media
```

Removing the clone restores the built-in `omarchy.media` widget.

## License

MIT. Derived from Omarchy's `omarchy.media` plugin.
