//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
//@ pragma IconTheme Papirus-Dark
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "ui"

// Фоновая служба Arven: панель, «Пуск», скриншоты и переходы.
ShellRoot {
    id: app

    readonly property string root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/arven"
    property var settings: null
    property var workspaces: ({})   // по имени экрана
    // panel.mode "dock": вместо панели один док
    readonly property bool docked: settings !== null && settings.panel.mode === "dock"
    readonly property int dockHeight: settings ? Math.max(56, settings.panel.height + 12) : 56
    readonly property bool launcherOpen: launcher.active
    readonly property var privacy: privacyState
    readonly property var network: networkState

    // открыто не больше одного меню панели, на всех экранах
    property Item openMenu: null
    function toggleMenu(owner) {
        const next = openMenu === owner ? null : owner
        openMenu = null
        // новое открывается после того, как прежнее отпустило захват мыши
        if (next) Qt.callLater(() => openMenu = next)
    }
    function closeMenu(owner) { if (openMenu === owner) openMenu = null }

    Privacy { id: privacyState; root: app.root }
    Network { id: networkState }

    FileView {
        id: settingsFile
        path: app.configDir + "/settings.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { app.settings = JSON.parse(text()) } catch (error) { console.warn(error) }
        }
    }

    Process {
        running: true
        command: [app.root + "/bin/arven-workspaces", "watch"]
        stdout: SplitParser {
            onRead: line => {
                const state = JSON.parse(line)
                const next = Object.assign({}, app.workspaces)
                next[state.name] = state
                app.workspaces = next
            }
        }
    }

    Variants {
        model: app.settings && !app.docked ? Quickshell.screens : []
        Panel {
            required property var modelData
            screen: modelData
            shell: app
        }
    }

    Variants {
        model: app.docked ? Quickshell.screens : []
        Dock {
            required property var modelData
            screen: modelData
            shell: app
        }
    }

    Variants {
        model: app.settings && Season.snow ? Quickshell.screens.slice(1) : []
        Snow {
            required property var modelData
            screen: modelData
            shell: app
        }
    }

    Desktop { id: desktop; shell: app; onLauncherRequested: launcher.toggle() }
    Screenshot { id: screenshot; shell: app }

    Launcher {
        id: launcher
        shell: app
        desk: desktop
        quiet: notifications.quiet
        notices: notifications.history
        onClearNotices: notifications.clear()
        onQuietRequested: notifications.quiet = !notifications.quiet
        onScreenshot: screenshot.open()
        onClipboard: clipboard.toggle()
        onSession: name => curtain.run(name)
    }

    Overview { id: overview; shell: app }
    PolkitDialog {}
    Curtain { id: curtain; shell: app }
    Clipboard { id: clipboard; shell: app }
    Notifications { id: notifications; shell: app }
    Osd { id: osd; shell: app }

    Variants {
        model: app.settings ? Quickshell.screens : []
        Switcher {
            required property var modelData
            screenInfo: modelData
            shell: app
        }
    }

    // Меняет копию настроек и отдаёт её arven-apply: тот проверит и сохранит.
    function save(change) {
        const next = JSON.parse(JSON.stringify(app.settings))
        change(next)
        app.settings = next
        Quickshell.execDetached([app.root + "/bin/arven-apply", "--save", JSON.stringify(next)])
    }

    function openLauncher() {
        const own = app.settings.apps.launcher
        if (own) Quickshell.execDetached(["sh", "-c", own])
        else { openMenu = null; launcher.toggle() }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { app.openMenu = null; launcher.toggle() }
        function terminal(): void { launcher.terminalKey() }
    }

    IpcHandler {
        target: "overview"
        // не show: quickshell принимает это слово за свою подкоманду «ipc show»
        function open(): void { app.openMenu = null; overview.show() }
        function commit(): void { overview.commit() }
    }

    IpcHandler {
        target: "clipboard"
        function toggle(): void { app.openMenu = null; clipboard.toggle() }
    }

    IpcHandler {
        target: "osd"
        function brightness(): void { osd.brightness() }
    }

    IpcHandler {
        target: "screenshot"
        function open(): void { screenshot.open() }
    }
}
