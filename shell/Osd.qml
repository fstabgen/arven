import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import "ui"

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
            readonly property var panel: root.shell.settings.panel
            anchors { bottom: true }
            margins { bottom: panel.position === "top" ? 24 : panel.height + 24 }
            // не занимает места, поэтому окна под ним не сдвигаются
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: 340
            implicitHeight: 64
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            mask: Region {}

            Rectangle {
                anchors.fill: parent
                radius: 32
                color: Style.bg

                Rectangle {
                    id: track
                    x: 8
                    y: 8
                    width: parent.width - 80
                    height: 48
                    radius: 24
                    color: Style.card
                    Rectangle {
                        width: 48 + (parent.width - 48) * root.value
                        height: 48
                        radius: 24
                        color: Style.accent
                        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }
                    Shape {      // значок внутри заливки: динамик или солнце
                        x: 12
                        y: 12
                        width: 24
                        height: 24
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: Style.onAccent
                            strokeWidth: 2
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            PathSvg {
                                path: root.title === "Яркость" ? "M16 12A4 4 0 1 1 8 12A4 4 0 1 1 16 12M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.500 1.500M17.500 17.500L19 19M19 5l-1.500 1.500M6.500 17.500L5 19"
                                    : root.title === "Без звука" ? "M4 9h4l5-4v14l-5-4H4zM16 9l5 6M21 9l-5 6"
                                    : "M4 9h4l5-4v14l-5-4H4zM16 9q3 3 0 6M18.500 6.500q5 5.500 0 11"
                            }
                        }
                    }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: Math.round(root.value * 100)
                    color: Style.text
                    font.pixelSize: 20
                    font.weight: Font.Bold
                }
            }
        }
    }
}
