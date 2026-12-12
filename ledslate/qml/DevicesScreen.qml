import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LedSlate

// Devices: set up the case (outline, parts, which header lights which part) and the device list.
// While this screen is open, every header on the real PC glows in its own constant colour.
Item {
    id: screen

    property string view: "setup"
    property bool dragging: false                       // a part or header is held: side panels don't scroll
    readonly property bool identifyOn: visible && Window.window !== null && Window.window.visible
    onIdentifyOnChanged: CaseSetup.setIdentify(identifyOn)

    // ------------------------------------------------------------ drag and drop
    Rectangle {
        id: proxy
        property string kind: ""
        property string key: ""
        property color tint: Theme.pri
        property string label: ""
        z: 1000
        visible: Drag.active
        Drag.active: screen.activeSource !== null && screen.activeSource.drag.active
        width: proxyRow.implicitWidth + 20; height: 30; radius: 15
        color: "#1B1E25"; border.width: 2; border.color: tint
        Drag.hotSpot.x: width / 2; Drag.hotSpot.y: height / 2
        Row {
            id: proxyRow
            anchors.centerIn: parent
            spacing: 8
            Rectangle { width: 12; height: 12; radius: 6; color: proxy.tint; anchors.verticalCenter: parent.verticalCenter }
            Text { text: proxy.label; color: "#F1EFE8"; font.family: Theme.font; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // Qt's standard pattern: the MouseArea drags the proxy chip, the chip carries the drag
    property var activeSource: null
    component DragSource: MouseArea {
        id: src
        property var dragKeys: []
        property string kind: ""
        property string key: ""
        property color tint: Theme.pri
        property string label: ""
        cursorShape: Qt.OpenHandCursor
        preventStealing: true
        drag.target: proxy
        drag.threshold: 6
        onPressed: (mouse) => {
            var p = mapToItem(screen, mouse.x, mouse.y);
            proxy.kind = src.kind; proxy.key = src.key; proxy.tint = src.tint; proxy.label = src.label;
            proxy.Drag.keys = src.dragKeys;
            proxy.x = p.x - proxy.width / 2; proxy.y = p.y - proxy.height / 2;
            screen.activeSource = src;
            screen.dragging = true;
        }
        onCanceled: { screen.activeSource = null; screen.dragging = false }
        onReleased: {
            if (proxy.Drag.active)
                proxy.Drag.drop();
            screen.activeSource = null;
            screen.dragging = false;
        }
    }

    // small drawings for the parts palette
    component PartGlyph: Item {
        id: g
        property string kind
        implicitWidth: 46; implicitHeight: 30
        Repeater {
            model: g.kind === "fan" ? 1 : (g.kind === "fanrow" ? 3 : (g.kind === "pump" ? 1 : 0))
            Rectangle {
                required property int index
                readonly property real d: g.kind === "fanrow" ? 14 : (g.kind === "pump" ? 18 : 24)
                width: d; height: d; radius: d / 2
                x: g.kind === "fanrow" ? 1 + index * 15 : (g.width - d) / 2; y: (g.height - d) / 2
                color: "transparent"; border.width: 2; border.color: Theme.pri
                Rectangle { anchors.centerIn: parent; width: parent.width * 0.3; height: width; radius: width / 2; color: Theme.pri; opacity: 0.6 }
            }
        }
        Rectangle {
            visible: g.kind === "strip" || g.kind === "gpu" || g.kind === "ram" || g.kind === "spot"
            anchors.centerIn: parent
            width: g.kind === "ram" ? 6 : (g.kind === "spot" ? 14 : (g.kind === "gpu" ? 42 : 40))
            height: g.kind === "ram" ? 26 : (g.kind === "gpu" ? 14 : (g.kind === "spot" ? 10 : 5))
            radius: 3; color: g.kind === "gpu" ? "transparent" : Theme.pri
            border.width: g.kind === "gpu" ? 2 : 0; border.color: Theme.pri
            Rectangle { visible: g.kind === "gpu"; anchors.bottom: parent.bottom; anchors.bottomMargin: 2; anchors.horizontalCenter: parent.horizontalCenter; width: parent.width - 8; height: 3; radius: 1.5; color: Theme.pri }
        }
    }

    component StepButton: Rectangle {
        id: sb
        property string label
        signal clicked()
        implicitWidth: 26; implicitHeight: 26; radius: 7
        color: sbm.containsMouse ? "#2A2E36" : "#22252C"
        border.width: 1; border.color: "#2E333D"
        Text { anchors.centerIn: parent; text: sb.label; color: "#F1EFE8"; font.family: Theme.font; font.pixelSize: 13 }
        property bool repeat: false              // hold to repeat (LED counts)
        MouseArea {
            id: sbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onPressed: sb.clicked()
            onReleased: sbr.ticks = 0
            Timer {
                id: sbr
                property int ticks: 0
                running: sb.repeat && sbm.pressed
                interval: ticks === 0 ? 450 : 70          // a short click is one step, holding repeats
                repeat: true
                onTriggered: { ticks++; sb.clicked() }
            }
        }
    }

    component StepTitle: RowLayout {
        id: st
        property string num
        property string title
        spacing: 8
        Rectangle {
            implicitWidth: 22; implicitHeight: 22; radius: 11; color: Theme.pri
            Text { anchors.centerIn: parent; text: st.num; color: "#0E0F12"; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Bold }
        }
        Text { text: st.title; color: Theme.tx; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
    }

    // ------------------------------------------------------------ layout
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 60; color: "transparent"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 20; spacing: 12
                Text { text: "Devices"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
                Chip {
                    Rectangle { width: 8; height: 8; radius: 4; color: Backend.detecting ? Theme.warn : Theme.pri }
                    Text {
                        text: Backend.detecting ? "Scanning… " + Backend.detectionPercent + "%" : Backend.devices.count + " found"
                        color: Theme.tx; font.family: Theme.font; font.pixelSize: 13
                    }
                }
                Seg {
                    model: [{ value: "setup", label: "Case setup" }, { value: "list", label: "Device list" }]
                    current: screen.view
                    onPicked: (v) => screen.view = v
                }
                Item { Layout.fillWidth: true }
                GhostButton { objectName: "hardwareSetupsButton"; text: "Hardware setups"; onClicked: hwDialog.open() }
                PrimaryButton { text: "Rescan"; onClicked: Backend.rescan() }
            }
        }

        // ======================================================== case setup
        RowLayout {
            visible: screen.view === "setup"
            Layout.fillWidth: true; Layout.fillHeight: true
            spacing: 0

            // ---------------------------------------------- 1 case, 2 parts
            Flickable {
                Layout.preferredWidth: 236; Layout.fillHeight: true
                contentHeight: left.implicitHeight + 32
                clip: true
                interactive: !screen.dragging
                ColumnLayout {
                    id: left
                    x: 16; y: 16; width: parent.width - 32
                    spacing: 10
                    StepTitle { num: "1"; title: "Case outline" }
                    Repeater {
                        model: CaseSetup.outlines
                        Card {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: oc.implicitHeight + 18
                            selected: CaseSetup.outline === modelData.value
                            ColumnLayout {
                                id: oc
                                x: 10; y: 9; width: parent.width - 20
                                spacing: 2
                                Text { text: modelData.label; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Text { text: modelData.note; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: CaseSetup.setOutline(modelData.value) }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        GhostButton { text: "Add usual parts"; enabled: CaseSetup.outline !== "plain"; onClicked: CaseSetup.fillPreset() }
                        GhostButton { text: "Clear"; textColor: Theme.bad; onClicked: clearConfirm.open() }
                    }

                    Item { implicitHeight: 6 }
                    StepTitle { num: "2"; title: "Parts" }
                    Text { text: "Drag each part in your PC onto the case."; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2; rowSpacing: 8; columnSpacing: 8
                        uniformCellWidths: true
                        Repeater {
                            model: CaseSetup.kinds
                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 66
                                radius: 10; color: tile.containsMouse ? Theme.panel : Theme.panel2
                                border.width: 1; border.color: Theme.line
                                PartGlyph { kind: modelData.kind; anchors.horizontalCenter: parent.horizontalCenter; y: 9 }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 44; text: modelData.label; color: Theme.tx; font.family: Theme.font; font.pixelSize: 11 }
                                DragSource {
                                    id: tile
                                    objectName: "part_" + modelData.kind
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    dragKeys: ["shape"]
                                    kind: modelData.kind
                                    label: modelData.label
                                    tint: Theme.pri
                                }
                            }
                        }
                    }
                }
            }
            Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Theme.line }

            // ---------------------------------------------- the case
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                color: Theme.stage
                clip: true
                CaseCanvas {
                    id: canvas
                    objectName: "setupCanvas"
                    anchors.fill: parent
                    anchors.topMargin: 100; anchors.bottomMargin: 40
                    editable: true
                    identifyColors: true
                }

                // Saved parts whose headers aren't detected yet (start-up) or are gone: say so, instead of
                // looking like the setup was lost
                Rectangle {
                    objectName: "waitingBanner"
                    readonly property string msg: { CaseSetup.revision; Backend.detecting; Backend.detectionPercent; return CaseSetup.waitingText() }
                    visible: msg !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top; anchors.topMargin: canvas.anchors.topMargin + 6
                    width: Math.min(parent.width - 40, 560); height: waitText.implicitHeight + 16
                    radius: 8; color: "#2A2414"; border.width: 1; border.color: Theme.warn
                    z: 20
                    Text {
                        id: waitText
                        x: 12; y: 8; width: parent.width - 24
                        text: parent.msg; wrapMode: Text.WordWrap
                        color: "#F1EFE8"; font.family: Theme.font; font.pixelSize: 12
                    }
                }

                // toolbar for the selected part
                Rectangle {
                    id: partBar
                    readonly property var part: { CaseSetup.revision; return CaseSetup.fixture(canvas.selectedId) }
                    visible: part !== null
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.top; anchors.topMargin: 12
                    height: barCol.implicitHeight + 14; width: barCol.implicitWidth + 20
                    radius: 10; color: "#1B1E25"; border.width: 1; border.color: "#2A2E36"
                    ColumnLayout {
                    id: barCol
                    anchors.centerIn: parent
                    spacing: 6
                    RowLayout {
                        id: barRow
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        Text { text: partBar.part ? CaseSetup.kindLabel(partBar.part.kind) : ""; color: "#F1EFE8"; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Rectangle {
                            id: chip
                            readonly property var h: partBar.part && partBar.part.zone ? CaseSetup.header(partBar.part.zone) : null
                            implicitHeight: 24; implicitWidth: hl.implicitWidth + (h ? 46 : 18); radius: 12
                            color: "#22252C"; border.width: 1; border.color: h ? h.color : "#3A404C"
                            Rectangle { visible: chip.h !== null; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: chip.h ? chip.h.color : "transparent" }
                            Text { id: hl; x: chip.h ? 24 : 9; anchors.verticalCenter: parent.verticalCenter; text: chip.h ? chip.h.zone : "No header yet"; color: "#C9C7C0"; font.family: Theme.font; font.pixelSize: 11 }
                            Text {
                                visible: chip.h !== null
                                anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                text: "×"; color: "#9A9890"; font.pixelSize: 14
                                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: CaseSetup.unassign(canvas.selectedId) }
                            }
                        }
                        Row {
                            visible: partBar.part !== null && partBar.part.shape === "fans"
                            spacing: 4
                            StepButton { label: "−"; onClicked: { partBar.part.n = Math.max(1, partBar.part.n - 1); CaseSetup.changed() } }
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 46; horizontalAlignment: Text.AlignHCenter; text: (partBar.part ? partBar.part.n : 0) + " fans"; color: "#C9C7C0"; font.family: Theme.font; font.pixelSize: 12 }
                            StepButton { label: "+"; onClicked: { partBar.part.n = Math.min(8, partBar.part.n + 1); CaseSetup.changed() } }
                        }
                        Row {
                            visible: partBar.part !== null && partBar.part.shape !== "line"
                            spacing: 4
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Size"; color: "#9A9890"; font.family: Theme.font; font.pixelSize: 12; rightPadding: 2 }
                            StepButton {
                                label: "−"
                                onClicked: { var p = partBar.part; if (p.shape === "ring") p.x2 = Math.max(0.02, p.x2 - 0.01); else p.r = Math.max(0.03, p.r - 0.01); CaseSetup.changed() }
                            }
                            StepButton {
                                label: "+"
                                onClicked: { var p = partBar.part; if (p.shape === "ring") p.x2 = Math.min(0.3, p.x2 + 0.01); else p.r = Math.min(0.15, p.r + 0.01); CaseSetup.changed() }
                            }
                        }
                        GhostButton { text: "Remove"; textColor: Theme.bad; onClicked: { CaseSetup.remove(canvas.selectedId); canvas.selectedId = -1 } }
                    }
                    // the header this part is on: how it's wired and how many LEDs it really drives
                    RowLayout {
                        id: hdrRow
                        readonly property string key: partBar.part && partBar.part.zone ? partBar.part.zone : ""
                        readonly property bool split: { CaseSetup.revision; return key !== "" && CaseSetup.isSplit(key) }
                        readonly property int real: { CaseSetup.revision; return key !== "" ? CaseSetup.realLeds(key) : 0 }
                        readonly property int slots: chip.h ? chip.h.leds : 0
                        visible: key !== ""
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        Seg {
                            onStage: true
                            model: [ { value: false, label: "Chained" }, { value: true, label: "Split" } ]
                            current: hdrRow.split
                            onPicked: (v) => CaseSetup.setSplit(hdrRow.key, v)
                        }
                        Row {
                            spacing: 4
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Header LEDs"; color: "#9A9890"; font.family: Theme.font; font.pixelSize: 12; rightPadding: 2 }
                            StepButton { label: "−"; repeat: true; onClicked: CaseSetup.setReal(hdrRow.key, Math.max(1, hdrRow.real - 1)) }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; width: 66; horizontalAlignment: Text.AlignHCenter
                                text: hdrRow.real < hdrRow.slots ? hdrRow.real + " of " + hdrRow.slots : "all " + hdrRow.slots
                                color: hdrRow.real < hdrRow.slots ? "#F1EFE8" : "#C9C7C0"; font.family: Theme.font; font.pixelSize: 12
                            }
                            StepButton { label: "+"; repeat: true; onClicked: CaseSetup.setReal(hdrRow.key, hdrRow.real + 1) }
                            StepButton {
                                visible: hdrRow.real < hdrRow.slots
                                implicitWidth: 36; label: "All"
                                onClicked: CaseSetup.setReal(hdrRow.key, 0)
                            }
                        }
                        // chained header on several parts: where this part sits in the chain, and its LED share
                        Row {
                            id: chainCtl
                            readonly property var sg: { CaseSetup.revision; return partBar.part ? CaseSetup.segmentOf(partBar.part.id) : null }
                            visible: sg !== null && sg.of > 1 && !hdrRow.split
                            spacing: 4
                            StepButton { label: "‹"; opacity: chainCtl.sg && chainCtl.sg.index > 0 ? 1 : 0.35; onClicked: CaseSetup.moveInChain(canvas.selectedId, -1) }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; width: 62; horizontalAlignment: Text.AlignHCenter
                                text: chainCtl.sg ? "Part " + (chainCtl.sg.index + 1) + " of " + chainCtl.sg.of : ""
                                color: "#C9C7C0"; font.family: Theme.font; font.pixelSize: 12
                            }
                            StepButton { label: "›"; opacity: chainCtl.sg && chainCtl.sg.index < chainCtl.sg.of - 1 ? 1 : 0.35; onClicked: CaseSetup.moveInChain(canvas.selectedId, 1) }
                        }
                        Row {
                            id: ledCtl
                            readonly property var sg: chainCtl.sg
                            readonly property bool manual: partBar.part !== null && partBar.part.leds > 0
                            visible: sg !== null && sg.of > 1 && !hdrRow.split
                            spacing: 4
                            StepButton { label: "−"; repeat: true; onClicked: CaseSetup.setLeds(canvas.selectedId, Math.max(1, ledCtl.sg.count - 1)) }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; width: 58; horizontalAlignment: Text.AlignHCenter
                                text: ledCtl.sg ? ledCtl.sg.count + " LEDs" : ""
                                color: ledCtl.manual ? "#F1EFE8" : "#C9C7C0"; font.family: Theme.font; font.pixelSize: 12
                            }
                            StepButton { label: "+"; repeat: true; onClicked: CaseSetup.setLeds(canvas.selectedId, ledCtl.sg.count + 1) }
                            StepButton {
                                visible: ledCtl.manual
                                implicitWidth: 44; label: "Auto"
                                onClicked: CaseSetup.setLeds(canvas.selectedId, 0)
                            }
                        }
                    }
                    }
                }

                Text {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.margins: 12
                    wrapMode: Text.WordWrap
                    text: CaseSetup.fixtures.length === 0
                          ? "Start by dragging parts from the left onto the case, or press Add usual parts."
                          : partBar.part !== null && partBar.part.zone
                          ? "Chained: the parts run one after another on the cable. Split: they hang off a splitter or hub and all show the same LEDs. Then change Header LEDs until the WHITE LED on your PC sits on the last LED (of the last part if chained, of every part if split). LEDs past it stay dark."
                          : "Your PC is lighting each header in its own colour right now. Drag a header from the right onto each part that glows in that colour. A header on several parts shares its LEDs between them in chain order."
                    color: "#9A9890"; font.family: Theme.font; font.pixelSize: 11
                }
            }
            Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Theme.line }

            // ---------------------------------------------- 3 headers
            Flickable {
                Layout.preferredWidth: 270; Layout.fillHeight: true
                contentHeight: right.implicitHeight + 32
                clip: true
                interactive: !screen.dragging
                ColumnLayout {
                    id: right
                    x: 16; y: 16; width: parent.width - 32
                    spacing: 8
                    StepTitle { num: "3"; title: "Headers" }
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        text: "Each header glows in its colour on your PC while this page is open. Drag it onto every part that glows in that colour: one header can light several parts."
                        color: Theme.tx2; font.family: Theme.font; font.pixelSize: 11
                    }

                    // colour check: every header red, then green, then blue
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: checkCol.implicitHeight + 20
                        radius: 10
                        color: CaseSetup.checkColor !== "" ? "#22252C" : "transparent"
                        border.width: 1; border.color: CaseSetup.checkColor !== "" ? CaseSetup.checkColor : Theme.line
                        ColumnLayout {
                            id: checkCol
                            x: 10; y: 10; width: parent.width - 20
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                GhostButton {
                                    objectName: "colorCheckButton"
                                    text: CaseSetup.checkColor !== "" ? "Stop" : "Check colours"
                                    onClicked: CaseSetup.checkColor !== "" ? CaseSetup.stopColorCheck() : CaseSetup.startColorCheck()
                                }
                                Rectangle {
                                    visible: CaseSetup.checkColor !== ""
                                    width: 18; height: 18; radius: 9; color: CaseSetup.checkColor
                                }
                                Text {
                                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                                    text: CaseSetup.checkColor !== "" && CaseSetup.checkStep >= 0 && CaseSetup.checkStep < 3
                                          ? "Every light should be " + CaseSetup.checkColors[CaseSetup.checkStep].name.toUpperCase() + " now (" + (CaseSetup.checkStep + 1) + " of 3)"
                                          : "Lights every header red, then green, then blue."
                                    color: CaseSetup.checkColor !== "" ? Theme.tx : Theme.tx2; font.family: Theme.font; font.pixelSize: 11
                                    font.weight: CaseSetup.checkColor !== "" ? Font.DemiBold : Font.Normal
                                }
                            }
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.WordWrap
                                text: "If a header shows green when the rest are red (or red when they're green), press its R/G button to swap its red and green."
                                color: Theme.tx2; font.family: Theme.font; font.pixelSize: 11
                            }
                        }
                    }
                    Repeater {
                        model: CaseSetup.headers
                        ColumnLayout {
                            id: hrow
                            required property var modelData
                            required property int index
                            readonly property bool firstOfDevice: index === 0 || CaseSetup.headers[index - 1].device !== modelData.device
                            readonly property var parts: { CaseSetup.revision; return CaseSetup.partsFor(modelData.key) }
                            readonly property bool placed: parts.length > 0
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                visible: hrow.firstOfDevice
                                Layout.topMargin: 8
                                text: hrow.modelData.device
                                color: Theme.tx2; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 44
                                radius: 10
                                color: hdr.containsMouse ? Theme.panel : Theme.panel2
                                border.width: hrow.placed ? 2 : 1
                                border.color: hrow.placed ? hrow.modelData.color : Theme.line
                                Rectangle {
                                    x: 8; anchors.verticalCenter: parent.verticalCenter
                                    width: 26; height: 26; radius: 13; color: hrow.modelData.color
                                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.35)
                                }
                                ColumnLayout {
                                    x: 44; anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 52 - 44
                                    spacing: 0
                                    Text { text: hrow.modelData.zone; color: Theme.tx; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text {
                                        text: {
                                            CaseSetup.revision;
                                            var total = hrow.modelData.leds;
                                            if (!hrow.placed) return total + (total === 1 ? " LED" : " LEDs") + " · not placed yet";
                                            var used = CaseSetup.usedLeds(hrow.modelData.key);
                                            return (used < total ? used + " of " + total : total) + (total === 1 ? " LED" : " LEDs") + " · on "
                                                 + (hrow.parts.length > 1 ? hrow.parts.length + " parts" : CaseSetup.kindLabel(hrow.parts[0].kind));
                                        }
                                        color: hrow.placed ? Theme.tx2 : Theme.warn; font.family: Theme.font; font.pixelSize: 11
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                                DragSource {
                                    id: hdr
                                    objectName: "header_" + hrow.index
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    dragKeys: ["header"]
                                    key: hrow.modelData.key
                                    tint: hrow.modelData.color
                                    label: hrow.modelData.zone
                                }
                                // red/green order for this header (after the drag area, so it gets the click)
                                Rectangle {
                                    id: swapBtn
                                    objectName: "swap_" + hrow.index
                                    readonly property bool on: { CaseSetup.revision; return CaseSetup.isSwapped(hrow.modelData.key) }
                                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                    width: 38; height: 22; radius: 11
                                    color: on ? Theme.pri : (swapMouse.containsMouse ? "#2A2E36" : "#22252C")
                                    border.width: 1; border.color: on ? Theme.pri : "#3A404C"
                                    Text {
                                        anchors.centerIn: parent; text: "R/G"
                                        color: swapBtn.on ? "#0E0F12" : "#C9C7C0"; font.family: Theme.font; font.pixelSize: 10; font.weight: Font.DemiBold
                                    }
                                    MouseArea {
                                        id: swapMouse
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: CaseSetup.toggleSwap(hrow.modelData.key)
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        visible: CaseSetup.headers.length === 0
                        text: "No lighting devices found yet."
                        color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12
                    }
                }
            }
        }

        // ======================================================== device list
        Flickable {
            visible: screen.view === "list"
            Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: content.height + 40
            clip: true
            ColumnLayout {
                id: content
                x: 20; y: 20
                width: parent.width - 40
                spacing: 16
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2; rowSpacing: 16; columnSpacing: 16
                    Repeater {
                        model: Backend.devices
                        Card {
                            required property string name
                            required property string vendor
                            required property string deviceType
                            required property string location
                            required property var zones
                            required property var modes
                            required property bool hasDirect
                            required property string activeMode
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            implicitHeight: body.implicitHeight + 32
                            ColumnLayout {
                                id: body
                                x: 16; y: 16; width: parent.width - 32
                                spacing: 8
                                RowLayout {
                                    spacing: 12
                                    Rectangle {
                                        implicitWidth: 44; implicitHeight: 44; radius: 11; color: Theme.panel2
                                        Text { anchors.centerIn: parent; text: deviceType.length > 0 ? deviceType.charAt(0).toUpperCase() : "?"; color: Theme.acc; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold }
                                    }
                                    ColumnLayout {
                                        spacing: 1
                                        Layout.fillWidth: true
                                        Text { text: name; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { text: deviceType + (vendor !== "" ? " · " + vendor : "") + (location !== "" ? " · " + location : ""); color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }
                                    Tag { text: hasDirect ? "Per-LED" : "Built-in modes only"; kind: hasDirect ? "pri" : "warn" }
                                }
                                Repeater {
                                    model: zones
                                    ColumnLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: 7; Layout.bottomMargin: 7
                                            Text { text: modelData.name; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13; Layout.fillWidth: true }
                                            Text {
                                                text: modelData.leds + (modelData.leds === 1 ? " LED" : " LEDs") + (modelData.resizable ? " · size " + modelData.min + "–" + modelData.max : "")
                                                color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12
                                            }
                                        }
                                    }
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Tag { text: modes.length + " built-in modes" }
                                    Tag { text: hasDirect ? "Direct control" : "No direct control" }
                                    Tag { text: "Now: " + (activeMode === "" ? "—" : activeMode) }
                                }
                            }
                        }
                    }
                }
                Card {
                    Layout.fillWidth: true
                    implicitHeight: help.implicitHeight + 32
                    ColumnLayout {
                        id: help
                        x: 16; y: 16; width: parent.width - 32
                        spacing: 6
                        Text { text: "Not seeing a device?"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Repeater {
                            model: [
                                "Motherboard and RAM lights need the PawnIO driver (installed with OpenRGB) and may need LED Slate to run as administrator.",
                                "Close other RGB apps (Armoury Crate, iCUE, MSI Center, SignalRGB, OpenRGB). Two apps fighting over the same lights causes flicker or missing devices.",
                                "Network lights (Hue, Nanoleaf, WLED, Govee…) are only found after they're added. Adding them here comes in the next milestone; until then use OpenRGB's settings.",
                                "Then press Rescan."
                            ]
                            Text { required property string modelData; text: "•  " + modelData; color: Theme.tx2; wrapMode: Text.WordWrap; Layout.fillWidth: true; font.family: Theme.font; font.pixelSize: 13 }
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: clearConfirm
        anchors.centerIn: Overlay.overlay
        modal: true
        padding: 18
        background: Rectangle { color: Theme.panel; radius: 14; border.width: 1; border.color: Theme.line }
        ColumnLayout {
            spacing: 12
            Text { text: "Clear the case?"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text { text: "All parts and header assignments are removed from the drawing. Your devices aren't changed."; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
            RowLayout {
                Item { Layout.fillWidth: true }
                GhostButton { text: "Cancel"; onClicked: clearConfirm.close() }
                PrimaryButton { text: "Clear"; onClicked: { CaseSetup.clearAll(); canvas.selectedId = -1; clearConfirm.close() } }
            }
        }
    }

    // ============================================================ hardware setups
    Popup {
        id: hwDialog
        objectName: "hardwareSetupsDialog"
        property string message: ""
        property string deleting: ""
        onOpened: { message = ""; deleting = ""; hwName.text = "" }
        anchors.centerIn: Overlay.overlay
        modal: true
        padding: 18
        width: 520
        background: Rectangle { color: Theme.panel; radius: 14; border.width: 1; border.color: Theme.line }
        function say(m) { if (m !== "") message = m; canvas.selectedId = -1 }
        ColumnLayout {
            width: parent.width
            spacing: 12
            Text { text: "Hardware setups"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text {
                text: "A hardware setup is this case drawing: outline, parts, which header lights each part, LED counts and colour order. "
                      + "Save it under a name, switch between setups, or export it to a file and import it on another PC. "
                      + "Headers are matched to that PC's devices by name."
                color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true
            }
            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: hwName
                    objectName: "hardwareSetupName"
                    Layout.fillWidth: true
                    placeholderText: "Name for this setup"
                    color: Theme.tx; font.family: Theme.font; font.pixelSize: 13
                    background: Rectangle { radius: 8; color: Theme.panel2; border.width: 1; border.color: Theme.line }
                    onAccepted: hwDialog.say(CaseSetup.saveSetupAs(text))
                }
                PrimaryButton { text: "Save"; onClicked: hwDialog.say(CaseSetup.saveSetupAs(hwName.text)) }
            }
            Text {
                visible: Backend.hardwareSetups.length === 0
                text: "No saved setups yet."
                color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: Backend.hardwareSetups
                    Rectangle {
                        required property string modelData
                        Layout.fillWidth: true
                        implicitHeight: 44
                        radius: 10; color: Theme.panel2; border.width: 1; border.color: Theme.line
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 6; spacing: 6
                            Text {
                                text: modelData; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                            GhostButton { visible: hwDialog.deleting !== modelData; text: "Load"; onClicked: hwDialog.say(CaseSetup.loadSetup(modelData)) }
                            GhostButton { visible: hwDialog.deleting !== modelData; text: "Export…"; onClicked: hwDialog.say(CaseSetup.exportSetup(modelData)) }
                            GhostButton { visible: hwDialog.deleting !== modelData; text: "Delete"; textColor: Theme.bad; onClicked: hwDialog.deleting = modelData }
                            Text { visible: hwDialog.deleting === modelData; text: "To the Recycle Bin?"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                            GhostButton { visible: hwDialog.deleting === modelData; text: "Cancel"; onClicked: hwDialog.deleting = "" }
                            GhostButton {
                                visible: hwDialog.deleting === modelData; text: "Delete"; textColor: Theme.bad
                                onClicked: {
                                    hwDialog.message = Backend.deleteHardwareSetup(modelData) ? "\"" + modelData + "\" went to the Recycle Bin." : "Couldn't delete \"" + modelData + "\".";
                                    hwDialog.deleting = "";
                                }
                            }
                        }
                    }
                }
            }
            Text {
                visible: hwDialog.message !== ""
                text: hwDialog.message
                color: Theme.tx; font.family: Theme.font; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true
            }
            RowLayout {
                Layout.fillWidth: true
                GhostButton { text: "Import…"; onClicked: hwDialog.say(CaseSetup.importSetup(Backend.importHardwareSetup())) }
                GhostButton { text: "Export this setup…"; onClicked: hwDialog.say(CaseSetup.exportCurrent()) }
                Item { Layout.fillWidth: true }
                PrimaryButton { text: "Close"; onClicked: hwDialog.close() }
            }
        }
    }
}
