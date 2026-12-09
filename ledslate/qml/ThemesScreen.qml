import QtQuick
import QtQuick.Layouts
import LedSlate

Item {
    id: screen
    readonly property var engine: Backend.engine

    component ThemeTile: Card {
        id: tile
        required property var modelData
        readonly property bool now: LightingThemes.today === modelData.id
        readonly property bool applied: LightingThemes.activeTheme === modelData.id && screen.engine.effect === modelData.effect
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 150
        selected: applied
        clip: true
        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            EffectPreview {
                Layout.fillWidth: true; Layout.preferredHeight: 70
                radius: 0
                effect: tile.modelData.effect; colors: tile.modelData.colors; dots: 18
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: 12
                spacing: 3
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text { text: tile.modelData.name; color: Theme.tx; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                    Tag { visible: tile.now; text: "Now"; kind: "pri" }
                    Tag { visible: tile.applied; text: "On" }
                }
                Text { text: tile.modelData.when + " · " + tile.modelData.note; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                Row {
                    spacing: 4
                    Repeater {
                        model: tile.modelData.colors
                        Rectangle { required property string modelData; width: 14; height: 14; radius: 4; color: modelData; border.width: 1; border.color: Theme.line }
                    }
                }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: LightingThemes.apply(tile.modelData.id) }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 60; color: "transparent"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 20; spacing: 12
                Text { text: "Themes"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
                Text { text: "Lighting for the seasons and holidays"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                Item { Layout.fillWidth: true }
                Chip {
                    Text { text: "Follow the calendar"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 13 }
                    Toggle { checked: LightingThemes.followCalendar; onToggled: (v) => LightingThemes.followCalendar = v }
                }
            }
        }
        Flickable {
            Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: content.height + 40
            clip: true
            ColumnLayout {
                id: content
                x: 20; y: 16; width: parent.width - 40
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12
                    text: (LightingThemes.followCalendar
                           ? "Following the calendar: LED Slate switches to the holiday when one is on, otherwise the season, at start-up and when the date changes. Pick any theme to override it until the next change."
                           : "Pick a theme to use it now, or turn on Follow the calendar to switch automatically.")
                          + " Today's pick: " + (LightingThemes.byId(LightingThemes.today) ? LightingThemes.byId(LightingThemes.today).name : "—") + "."
                }

                SectionLabel { text: "Seasons" }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 4; rowSpacing: 12; columnSpacing: 12
                    uniformCellWidths: true
                    Repeater { model: LightingThemes.seasons; ThemeTile {} }
                }

                SectionLabel { text: "Holidays"; Layout.topMargin: 6 }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 3; rowSpacing: 12; columnSpacing: 12
                    uniformCellWidths: true
                    Repeater { model: LightingThemes.holidays; ThemeTile {} }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    wrapMode: Text.WordWrap
                    color: Theme.tx2; font.family: Theme.font; font.pixelSize: 11
                    text: "On devices running their own modes, a theme's colours go one per zone (for example red, green and white headers for Christmas) with a slow breathe or a steady glow. Choose Runs on → This PC on the Lighting screen for the full moving effect."
                }
            }
        }
    }
}
