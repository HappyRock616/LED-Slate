import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LedSlate

Item {
    id: screen

    // A colour strip for one device in a profile; devices running their own effect get a hint bar
    component DeviceRow: ColumnLayout {
        id: row
        required property var modelData
        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            Text { text: row.modelData.name; color: Theme.tx; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
            Tag { text: row.modelData.mode === "" ? "—" : row.modelData.mode }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 14
            radius: 7
            color: Theme.stage
            clip: true
            Row {
                id: strip
                visible: row.modelData.colors.length > 0
                anchors.fill: parent
                anchors.margins: 3
                Repeater {
                    model: row.modelData.colors
                    Rectangle {
                        required property string modelData
                        width: strip.width / Math.max(1, row.modelData.colors.length)
                        height: strip.height
                        color: modelData
                    }
                }
            }
            Rectangle {
                visible: row.modelData.colors.length === 0
                anchors.fill: parent; anchors.margins: 3
                radius: 4
                opacity: 0.85
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0;  color: "#FF0000" }
                    GradientStop { position: 0.2;  color: "#FFFF00" }
                    GradientStop { position: 0.4;  color: "#00FF00" }
                    GradientStop { position: 0.6;  color: "#00FFFF" }
                    GradientStop { position: 0.8;  color: "#0000FF" }
                    GradientStop { position: 1.0;  color: "#FF00FF" }
                }
            }
        }
    }

    component ProfileCard: Card {
        id: card
        required property string modelData
        readonly property bool active: Backend.activeProfile === modelData
        property var details: Backend.profileDetails(modelData)
        Connections { target: Backend; function onProfilesChanged() { card.details = Backend.profileDetails(card.modelData) } }
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.alignment: Qt.AlignTop
        implicitHeight: body.implicitHeight + 28
        selected: active
        ColumnLayout {
            id: body
            x: 14; y: 14; width: parent.width - 28
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true
                    Text { text: card.modelData; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                    Text {
                        text: (card.active ? "Active · " : "") + card.details.length + (card.details.length === 1 ? " device" : " devices")
                        color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12
                    }
                }
                GhostButton { text: "Edit"; onClicked: { editDialog.target = card.modelData; editName.text = card.modelData; editDialog.open() } }
                GhostButton { text: "Delete"; textColor: Theme.bad; onClicked: { confirm.target = card.modelData; confirm.open() } }
                PrimaryButton { text: card.active ? "Loaded" : "Load"; onClicked: Backend.loadProfile(card.modelData) }
            }
            Repeater { model: card.details; DeviceRow {} }
            Text {
                visible: card.details.length === 0
                text: "This profile couldn't be read."
                color: Theme.warn; font.family: Theme.font; font.pixelSize: 12
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 60; color: "transparent"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 20; spacing: 12
                Text { text: "Profiles"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
                Text { text: Backend.profiles.length + " saved · shared with OpenRGB"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
                Item { Layout.fillWidth: true }
                PrimaryButton { text: "Save current as new"; onClicked: { saveName.text = ""; saveDialog.open() } }
            }
        }
        Flickable {
            Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: content.height + 40
            clip: true
            ColumnLayout {
                id: content
                x: 20; y: 20; width: parent.width - 40
                spacing: 16
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2; rowSpacing: 14; columnSpacing: 14
                    uniformCellWidths: true
                    Repeater { model: Backend.profiles; ProfileCard {} }
                }
                Text {
                    visible: Backend.profiles.length === 0
                    text: "No profiles yet. Set up the lighting you like, then press Save current as new."
                    color: Theme.tx2; font.family: Theme.font; font.pixelSize: 13; wrapMode: Text.WordWrap; Layout.fillWidth: true
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Theme.tx2; font.family: Theme.font; font.pixelSize: 11
                    text: "Deleted and replaced profiles go to the Recycle Bin, so you can always get them back. Automatic switching by time, app or event comes with the automation rules."
                }
            }
        }
    }

    Popup {
        id: confirm
        property string target: ""
        anchors.centerIn: Overlay.overlay
        modal: true
        padding: 18
        background: Rectangle { color: Theme.panel; radius: 14; border.width: 1; border.color: Theme.line }
        ColumnLayout {
            spacing: 12
            Text { text: "Delete \"" + confirm.target + "\"?"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text { text: "The profile file goes to the Recycle Bin. You can restore it from there."; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
            RowLayout {
                Item { Layout.fillWidth: true }
                GhostButton { text: "Cancel"; onClicked: confirm.close() }
                PrimaryButton { text: "Delete"; onClicked: { Backend.deleteProfile(confirm.target); confirm.close() } }
            }
        }
    }

    Popup {
        id: editDialog
        property string target: ""
        property string message: ""
        onOpened: message = ""
        anchors.centerIn: Overlay.overlay
        modal: true
        padding: 18
        width: 440
        background: Rectangle { color: Theme.panel; radius: 14; border.width: 1; border.color: Theme.line }
        ColumnLayout {
            width: parent.width
            spacing: 12
            Text { text: "Edit \"" + editDialog.target + "\""; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text { text: "Name"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: editName
                    Layout.fillWidth: true
                    color: Theme.tx; font.family: Theme.font; font.pixelSize: 13
                    background: Rectangle { radius: 8; color: Theme.panel2; border.width: 1; border.color: Theme.line }
                }
                PrimaryButton {
                    text: "Rename"
                    onClicked: {
                        if (Backend.renameProfile(editDialog.target, editName.text)) editDialog.close();
                        else editDialog.message = "That name is empty, unchanged or already used.";
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }
            Text { text: "Lighting"; color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12 }
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: "To change what this profile looks like, load it, adjust the lights on the Lighting screen, then come back and replace it. The old version goes to the Recycle Bin."
                color: Theme.tx2; font.family: Theme.font; font.pixelSize: 12
            }
            RowLayout {
                Layout.fillWidth: true
                GhostButton { text: "Load it to adjust"; onClicked: { Backend.loadProfile(editDialog.target); editDialog.close() } }
                Item { Layout.fillWidth: true }
                PrimaryButton { text: "Replace with current"; onClicked: { Backend.replaceProfile(editDialog.target); editDialog.close() } }
            }
            Text { visible: editDialog.message !== ""; text: editDialog.message; color: Theme.bad; font.family: Theme.font; font.pixelSize: 12 }
            RowLayout {
                Item { Layout.fillWidth: true }
                GhostButton { text: "Close"; onClicked: editDialog.close() }
            }
        }
    }

    Popup {
        id: saveDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        padding: 18
        width: 380
        background: Rectangle { color: Theme.panel; radius: 14; border.width: 1; border.color: Theme.line }
        ColumnLayout {
            width: parent.width
            spacing: 12
            Text { text: "Save current lighting as a profile"; color: Theme.tx; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            TextField {
                id: saveName
                Layout.fillWidth: true
                placeholderText: "Profile name"
                color: Theme.tx; font.family: Theme.font; font.pixelSize: 13
                background: Rectangle { radius: 8; color: Theme.panel2; border.width: 1; border.color: Theme.line }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                GhostButton { text: "Cancel"; onClicked: saveDialog.close() }
                PrimaryButton { text: "Save"; onClicked: { if (Backend.saveProfile(saveName.text)) saveDialog.close() } }
            }
        }
    }
}
