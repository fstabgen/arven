//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
import QtQuick
import Quickshell
import "ui/Style.js" as Style

// Окно «Arven Update».
ShellRoot {
    // обновление подменяет файлы окна: перезагружаться на ходу нельзя, оборвётся анимация и само обновление
    Component.onCompleted: Quickshell.watchFiles = false

    // пока идёт установка или обновление, закрытое окно только прячется, чтобы не оборвать их
    FloatingWindow {
        id: window
        title: "Arven Update"
        implicitWidth: 900
        implicitHeight: 640
        color: Style.bg
        onClosed: if (!updater.working) Qt.quit()

        Updater {
            id: updater
            anchors.fill: parent
            root: Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")
            onWorkingChanged: if (!working && !window.visible) Qt.quit()
        }
    }
}
