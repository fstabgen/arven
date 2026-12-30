import QtQuick
import Quickshell
import Quickshell.Wayland

// Перед блокировкой и выключением стол закрывает чёрная «планета».
Scope {
    id: root
    property var shell
    property string action: ""

    function run(name) {
        if (action) return
        // у блокировки своё вступление: вторая планета поверх не нужна
        if (name === "lock") {
            Quickshell.execDetached(["sh", "-c", shell.settings.apps.lock])
            return
        }
        action = name
        act.restart()
    }

    readonly property int duration: shell.settings && shell.settings.animations.enabled ? 1100 : 0

    Timer {
        id: act
        interval: root.duration + 100
        onTriggered: {
            const commands = {
                lock: ["sh", "-c", root.shell.settings.apps.lock],
                reboot: ["systemctl", "reboot"],
                poweroff: ["systemctl", "poweroff"],
                logout: ["pkill", "-x", "wayfire"]
            }
            Quickshell.execDetached(commands[root.action])
            // если действие не сработало, стол не должен остаться чёрным навсегда
            release.interval = root.action === "lock" ? 900 : 15000
            release.restart()
        }
    }
    Timer { id: release; onTriggered: root.action = "" }

    Variants {
        model: root.action ? Quickshell.screens : []
        PanelWindow {
            id: window
            required property var modelData
            screen: modelData
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay

            Rectangle {
                id: planet
                property real progress: 0
                readonly property real full: Math.sqrt(window.width * window.width + window.height * window.height) + 40
                width: full * (0.45 + 0.55 * progress)
                height: width
                radius: width / 2
                x: (window.width - width) / 2
                // всходит из-под нижнего края в середину экрана
                y: window.height - (window.height / 2 + width / 2) * progress
                color: "black"
                border.width: progress < 1 ? 3 : 0
                border.color: "#5E81AC"
                Component.onCompleted: rise.start()
                NumberAnimation { id: rise; target: planet; property: "progress"; from: 0; to: 1; duration: root.duration; easing.type: Easing.InOutCubic }
            }
            // щелчок после анимации убирает занавес
            MouseArea { anchors.fill: parent; onClicked: if (!act.running) root.action = "" }
        }
    }
}
