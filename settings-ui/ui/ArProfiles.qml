import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import "Style.js" as Style

// Режим питания. Меняется сразу, в settings.json не пишется: его помнит система.
Column {
    id: root
    property bool running: true
    spacing: 8

    Row {
        spacing: 4
        visible: root.running
        Repeater {
            model: [[PowerProfile.PowerSaver, "тихий"], [PowerProfile.Balanced, "обычный"], [PowerProfile.Performance, "быстрый"]]
            ArButton {
                required property var modelData
                visible: modelData[0] !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                text: modelData[1]
                primary: PowerProfiles.profile === modelData[0]
                onClicked: PowerProfiles.profile = modelData[0]
            }
        }
    }
    Text {
        visible: !root.running
        width: parent.width
        text: "служба не запущена: sudo systemctl enable --now power-profiles-daemon"
        color: Style.muted
        font.pixelSize: 13
        wrapMode: Text.Wrap
    }
    Process {
        running: true
        command: ["systemctl", "is-active", "--quiet", "power-profiles-daemon"]
        onExited: exitCode => root.running = exitCode === 0
    }
}
