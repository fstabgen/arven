import QtQuick
import Quickshell
import Quickshell.Wayland

// Окно приветствия поверх всего на первом экране.
PanelWindow {
    id: window
    property var shell

    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "black"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    WelcomeScene {
        anchors.fill: parent
        keys: window.shell.settings.keys
        keep: false
        onFinished: keep => window.shell.closeWelcome(keep)
    }
}
