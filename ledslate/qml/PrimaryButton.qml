import QtQuick

Rectangle {
    id: b
    property string text: ""
    signal clicked()
    implicitWidth: label.implicitWidth + 28
    implicitHeight: 34
    radius: 9
    color: area.pressed ? Qt.darker(Theme.pri, 1.1) : Theme.pri
    Text {
        id: label
        anchors.centerIn: parent
        text: b.text
        color: Theme.onPri
        font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
    }
    MouseArea { id: area; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
