import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "CavaModel.js" as Model

// A small audio visualizer for the bar: cava's bars drawn in the theme's
// accent. It shows only while audio is really playing, and draws from the
// plugin's shared engine (Service.qml), so one cava serves every monitor's bar.
// Click opens cava in a terminal, middle-click plays/pauses, scroll sets volume.
BarWidget {
  id: root
  moduleName: "eyad.cava"

  // Let the bar tell us when a fullscreen window covers it, so cava can stop.
  readonly property bool acceptsUnderFullscreen: true

  // The shared engine. serviceFor isn't a binding the shell updates, so a bar
  // built before the service registered looks again for a few seconds.
  property var service: null
  function findService() {
    if (bar && bar.shell && typeof bar.shell.serviceFor === "function")
      service = bar.shell.serviceFor(root.moduleName) || null
  }
  onBarChanged: { lookups = 0; findService() }
  property int lookups: 0
  Timer {
    interval: 500
    repeat: true
    running: !!root.bar && !root.service && root.lookups < 10
    onTriggered: { root.lookups++; root.findService() }
  }
  // A replacement bar may hand its widgets a shell without our service; once
  // the lookups give up, the widget runs an engine of its own.
  LazyLoader {
    id: ownEngine
    active: !!root.bar && !root.service && root.lookups >= 10
    Engine {}
  }
  readonly property var engine: service || ownEngine.item || null

  // ---- Settings (shell.json: {"id": "eyad.cava", "bars": 16, ...}) ----------
  readonly property int bars: Model.clampBars(setting("bars", Model.DEFAULT_BARS))
  readonly property real barWidth: Math.max(1, Number(setting("barWidth", 3)) || 3)
  readonly property real gap: Math.max(0, Number(setting("gap", 2)))
  readonly property string configPath: String(setting("configPath", ""))

  // Whether this bar can be seen at all; a hidden one asks the engine for nothing.
  readonly property bool wants: !!bar && !underFullscreen && !bar.barHidden && !bar.sessionLocked

  function report() {
    if (engine) engine.update(root, { wants: wants, bars: bars, configPath: configPath })
  }
  onWantsChanged: report()
  onBarsChanged: report()
  onConfigPathChanged: report()
  property var reportedTo: null
  onEngineChanged: {
    if (reportedTo && reportedTo !== engine) reportedTo.release(root)
    reportedTo = engine
    report()
  }
  Component.onCompleted: report()
  Component.onDestruction: if (reportedTo) reportedTo.release(root)

  // Plain bindings rather than readonly, so a preview can set them.
  property var levels: engine ? engine.levels : []
  property bool shown: !!engine && engine.shown
  // A custom cava config may output another count than the setting.
  readonly property int count: levels.length > 0 ? levels.length : bars

  readonly property color accent: Commons.Color.accent
  readonly property real depth: barSize * 0.55   // how far a full bar reaches
  readonly property real length: count * barWidth + (count - 1) * gap

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  visible: shown
  // Collapsed along the bar while silent, keeping the bar's thickness.
  implicitWidth: vertical ? barSize : (visible ? length + Style.space(12) : 0)
  implicitHeight: vertical ? (visible ? length + Style.space(12) : 0) : barSize

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: root.implicitWidth
    fixedHeight: root.implicitHeight
    tooltipText: {
      var track = root.engine ? root.engine.trackText : ""
      return (track || strings.t("tooltip.playing")) + "\n" + strings.t("tooltip.hint")
    }
    onPressed: function(mouseButton) {
      if (!root.bar) return
      if (mouseButton === Qt.MiddleButton) {
        if (root.engine) root.engine.togglePlaying()
      } else if (mouseButton === Qt.LeftButton) {
        root.bar.run("omarchy-launch-or-focus-tui cava")
      }
    }
    onWheelMoved: function(delta) {
      if (root.bar && delta !== 0)
        root.bar.run("omarchy-audio-output-volume " + (delta > 0 ? "raise" : "lower"))
    }

    // On a horizontal bar the bars rise from its inner edge toward the screen
    // edge; on a vertical bar they grow sideways the same way.
    Item {
      id: field
      anchors.centerIn: parent
      width: root.vertical ? root.depth : root.length
      height: root.vertical ? root.length : root.depth
      scale: button.pressScale

      readonly property bool growLeft: root.vertical && root.bar && root.bar.position === "left"
      readonly property bool growDown: !root.vertical && root.bar && root.bar.position === "bottom"

      Repeater {
        model: root.count
        Rectangle {
          required property int index
          readonly property real level: root.levels[index] || 0
          // A floor, so silence between songs still reads as the visualizer.
          property real reach: Math.max(2, level * root.depth)
          readonly property real offset: index * (root.barWidth + root.gap)

          x: root.vertical ? (field.growLeft ? field.width - reach : 0) : offset
          y: root.vertical ? offset : (field.growDown ? 0 : field.height - reach)
          width: root.vertical ? reach : root.barWidth
          height: root.vertical ? root.barWidth : reach
          radius: 1
          color: root.accent
          opacity: 0.55 + 0.45 * level

          Behavior on reach { NumberAnimation { duration: Style.duration(60) } }
        }
      }
    }
  }
}
