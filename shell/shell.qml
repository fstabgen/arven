//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
import QtQuick
import Quickshell
import Quickshell.Io

// Фоновая служба Arven: панель и скриншоты.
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

    Screenshot { id: screenshot; shell: app }

    Launcher {
        id: launcher
        shell: app
        onScreenshot: screenshot.open()
    }

    function openLauncher() {
        const own = app.settings.apps.launcher
        if (own) Quickshell.execDetached(["sh", "-c", own])
        else launcher.toggle()
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { launcher.toggle() }
    }

    IpcHandler {
        target: "screenshot"
        function open(): void { screenshot.open() }
    }
}
