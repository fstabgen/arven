pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Все цвета и размеры Arven. Если включены «цвета из обоев», arven-apply кладёт палитру
// в colors.json, и всё открытое перекрашивается на лету.
Singleton {
    id: style
    property var palette: ({})

    readonly property color bg: palette.bg || "#1C2029"
    readonly property color side: palette.side || "#1C2029"
    readonly property color card: palette.card || "#242935"
    readonly property color field: palette.field || "#242935"
    readonly property color hover: palette.hover || "#3F465C"
    readonly property color line: palette.line || "#2E3340"
    readonly property color text: palette.text || "#D8DEE9"
    readonly property color muted: palette.muted || "#858EA2"
    readonly property color accent: palette.accent || "#8A93C8"
    readonly property color onAccent: palette.onAccent || "#14161D"
    readonly property color soft: palette.soft || "#333A4C"
    readonly property int radius: 12

    // эти цвета говорят, что сейчас произойдёт, поэтому от обоев не зависят
    readonly property color gold: "#EBCB8B"       // обновить
    readonly property color calm: "#8A93C8"       // вернуться на стабильную
    readonly property color danger: "#E5734F"     // откат к снимку
    readonly property color fresh: "#8FBCBB"      // новый снимок
    readonly property color dark: "#14161D"       // надписи на этих цветах

    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/arven/colors.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { style.palette = JSON.parse(text()).colors || {} } catch (error) { console.warn(error) }
        }
    }
}
