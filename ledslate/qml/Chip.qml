import QtQuick
import QtQuick.Layouts

Rectangle {
    id: chip
    default property alias content: row.data
    property bool active: false
    signal clicked()
    implicitHeight: 32
    implicitWidth: row.implicitWidth + 24
    radius: height / 2
    color: Theme.panel2
    border.width: 1
    border.color: active ? Theme.pri : Theme.line
    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 8
    }
    MouseArea {
        anchors.fill: parent
        onClicked: chip.clicked()
        cursorShape: Qt.PointingHandCursor
        z: -1
    }
}
