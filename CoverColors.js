// Turns a small sample of the album cover into an accent colour and a scrim
// strength, both chosen so text and controls stay readable over the blurred
// cover. Colours are { r, g, b } in 0..1.

function luminance(c) {
  function channel(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
}

function contrast(a, b) {
  var x = luminance(a), y = luminance(b)
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
}

function mix(a, b, t) {
  return { r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t }
}

function average(list) {
  var sum = { r: 0, g: 0, b: 0 }
  for (var i = 0; i < list.length; i++) { sum.r += list[i].r; sum.g += list[i].g; sum.b += list[i].b }
  var n = Math.max(1, list.length)
  return { r: sum.r / n, g: sum.g / n, b: sum.b / n }
}

// Each pixel averaged with its neighbours, as the popup's blur does, so the
// extremes measured below are ones that are really on screen.
function soften(pixels, side) {
  var out = []
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      var near = []
      for (var ny = Math.max(0, y - 2); ny <= Math.min(side - 1, y + 2); ny++)
        for (var nx = Math.max(0, x - 2); nx <= Math.min(side - 1, x + 2); nx++) near.push(pixels[ny * side + nx])
      out.push(average(near))
    }
  }
  return out
}

// bytes: the RGBA bytes of a square image. Returns null for an empty sample. `vivid` is the cover's
// strongest hue, or null for a cover that is close to grey. `brightness` is
// what the popup adds to the cover it draws.
function analyze(bytes, brightness) {
  var BINS = 24
  var bins = []
  for (var b = 0; b < BINS; b++) bins.push({ weight: 0, r: 0, g: 0, b: 0 })
  var pixels = []

  for (var i = 0; i + 3 < bytes.length; i += 4) {
    if (bytes[i + 3] < 128) continue
    var p = { r: bytes[i] / 255, g: bytes[i + 1] / 255, b: bytes[i + 2] / 255 }
    pixels.push(p)

    var max = Math.max(p.r, p.g, p.b), min = Math.min(p.r, p.g, p.b), d = max - min
    if (max < 0.15 || d / max < 0.18) continue
    var hue = max === p.r ? ((p.g - p.b) / d + 6) % 6 : (max === p.g ? (p.b - p.r) / d + 2 : (p.r - p.g) / d + 4)
    var bin = bins[Math.floor(hue / 6 * BINS) % BINS]
    // Chroma cubed: a small vivid area beats a large muddy one.
    var weight = d * d * d
    bin.weight += weight
    bin.r += p.r * weight; bin.g += p.g * weight; bin.b += p.b * weight
  }
  if (pixels.length === 0) return null

  var best = 0, bestWeight = 0
  for (var k = 0; k < BINS; k++) {
    var around = bins[(k + BINS - 1) % BINS].weight + bins[k].weight + bins[(k + 1) % BINS].weight
    if (around > bestWeight) { bestWeight = around; best = k }
  }

  var vivid = null
  if (bestWeight / pixels.length > 0.002) {
    var total = { r: 0, g: 0, b: 0 }
    for (var j = -1; j <= 1; j++) {
      var near = bins[(best + j + BINS) % BINS]
      total.r += near.r; total.g += near.g; total.b += near.b
    }
    vivid = { r: total.r / bestWeight, g: total.g / bestWeight, b: total.b / bestWeight }
  }

  // A cover with transparent parts is not a full square; measure it as it is.
  var side = Math.sqrt(pixels.length)
  if (side === Math.floor(side)) pixels = soften(pixels, side)
  pixels.sort(function(x, y) { return luminance(x) - luminance(y) })
  var tenth = Math.max(1, Math.floor(pixels.length / 10))
  function shifted(c) {
    function channel(v) { return Math.max(0, Math.min(1, v + (brightness || 0))) }
    return { r: channel(c.r), g: channel(c.g), b: channel(c.b) }
  }
  return {
    vivid: vivid,
    darkest: shifted(average(pixels.slice(0, tenth))),
    brightest: shifted(average(pixels.slice(-tenth)))
  }
}

// What the text sits on: the cover at artOpacity over the popup background,
// then the scrim, which is more popup background. The part of the cover that
// is hardest to read on is the bright one for light text, the dark for dark.
function backdrop(cover, background, foreground, artOpacity, scrim) {
  var hard = luminance(foreground) > luminance(background) ? cover.brightest : cover.darkest
  return mix(mix(background, hard, artOpacity), background, scrim)
}

// The lightest scrim that keeps secondary text (foreground at softAlpha) at
// 4.5:1, so dark covers under light text keep nearly all their glass.
function scrimFor(cover, background, foreground, artOpacity, softAlpha) {
  if (!cover) return 0
  for (var scrim = 0.1; scrim < 0.85; scrim += 0.05) {
    var under = backdrop(cover, background, foreground, artOpacity, scrim)
    if (contrast(mix(under, foreground, softAlpha), under) >= 4.5) return scrim
  }
  return 0.85
}

// The cover's hue, moved towards the text colour's end until it reads at
// `ratio`, 4.5:1 unless given.
function accentFor(cover, background, foreground, artOpacity, scrim, fallback, ratio) {
  var accent = cover && cover.vivid ? cover.vivid : fallback
  var under = cover ? backdrop(cover, background, foreground, artOpacity, scrim) : background
  var end = luminance(foreground) > luminance(background) ? { r: 1, g: 1, b: 1 } : { r: 0, g: 0, b: 0 }
  for (var t = 0; t < 1; t += 0.05) {
    var candidate = mix(accent, end, t)
    if (contrast(candidate, under) >= (ratio || 4.5)) return candidate
  }
  return end
}

if (typeof module !== "undefined") {
  module.exports = { luminance: luminance, contrast: contrast, mix: mix, analyze: analyze,
    backdrop: backdrop, scrimFor: scrimFor, accentFor: accentFor }
}
