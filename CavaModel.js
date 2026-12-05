// Plain functions the engine and the widget share. No QML here, so the tests
// load this file in Node.

var MIN_BARS = 2
var MAX_BARS = 32
var DEFAULT_BARS = 10

// The bar count a setting asks for, as a whole number cava and the widget agree on.
function clampBars(value) {
  var n = Math.round(Number(value))
  if (!isFinite(n)) return DEFAULT_BARS
  return Math.max(MIN_BARS, Math.min(MAX_BARS, n))
}

// One frame of cava's raw ascii output, "12;40;7;...;", as levels 0..1.
// Takes however many bars the line holds, up to MAX_BARS, so a custom
// config with another bar count still draws.
function parseFrame(line) {
  var parts = String(line || "").split(";")
  var out = []
  for (var i = 0; i < parts.length && out.length < MAX_BARS; i++) {
    var part = parts[i].trim()
    if (part === "") continue
    var value = parseInt(part, 10)
    out.push(isFinite(value) ? Math.max(0, Math.min(1, value / 100)) : 0)
  }
  return out
}

// Quickshell reports a peak on the cubic scale PipeWire volumes use, so
// 60 * log10 of it is decibels. Music sits roughly between -50 and -5 dBFS.
function peakLevel(peak) {
  var p = Number(peak)
  if (!(p > 0)) return 0
  var db = 60 * Math.log(p) / Math.LN10
  return Math.max(0, Math.min(1, (db + 50) / 45))
}

// Without cava there is no spectrum, only the loudness of each channel. Spread
// it over the bars: left channel on the left half, right on the right, taller
// toward the middle, with a slow ripple so it moves like a visualizer and not
// a single meter. `phase` is any number that grows over time.
function fallbackLevels(peaks, count, phase) {
  var list = []
  var channels = []
  for (var c = 0; peaks && c < peaks.length; c++) channels.push(peakLevel(peaks[c]))
  if (channels.length === 0) channels = [0]
  var n = clampBars(count)
  for (var i = 0; i < n; i++) {
    var t = n > 1 ? i / (n - 1) : 0.5
    var channel = channels[Math.min(channels.length - 1, Math.floor(t * channels.length))]
    var shape = 0.55 + 0.45 * Math.sin(Math.PI * t)
    var ripple = 0.8 + 0.2 * Math.sin(phase * 0.9 + i * 1.7)
    list.push(Math.max(0, Math.min(1, channel * shape * ripple)))
  }
  return list
}

// Whether a PipeWire node is an app's playback stream (as the shell's media
// service decides it).
function isPlaybackStream(node) {
  if (!node || !node.isStream) return false
  if (node.isSink === true) return true
  var mediaClass = String(node.type || "")
  return mediaClass.indexOf("Stream/Output/Audio") !== -1
    || mediaClass.indexOf("AudioOutStream") !== -1
    || mediaClass.indexOf("Output") !== -1
}

// Whether a playback stream comes from an app. System audio processing, such as
// Omarchy's speaker tuning, keeps a stream open all the time and names no app.
function isAppStream(properties) {
  if (!properties) return false
  return !!(properties["application.name"] || properties["application.process.binary"])
}

// The shell's own peak monitor, named after the shell or after its stream
// depending on the PipeWire version.
function isShellLevelMeter(name) {
  var value = String(name || "")
  return value === "quickshell" || value === "quickshell-peak-monitor"
}

// Track metadata comes from any app on the bus: keep it to one short line of
// plain text before it reaches a tooltip.
function cleanText(value, maxLength) {
  var text = String(value === undefined || value === null ? "" : value)
  text = text.replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]+/g, " ").replace(/\s+/g, " ").trim()
  var limit = maxLength || 80
  return text.length > limit ? text.slice(0, limit - 1) + "…" : text
}

function trackLine(title, artist) {
  var t = cleanText(title)
  var a = cleanText(artist)
  if (t && a) return t + " · " + a
  return t || a
}

if (typeof module !== "undefined") {
  module.exports = {
    MIN_BARS: MIN_BARS,
    MAX_BARS: MAX_BARS,
    DEFAULT_BARS: DEFAULT_BARS,
    clampBars: clampBars,
    parseFrame: parseFrame,
    peakLevel: peakLevel,
    fallbackLevels: fallbackLevels,
    isPlaybackStream: isPlaybackStream,
    isAppStream: isAppStream,
    isShellLevelMeter: isShellLevelMeter,
    cleanText: cleanText,
    trackLine: trackLine
  }
}
