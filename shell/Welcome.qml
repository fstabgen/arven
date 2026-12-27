import QtQuick
import Quickshell
import Quickshell.Io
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

    FileView { id: versionFile; path: window.shell.root + "/VERSION"; blockLoading: true }

    WelcomeScene {
        version: versionFile.text().trim()
        anchors.fill: parent
        keys: window.shell.settings.keys
        keep: false
        onFinished: keep => window.shell.closeWelcome(keep)
    }
}
