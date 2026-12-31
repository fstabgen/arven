pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Новогоднее оформление: один ответ на «что сейчас украшено» для всех окон Arven.
// holiday.mode: "auto" по календарю, "on" всегда, "off" никогда.
Singleton {
    id: season
    property var saved: ({})
    property date now: new Date()
    // с 1 декабря по 15 января
    readonly property bool inSeason: now.getMonth() === 11 || (now.getMonth() === 0 && now.getDate() <= 15)
    readonly property string mode: saved.mode || "auto"
    readonly property bool on: mode === "on" || (mode === "auto" && inSeason)

    readonly property bool snow: on && saved.snow !== false
    readonly property bool snowmen: on && saved.snowmen !== false
    readonly property bool garland: on && saved.garland !== false
    readonly property bool tiles: on && saved.tiles !== false
    readonly property bool blizzard: on && saved.blizzard !== false
    readonly property bool hat: on && saved.hat !== false

    Timer { interval: 60000; repeat: true; running: true; onTriggered: season.now = new Date() }

    FileView {
        id: file
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/arven/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: season.read()
    }
    function read() {
        try { season.saved = JSON.parse(file.text()).holiday || {} } catch (error) { season.saved = {} }
    }
    Component.onCompleted: read()
}
