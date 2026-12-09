import QtQuick

// Live miniature of an effect: a row of LED dots on black (always dark, like the stage)
Rectangle {
    id: prev
    property string effect: "wave"
    property var colors: ["#FF8A1F", "#C2410C", "#FFD84D"]
    property int dots: 9
    property bool running: visible
    color: "#050506"
    radius: 6
    clip: true

    property real time: 0
    Timer {
        interval: 50; repeat: true; running: prev.running
        onTriggered: { prev.time += 0.05; cv.requestPaint() }
    }

    function sample(t) {
        var p = prev.colors;
        if (!p || p.length === 0) return Qt.rgba(1, 1, 1, 1);
        if (p.length === 1) return Qt.color(p[0]);
        t = t - Math.floor(t);
        var f = t * p.length, i = Math.floor(f) % p.length, j = (i + 1) % p.length, k = f - Math.floor(f);
        var a = Qt.color(p[i]), b = Qt.color(p[j]);
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1);
    }

    Canvas {
        id: cv
        anchors.fill: parent
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            var n = prev.dots, w = width, h = height, dx = w / n, t = prev.time;
            var r = Math.min(dx * 0.3, h * 0.22);
            for (var i = 0; i < n; i++) {
                var u = i / n, k = 1.0, c;
                if (prev.effect === "static") c = prev.sample(0);
                else if (prev.effect === "breathing") { k = 0.15 + 0.85 * (0.5 - 0.5 * Math.cos(t * 2.4)); c = prev.sample(t * 0.05); }
                else if (prev.effect === "wave") c = prev.sample(u * 0.8 - t * 0.35);
                else if (prev.effect === "spectrum") c = Qt.hsva((t * 0.15) % 1, 0.95, 1, 1);
                else if (prev.effect === "chase") {
                    var head = ((t * 0.5) % 1) * n, d = head - i; if (d < 0) d += n;
                    var tail = Math.max(3, n * 0.4);
                    k = d < tail ? Math.pow(1 - d / tail, 1.6) : 0.06;
                    c = prev.sample(u);
                }
                else if (prev.effect === "stars") {
                    var s = Math.sin(i * 12.9898 + Math.floor(t * 3 + i) * 78.233) * 43758.5;
                    var v = s - Math.floor(s);
                    c = v > 0.78 ? Qt.color(prev.colors.length > 1 ? prev.colors[1] : "#FFF8E0") : Qt.darker(prev.sample(0), 6);
                }
                else c = prev.sample(0);
                var col = Qt.rgba(c.r * k, c.g * k, c.b * k, 1);
                ctx.shadowColor = col;
                ctx.shadowBlur = r * 1.6;
                ctx.fillStyle = col;
                ctx.beginPath();
                ctx.arc(dx * (i + 0.5), h / 2, r, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }
}
