import QtQuick
import Quickshell
import Quickshell.Wayland

// Перед выключением, перезагрузкой и выходом стол заливает тот же водопад,
// что и на экране блокировки (Intro.qml — ссылка на lock/).
Scope {
    id: root
    property var shell
    property string action: ""

    function run(name) {
        if (action) return
        // у блокировки водопад свой: второй поверх не нужен
        if (name === "lock") {
            Quickshell.execDetached(["sh", "-c", shell.settings.apps.lock])
            return
        }
        action = name
        act.restart()
    }

    readonly property int duration: shell.settings && shell.settings.animations.enabled ? 1100 : 0

    // фон тот же, что у блокировки: обои ищутся так же, как в arven-wallpaper
    readonly property var look: (shell.settings && shell.settings.lock) || ({})
    readonly property string picture: {
        const desktop = shell.settings && shell.settings.desktop
        let name = (desktop && desktop.wallpaper) || ""
        if (!name) return ""
        if (name.startsWith("~")) name = Quickshell.env("HOME") + name.slice(1)
        if (!name.startsWith("/"))
            name = shell.root + "/wallpapers/" + (desktop.logo === false ? "plain/" : "") + name
        return "file://" + name.split("/").map(encodeURIComponent).join("/")
    }

    Timer {
        id: act
        interval: root.duration + 100
        onTriggered: {
            const commands = {
                reboot: ["systemctl", "reboot"],
                poweroff: ["systemctl", "poweroff"],
                logout: ["pkill", "-x", "wayfire"]
            }
            Quickshell.execDetached(commands[root.action])
            // если действие не сработало, стол не должен остаться закрытым навсегда
            release.restart()
        }
    }
    Timer { id: release; interval: 15000; onTriggered: root.action = "" }

    Variants {
        model: root.action && root.duration ? Quickshell.screens : []
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay

            Intro {
                anchors.fill: parent
                picture: root.picture
                blur: (root.look.blur ?? 70) / 100
                dim: (root.look.dim ?? 40) / 100
            }
            // щелчок после анимации убирает занавес
            MouseArea { anchors.fill: parent; onClicked: if (!act.running) root.action = "" }
        }
    }
}
