import QtQuick
import Quickshell
import Quickshell.Wayland
import "ui"

// Снег на обоях второго и следующих экранов (на первом он живёт в окне рабочего стола).
// Слой лежит под окнами и ловит мышь только там, где есть снег.
PanelWindow {
    id: layer
    property var shell

    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "arven-snow"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Variants {
        id: catches
        model: scene.hit
        Region {
            required property var modelData
            x: modelData.x
            y: modelData.y
            width: modelData.w
            height: modelData.h
        }
    }
    mask: Region { regions: catches.instances }

    SnowScene {
        id: scene
        anchors.fill: parent
        shell: layer.shell
        output: layer.screen.name
    }
}
