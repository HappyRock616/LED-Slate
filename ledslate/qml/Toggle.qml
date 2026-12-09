import QtQuick

Rectangle {
    id: tog
    property bool checked: true
    signal toggled(bool value)
    width: 38; height: 22; radius: 11
    color: checked ? Theme.pri : Theme.track
    Behavior on color { ColorAnimation { duration: 120 } }
    Rectangle {
        width: 16; height: 16; radius: 8
        y: 3
        x: tog.checked ? tog.width - width - 3 : 3
        color: tog.checked ? Theme.onPri : Theme.tx2
        Behavior on x { NumberAnimation { duration: 120 } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tog.toggled(!tog.checked)
    }
}
