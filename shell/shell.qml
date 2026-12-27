//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
//@ pragma IconTheme Papirus-Dark
import QtQuick
import Quickshell
import Quickshell.Io

// Фоновая служба Arven: панель, «Пуск», скриншоты и переходы.
ShellRoot {
    id: app

    readonly property string root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/arven"
    property var settings: null
    property var workspaces: ({})   // по имени экрана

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
        model: app.settings ? Quickshell.screens : []
        Panel {
            required property var modelData
            screen: modelData
            shell: app
        }
    }

    // приветствие: один раз, при первой загрузке настроек
    property bool welcoming: false
    property bool welcomed: false
    onSettingsChanged: if (settings && !welcomed) { welcomed = true; welcoming = settings.desktop.welcome === true }

    function closeWelcome(keep) {
        welcoming = false
        save(next => next.desktop.welcome = keep)
    }

    LazyLoader {
        active: app.welcoming
        Welcome { shell: app }
    }

    Screenshot { id: screenshot; shell: app }

    Launcher {
        id: launcher
        shell: app
        quiet: notifications.quiet
        onQuietRequested: notifications.quiet = !notifications.quiet
        onScreenshot: screenshot.open()
        onSession: name => curtain.run(name)
    }

    Curtain { id: curtain; shell: app }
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
        else launcher.toggle()
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { launcher.toggle() }
        function terminal(): void { launcher.terminalKey() }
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
