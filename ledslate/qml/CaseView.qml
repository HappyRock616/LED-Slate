import QtQuick
import QtQuick.Layouts
import LedSlate

// Lighting tab: the case as set up on the Devices tab, with live LED colours.
Item {
    id: view

    CaseCanvas {
        anchors.fill: parent
        anchors.bottomMargin: 26
        editable: false
    }


    // Saved parts whose headers aren't detected yet (start-up) or are gone: say so, instead of
    // looking like the setup was lost
    Rectangle {
        objectName: "waitingBanner"
        readonly property string msg: { CaseSetup.revision; Backend.detecting; Backend.detectionPercent; return CaseSetup.waitingText() }
        visible: msg !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top; anchors.topMargin: 10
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
    // Not set up yet: point to the Devices tab
    Rectangle {
        visible: { CaseSetup.revision; return CaseSetup.assignedCount() === 0 }
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 420); height: col.implicitHeight + 36
        radius: 14; color: "#1B1E25"; border.width: 1; border.color: "#2A2E36"
        ColumnLayout {
            id: col
            x: 18; y: 18; width: parent.width - 36
            spacing: 10
            Text { text: "Show your own PC here"; color: "#F1EFE8"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: "On the Devices tab, pick a case outline, drop your fans and strips on it, then drag each colour-coded header onto the part it lights. The effects then follow your real layout."
                color: "#9A9890"; font.family: Theme.font; font.pixelSize: 12
            }
            PrimaryButton { text: "Set up on the Devices tab"; onClicked: if (view.Window.window) view.Window.window.screen = "devices" }
        }
    }

    Text {
        anchors.left: parent.left; anchors.bottom: parent.bottom
        anchors.leftMargin: 16; anchors.bottomMargin: 8
        text: "Your case from the Devices tab. Change parts and headers there."
        color: "#9A9890"; font.family: Theme.font; font.pixelSize: 11
    }
}
