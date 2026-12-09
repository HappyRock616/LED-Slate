import QtQuick

Rectangle {
    id: nav
    property string label: ""
    property string glyph: ""      // SVG path data, 24x24 viewBox
    property bool active: false
    signal clicked()
    width: 64; height: 58; radius: 10
    color: active ? Theme.panel2 : "transparent"
    readonly property color fg: active ? Theme.acc : (area.containsMouse ? Theme.tx : Theme.tx2)
    Canvas {
        id: icon
        width: 24; height: 24
        anchors.horizontalCenter: parent.horizontalCenter
        y: 9
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            ctx.strokeStyle = nav.fg;
            ctx.lineWidth = 1.7;
            ctx.lineCap = "round"; ctx.lineJoin = "round";
            ctx.path = nav.glyph;
            ctx.stroke();
        }
        Connections { target: nav; function onFgChanged() { icon.requestPaint() } }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 37
        text: nav.label
        color: nav.fg
        font.family: Theme.font; font.pixelSize: 11
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nav.clicked() }
}
