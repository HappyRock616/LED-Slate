import QtQuick
import QtQuick.Layouts
import LedSlate

// The live LED view: "strips" (one strip per device, zones in order) or "case"
// (zones placed in a drawn PC case). The case view always exists, so the effect
// engine gets the case positions whichever view is showing.
Rectangle {
    id: stage
    objectName: "ledStage"
    property string view: "case"
    property int selected: 0
    signal select(int row)
    color: Theme.stage
    clip: true

    CaseView {
        id: caseView
        anchors.fill: parent
        anchors.topMargin: 52
        visible: stage.view === "case"
    }

    Flickable {
        visible: stage.view === "strips"
        anchors.fill: parent
        anchors.margins: 20
        anchors.topMargin: 60
        contentHeight: col.height
        clip: true
        Column {
            id: col
            width: parent.width
            spacing: 18
            Repeater {
                model: Backend.devices
                delegate: Rectangle {
                    id: dev
                    required property int index
                    required property string name
                    required property var zones
                    required property var ledColors
                    required property bool hasDirect
                    required property string fallbackMode
                    width: col.width
                    height: inner.height + 24
                    radius: 12
                    color: "#15171B"
                    border.width: stage.selected === index ? 2 : 1
                    border.color: stage.selected === index ? Theme.pri : "#262930"
                    MouseArea { anchors.fill: parent; onClicked: stage.select(dev.index) }
                    Column {
                        id: inner
                        x: 14; y: 12
                        width: parent.width - 28
                        spacing: 8
                        RowLayout {
                            width: parent.width
                            Text { text: dev.name; color: "#E6E4DD"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: dev.hasDirect && dev.fallbackMode === "" ? "PC effect" : "Built-in: " + (dev.fallbackMode === "" ? "—" : dev.fallbackMode)
                                color: dev.hasDirect && dev.fallbackMode === "" ? Theme.pri : Theme.warn
                                font.family: Theme.font; font.pixelSize: 11
                            }
                        }
                        Repeater {
                            model: dev.zones
                            delegate: Column {
                                required property var modelData
                                width: inner.width
                                spacing: 4
                                Text { text: modelData.name + "  ·  " + modelData.leds + (modelData.leds === 1 ? " LED" : " LEDs"); color: "#8A8880"; font.family: Theme.font; font.pixelSize: 11 }
                                Flow {
                                    width: parent.width
                                    spacing: 5
                                    Repeater {
                                        model: modelData.leds
                                        delegate: Rectangle {
                                            required property int index
                                            readonly property color c: {
                                                var i = modelData.start + index;
                                                return i < dev.ledColors.length ? dev.ledColors[i] : "#000000";
                                            }
                                            width: 11; height: 11; radius: 5.5
                                            color: c
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 19; height: 19; radius: 9.5
                                                color: Qt.rgba(parent.c.r, parent.c.g, parent.c.b, 0.22)
                                                z: -1
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Text {
                visible: Backend.devices.count === 0
                text: Backend.detecting ? "Looking for devices… " + Backend.detectionPercent + "%" : "No devices found. See Devices for help."
                color: "#8A8880"; font.family: Theme.font; font.pixelSize: 14
            }
        }
    }
}
