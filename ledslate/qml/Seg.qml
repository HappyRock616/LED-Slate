import QtQuick
import QtQuick.Layouts

// Segmented control: model = [{ value, label }], current = selected value
Rectangle {
    id: seg
    property var model: []
    property var current
    property bool onStage: false
    signal picked(var value)
    implicitWidth: row.implicitWidth + 6
    implicitHeight: 32
    radius: 9
    color: onStage ? "#16181C" : Theme.panel2
    border.width: 1
    border.color: onStage ? "#2A2D33" : Theme.line
    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: seg.model
            Rectangle {
                required property var modelData
                readonly property bool isOn: seg.current === modelData.value
                implicitWidth: lbl.implicitWidth + 22
                implicitHeight: 26
                radius: 7
                color: isOn ? (seg.onStage ? "#2A2E36" : Theme.panel) : "transparent"
                Text {
                    id: lbl
                    anchors.centerIn: parent
                    text: modelData.label
                    color: isOn ? (seg.onStage ? "#F1EFE8" : Theme.tx) : (seg.onStage ? "#9A9890" : Theme.tx2)
                    font.family: Theme.font; font.pixelSize: 12
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: seg.picked(modelData.value) }
            }
        }
    }
}
