import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "ui"
import "js/Sound.js" as Sound

// Уведомления: карточки в правом верхнем углу и история в «Пуске».
// История хранится в ~/.local/state/arven/notifications.json и переживает перезапуск.
Scope {
    id: root
    property var shell
    property int nowMinutes: 0
    readonly property var options: shell && shell.settings && shell.settings.notifications
                                    ? shell.settings.notifications : ({ quiet: false, schedule: false, from: "23:00", to: "07:00" })
    // «не беспокоить»: вручную или по расписанию; показываются только срочные
    readonly property bool quiet: Sound.quiet(options, nowMinutes)
    property var history: []     // для списка в «Пуске», новые сверху
    property bool ready: false

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const now = new Date()
            root.nowMinutes = now.getHours() * 60 + now.getMinutes()
        }
    }

    function toggleQuiet() {
        if (!root.shell) return
        root.shell.save(s => { s.notifications.quiet = !(s.notifications.quiet === true) })
    }

    readonly property string historyDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
                                         + "/arven"
    readonly property string historyPath: historyDir + "/notifications.json"
    property bool dirReady: false

    function save() {
        if (!root.ready) return
        try { historyFile.setText(JSON.stringify(root.history)) } catch (error) { console.warn(error) }
    }

    // копируем текст: сам объект уведомления пропадает вместе с карточкой
    function remember(notification) {
        const image = String(notification.image || "")
        const own = image.startsWith("/") || image.startsWith("file:")   // остальные картинки живут только с карточкой
        const icon = notification.appIcon || notification.desktopEntry
        const entry = { id: notification.id, title: notification.summary || notification.appName, body: notification.body,
                        picture: own ? image : icon ? Quickshell.iconPath(icon, true) : "",
                        time: Qt.formatDateTime(new Date(), "HH:mm"), stamp: Date.now() }
        history = [entry].concat(history.filter(old => old.id !== entry.id)).slice(0, 50)
        save()
    }

    function clear() {
        history = []
        save()
        for (const notification of Array.from(server.trackedNotifications.values)) notification.dismiss()
    }

    // FileView не создаёт папку сам: без неё история не сохранится
    Process {
        id: makeDir
        command: ["mkdir", "-p", root.historyDir]
        onExited: {
            root.dirReady = true
            historyFile.reload()
        }
    }

    FileView {
        id: historyFile
        path: root.historyPath
        blockLoading: true
        blockWrites: false
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(text())
                if (Array.isArray(parsed)) {
                    const loaded = parsed.filter(entry => entry && typeof entry === "object" && entry.title)
                        .map(entry => ({ id: Number(entry.id) || 0, title: String(entry.title),
                            body: String(entry.body || ""), picture: String(entry.picture || ""),
                            time: String(entry.time || ""), stamp: Number(entry.stamp) || 0 }))
                    const current = root.history.slice()
                    const older = loaded.filter(entry => !entry.id || !current.some(item => item.id === entry.id))
                    root.history = current.concat(older).slice(0, 50)
                }
            } catch (error) { console.warn(error) }
            root.ready = true
        }
        onLoadFailed: {
            if (!root.dirReady) {
                if (!makeDir.running) makeDir.running = true
                return
            }
            root.ready = true
            if (root.history.length) root.save()
        }
    }

    NotificationServer {
        id: server
        bodySupported: true
        actionsSupported: true      // только действие по щелчку, кнопок нет
        imageSupported: true
        onNotification: notification => {
            if (!notification.transient) root.remember(notification)   // в «не беспокоить» тоже запоминаем
            const critical = notification.urgency === NotificationUrgency.Critical
            if (!root.quiet || critical) notification.tracked = true
            if (root.shell && (!root.quiet || critical)
                    && Sound.want(root.shell.settings, notification.appName || notification.desktopEntry || "")) {
                const command = Sound.command(Number(root.shell.settings.sound.volume))
                if (command) Quickshell.execDetached(["sh", "-c", command])
            }
        }
    }

    Loader {
        active: server.trackedNotifications.values.length > 0
        sourceComponent: PanelWindow {
            anchors { top: true; right: true }
            margins { top: 8; right: 8 }
            implicitWidth: 360
            implicitHeight: Math.max(1, cards.implicitHeight)
            exclusionMode: ExclusionMode.Normal
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay

            Column {
                id: cards
                width: parent.width
                spacing: 8
                Repeater {
                    // не больше четырёх самых новых
                    model: server.trackedNotifications.values.slice(-4)
                    ClippingRectangle {
                        id: card
                        required property var modelData
                        readonly property bool critical: modelData.urgency === NotificationUrgency.Critical
                        // своя картинка, иначе значок программы; пусто — нарисуем колокольчик
                        readonly property string picture: modelData.image
                            || (modelData.appIcon || modelData.desktopEntry
                                ? Quickshell.iconPath(modelData.appIcon || modelData.desktopEntry, true) : "")
                        // фигура на фоне: у каждого уведомления своя, но не меняется при перерисовке
                        readonly property int shape: modelData.id % 4
                        width: cards.width
                        implicitHeight: Math.max(80, content.implicitHeight + 32)
                        radius: 28
                        color: Style.bg
                        border.width: critical ? 2 : 0
                        border.color: Style.danger

                        Rectangle {
                            width: 110
                            height: 110
                            x: card.width - 78
                            y: card.shape % 2 ? -36 : card.height - 70
                            radius: [55, 34, 18, 44][card.shape]
                            rotation: [0, 20, 45, -15][card.shape]
                            color: card.critical ? Style.danger : Style.accent
                            opacity: 0.14
                        }

                        // время от программы приходит в миллисекундах, 0 и -1 значат «на наше усмотрение»
                        Timer {
                            readonly property real asked: card.modelData.expireTimeout
                            interval: asked > 0 ? (asked < 100 ? asked * 1000 : asked) : 6000
                            running: !card.critical && !hover.containsMouse
                            onTriggered: card.modelData.expire()
                        }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                // левая открывает программу, правая просто закрывает
                                if (mouse.button === Qt.LeftButton) {
                                    const action = card.modelData.actions.find(item => item.identifier === "default")
                                    if (action) action.invoke()
                                }
                                card.modelData.dismiss()
                            }
                        }
                        Rectangle {
                            id: badge
                            x: 16
                            y: 16
                            width: 48
                            height: 48
                            radius: 18
                            color: Style.soft
                            IconImage {
                                anchors.centerIn: parent
                                visible: card.picture !== ""
                                implicitSize: 32
                                source: card.picture
                            }
                            Shape {
                                anchors.centerIn: parent
                                visible: card.picture === ""
                                width: 24
                                height: 24
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeColor: Style.accent
                                    strokeWidth: 2
                                    fillColor: "transparent"
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg { path: "M6 17V11a6 6 0 0 1 12 0v6l2 2H4zM10 21h4" }
                                }
                            }
                        }
                        Column {
                            id: content
                            x: 76
                            y: 16
                            width: parent.width - 96
                            spacing: 4
                            Text {
                                width: parent.width
                                text: card.modelData.summary || card.modelData.appName
                                textFormat: Text.PlainText
                                color: Style.text
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: card.modelData.body
                                textFormat: Text.PlainText
                                color: Style.muted
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                                maximumLineCount: 5
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
