import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

// Padlock next to the indicators. Toggles `bar.locked`, which the Desktops+
// bar reads to refuse widget reordering and bar edge moves. The toggle goes
// through the bar's IPC handler. The state is read straight from shell.json:
// the bar config snapshot widgets get is not refreshed after the toggle, so the
// icon stayed stale until a shell restart. Locked unless set to false.
BarWidget {
  id: root
  moduleName: "desktops-plus.bar-lock"

  property bool locked: true

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var config = JSON.parse(String(text() || "{}"))
        root.locked = !(config.bar && config.bar.locked === false)
      } catch (e) {
        // Half-written file; the next change event brings the full one.
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.locked ? "󰌾" : "󰌿"
    tooltipText: root.locked ? "Unlock Bar Layout" : "Lock Bar Layout"
    dimmed: !root.locked
    opacity: root.locked ? 1 : 0.45
    useActiveColor: false
    fontSize: Style.font.caption
    horizontalMargin: 5
    verticalPadding: 5
    fixedWidth: root.vertical ? -1 : Style.bar.statusSlot
    fixedHeight: root.vertical ? Style.bar.statusSlot : -1
    onPressed: function() {
      // Flip the icon now; the file watch confirms it once shell.json is written.
      root.locked = !root.locked
      if (root.bar) root.bar.run("omarchy-shell -q desktops-plus.bar setLocked " + root.locked)
    }
  }
}
