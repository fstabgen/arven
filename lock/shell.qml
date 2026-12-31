//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import "ui"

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

    // перед сном (и без анимаций) блокируем сразу, без вступления
    readonly property bool instant: Quickshell.env("ARVEN_LOCK_INSTANT") === "1" || look.intro === false

    // настройки читаются сразу: фон нужен уже в первом кадре
    FileView {
        id: settingsFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/arven/settings.json"
        blockLoading: true
        printErrors: false
    }
    readonly property var saved: {
        try { return JSON.parse(settingsFile.text()) } catch (error) { return ({}) }
    }
    readonly property var look: saved.lock || ({})
    // обои ищутся так же, как в arven-wallpaper
    readonly property string picture: {
        const desktop = saved.desktop || ({ wallpaper: "dusk.png", logo: false })
        let name = desktop.wallpaper || ""
        if (!name) return ""
        if (name.startsWith("~")) name = Quickshell.env("HOME") + name.slice(1)
        if (!name.startsWith("/"))
            name = Quickshell.shellDir + "/../wallpapers/" + (desktop.logo === false ? "plain/" : "") + name
        return "file://" + name.split("/").map(encodeURIComponent).join("/")
    }
    readonly property real blurAmount: (look.blur ?? 70) / 100
    readonly property real dimAmount: (look.dim ?? 40) / 100
    property bool engaged: false        // сессия должна быть заблокирована
    property bool introRunning: false
    property bool veiled: false         // поверх рабочего стола висит размытие
    property real keyOpen: 0
    property real veilOpacity: 1

    // снимки экранов для размытия; только в личном каталоге сессии
    readonly property string shots: Quickshell.env("XDG_RUNTIME_DIR")
    function shot(screen) { return shots ? shots + "/arven-lock-" + screen + ".ppm" : "" }
    function forget() {
        if (shots) Quickshell.execDetached(["sh", "-c", 'rm -f "$1"/arven-lock-*.ppm', "sh", shots])
    }

    function engage() {
        if (preview || opened) return
        engaged = true
    }
    function startIntro() {
        if (introRunning || engaged) return
        if (instant) { engage(); return }
        introRunning = true
        introTime.restart()
    }

    Process {
        id: grab
        running: root.shots !== ""
        command: ["sh", "-c", 'dir=$1; shift; for o in "$@"; do timeout 1 grim -t ppm -o "$o" "$dir/arven-lock-$o.ppm"; done',
                  "sh", root.shots].concat(Quickshell.screens.map(screen => screen.name))
        onExited: root.startIntro()
    }
    // блокировка не зависит ни от снимка, ни от анимации: их отсчитывают таймеры
    Timer { interval: root.instant ? 250 : 500; running: true; onTriggered: root.startIntro() }
    Timer { id: introTime; interval: 1200; onTriggered: root.engage() }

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
                unlocking.restart()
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

    // замок открывается → сессия разблокируется → размытие тает над столом
    SequentialAnimation {
        id: unlocking
        ScriptAction { script: root.veiled = true }
        PauseAnimation { duration: 150 }
        NumberAnimation { target: root; property: "keyOpen"; to: 1; duration: 420; easing.type: Easing.OutBack }
        PauseAnimation { duration: 250 }
        ScriptAction { script: root.engaged = false }
        NumberAnimation { target: root; property: "veilOpacity"; to: 0; duration: 550; easing.type: Easing.InOutSine }
    }
    // выход по таймеру: даже если анимация не идёт, блокировка снимется
    Timer {
        interval: 1700
        running: root.opened
        onTriggered: {
            root.engaged = false
            root.forget()
            Qt.quit()
        }
    }

    // вода уже залила экран его фоном, поэтому части появляются прямо на нём
    component LockScreen: Rectangle {
        property string screenName: ""
        color: Style.bg
        LockSurface {
            anchors.fill: parent
            context: root
            instant: root.instant
            picture: root.picture
            blur: root.blurAmount
            dim: root.dimAmount
            shapes: root.look.shapes !== false
            media: root.look.media !== false
            charge: root.look.battery !== false
        }
        Veil {
            anchors.fill: parent
            visible: opacity > 0
            opacity: root.veiled ? 1 : 0
            open: root.keyOpen
            picture: root.veiled && root.shot(screenName) ? "file://" + root.shot(screenName) : ""
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
    }

    WlSessionLock {
        id: lock
        locked: root.engaged
        // arven-lock ждёт эту метку: только после неё можно засыпать
        onSecureChanged: if (secure) {
            root.introRunning = false
            Quickshell.execDetached(["touch", Quickshell.env("ARVEN_LOCK_MARK")])
        }

        WlSessionLockSurface {
            id: surface
            color: "black"
            LockScreen { anchors.fill: parent; screenName: surface.screen ? surface.screen.name : "" }
        }
    }

    // поверх рабочего стола: вступление до блокировки и размытие после неё
    Variants {
        model: !root.preview && (root.introRunning || root.veiled) ? Quickshell.screens : []

        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.introRunning ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Loader {
                anchors.fill: parent
                active: root.introRunning
                sourceComponent: Intro { picture: root.picture; blur: root.blurAmount; dim: root.dimAmount }
            }
            Veil {
                anchors.fill: parent
                visible: root.veiled
                opacity: root.veilOpacity
                open: root.keyOpen
                picture: root.veiled && root.shot(modelData.name) ? "file://" + root.shot(modelData.name) : ""
            }
        }
    }

    // проба в окне: те же три сцены, но ничего не блокируется
    LazyLoader {
        active: root.preview
        FloatingWindow {
            id: window
            title: "Arven Lock"
            implicitWidth: 900
            implicitHeight: 640
            color: "black"
            onClosed: Qt.quit()

            property bool landed: root.instant
            Timer { interval: 1200; running: true; onTriggered: window.landed = true }
            Loader { anchors.fill: parent; active: !window.landed; sourceComponent: Intro { picture: root.picture; blur: root.blurAmount; dim: root.dimAmount } }
            Loader {
                anchors.fill: parent
                active: window.landed
                sourceComponent: LockScreen { screenName: Quickshell.screens.length ? Quickshell.screens[0].name : "" }
            }
        }
    }

}
