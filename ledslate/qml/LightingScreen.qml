import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LedSlate

Item {
    id: screen
    property int selectedDevice: 0
    readonly property var engine: Backend.engine

    readonly property var effectLabels: ({ static: "Static", breathing: "Breathing", wave: "Wave", spectrum: "Spectrum", chase: "Chaser", stars: "Starry night" })
    readonly property var palettes: [
        { name: "Autumn",  colors: ["#FF8A1F", "#C2410C", "#FFD84D"] },
        { name: "Ocean",   colors: ["#0EA5E9", "#1E3A8A", "#22D3EE"] },
        { name: "Neon",    colors: ["#FF2BD6", "#7C3AED", "#22D3EE"] },
        { name: "Forest",  colors: ["#16A34A", "#84CC16", "#065F46"] },
        { name: "Fire",    colors: ["#FF2A00", "#FF8A00", "#FFD000"] },
        { name: "Ice",     colors: ["#E0F2FE", "#60A5FA", "#FFFFFF"] },
        { name: "Rainbow", colors: ["#FF0000", "#FFFF00", "#00FF00", "#00FFFF", "#0000FF", "#FF00FF"] },
        { name: "White",   colors: ["#FFF4E0"] }
    ]

    function setColors(list) { engine.colors = list; Backend.setSetting("colors", list) }
    function devicesWithoutDirect() {
        var out = [];
        for (var i = 0; i < Backend.devices.count; i++) {
            var idx = Backend.devices.index(i, 0);
            if (!Backend.devices.data(idx, 265 /* HasDirectRole */)) out.push(Backend.devices.data(idx, 257 /* NameRole */));
        }
        return out;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---------------------------------------------------- top bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            color: "transparent"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20; anchors.rightMargin: 20
                spacing: 12
                Text { text: "Lighting"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
                Chip {
                    Rectangle { width: 8; height: 8; radius: 4; color: Theme.pri }
                    Text { text: Backend.activeProfile === "" ? "No profile" : "Profile  " + Backend.activeProfile; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13 }
                    Text { text: "▾"; color: Theme.tx2; font.pixelSize: 11 }
                    onClicked: profileMenu.popup()
                    Menu {
                        id: profileMenu
                        Repeater {
                            model: Backend.profiles
                            MenuItem { required property string modelData; text: modelData; onTriggered: Backend.loadProfile(modelData) }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                Chip {
                    Text { text: "☀"; color: Theme.tx2; font.pixelSize: 13 }
                    LabeledSlider {
                        value: engine.master; suffix: "%"; sliderWidth: 120
                        onMoved: (v) => { engine.master = v; Backend.setSetting("master", v) }
                    }
                }
                Chip {
                    Text { text: "Lights"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13 }
                    Toggle { checked: engine.lightsOn; onToggled: (v) => engine.lightsOn = v }
                }
                PrimaryButton { text: "Save profile"; onClicked: saveDialog.open() }
            }
        }

        // ---------------------------------------------------- stage + inspector
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                LedStage {
                    id: stage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    view: Backend.setting("stageView", "case")
                    selected: screen.selectedDevice
                    onSelect: (row) => screen.selectedDevice = row
                    Seg {
                        x: 16; y: 14
                        onStage: true
                        model: [{ value: "case", label: "Case view" }, { value: "strips", label: "Strips" }]
                        current: stage.view
                        onPicked: (v) => { stage.view = v; Backend.setSetting("stageView", v) }
                    }
                }
                // device strip
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 118
                    color: "transparent"
                    Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.line }
                    ListView {
                        anchors.fill: parent
                        anchors.margins: 14
                        orientation: ListView.Horizontal
                        spacing: 12
                        clip: true
                        model: Backend.devices
                        delegate: Card {
                            required property int index
                            required property string name
                            required property int ledCount
                            required property var zones
                            required property var ledColors
                            required property bool hasDirect
                            required property string fallbackMode
                            width: 260; height: 88
                            selected: screen.selectedDevice === index
                            MouseArea { anchors.fill: parent; onClicked: screen.selectedDevice = index }
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 12
                                spacing: 6
                                RowLayout {
                                    Text { text: name; color: Theme.tx; elide: Text.ElideRight; Layout.fillWidth: true; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                                    Tag { text: hasDirect && fallbackMode === "" ? "PC effect" : "Built-in mode"; kind: hasDirect && fallbackMode === "" ? "pri" : "warn" }
                                }
                                Text { text: zones.length + (zones.length === 1 ? " zone · " : " zones · ") + ledCount + (ledCount === 1 ? " LED" : " LEDs") + (fallbackMode !== "" ? " · " + fallbackMode : ""); color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                                Row {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 10
                                    Repeater {
                                        model: Math.min(24, ledColors.length)
                                        Rectangle {
                                            required property int index
                                            width: (parent.width) / Math.max(1, Math.min(24, ledColors.length)); height: 10
                                            color: ledColors[Math.floor(index * ledColors.length / Math.min(24, ledColors.length))]
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // inspector
            Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Theme.line }
            Flickable {
                Layout.preferredWidth: 340
                Layout.fillHeight: true
                contentHeight: insp.height + 32
                clip: true
                ColumnLayout {
                    id: insp
                    x: 16; y: 16
                    width: 308
                    spacing: 14

                    SectionLabel { text: "Effect" }
                    GridLayout {
                        columns: 3; rowSpacing: 8; columnSpacing: 8
                        Layout.fillWidth: true
                        Repeater {
                            model: engine.effects
                            Card {
                                required property string modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 66
                                selected: engine.effect === modelData
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 6
                                    spacing: 4
                                    EffectPreview { Layout.fillWidth: true; Layout.preferredHeight: 30; effect: modelData; colors: engine.colors }
                                    Text { text: screen.effectLabels[modelData]; color: Theme.tx; font.family: Theme.font; font.pixelSize: 12; Layout.alignment: Qt.AlignHCenter }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { engine.effect = modelData; Backend.setSetting("effect", modelData) } }
                            }
                        }
                    }

                    SectionLabel { text: "Colours" }
                    RowLayout {
                        spacing: 8
                        Repeater {
                            model: engine.colors
                            Rectangle {
                                required property var modelData
                                required property int index
                                width: 30; height: 30; radius: 8
                                color: modelData
                                border.width: 2; border.color: Theme.line
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { colorPopup.editIndex = index; colorPopup.open() }
                                }
                            }
                        }
                        Rectangle {
                            implicitWidth: 30; implicitHeight: 30; radius: 8
                            visible: engine.colors.length < 6
                            color: "transparent"; border.width: 1; border.color: Theme.tx2
                            Text { anchors.centerIn: parent; text: "+"; color: Theme.tx2; font.pixelSize: 16 }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { var l = engine.colors.slice(); l.push("#FFFFFF"); screen.setColors(l) }
                            }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: screen.palettes
                            Rectangle {
                                required property var modelData
                                width: palRow.width + 16; height: 24; radius: 12
                                color: Theme.panel2
                                border.width: 1; border.color: Theme.line
                                Row {
                                    id: palRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        Repeater { model: modelData.colors.slice(0, 4); Rectangle { required property var modelData; width: 7; height: 12; color: modelData } }
                                    }
                                    Text { text: modelData.name; color: Theme.tx; font.family: Theme.font; font.pixelSize: 11 }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: screen.setColors(modelData.colors) }
                            }
                        }
                    }

                    LabeledSlider { Layout.fillWidth: true; label: "Speed"; value: engine.speed; onMoved: (v) => { engine.speed = v; Backend.setSetting("speed", v) } }
                    LabeledSlider { Layout.fillWidth: true; label: "Brightness"; value: engine.brightness; suffix: "%"; onMoved: (v) => { engine.brightness = v; Backend.setSetting("brightness", v) } }
                    RowLayout {
                        visible: engine.effect === "wave"
                        Text { text: "Direction"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13; Layout.fillWidth: true }
                        Seg {
                            model: [{ value: "left", label: "←" }, { value: "right", label: "→" }, { value: "up", label: "↑" }, { value: "down", label: "↓" }, { value: "diag", label: "↘" }, { value: "out", label: "◎" }]
                            current: engine.direction
                            onPicked: (v) => { engine.direction = v; Backend.setSetting("direction", v) }
                        }
                    }

                    SectionLabel { text: "Runs on" }
                    RowLayout {
                        spacing: 8
                        Repeater {
                            model: [{ pc: true, title: "This PC", text: "Smooth, whole rig. Needs LED Slate running." },
                                    { pc: false, title: "The devices", text: "Built-in modes. Keep going when LED Slate closes." }]
                            Card {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.alignment: Qt.AlignTop
                                Layout.preferredHeight: Math.max(78, runsCol.implicitHeight + 20)
                                selected: engine.runOnPc === modelData.pc
                                color: selected ? Qt.rgba(Theme.pri.r, Theme.pri.g, Theme.pri.b, 0.10) : Theme.panel
                                ColumnLayout {
                                    id: runsCol
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 10
                                    spacing: 2
                                    Text { text: modelData.title; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                                    Text { text: modelData.text; color: Theme.tx2; wrapMode: Text.WordWrap; Layout.fillWidth: true; font.family: Theme.font; font.pixelSize: 12 }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { engine.runOnPc = modelData.pc; Backend.setSetting("runOnPc", modelData.pc) } }
                            }
                        }
                    }

                    Rectangle {
                        readonly property var missing: { Backend.devices.count; return screen.devicesWithoutDirect() }
                        visible: engine.runOnPc && missing.length > 0
                        Layout.fillWidth: true
                        implicitHeight: warnText.implicitHeight + 20
                        radius: 10
                        color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.10)
                        border.width: 1; border.color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.5)
                        Text {
                            id: warnText
                            anchors.fill: parent; anchors.margins: 10
                            wrapMode: Text.WordWrap
                            color: Theme.tx
                            font.family: Theme.font; font.pixelSize: 12
                            text: "⚠ " + parent.missing.join(", ") + (parent.missing.length === 1 ? " can't" : " can't") + " follow PC effects (no per-LED control), so it uses its closest built-in mode."
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------- status line
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            color: "transparent"
            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.line }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                spacing: 18
                Row { spacing: 6; Rectangle { width: 8; height: 8; radius: 4; color: Theme.pri; anchors.verticalCenter: parent.verticalCenter } Text { text: Backend.backendVersion + " back end"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 } }
                Text { text: Backend.devices.count + (Backend.devices.count === 1 ? " device · " : " devices · ") + Backend.devices.totalLeds + " LEDs"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                Text { text: "Effect engine " + engine.fps + " fps"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                Item { Layout.fillWidth: true }
                Text { text: Backend.detecting ? "Scanning devices… " + Backend.detectionPercent + "%" : "Closing the window keeps effects running in the tray"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
            }
        }
    }

    // ---------------------------------------------------- dialogs
    Popup {
        id: colorPopup
        property int editIndex: 0
        anchors.centerIn: Overlay.overlay
        modal: true
        padding: 18
        background: Rectangle { color: Theme.panel; radius: 14; border.width: 1; border.color: Theme.line }
        ColumnLayout {
            spacing: 12
            Text { text: "Colour " + (colorPopup.editIndex + 1); color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            ColorWheel {
                color: engine.colors.length > colorPopup.editIndex ? engine.colors[colorPopup.editIndex] : "#FFFFFF"
                onPicked: (c) => { var l = engine.colors.slice(); l[colorPopup.editIndex] = c; screen.setColors(l) }
            }
            RowLayout {
                GhostButton {
                    text: "Remove"; visible: engine.colors.length > 1; textColor: Theme.bad
                    onClicked: { var l = engine.colors.slice(); l.splice(colorPopup.editIndex, 1); screen.setColors(l); colorPopup.close() }
                }
                Item { Layout.fillWidth: true }
                PrimaryButton { text: "Done"; onClicked: colorPopup.close() }
            }
        }
    }

    Popup {
        id: saveDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        padding: 18
        onOpened: { nameField.text = Backend.activeProfile; nameField.forceActiveFocus(); nameField.selectAll() }
        background: Rectangle { color: Theme.panel; radius: 14; border.width: 1; border.color: Theme.line }
        ColumnLayout {
            spacing: 12
            Text { text: "Save profile"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text { text: "Saves what every device is showing now."; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
            TextField {
                id: nameField
                Layout.preferredWidth: 280
                placeholderText: "Profile name"
                color: Theme.tx
                background: Rectangle { color: Theme.panel2; radius: 8; border.width: 1; border.color: Theme.line }
                onAccepted: saveBtn.clicked()
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                GhostButton { text: "Cancel"; onClicked: saveDialog.close() }
                PrimaryButton { id: saveBtn; text: "Save"; onClicked: { if (Backend.saveProfile(nameField.text)) saveDialog.close() } }
            }
        }
    }
}
