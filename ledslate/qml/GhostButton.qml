import QtQuick

Rectangle {
    id: b
    property string text: ""
    property color textColor: Theme.tx
    signal clicked()
    implicitWidth: label.implicitWidth + 28
    implicitHeight: 34
    radius: 9
    color: area.containsMouse ? Theme.panel2 : "transparent"
    border.width: 1
    border.color: Theme.line
    Text {
        id: label
        anchors.centerIn: parent
        text: b.text
        color: b.textColor
        font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
