import QtQuick
import "Style.js" as Style

// Сочетание задаётся нажатием. Формат как у Wayfire: <super> KEY_Q
ArButton {
    id: key
    property string value: ""
    property bool waiting: false
    signal edited(string next)
    text: waiting ? "нажмите клавиши…" : value === "none" || !value ? "не задано"
        : value.replace(/<(\w+)>/g, "$1 +").replace(/KEY_/g, "").replace(/\|/g, "или")
    active: true
    onClicked: { waiting = true; forceActiveFocus() }
    onActiveFocusChanged: if (!activeFocus) waiting = false

    // по скан-коду, чтобы русская раскладка не мешала
    function name(code) {
        const rows = { 2: "1234567890", 16: "QWERTYUIOP", 30: "ASDFGHJKL", 44: "ZXCVBNM" }
        for (const first in rows) {
            const at = code - first
            if (at >= 0 && at < rows[first].length)
                return rows[first][at]
        }
        const other = { 14: "BACKSPACE", 15: "TAB", 28: "ENTER", 57: "SPACE", 87: "F11", 88: "F12", 99: "SYSRQ",
            102: "HOME", 103: "UP", 104: "PAGEUP", 105: "LEFT", 106: "RIGHT", 107: "END", 108: "DOWN",
            109: "PAGEDOWN", 110: "INSERT", 111: "DELETE" }
        return code >= 59 && code <= 68 ? "F" + (code - 58) : other[code] || ""
    }
    Keys.onPressed: event => {
        if (!waiting)
            return
        event.accepted = true
        if (event.key === Qt.Key_Escape) { waiting = false; return }
        const found = name(event.nativeScanCode - 8)
        if (!found)
            return
        const mods = [[Qt.MetaModifier, "<super>"], [Qt.ControlModifier, "<ctrl>"],
            [Qt.AltModifier, "<alt>"], [Qt.ShiftModifier, "<shift>"]]
            .filter(pair => event.modifiers & pair[0]).map(pair => pair[1])
        waiting = false
        value = mods.concat(["KEY_" + found]).join(" ")
        edited(value)
    }
}
