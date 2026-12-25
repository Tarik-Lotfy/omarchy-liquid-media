const test = require("node:test")
const assert = require("node:assert")
const c = require("../CoverColors.js")

const SIDE = 24
const dark = { background: { r: 0.16, g: 0.16, b: 0.16 }, foreground: { r: 0.83, g: 0.75, b: 0.6 } }
const light = { background: { r: 0.98, g: 0.95, b: 0.78 }, foreground: { r: 0.24, g: 0.22, b: 0.21 } }
const theme = { r: 0.49, g: 0.68, b: 0.64 }

// A cover of `field` with the first `share` of its pixels in `patch`.
function cover(field, patch, share) {
  const bytes = []
  for (let i = 0; i < SIDE * SIDE; i++) bytes.push(...(i < SIDE * SIDE * share ? patch : field), 255)
  return c.analyze(bytes)
}

const covers = {
  white: cover([255, 255, 255], [232, 65, 44], 0.1),
  black: cover([0, 0, 0], [0, 0, 0], 0),
  neon: cover([20, 12, 50], [194, 59, 255], 0.15),
  yellow: cover([255, 230, 0], [255, 230, 0], 0)
}

test("text and accent stay readable on any cover, in dark and light themes", () => {
  for (const [themeName, t] of Object.entries({ dark, light })) {
    for (const [name, sample] of Object.entries(covers)) {
      const scrim = c.scrimFor(sample, t.background, t.foreground, 0.55, 0.88)
      const under = c.backdrop(sample, t.background, t.foreground, 0.55, scrim)
      const soft = c.mix(under, t.foreground, 0.88)
      const accent = c.accentFor(sample, t.background, t.foreground, 0.55, scrim, theme)
      assert.ok(c.contrast(soft, under) >= 4.4, `${themeName}/${name}: text`)
      assert.ok(c.contrast(accent, under) >= 4.4, `${themeName}/${name}: accent`)
    }
  }
})

test("a small vivid patch sets the hue, a grey cover does not", () => {
  assert.ok(covers.neon.vivid.b > 0.9 && covers.neon.vivid.g < 0.4)
  assert.equal(cover([120, 120, 120], [90, 90, 90], 0.5).vivid, null)
})

test("no pixels gives no colours, and the theme's accent is used", () => {
  assert.equal(c.analyze([]), null)
  assert.deepEqual(c.accentFor(null, dark.background, dark.foreground, 0.55, 0, theme), theme)
  assert.equal(c.scrimFor(null, dark.background, dark.foreground, 0.55, 0.88), 0)
})
