import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "desktops-plus.claude-usage"

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  // Shape contract for shell.summon/hide/toggle routing (Bar.findPanelWidget
  // requires open/close/opened on the bar-widget root).
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false

  function open() {
    if (panelLoader.item && panelLoader.item.openFromHotkey) panelLoader.item.openFromHotkey()
  }

  function close() {
    if (panelLoader.item && panelLoader.item.close) panelLoader.item.close()
  }

  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  readonly property color normalColor: bar ? bar.foreground : "white"
  readonly property string metricsFont: bar ? bar.fontFamily : "monospace"
  readonly property real sessionPercent: panelLoader.item ? panelLoader.item.sessionPercent : NaN
  readonly property real weeklyPercent: panelLoader.item ? panelLoader.item.weeklyPercent : NaN
  readonly property int waitingCount: panelLoader.item ? panelLoader.item.waiting.length : 0

  function usageColor(value) {
    return panelLoader.item ? panelLoader.item.usageColor(value) : normalColor
  }

  function formatPercent(value) {
    if (!isFinite(value)) return "--"
    var rounded = Math.round(value)
    return (rounded < 10 ? "0" : "") + rounded + "%"
  }

  // The open-panel mark spans what is drawn, without the empty space after it.
  readonly property real openPanelIndicatorX: content.x
  readonly property real openPanelIndicatorWidth: content.implicitWidth - trailingSpace.width - content.spacing

  implicitWidth: content.implicitWidth
  implicitHeight: bar ? bar.barSize : 26

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: true
    labelVisible: false
    fixedWidth: content.implicitWidth
    tooltipText: ""

    onPressed: function(b) {
      if (!panelLoader.item) return
      if (b === Qt.MiddleButton) panelLoader.item.refresh()
      else panelLoader.item.toggle()
    }
  }

  Row {
    id: content
    anchors.centerIn: parent
    spacing: 5

    Item {
      anchors.verticalCenter: parent.verticalCenter
      width: clawd.width + (badge.visible ? badge.width * 0.6 : 0)
      height: clawd.height

      Clawd {
        id: clawd
        x: badge.visible ? badge.width * 0.6 : 0
        pixel: Math.max(2, Math.round((root.bar ? root.bar.barSize : 26) * 0.08))
      }

      // How many sessions wait for the user (Panel.waiting). It blinks between red with a white
      // number and black with a red one, to be noticed.
      Rectangle {
        id: badge
        property bool lit: true
        visible: root.waitingCount > 0
        width: Math.max(height, badgeText.implicitWidth + 6)
        height: Math.round((root.bar ? root.bar.barSize : 26) * 0.44)
        radius: height / 2
        color: lit ? "#e64553" : "black"
        border.color: "#e64553"
        border.width: 1
        x: 0
        y: -height * 0.45

        Timer {
          interval: 500
          running: badge.visible
          repeat: true
          onTriggered: badge.lit = !badge.lit
          onRunningChanged: badge.lit = true
        }

        Text {
          id: badgeText
          anchors.centerIn: parent
          text: root.waitingCount > 9 ? "9+" : root.waitingCount
          color: badge.lit ? "white" : "#e64553"
          font.family: root.metricsFont
          font.pixelSize: Math.round(parent.height * 0.72)
          font.bold: true
        }
      }
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: root.formatPercent(root.sessionPercent)
      color: root.usageColor(root.sessionPercent)
      font.family: root.metricsFont
      font.pixelSize: Style.font.body
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: "|"
      color: root.normalColor
      opacity: 0.4
      font.family: root.metricsFont
      font.pixelSize: Style.font.body
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: root.formatPercent(root.weeklyPercent)
      color: root.usageColor(root.weeklyPercent)
      font.family: root.metricsFont
      font.pixelSize: Style.font.body
    }

    Item {
      id: trailingSpace
      width: 9
      height: 1
    }
  }
}
