//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
import QtQuick
import Quickshell
import "ui/Style.js" as Style

// Окно «Arven Update».
ShellRoot {
    // обновление подменяет файлы окна: перезагружаться на ходу нельзя, оборвётся анимация и само обновление
    Component.onCompleted: Quickshell.watchFiles = false

    FloatingWindow {
        title: "Arven Update"
        implicitWidth: 720
        implicitHeight: 600
        color: Style.bg
        onClosed: Qt.quit()

        Updater {
            anchors.fill: parent
            root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")
        }
    }
}
