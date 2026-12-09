import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LedSlate

ApplicationWindow {
    id: win
    width: 1320
    height: 820
    minimumWidth: 1100
    minimumHeight: 700
    title: "LED Slate"
    color: Theme.bg
    visible: false

    property string screen: "lighting"

    Component.onCompleted: {
        var fps = Backend.setting("fps", 30);
        Backend.engine.fps = fps;
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ------------------------------------------------ navigation rail
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 78
            color: Theme.rail
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.line }
            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 14; anchors.bottomMargin: 14
                spacing: 6
                Image {
                    source: "qrc:/ledslate/branding/ledslate-icon-64.png"
                    Layout.preferredWidth: 42; Layout.preferredHeight: 42
                    Layout.alignment: Qt.AlignHCenter
                }
                Text {
                    text: "LED\nSlate"
                    horizontalAlignment: Text.AlignHCenter
                    lineHeight: 0.9
                    color: Theme.tx
                    font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Bold
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: 10
                }
                NavButton { Layout.alignment: Qt.AlignHCenter; label: "Lighting"; active: win.screen === "lighting"; onClicked: win.screen = "lighting"
                    glyph: "M12 8a4 4 0 1 1 0 8a4 4 0 1 1 0-8M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M4.9 19.1L7 17M17 7l2.1-2.1" }
                NavButton { Layout.alignment: Qt.AlignHCenter; label: "Themes"; active: win.screen === "themes"; onClicked: win.screen = "themes"
                    glyph: "M12 3l2.2 5.6 5.8.7-4.5 3.9 1.5 5.8-5-3-5 3 1.5-5.8L4 9.3l5.8-.7z" }
                NavButton { Layout.alignment: Qt.AlignHCenter; label: "Profiles"; active: win.screen === "profiles"; onClicked: win.screen = "profiles"
                    glyph: "M6 4h12a2 2 0 0 1 2 2v2a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2M6 14h12a2 2 0 0 1 2 2v2a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-2a2 2 0 0 1 2-2" }
                NavButton { Layout.alignment: Qt.AlignHCenter; label: "Devices"; active: win.screen === "devices"; onClicked: win.screen = "devices"
                    glyph: "M5 6h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2M7 10h4M7 14h2" }
                Item { Layout.fillHeight: true }
                NavButton { Layout.alignment: Qt.AlignHCenter; label: "Settings"; active: win.screen === "settings"; onClicked: win.screen = "settings"
                    glyph: "M12 9a3 3 0 1 1 0 6a3 3 0 1 1 0-6M12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1" }
            }
        }

        // ------------------------------------------------ screens
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: ["lighting", "themes", "profiles", "devices", "settings"].indexOf(win.screen)
            LightingScreen {}
            ThemesScreen {}
            ProfilesScreen {}
            DevicesScreen {}
            SettingsScreen {}
        }
    }
}
