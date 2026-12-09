import QtQuick
import QtQuick.Layouts

// Hue/saturation wheel with a brightness slider. Emits picked(color) while dragging.
ColumnLayout {
    id: wheel
    property color color: "#FF8A1F"
    signal picked(color c)
    spacing: 10

    property real hue: Math.max(0, color.hsvHue)
    property real sat: color.hsvSaturation
    property real val: color.hsvValue

    function emitColor() { wheel.picked(Qt.hsva(hue, sat, val, 1)) }

    Item {
        Layout.preferredWidth: 200; Layout.preferredHeight: 200
        Layout.alignment: Qt.AlignHCenter
        Canvas {
            id: disc
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d");
                var r = width / 2;
                var img = ctx.createImageData(width, height);
                for (var y = 0; y < height; y++) {
                    for (var x = 0; x < width; x++) {
                        var dx = x - r, dy = y - r, d = Math.sqrt(dx * dx + dy * dy);
                        var i = (y * width + x) * 4;
                        if (d > r) { img.data[i + 3] = 0; continue; }
                        var h = (Math.atan2(dy, dx) / (2 * Math.PI) + 1) % 1, s = d / r;
                        var c = Qt.hsva(h, s, 1, 1);
                        img.data[i] = c.r * 255; img.data[i + 1] = c.g * 255; img.data[i + 2] = c.b * 255; img.data[i + 3] = 255;
                    }
                }
                ctx.drawImage(img, 0, 0);
            }
        }
        Rectangle {
            width: 16; height: 16; radius: 8
            color: "transparent"; border.width: 3; border.color: "white"
            x: disc.width / 2 + Math.cos(wheel.hue * 2 * Math.PI) * wheel.sat * disc.width / 2 - 8
            y: disc.height / 2 + Math.sin(wheel.hue * 2 * Math.PI) * wheel.sat * disc.height / 2 - 8
        }
        MouseArea {
            anchors.fill: parent
            function pick(mx, my) {
                var r = width / 2, dx = mx - r, dy = my - r;
                wheel.hue = (Math.atan2(dy, dx) / (2 * Math.PI) + 1) % 1;
                wheel.sat = Math.min(1, Math.sqrt(dx * dx + dy * dy) / r);
                wheel.emitColor();
            }
            onPressed: (m) => pick(m.x, m.y)
            onPositionChanged: (m) => pick(m.x, m.y)
        }
    }
    LabeledSlider {
        label: "Brightness"
        value: Math.round(wheel.val * 100)
        suffix: "%"
        sliderWidth: 120
        onMoved: (v) => { wheel.val = v / 100; wheel.emitColor() }
    }
}
