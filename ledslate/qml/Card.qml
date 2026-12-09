import QtQuick

Rectangle {
    property bool selected: false
    color: Theme.panel
    radius: Theme.radius
    border.width: selected ? 2 : 1
    border.color: selected ? Theme.pri : Theme.line
}
