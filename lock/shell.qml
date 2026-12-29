//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam

// Экран блокировки Arven. Запускается только через bin/arven-lock.
// ВАЖНО: если процесс умрёт, не сняв блокировку, композитор оставит экран закрытым.
ShellRoot {
    id: root
    // --preview: обычное окно с настоящей проверкой пароля, ничего не блокируется
    readonly property bool preview: Quickshell.env("ARVEN_LOCK_PREVIEW") === "1"

    property string buffer: ""          // набранное; общее для всех экранов
    property string secret: ""          // отданное на проверку
    property string error: ""
    property bool checking: false
    property bool opened: false         // пароль подошёл, доигрываем анимацию

    function submit() {
        if (checking || opened || buffer === "") return
        secret = buffer
        buffer = ""
        error = ""
        checking = true
        if (!pam.start()) fail("не получилось запустить проверку")
    }

    function fail(message) {
        secret = ""
        checking = false
        error = message
    }

    Component.onCompleted: Quickshell.watchFiles = false

    // настройки PAM берём системные («login»), как при обычном входе
    PamContext {
        id: pam
        onPamMessage: {
            if (!responseRequired) return
            respond(root.secret)
            root.secret = ""
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                root.checking = false
                root.opened = true
                // сторожу: вышли по паролю, поднимать запасной замок не надо
                if (!root.preview) Quickshell.execDetached(["touch", Quickshell.env("ARVEN_LOCK_DONE")])
                leave.restart()
            } else {
                root.fail("не тот пароль · проверьте раскладку")
            }
        }
    }

    // проверка не должна висеть вечно: тогда ввод так и остался бы закрытым
    Timer {
        interval: 15000
        running: root.checking
        onTriggered: {
            pam.abort()
            root.fail("проверка не ответила, попробуйте ещё раз")
        }
    }

    Timer {
        id: leave
        interval: 420
        onTriggered: {
            lock.locked = false
            Qt.quit()
        }
    }

    WlSessionLock {
        id: lock
        locked: !root.preview
        // arven-lock ждёт эту метку: только после неё можно засыпать
        onSecureChanged: if (secure) Quickshell.execDetached(["touch", Quickshell.env("ARVEN_LOCK_MARK")])

        WlSessionLockSurface {
            color: "black"
            LockSurface { anchors.fill: parent; context: root }
        }
    }

    LazyLoader {
        active: root.preview
        FloatingWindow {
            title: "Arven Lock"
            implicitWidth: 900
            implicitHeight: 640
            color: "black"
            onClosed: Qt.quit()
            LockSurface { anchors.fill: parent; context: root }
        }
    }
}
