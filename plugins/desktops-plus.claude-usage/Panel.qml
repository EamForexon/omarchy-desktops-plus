import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Reads the Claude record that omarchy-agent-usage-update keeps in
// ~/.local/state/omarchy/agents/usage/ (the same one omarchy.agents shows)
// and refreshes only its limits, which is a single cheap request.
Panel {
  id: root
  moduleName: "desktops-plus.claude-usage"
  ipcTarget: "desktops-plus.claude-usage"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  function open() {
    setCenterHoverRevealSuppressed(false)
    root.controller.show()
  }

  function openFromHotkey() {
    root.controller.show()
    Qt.callLater(function() {
      if (root.opened) setCenterHoverRevealSuppressed(true)
    })
  }

  function close() {
    setCenterHoverRevealSuppressed(false)
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.openFromHotkey()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function setCenterHoverRevealSuppressed(value) {
    if (root.bar && typeof root.bar.setCenterHoverRevealSuppressed === "function")
      root.bar.setCenterHoverRevealSuppressed(value)
    else if (root.bar && "centerHoverRevealSuppressed" in root.bar)
      root.bar.centerHoverRevealSuppressed = value
  }

  property var record: null
  property double now: Date.now()

  // English, or Spanish with "language": "es" in the widget's settings or a Spanish locale.
  readonly property bool spanish: String(setting("language", Qt.locale().name)).indexOf("es") === 0

  function tr(en, es) { return spanish ? es : en }

  // Claude Code sessions waiting for the user; bin/claude-bell writes them, from Claude Code's hooks.
  property var waiting: []

  readonly property string bellScript: decodeURIComponent(String(Qt.resolvedUrl("bin/claude-bell")).replace(/^file:\/\//, ""))
  // Its switch shows once `claude-bell setup` has run (the state file exists then).
  property bool bellReady: false
  property bool bellOn: false

  function toggleBell() {
    bellOn = !bellOn
    Quickshell.execDetached([bellScript, bellOn ? "on" : "off"])
  }

  function waitingSince(item) {
    var ago = span(root.now - item.since * 1000)
    return tr(ago + " ago", "hace " + ago)
  }

  function goTo(item) {
    if (item.window) Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" + item.window + "\" })"])
    root.close()
  }

  readonly property int refreshMinutes: Math.max(2, parseInt(setting("refreshMinutes", 5), 10) || 5)
  readonly property var limits: record && record.limits ? record.limits : []
  readonly property string planLabel: record && record.tierLabel ? record.tierLabel : "?"
  readonly property double updatedAt: record && record.updatedAt ? Date.parse(record.updatedAt) : 0

  function findLimit(pattern) {
    for (var i = 0; i < limits.length; i++)
      if (pattern.test(String(limits[i].label || ""))) return limits[i]
    return null
  }

  function percentOf(limit) {
    if (!limit) return NaN
    // A window that already reset still carries its old percentage.
    if (limit.resetsAt && Date.parse(limit.resetsAt) <= now) return 0
    return Number(limit.percent) * 100
  }

  readonly property real sessionPercent: percentOf(findLimit(/^Session/))
  readonly property real weeklyPercent: percentOf(findLimit(/^Weekly/))

  function usageColor(value) {
    var normal = root.bar ? root.bar.foreground : "white"
    if (!isFinite(value)) return normal
    if (value >= 90) return "#f38ba8"
    if (value >= 75) return "#fab387"
    if (value >= 50) return "#f9e2af"
    return normal
  }

  function title(label) {
    label = String(label || "")
    if (/^Session/.test(label)) return tr("Current session", "Sesión actual")
    if (/^Weekly/.test(label)) return tr("Current week (all models)", "Semana actual (todos los modelos)")
    var model = label.match(/^(.+) Weekly$/)
    if (model) return tr("Current week (", "Semana actual (") + model[1] + ")"
    return label
  }

  function dayLabel(date) {
    var today = new Date(root.now)
    today.setHours(0, 0, 0, 0)
    var day = new Date(date.getTime())
    day.setHours(0, 0, 0, 0)
    var diff = Math.round((day.getTime() - today.getTime()) / 86400000)
    if (diff === 0) return tr("today", "hoy")
    if (diff === 1) return tr("tomorrow", "mañana")
    if (!spanish) return Qt.locale("en_US").toString(date, "ddd, MMM d")
    var days = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
    var months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
    return days[date.getDay()] + " " + date.getDate() + " " + months[date.getMonth()]
  }

  function span(ms) {
    var minutes = Math.max(0, Math.round(ms / 60000))
    if (minutes < 60) return minutes + " min"
    var hours = Math.floor(minutes / 60)
    if (hours < 24) return hours + " h " + (minutes % 60) + " min"
    return Math.floor(hours / 24) + " d " + (hours % 24) + " h"
  }

  function resetText(limit) {
    if (!limit.resetsAt) return ""
    var at = Date.parse(limit.resetsAt)
    if (at <= root.now) return tr("Already reset", "Ya se reinició")
    // Resets land at :59:59; show the round minute they mean.
    var date = new Date(Math.round(at / 60000) * 60000)
    return tr("Resets ", "Se reinicia ") + dayLabel(date) + " " + Qt.formatTime(date, "HH:mm") + tr(" · in ", " · en ") + span(at - root.now)
  }

  function refresh() {
    if (updateProc.running) return
    updateProc.running = true
  }

  onOpenedChanged: {
    if (!opened) return
    bellFile.reload()
    if (root.now - root.updatedAt > 60000) refresh()
  }

  FileView {
    id: bellFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/desktops-plus/claude-bell"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var state = String(text() || "").trim()
      if (state === "") return  // being written
      root.bellReady = true
      root.bellOn = state !== "off"
    }
    onLoadFailed: root.bellReady = false
  }

  Process {
    id: updateProc
    command: ["omarchy-agent-usage-update", "--limits-only", "claude"]
    onExited: root.now = Date.now()
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/agents/usage/claude.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(String(text() || ""))
        if (parsed && typeof parsed === "object") root.record = parsed
      } catch (e) {
        // Keep the last good record; the writer replaces the file atomically.
      }
      root.now = Date.now()
    }
  }

  Timer {
    interval: root.refreshMinutes * 60 * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    interval: 30000
    running: true
    repeat: true
    onTriggered: root.now = Date.now()
  }

  FileView {
    id: waitingFile
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/claude-bell/waiting.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(String(text() || "[]"))
        root.waiting = Array.isArray(parsed) ? parsed : []
      } catch (e) {
        // Half-written file: keep the last good list.
      }
      root.now = Date.now()
    }
    onLoadFailed: root.waiting = []
  }

  // Drops sessions closed without an answer. The file does not exist until the first notice after a
  // boot, and a missing file is not watched: hence the reload.
  Timer {
    interval: 60000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      if (root.waiting.length > 0) Quickshell.execDetached([root.bellScript, "prune"])
      waitingFile.reload()
    }
  }

  IpcHandler {
    target: root.ipcTarget

    function open(): void { root.openFromHotkey() }
    function close(): void { root.close() }
    function show(): void { root.openFromHotkey() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
    function toggleBell(): void { root.toggleBell() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(usageColumn.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: usageColumn
        width: parent.width
        spacing: Style.space(14)

        Row {
          id: header
          width: parent.width
          spacing: Style.space(12)

          Clawd {
            id: mascot
            anchors.verticalCenter: parent.verticalCenter
            pixel: Style.space(3)
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: header.width - mascot.width - header.spacing - (bell.visible ? bell.width + header.spacing : 0)
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: "Claude Code"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              text: root.tr(root.planLabel + " plan", "Plan " + root.planLabel)
                + (root.updatedAt ? root.tr(" · updated " + root.span(root.now - root.updatedAt) + " ago", " · actualizado hace " + root.span(root.now - root.updatedAt)) : "")
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }

          // The bell's switch: off, sessions still show as waiting but nothing rings.
          Rectangle {
            id: bell
            visible: root.bellReady
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(30)
            height: width
            radius: Style.space(6)
            color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, bellMouse.containsMouse ? 0.14 : 0)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.bellOn ? "󰂚" : "󰂛"
              color: root.bar.foreground
              opacity: root.bellOn ? 1 : 0.4
              font.family: root.bar.fontFamily
              font.pixelSize: Style.space(18)
            }

            MouseArea {
              id: bellMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.toggleBell()
            }
          }
        }

        Column {
          visible: root.waiting.length > 0
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: root.waiting.length === 1 ? root.tr("1 session is waiting for you", "1 sesión te está esperando")
              : root.waiting.length + root.tr(" sessions are waiting for you", " sesiones te están esperando")
            color: "#e64553"
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
            font.bold: true
          }

          Repeater {
            model: root.waiting

            Rectangle {
              id: waitItem
              required property var modelData
              width: parent.width
              height: waitText.implicitHeight + Style.space(16)
              radius: Style.space(6)
              color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, waitMouse.containsMouse ? 0.14 : 0.07)

              Column {
                id: waitText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Style.space(10)
                spacing: Style.space(3)

                Text {
                  textFormat: Text.PlainText
                  text: waitItem.modelData.project + "  ·  " + root.waitingSince(waitItem.modelData)
                  color: Qt.darker(root.bar.foreground, 1.4)
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: waitItem.modelData.reason
                  color: root.bar.foreground
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  wrapMode: Text.WordWrap
                }
              }

              MouseArea {
                id: waitMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.goTo(waitItem.modelData)
              }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: text !== ""
          width: parent.width
          text: root.limits.length === 0
            ? String(root.record && (root.record.usageStatusText || root.record.authHelpText) || root.tr("No usage data yet.", "Sin datos de uso todavía."))
            : String(root.record.usageStatusText || "")
          color: "#fab387"
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
        }

        Repeater {
          model: root.limits

          Column {
            id: entry
            required property var modelData
            readonly property real percent: root.percentOf(modelData)
            width: usageColumn.width
            spacing: Style.space(6)

            Rectangle {
              width: parent.width
              height: Style.spacing.hairline
              color: root.bar.foreground
              opacity: 0.12
            }

            Item { width: 1; height: Style.space(4) }

            Text {
              textFormat: Text.PlainText
              text: root.title(entry.modelData.label)
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Row {
              width: parent.width
              spacing: Style.space(12)

              Rectangle {
                id: meter
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - percentText.width - parent.spacing
                height: Style.space(6)
                radius: height / 2
                color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)

                Rectangle {
                  width: Math.max(parent.height, parent.width * Math.min(100, entry.percent) / 100)
                  visible: entry.percent > 0
                  height: parent.height
                  radius: parent.radius
                  color: entry.percent >= 50 ? root.usageColor(entry.percent) : "#d97757"
                }
              }

              Text {
                id: percentText
                textFormat: Text.PlainText
                text: Math.round(entry.percent) + root.tr("% used", "% usado")
                color: root.usageColor(entry.percent)
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
            }

            Text {
              textFormat: Text.PlainText
              text: root.resetText(entry.modelData)
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }
  }
}
