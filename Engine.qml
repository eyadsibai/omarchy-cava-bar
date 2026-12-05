import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "CavaModel.js" as Model

// Everything the visualizer knows, kept in one place so one cava serves every
// bar: there is a bar per monitor, and each would otherwise start its own.
//
// It shows while this machine's output carries sound from an app, and never
// while that output is muted. A player reporting "playing" over MPRIS isn't
// enough: it may be playing on another device (a TV, a phone). cava
// runs only while it shows and at least one bar wants it (a bar under a
// fullscreen window, hidden, or locked doesn't). Without cava, or if cava
// fails, the bars follow PipeWire's own level meter instead.
Item {
  id: engine
  visible: false

  // ---- Bars that draw this engine -------------------------------------------
  // Each widget calls update(owner, { wants, bars, configPath }) and release(owner).
  property var consumers: []

  function update(owner, state) {
    var list = consumers.filter(function(c) { return c.owner !== owner })
    list.push({
      owner: owner,
      wants: !!state.wants,
      bars: Model.clampBars(state.bars),
      configPath: String(state.configPath || "")
    })
    consumers = list
  }

  function release(owner) {
    consumers = consumers.filter(function(c) { return c.owner !== owner })
  }

  readonly property bool wanted: consumers.some(function(c) { return c.wants })
  // The widget allows only one entry in shell.json, so every bar carries the
  // same settings; the first one speaks for all.
  readonly property int bars: consumers.length ? consumers[0].bars : Model.DEFAULT_BARS
  readonly property string userConfigPath: consumers.length ? consumers[0].configPath : ""

  // ---- What is playing ------------------------------------------------------
  readonly property var players: Mpris.players ? Mpris.players.values : []
  // Only players with a stream on this machine: one casting to a TV reports
  // "playing" too, but its track isn't what the bars show.
  readonly property var localPlayers: Model.localPlayers(players, playbackStreams)
  readonly property var playingPlayer: localPlayers.length && localPlayers[0].isPlaying ? localPlayers[0] : null
  readonly property var controllablePlayer: {
    for (let i = 0; i < localPlayers.length; i++)
      if (localPlayers[i].canTogglePlaying) return localPlayers[i]
    return null
  }
  readonly property string trackText: playingPlayer
    ? Model.trackLine(playingPlayer.trackTitle, playingPlayer.trackArtist) : ""

  function togglePlaying() {
    var p = controllablePlayer
    if (p && p.canTogglePlaying) p.togglePlaying()
  }

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property bool sinkMuted: !!sink && !!sink.audio && (sink.audio.muted || sink.audio.volume <= 0)

  readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
  readonly property var playbackStreams: {
    var list = []
    for (let i = 0; i < nodes.length; i++) {
      const n = nodes[i]
      if (Model.isPlaybackStream(n) && !Model.isShellLevelMeter(n.name)) list.push(n)
    }
    return list
  }
  // Properties arrive once the tracker below binds the streams.
  readonly property bool hasLiveStream: playbackStreams.some(function(n) {
    return Model.isAppStream(n.properties) && (!n.audio || !n.audio.muted)
  })

  PwObjectTracker { objects: (engine.sink ? [engine.sink] : []).concat(engine.playbackStreams) }

  // A stream can sit open and silent (a paused browser tab), so an open stream
  // alone doesn't count: the output's level meter decides, and only listens
  // while a stream is open, so nothing runs when nothing plays.
  property bool sounding: false
  Timer { id: silence; interval: 1500; onTriggered: engine.sounding = false }

  readonly property bool audible: !sinkMuted && sounding

  // Keep showing for a moment after audio stops, so a track skip doesn't blink.
  property bool shown: false
  onAudibleChanged: if (audible) { idle.stop(); shown = true } else idle.restart()
  Timer { id: idle; interval: 2500; onTriggered: engine.shown = engine.audible }

  readonly property bool active: shown && wanted

  // ---- Levels ---------------------------------------------------------------
  property var levels: []   // 0..1 per bar

  // cava is optional: look for it once, and fall back to the level meter if
  // it's missing or keeps failing.
  property bool cavaAvailable: false
  property int cavaFailures: 0
  readonly property bool useCava: cavaAvailable && cavaFailures < 3

  Process {
    id: probe
    command: ["sh", "-c", "command -v cava"]
    onExited: function(code) { engine.cavaAvailable = code === 0 }
  }
  Component.onCompleted: { probe.running = true; shown = audible }

  // The shipped cava.conf draws 10 bars; another count gets a copy written to
  // the runtime dir with only that line changed. A user's own config is used
  // as it is, and draws however many bars it outputs.
  readonly property string shippedConfig: Qt.resolvedUrl("cava.conf").toString().replace(/^file:\/\//, "")
  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
  // One file, rewritten when the count changes, so nothing piles up.
  readonly property string generatedConfig: runtimeDir + "/eyad.cava.conf"
  readonly property bool needsGenerated: userConfigPath === "" && bars !== Model.DEFAULT_BARS
  readonly property string configPath: userConfigPath !== "" ? userConfigPath
    : (needsGenerated ? generatedConfig : shippedConfig)
  property int writtenBars: 0
  readonly property bool configReady: !needsGenerated || writtenBars === bars

  // cava reads its config once, so a new one needs a fresh cava.
  property bool restarting: false
  function kickCava() {
    restarting = true
    Qt.callLater(function() { engine.restarting = false })
  }
  function restartCava() {
    cavaFailures = 0
    if (cava.running) kickCava()
  }
  onConfigPathChanged: restartCava()
  onWrittenBarsChanged: restartCava()

  Process {
    id: writer
    property int target: 0
    // The values are a clamped number and paths the engine built, passed as
    // arguments rather than spliced into the script.
    command: ["sh", "-c", "sed \"s/^bars *=.*/bars = $1/\" \"$2\" > \"$3\"",
      "sh", String(target), engine.shippedConfig, engine.generatedConfig]
    onExited: function(code) {
      if (code === 0) engine.writtenBars = target
      engine.writeConfig()   // the count may have changed meanwhile
    }
  }

  function writeConfig() {
    if (!needsGenerated || writtenBars === bars || writer.running) return
    writer.target = bars
    writer.running = true
  }
  onNeedsGeneratedChanged: writeConfig()
  onBarsChanged: writeConfig()

  readonly property bool shouldRun: active && useCava && configReady && !restarting
  // Set when we stop cava, until it next starts.
  property bool stopping: false
  onShouldRunChanged: if (!shouldRun && cava.running) stopping = true

  Process {
    id: cava
    command: ["cava", "-p", engine.configPath]
    running: engine.shouldRun
    property double startedAt: 0
    stdout: SplitParser {
      onRead: function(line) { engine.levels = Model.parseFrame(line) }
    }
    onExited: function(code) {
      // The exit arrives after the stop that caused it, by when a new widget
      // may already want cava again, so it's checked against what we asked for.
      // A kill signal (SIGTERM 15, SIGKILL 9) came from us or the system.
      if (engine.stopping || !engine.shouldRun || code === 15 || code === 9) return
      // It died on its own. Right after starting (a bad config, no audio
      // server) that counts toward giving up on cava; either way, try again.
      if (code !== 0 && Date.now() - startedAt < 3000) {
        engine.cavaFailures++
        console.warn("eyad.cava: cava exited with " + code + " (" + engine.cavaFailures + "/3)")
      }
      retry.restart()
    }
    onRunningChanged: {
      if (running) { startedAt = Date.now(); engine.stopping = false }
      else engine.levels = []
    }
  }
  Timer { id: retry; interval: 1000; onTriggered: engine.kickCava() }

  // Watches the output while an app's stream is open (to tell sound from
  // silence), and draws the bars itself when cava can't.
  PwNodePeakMonitor {
    id: meter
    node: engine.sink
    enabled: !!engine.sink && !engine.sinkMuted && engine.wanted
      && (engine.hasLiveStream || (engine.active && !engine.useCava))
    // A steady sound keeps the same peaks and signals nothing, so each change
    // only says loud or quiet; quiet for a while means silence.
    onPeaksChanged: {
      let loud = false
      for (let i = 0; i < peaks.length; i++) if (Model.peakLevel(peaks[i]) > 0.05) loud = true
      if (loud) { engine.sounding = true; silence.stop() }
      else if (!silence.running) silence.start()
    }
    onEnabledChanged: if (!enabled) { engine.sounding = false; silence.stop() }
  }

  // Without cava the bars follow the meter, redrawn at cava's frame rate so the
  // ripple moves even while the level holds.
  property real phase: 0
  Timer {
    interval: 33
    repeat: true
    running: engine.active && !engine.useCava && meter.enabled
    onTriggered: {
      engine.phase += 0.25
      engine.levels = Model.fallbackLevels(meter.peaks, engine.bars, engine.phase)
    }
  }

  onUseCavaChanged: levels = []
  onActiveChanged: if (!active) levels = []
}
