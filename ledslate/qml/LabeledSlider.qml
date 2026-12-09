import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    id: ls
    property string label: ""
    property int value: 50
    property string suffix: ""
    property int from: 0
    property int to: 100
    property int sliderWidth: 170
    signal moved(int value)
    spacing: 10
    Text {
        text: ls.label
        visible: ls.label !== ""
        color: Theme.tx
        font.family: Theme.font; font.pixelSize: 13
        Layout.fillWidth: true
    }
    Slider {
        id: s
        from: ls.from; to: ls.to; stepSize: 1
        value: ls.value
        Layout.preferredWidth: ls.sliderWidth
        onMoved: ls.moved(Math.round(value))
        background: Rectangle {
            x: s.leftPadding; y: s.topPadding + s.availableHeight / 2 - height / 2
            width: s.availableWidth; height: 4; radius: 2
            color: Theme.track
            Rectangle { width: s.visualPosition * parent.width; height: parent.height; radius: 2; color: Theme.pri }
        }
        handle: Rectangle {
            x: s.leftPadding + s.visualPosition * (s.availableWidth - width)
            y: s.topPadding + s.availableHeight / 2 - height / 2
            width: 16; height: 16; radius: 8
            color: Theme.tx
            border.width: 3; border.color: Theme.pri
        }
    }
    Text {
        text: Math.round(s.value) + ls.suffix
        color: Theme.tx2
        font.family: Theme.font; font.pixelSize: 12
        horizontalAlignment: Text.AlignRight
        Layout.preferredWidth: 38
    }
}
