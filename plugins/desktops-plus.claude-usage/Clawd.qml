import QtQuick

// The Claude Code mascot drawn on a pixel grid; the eyes are holes, so the
// bar shows through them.
Item {
  id: root

  property real pixel: 2
  property color color: "#d97757"

  readonly property var cells: [
    [1, 2, 3, 4, 5, 6, 7, 8, 9],
    [1, 2, 4, 5, 6, 8, 9],
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
    [1, 2, 3, 4, 5, 6, 7, 8, 9],
    [2, 4, 6, 8],
    [2, 4, 6, 8]
  ]

  implicitWidth: 11 * pixel
  implicitHeight: cells.length * pixel

  Repeater {
    model: root.cells

    Repeater {
      id: rowRepeater
      required property var modelData
      required property int index
      model: modelData

      Rectangle {
        required property var modelData
        x: modelData * root.pixel
        y: rowRepeater.index * root.pixel
        width: root.pixel
        height: root.pixel
        color: root.color
      }
    }
  }
}
