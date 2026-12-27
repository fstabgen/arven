//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
import QtQuick
import Quickshell
import "ui/Style.js" as Style

// Окно «Arven Update».
ShellRoot {
    FloatingWindow {
        title: "Arven Update"
        implicitWidth: 640
        implicitHeight: 520
        color: Style.bg
        onClosed: Qt.quit()

        Updater {
            anchors.fill: parent
            anchors.margins: 20
            root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")
        }
    }
}
