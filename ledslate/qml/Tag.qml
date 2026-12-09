import QtQuick

Rectangle {
    id: tag
    property string text: ""
    property string kind: ""      // "" neutral, "pri" theme, "warn" attention, "bad" error
    readonly property color fg: kind === "pri" ? Theme.acc : kind === "warn" ? Theme.warn : kind === "bad" ? Theme.bad : Theme.tx2
    implicitWidth: label.implicitWidth + 16
    implicitHeight: 20
    radius: 10
    color: "transparent"
    border.width: 1
    border.color: kind === "" ? Theme.line : Qt.rgba(fg.r, fg.g, fg.b, 0.55)
    Text {
        id: label
        anchors.centerIn: parent
        text: tag.text
        color: tag.fg
        font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Medium
    }
}
