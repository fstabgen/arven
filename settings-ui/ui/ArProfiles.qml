import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower

// Режим питания. Меняется сразу, в settings.json не пишется: его помнит система.
Column {
    id: root
    property bool running: true
    spacing: 8

    readonly property var modes: [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
    ArPowerSlider {
        visible: root.running
        width: parent.width
        count: PowerProfiles.hasPerformanceProfile ? 3 : 2
        level: Math.max(0, root.modes.indexOf(PowerProfiles.profile))
        onPicked: level => PowerProfiles.profile = root.modes[level]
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
