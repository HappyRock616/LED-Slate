import QtQuick
import QtQuick.Layouts
import LedSlate

Item {
    id: screen
    readonly property var engine: Backend.engine
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 60; color: "transparent"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            Text { anchors.verticalCenter: parent.verticalCenter; x: 20; text: "Settings"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
        }
        Flickable {
            Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: grid.height + 40
            clip: true
            GridLayout {
                id: grid
                x: 20; y: 20; width: parent.width - 40
                columns: 2; rowSpacing: 16; columnSpacing: 16

                Card {
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    implicitHeight: look.implicitHeight + 32
                    ColumnLayout {
                        id: look
                        x: 16; y: 16; width: parent.width - 32
                        spacing: 10
                        Text { text: "Appearance"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                        RowLayout {
                            ColumnLayout {
                                spacing: 1; Layout.fillWidth: true
                                Text { text: "Look"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13 }
                                Text { text: "Dark is the default. The LED view and effect previews stay dark in every look so colours read true."; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                            }
                            Seg {
                                model: [{ value: "dark", label: "Dark" }, { value: "light", label: "Light" }, { value: "system", label: "System" }]
                                current: Theme.look
                                onPicked: (v) => Theme.look = v
                            }
                        }
                        Text { text: "Colour theme"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13 }
                        Text { text: "The same five themes as Self Watch and Just Go 5K. One choice colours buttons, toggles and selection."; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                        RowLayout {
                            spacing: 10
                            Repeater {
                                model: Theme.themeOrder
                                Rectangle {
                                    required property string modelData
                                    readonly property var th: Theme.themes[modelData]
                                    Layout.fillWidth: true
                                    implicitHeight: 70
                                    radius: 12
                                    color: Theme.panel2
                                    border.width: Theme.themeName === modelData ? 2 : 1
                                    border.color: Theme.themeName === modelData ? Theme.pri : Theme.line
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Row {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            spacing: -7
                                            Rectangle { width: 24; height: 24; radius: 12; color: th.pri; border.width: 2; border.color: Theme.panel2 }
                                            Rectangle { width: 24; height: 24; radius: 12; color: th.sec; border.width: 2; border.color: Theme.panel2 }
                                        }
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: th.label; color: Theme.tx; font.family: Theme.font; font.pixelSize: 12 }
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Theme.themeName = modelData }
                                }
                            }
                        }
                        RowLayout {
                            spacing: 10
                            PrimaryButton { text: "Primary" }
                            Tag { text: "PC effect"; kind: "pri" }
                            Toggle { checked: true }
                            Toggle { checked: false }
                            Text { text: "Secondary text"; color: Theme.acc2; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                            Tag { text: "Needs attention"; kind: "warn" }
                            Text { text: "Error"; color: Theme.bad; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                        }
                    }
                }

                Card {
                    Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                    implicitHeight: eng.implicitHeight + 32
                    ColumnLayout {
                        id: eng
                        x: 16; y: 16; width: parent.width - 32
                        spacing: 10
                        Text { text: "Effect engine"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                        RowLayout {
                            Text { text: "Frame rate"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13; Layout.fillWidth: true }
                            Seg {
                                model: [{ value: 20, label: "20" }, { value: 30, label: "30" }, { value: 60, label: "60" }]
                                current: engine.fps
                                onPicked: (v) => { engine.fps = v; Backend.setSetting("fps", v) }
                            }
                        }
                        Text { text: "Lower is lighter on the CPU and on slow motherboard buses."; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    }
                }

                Card {
                    Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                    implicitHeight: about.implicitHeight + 32
                    ColumnLayout {
                        id: about
                        x: 16; y: 16; width: parent.width - 32
                        spacing: 6
                        RowLayout {
                            spacing: 12
                            Image { source: "qrc:/ledslate/branding/ledslate-icon-64.png"; Layout.preferredWidth: 44; Layout.preferredHeight: 44 }
                            ColumnLayout {
                                spacing: 1
                                Text { text: "LED Slate " + Backend.appVersion; color: Theme.tx; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Text { text: "Uses the " + Backend.backendVersion + " engine"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                            }
                        }
                        Text { text: "Free software under the GNU GPL version 2 or later. No account, no telemetry, no ads."; color: Theme.tx2; wrapMode: Text.WordWrap; Layout.fillWidth: true; font.family: Theme.font; font.pixelSize: 12 }
                    }
                }
            }
        }
    }
}
