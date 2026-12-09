// LED Slate build standard: the Self Watch / Just Go 5K colour themes and looks.
// Values copied from Self Watch (SwTheme.kt, ThemeColors.kt). Orange + Dark are the defaults.
pragma Singleton
import QtQuick
import LedSlate

QtObject {
    id: theme

    property string themeName: Backend.setting("theme", "orange")
    property string look: Backend.setting("look", "dark")
    onThemeNameChanged: Backend.setSetting("theme", themeName)
    onLookChanged: Backend.setSetting("look", look)

    readonly property bool dark: look === "dark" || (look === "system" && Qt.styleHints.colorScheme !== Qt.Light)

    readonly property var themeOrder: ["turquoise", "purple", "orange", "yellow", "forest"]
    readonly property var themes: ({
        turquoise: { label: "Turquoise", pri: "#19D3C5", sec: "#FFD84D", onPri: "#04342C", onSec: "#412402", accD: "#19D3C5", acc2D: "#FFD84D", accL: "#04342C", acc2L: "#412402" },
        purple:    { label: "Purple",    pri: "#BD93F9", sec: "#7CC8FF", onPri: "#26215C", onSec: "#042C53", accD: "#C5A0FA", acc2D: "#7CC8FF", accL: "#26215C", acc2L: "#042C53" },
        orange:    { label: "Orange",    pri: "#FF8A1F", sec: "#4DABF7", onPri: "#412402", onSec: "#042C53", accD: "#FF993B", acc2D: "#68B8F8", accL: "#412402", acc2L: "#042C53" },
        yellow:    { label: "Yellow",    pri: "#F5B841", sec: "#2E9E5B", onPri: "#412402", onSec: "#E8F5EC", accD: "#F5B841", acc2D: "#77C094", accL: "#412402", acc2L: "#16202A" },
        forest:    { label: "Forest",    pri: "#2E9E5B", sec: "#F5B841", onPri: "#E8F5EC", onSec: "#412402", accD: "#77C094", acc2D: "#F5B841", accL: "#16202A", acc2L: "#412402" }
    })
    readonly property var t: themes[themeName] !== undefined ? themes[themeName] : themes.orange

    // Theme colours
    readonly property color pri:   t.pri
    readonly property color sec:   t.sec
    readonly property color onPri: t.onPri
    readonly property color onSec: t.onSec
    readonly property color acc:   dark ? t.accD : t.accL     // theme colour as small text
    readonly property color acc2:  dark ? t.acc2D : t.acc2L

    // Neutrals of the look
    readonly property color bg:     dark ? "#0B0B0B" : "#F7F6F2"
    readonly property color rail:   dark ? "#070707" : "#EFEDE7"
    readonly property color panel:  dark ? "#16324A" : "#FFFFFF"
    readonly property color panel2: dark ? "#1F4766" : "#E9EEF2"
    readonly property color line:   dark ? Qt.rgba(241/255, 239/255, 232/255, 0.10) : Qt.rgba(22/255, 32/255, 42/255, 0.12)
    readonly property color tx:     dark ? "#F1EFE8" : "#16202A"
    readonly property color tx2:    dark ? "#B4B2A9" : "#5F5E5A"
    readonly property color track:  dark ? "#3A3A38" : "#E2E1DB"

    // Status colours, the same in every theme
    readonly property color warn: "#E0A100"
    readonly property color bad:  "#FF453A"

    // The LED stage stays dark in every look so lights read true
    readonly property color stage: "#0E0F12"

    readonly property string font: "Segoe UI"
    readonly property int radius: 12
}
