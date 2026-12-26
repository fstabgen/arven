import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import "ui/Style.js" as Style

// Всплывающий индикатор громкости и яркости внизу экрана.
Scope {
    id: root
    property var shell
    property string title: ""
    property real value: 0
    property bool shown: false
    property bool ready: false
    readonly property var sink: Pipewire.defaultAudioSink

    function show(name, level) {
        title = name
        value = Math.max(0, Math.min(1, level))
        shown = true
        hide.restart()
    }
    function volume() {
        if (ready && sink && sink.audio)
            show(sink.audio.muted ? "Без звука" : "Громкость", sink.audio.muted ? 0 : sink.audio.volume)
    }
    function brightness() { reader.running = true }

    // первые значения приходят при запуске и смене устройства, их не показываем
    onSinkChanged: { ready = false; settle.restart() }
    Timer { id: settle; interval: 800; running: true; onTriggered: root.ready = true }
    Timer { id: hide; interval: 1400; onTriggered: root.shown = false }

    PwObjectTracker { objects: [root.sink] }
    Connections {
        target: root.sink ? root.sink.audio : null
        function onVolumeChanged() { root.volume() }
        function onMutedChanged() { root.volume() }
    }

    Process {
        id: reader
        command: ["brightnessctl", "-m", "-c", "backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                const percent = parseInt(text.split(",")[3])
                if (!isNaN(percent)) root.show("Яркость", percent / 100)
            }
        }
    }

    Loader {
        active: root.shown
        sourceComponent: PanelWindow {
            anchors { bottom: true }
            margins { bottom: 24 }
            implicitWidth: 280
            implicitHeight: 56
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            mask: Region {}

            Rectangle {
                anchors.fill: parent
                radius: 18
                color: Style.bg
                border.width: 1
                border.color: Style.line
                Text { x: 18; y: 10; text: root.title; color: Style.text; font.pixelSize: 13 }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    y: 10
                    text: Math.round(root.value * 100) + "%"
                    color: Style.muted
                    font.pixelSize: 13
                }
                Rectangle {
                    x: 18
                    y: 36
                    width: parent.width - 36
                    height: 6
                    radius: 3
                    color: Style.card
                    Rectangle {
                        width: parent.width * root.value
                        height: parent.height
                        radius: 3
                        color: Style.accent
                        Behavior on width { NumberAnimation { duration: 100 } }
                    }
                }
            }
        }
    }
}
