import QtQuick
import QtQuick.Layouts
import LedSlate

// The case drawing shared by the Devices tab (editable: drop parts and headers, move, resize)
// and the Lighting tab (read-only, live LED colours). Data lives in CaseSetup.
Item {
    id: cv

    property bool editable: false
    property bool identifyColors: false        // draw each header's identify colour instead of live colours
    property int selectedId: -1
    readonly property real aspect: CaseSetup.aspect
    readonly property int rev: CaseSetup.revision

    readonly property real caseW: Math.max(10, Math.min(width - 24, (height - 16) * aspect))
    readonly property real caseH: caseW / aspect
    readonly property alias caseBox: box

    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
    readonly property var dummy: ({ id: -2, kind: "strip", shape: "line", x1: 0, y1: 0, x2: 0, y2: 0, r: 0, n: 1, zone: "" })

    // Points of a shape, n of them, in case coordinates (0..1)
    function shapePoint(e, i, n) {
        if (e.shape === "ring") {
            var a = 2 * Math.PI * i / Math.max(1, n) - Math.PI / 2;
            return { x: e.x1 + e.x2 * Math.cos(a), y: e.y1 + e.x2 * aspect * Math.sin(a) };
        }
        if (e.shape === "fans") {
            var fans = Math.max(1, e.n), f = i * fans / Math.max(1, n), k = Math.min(fans - 1, Math.floor(f));
            var t = fans > 1 ? k / (fans - 1) : 0;
            var b = 2 * Math.PI * (f - k) - Math.PI / 2;
            return { x: e.x1 + (e.x2 - e.x1) * t + e.r * Math.cos(b), y: e.y1 + (e.y2 - e.y1) * t + e.r * aspect * Math.sin(b) };
        }
        var u = n > 1 ? i / (n - 1) : 0.5;
        return { x: e.x1 + (e.x2 - e.x1) * u, y: e.y1 + (e.y2 - e.y1) * u };
    }
    function bounds(e) {
        var r = e.shape === "ring" ? e.x2 : (e.shape === "fans" ? e.r : 0);
        var x2 = e.shape === "ring" ? e.x1 : e.x2, y2 = e.shape === "ring" ? e.y1 : e.y2;
        var pad = e.shape === "line" ? 0.02 : 0;
        return {
            l: Math.min(e.x1, x2) - r - pad, t: Math.min(e.y1, y2) - r * aspect - pad * aspect,
            r: Math.max(e.x1, x2) + r + pad, b: Math.max(e.y1, y2) + r * aspect + pad * aspect
        };
    }

    Item {
        id: box
        x: (cv.width - width) / 2; y: (cv.height - height) / 2
        width: cv.caseW; height: cv.caseH
        function px(v) { return v * width }
        function py(v) { return v * height }

        // ---------------------------------------------------- outline
        Rectangle { anchors.fill: parent; radius: 16; color: "#101216"; border.width: 2; border.color: "#2A2E36" }
        Loader {
            anchors.fill: parent
            sourceComponent: CaseSetup.outline === "dual" ? dualOutline : (CaseSetup.outline === "tower" ? towerOutline : null)
        }

        MouseArea { anchors.fill: parent; enabled: cv.editable; onPressed: cv.selectedId = -1 }

        // new parts dropped from the palette
        DropArea {
            anchors.fill: parent
            enabled: cv.editable
            keys: ["shape"]
            onDropped: (drop) => {
                cv.selectedId = CaseSetup.add(drop.source.kind, cv.clamp(drop.x / box.width, 0.05, 0.95), cv.clamp(drop.y / box.height, 0.05, 0.95));
            }
        }

        // ---------------------------------------------------- parts
        Repeater {
            model: CaseSetup.fixtures.length
            delegate: Item {
                id: part
                required property int index
                // the live object in CaseSetup.fixtures (edits go straight into it)
                readonly property var f: { cv.rev; return CaseSetup.fixtures[index] || cv.dummy }
                readonly property var e: f
                readonly property string zone: { cv.rev; return f.zone }
                readonly property bool assigned: zone !== ""
                readonly property color tint: assigned ? CaseSetup.colorFor(zone) : "#3A404C"
                readonly property bool selected: cv.selectedId === part.f.id
                readonly property var bb: { cv.rev; var b = cv.bounds(part.f); return Qt.rect(box.px(b.l), box.py(b.t), box.px(b.r - b.l), box.py(b.b - b.t)) }
                anchors.fill: parent

                // decoration by kind
                Repeater {
                    model: part.e.shape === "ring" ? 1 : (part.e.shape === "fans" ? Math.max(1, part.e.n) : 0)
                    Item {
                        required property int index
                        readonly property real rr: part.e.shape === "ring" ? part.e.x2 : part.e.r
                        readonly property real t: part.e.shape === "fans" && part.e.n > 1 ? index / (part.e.n - 1) : 0
                        readonly property real cx: part.e.shape === "ring" ? part.e.x1 : part.e.x1 + (part.e.x2 - part.e.x1) * t
                        readonly property real cy: part.e.shape === "ring" ? part.e.y1 : part.e.y1 + (part.e.y2 - part.e.y1) * t
                        width: box.px(rr * 2.2); height: width
                        x: box.px(cx) - width / 2; y: box.py(cy) - height / 2
                        Rectangle {
                            anchors.fill: parent; radius: width / 2; color: "#14171C"
                            border.width: part.assigned && cv.identifyColors ? 2 : 1
                            border.color: part.assigned && cv.identifyColors ? part.tint : "#2E333D"
                        }
                        Rectangle {
                            anchors.centerIn: parent; width: parent.width * (part.e.kind === "pump" ? 0.62 : 0.3); height: width; radius: width / 2
                            color: "#1A1D23"; border.width: 1; border.color: "#2E333D"
                        }
                    }
                }
                Rectangle {        // GPU card, RAM stick, strip track, logo plate
                    visible: part.e.shape === "line"
                    readonly property real th: part.e.kind === "gpu" ? box.py(0.07) : (part.e.kind === "ram" ? box.px(0.022) : box.px(0.014))
                    x: Math.min(box.px(part.e.x1), box.px(part.e.x2)) - th / 2
                    y: Math.min(box.py(part.e.y1), box.py(part.e.y2)) - th / 2
                    width: Math.abs(box.px(part.e.x2) - box.px(part.e.x1)) + th
                    height: Math.abs(box.py(part.e.y2) - box.py(part.e.y1)) + th
                    radius: Math.min(width, height) / 2.5
                    color: part.e.kind === "gpu" ? "#181B22" : "#15181D"
                    border.width: part.assigned && cv.identifyColors ? 2 : 1
                    border.color: part.assigned && cv.identifyColors ? part.tint : "#2E333D"
                }

                // placeholder LEDs on parts nobody drives yet
                Repeater {
                    model: part.assigned ? 0 : (part.e.shape === "fans" ? 10 * Math.max(1, part.e.n) : (part.e.shape === "ring" ? 12 : 8))
                    Rectangle {
                        required property int index
                        readonly property var p: { cv.rev; return cv.shapePoint(part.e, index, part.e.shape === "fans" ? 10 * Math.max(1, part.e.n) : (part.e.shape === "ring" ? 12 : 8)) }
                        width: 4; height: 4; radius: 2
                        x: box.px(p.x) - 2; y: box.py(p.y) - 2
                        color: "#3A404C"
                    }
                }

                // selection, header drop target, label
                Rectangle {
                    visible: part.selected || headerDrop.containsDrag
                    x: part.bb.x - 8; y: part.bb.y - 8; width: part.bb.width + 16; height: part.bb.height + 16
                    radius: 10; color: headerDrop.containsDrag ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.03)
                    border.width: headerDrop.containsDrag ? 2 : 1
                    border.color: headerDrop.containsDrag && headerDrop.drag.source ? headerDrop.drag.source.tint : Theme.pri
                }
                DropArea {
                    id: headerDrop
                    enabled: cv.editable
                    keys: ["header"]
                    x: part.bb.x - 8; y: part.bb.y - 8; width: part.bb.width + 16; height: part.bb.height + 16
                    onDropped: (drop) => { CaseSetup.assign(part.f.id, drop.source.key); cv.selectedId = part.f.id }
                }
                Rectangle {
                    visible: cv.editable && (part.assigned || part.selected)
                    // fans: in the middle of the fan(s); strips: below (or above near the bottom edge)
                    readonly property bool inside: part.e.shape !== "line"
                    x: Math.max(0, Math.min(box.width - width, part.bb.x + part.bb.width / 2 - width / 2))
                    y: inside ? part.bb.y + part.bb.height / 2 - height / 2
                              : (part.bb.y + part.bb.height + 6 > box.height - 22 ? part.bb.y - 26 : part.bb.y + part.bb.height + 6)
                    height: 20; width: lbl.implicitWidth + 24; radius: 10
                    color: "#1B1E25"; border.width: 1; border.color: part.assigned ? part.tint : "#2E333D"
                    Rectangle { x: 7; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: part.tint }
                    Text {
                        id: lbl
                        x: 19; anchors.verticalCenter: parent.verticalCenter
                        text: {
                            cv.rev;
                            if (!part.assigned) return "Drop a header here";
                            var h = CaseSetup.header(part.zone), sg = CaseSetup.segmentOf(part.f.id);
                            if (!h) return Backend.detecting ? "header not found yet…" : "header not found";
                            var name = h.zone;
                            if (sg && CaseSetup.isSplit(part.zone)) name += "  ·  split  ·  " + sg.count + " LEDs";
                            else if (sg && sg.of > 1) name += "  ·  " + (sg.index + 1) + " of " + sg.of + "  ·  " + sg.count + " LEDs";
                            else if (sg && part.f.leds > 0) name += "  ·  " + sg.count + " LEDs";
                            return name;
                        }
                        color: "#E6E4DD"; font.family: Theme.font; font.pixelSize: 10
                    }
                }

                // move
                MouseArea {
                    enabled: cv.editable
                    x: part.bb.x - 6; y: part.bb.y - 6; width: part.bb.width + 12; height: part.bb.height + 12
                    cursorShape: cv.editable ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                    property point start
                    property var orig
                    onPressed: (mouse) => {
                        cv.selectedId = part.f.id;
                        start = mapToItem(box, mouse.x, mouse.y);
                        orig = JSON.parse(JSON.stringify(part.f));
                    }
                    onPositionChanged: (mouse) => {
                        if (!pressed) return;
                        var p = mapToItem(box, mouse.x, mouse.y);
                        var dx = (p.x - start.x) / box.width, dy = (p.y - start.y) / box.height;
                        var e = part.f;
                        e.x1 = cv.clamp(orig.x1 + dx, 0, 1); e.y1 = cv.clamp(orig.y1 + dy, 0, 1);
                        if (e.shape !== "ring") { e.x2 = cv.clamp(orig.x2 + dx, 0, 1); e.y2 = cv.clamp(orig.y2 + dy, 0, 1); }
                        CaseSetup.revision++;
                    }
                    onReleased: CaseSetup.changed()
                }
                // handles: ends of strips and fan rows, edge of a fan (size)
                Repeater {
                    model: part.selected && cv.editable ? (part.e.shape === "ring" ? 1 : 2) : 0
                    Rectangle {
                        id: handle
                        required property int index
                        readonly property point p: {
                            cv.rev;
                            var e = part.f;
                            // fan size handle at the lower right, clear of the label in the middle
                            if (e.shape === "ring") return Qt.point(box.px(e.x1 + e.x2 * 0.7071), box.py(e.y1 + e.x2 * CaseSetup.aspect * 0.7071));
                            return index === 0 ? Qt.point(box.px(e.x1), box.py(e.y1)) : Qt.point(box.px(e.x2), box.py(e.y2));
                        }
                        width: 14; height: 14; radius: 7
                        x: p.x - 7; y: p.y - 7
                        color: Theme.pri; border.width: 2; border.color: "#0E0F12"
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -6
                            cursorShape: Qt.SizeAllCursor
                            onPositionChanged: (mouse) => {
                                if (!pressed) return;
                                var q = mapToItem(box, mouse.x, mouse.y);
                                var nx = cv.clamp(q.x / box.width, 0, 1), ny = cv.clamp(q.y / box.height, 0, 1);
                                var e = part.f;
                                if (e.shape === "ring") {
                                    var dx = nx - e.x1, dy = (ny - e.y1) / CaseSetup.aspect;
                                    e.x2 = cv.clamp(Math.sqrt(dx * dx + dy * dy), 0.02, 0.3);
                                }
                                else if (handle.index === 0) { e.x1 = nx; e.y1 = ny; }
                                else { e.x2 = nx; e.y2 = ny; }
                                CaseSetup.revision++;
                            }
                            onReleased: CaseSetup.changed()
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------- LEDs of every placed header
        Repeater {
            model: Backend.devices
            delegate: Item {
                id: dev
                required property string deviceKey
                required property var zones
                required property var ledColors
                anchors.fill: parent
                Repeater {
                    model: dev.zones
                    delegate: Item {
                        id: zone
                        required property var modelData
                        required property int index
                        readonly property string key: dev.deviceKey + "/" + index
                        // one slice of the header's LEDs per part it lights, in chain order
                        readonly property var segs: { cv.rev; return CaseSetup.segmentsFor(key) }
                        readonly property color ident: { cv.rev; return CaseSetup.colorFor(key) }
                        readonly property int real: { cv.rev; return CaseSetup.realLeds(key) }      // white end marker, as on the PC
                        anchors.fill: parent
                        Repeater {
                            model: zone.segs.length
                            delegate: Item {
                                id: seg
                                required property int index
                                readonly property var s: zone.segs[index] || { f: cv.dummy, start: 0, count: 0 }
                                readonly property var e: s.f
                                readonly property int count: s.count
                                readonly property int shown: Math.min(count, e.shape === "fans" ? 24 * Math.max(1, e.n) : (e.shape === "ring" ? 48 : 60))
                                anchors.fill: parent
                                Repeater {
                                    model: seg.shown
                                    Rectangle {
                                        required property int index
                                        readonly property var p: { cv.rev; return cv.shapePoint(seg.e, index, seg.shown) }
                                        readonly property real size: Math.max(4, Math.min(9, box.width / 95))
                                        readonly property int local: seg.s.start + (index === seg.shown - 1 ? seg.count - 1 : Math.floor(index * seg.count / Math.max(1, seg.shown)))
                                        readonly property int led: zone.modelData.start + local
                                        readonly property bool endMarker: zone.real < zone.modelData.leds && local === zone.real - 1
                                        width: size; height: size; radius: size / 2
                                        x: box.px(p.x) - size / 2; y: box.py(p.y) - size / 2
                                        color: cv.identifyColors ? (endMarker ? (Qt.colorEqual(zone.ident, "white") ? "#FF0000" : "#FFFFFF") : zone.ident)
                                                                 : (led < dev.ledColors.length ? dev.ledColors[led] : "#222")
                                        border.width: cv.identifyColors && endMarker ? 2 : 0
                                        border.color: "#0E0F12"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ outlines
    Component {
        id: dualOutline
        Item {
            Rectangle { x: box.px(0.775); y: box.py(0.02); width: 2; height: box.py(0.96); color: "#20242B" }
            Rectangle { x: box.px(0.05); y: box.py(0.06); width: box.px(0.62); height: box.py(0.52); radius: 6; color: "#14171C"; border.width: 1; border.color: "#232831" }
            Rectangle { x: box.px(0.265); y: box.py(0.16); width: box.px(0.09); height: box.px(0.09); radius: 6; color: "#191C23"; border.width: 1; border.color: "#2A303A" }
            Repeater {
                model: 4
                Rectangle { required property int index; x: box.px(0.425 + 0.02 * index); y: box.py(0.11); width: Math.max(3, box.px(0.012)); height: box.py(0.24); radius: 2; color: "#181B22"; border.width: 1; border.color: "#252A33" }
            }
            Rectangle { x: box.px(0.07); y: box.py(0.57); width: box.px(0.66); height: box.py(0.13); radius: 6; color: "#16191F"; border.width: 1; border.color: "#252A33" }
            Repeater {
                model: [{ x: 0.87, y: 0.19 }, { x: 0.87, y: 0.48 }, { x: 0.87, y: 0.77 }, { x: 0.20, y: 0.86 }, { x: 0.42, y: 0.86 }, { x: 0.64, y: 0.86 }]
                Rectangle {
                    required property var modelData
                    width: box.px(0.19); height: width; radius: width / 2
                    x: box.px(modelData.x) - width / 2; y: box.py(modelData.y) - height / 2
                    color: "transparent"; border.width: 1; border.color: "#1E2228"
                }
            }
            Text { x: box.px(0.80); y: box.py(0.025); text: "SIDE"; color: "#454B57"; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 2 }
            Text { x: box.px(0.05); y: box.py(0.735); text: "BOTTOM"; color: "#454B57"; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 2 }
        }
    }
    Component {
        id: towerOutline
        Item {
            Rectangle { x: box.px(0.13); y: box.py(0.12); width: box.px(0.58); height: box.py(0.62); radius: 6; color: "#14171C"; border.width: 1; border.color: "#232831" }
            Rectangle { x: box.px(0.285); y: box.py(0.21); width: box.px(0.09); height: box.px(0.09); radius: 6; color: "#191C23"; border.width: 1; border.color: "#2A303A" }
            Rectangle { x: box.px(0.15); y: box.py(0.60); width: box.px(0.54); height: box.py(0.12); radius: 6; color: "#16191F"; border.width: 1; border.color: "#252A33" }
            Rectangle { x: box.px(0.02); y: box.py(0.80); width: box.px(0.96); height: box.py(0.18); radius: 8; color: "#13151A"; border.width: 1; border.color: "#22262E" }
            Text { x: box.px(0.42); y: box.py(0.87); text: "PSU"; color: "#3A3F49"; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 2 }
            Repeater {
                model: [{ x: 0.88, y: 0.20, r: 0.08 }, { x: 0.88, y: 0.45, r: 0.08 }, { x: 0.88, y: 0.70, r: 0.08 }, { x: 0.36, y: 0.075, r: 0.055 }, { x: 0.56, y: 0.075, r: 0.055 }, { x: 0.07, y: 0.22, r: 0.055 }]
                Rectangle {
                    required property var modelData
                    width: box.px(modelData.r * 2.2); height: width; radius: width / 2
                    x: box.px(modelData.x) - width / 2; y: box.py(modelData.y) - height / 2
                    color: "transparent"; border.width: 1; border.color: "#1E2228"
                }
            }
            Text { x: box.px(0.84); y: box.py(0.03); text: "FRONT"; color: "#454B57"; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 2 }
            Text { x: box.px(0.03); y: box.py(0.03); text: "REAR"; color: "#454B57"; font.family: Theme.font; font.pixelSize: 10; font.letterSpacing: 2 }
        }
    }
}
