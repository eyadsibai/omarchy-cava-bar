const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const M = require("../CavaModel.js")

test("parseFrame reads cava's ascii frames", () => {
  assert.deepEqual(M.parseFrame("0;50;100;"), [0, 0.5, 1])
  assert.deepEqual(M.parseFrame("150;-3;x;"), [1, 0, 0])
  assert.deepEqual(M.parseFrame(""), [])
  assert.equal(M.parseFrame(Array(100).fill("5").join(";")).length, M.MAX_BARS)
})

test("clampBars keeps the count sane", () => {
  assert.equal(M.clampBars(undefined), M.DEFAULT_BARS)
  assert.equal(M.clampBars("abc"), M.DEFAULT_BARS)
  assert.equal(M.clampBars(0), M.MIN_BARS)
  assert.equal(M.clampBars(1000), M.MAX_BARS)
  assert.equal(M.clampBars("16"), 16)
  assert.equal(M.clampBars(7.6), 8)
})

test("peakLevel maps PipeWire peaks to 0..1", () => {
  assert.equal(M.peakLevel(0), 0)
  assert.equal(M.peakLevel(-1), 0)
  assert.equal(M.peakLevel(NaN), 0)
  assert.equal(M.peakLevel(1), 1)
  const mid = M.peakLevel(0.5) // about -18 dBFS
  assert.ok(mid > 0 && mid < 1)
})

test("fallbackLevels spreads channel peaks over the bars", () => {
  const levels = M.fallbackLevels([1, 1], 10, 0)
  assert.equal(levels.length, 10)
  for (const l of levels) assert.ok(l >= 0 && l <= 1)
  assert.deepEqual(M.fallbackLevels([], 4, 0), [0, 0, 0, 0])
  // Silence on the right leaves the right half flat.
  const lopsided = M.fallbackLevels([1, 0], 10, 0)
  assert.ok(lopsided.slice(5).every((l) => l === 0))
  assert.ok(lopsided.slice(0, 5).every((l) => l > 0))
})

test("isPlaybackStream follows the media service's rules", () => {
  assert.equal(M.isPlaybackStream(null), false)
  assert.equal(M.isPlaybackStream({ isStream: false, isSink: true }), false)
  assert.equal(M.isPlaybackStream({ isStream: true, isSink: true }), true)
  assert.equal(M.isPlaybackStream({ isStream: true, type: "Stream/Output/Audio" }), true)
  assert.equal(M.isPlaybackStream({ isStream: true, isSink: false, type: "Stream/Input/Audio" }), false)
})

test("isAppStream skips system audio processing", () => {
  assert.equal(M.isAppStream(null), false)
  assert.equal(M.isAppStream({ "node.name": "omarchy_speaker_tuning_output" }), false)
  assert.equal(M.isAppStream({ "application.name": "Firefox" }), true)
  assert.equal(M.isAppStream({ "application.process.binary": "mpv" }), true)
})

test("players match their own audio stream on this machine", () => {
  const stream = (name, extra = {}) => ({ ready: true, properties: { "application.name": name }, ...extra })
  const spotify = { identity: "Spotify", dbusName: "org.mpris.MediaPlayer2.spotify", isPlaying: true }
  const firefox = { desktopEntry: "firefox", dbusName: "org.mpris.MediaPlayer2.firefox.instance_1_23", isPlaying: false }
  const plex = { identity: "Plex", dbusName: "org.mpris.MediaPlayer2.plex", isPlaying: true }
  const streams = [stream("Spotify"), stream("Firefox")]

  assert.equal(M.streamLabelKey("PipeWire ALSA [Spotify]"), "spotify")
  assert.equal(M.playerHasStream(spotify, streams), true)
  assert.equal(M.playerHasStream(plex, streams), false)          // casting to a TV
  assert.equal(M.playerHasStream({}, streams), false)
  assert.equal(M.playerHasStream(spotify, []), false)
  // Falls back to the node's own names before its properties are ready.
  assert.equal(M.playerHasStream(spotify, [{ ready: false, name: "spotify" }]), true)

  // Playing first, then paused ones that still hold a stream; never Plex.
  assert.deepEqual(M.localPlayers([firefox, plex, spotify], streams), [spotify, firefox])
  assert.deepEqual(M.localPlayers([plex], streams), [])
})

test("track text stays one short plain line", () => {
  assert.equal(M.trackLine("Song", "Band"), "Song · Band")
  assert.equal(M.trackLine("", "Band"), "Band")
  assert.equal(M.trackLine(undefined, null), "")
  assert.equal(M.cleanText("a\nb c\td"), "a b c d")
  assert.equal(M.cleanText("x".repeat(200)).length, 80)
  // Markup is kept as literal text; the bar's tooltip renders PlainText.
  assert.equal(M.cleanText('<img src="https://example.invalid/t">'), '<img src="https://example.invalid/t">')
})

test("shipped cava.conf matches what the plugin parses", () => {
  const conf = fs.readFileSync(path.join(__dirname, "..", "cava.conf"), "utf8")
  const sections = {}
  let section = ""
  for (const raw of conf.split("\n")) {
    const line = raw.replace(/[#;].*$/, "").trim()
    if (!line) continue
    const header = line.match(/^\[(.+)\]$/)
    if (header) { section = header[1]; sections[section] = {}; continue }
    const [key, value] = line.split("=").map((s) => s.trim())
    sections[section][key] = value
  }
  assert.equal(Number(sections.general.bars), M.DEFAULT_BARS)
  assert.equal(sections.input.method, "pipewire")
  assert.equal(sections.output.method, "raw")
  assert.equal(sections.output.data_format, "ascii")
  assert.equal(sections.output.ascii_max_range, "100")
  assert.equal(sections.output.bar_delimiter, "59")   // ';'
  assert.equal(sections.output.frame_delimiter, "10") // '\n'
  // The engine rewrites this exact line for other bar counts.
  assert.match(conf, /^bars *=.*$/m)
})

test("every translation has the English keys", () => {
  const dir = path.join(__dirname, "..", "i18n")
  const en = JSON.parse(fs.readFileSync(path.join(dir, "en.json"), "utf8"))
  for (const file of fs.readdirSync(dir)) {
    const catalog = JSON.parse(fs.readFileSync(path.join(dir, file), "utf8"))
    for (const key of Object.keys(catalog)) assert.ok(key in en, `${file}: unknown key ${key}`)
  }
})
