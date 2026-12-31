import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "ui"

// Уведомления: карточки в правом верхнем углу.
Scope {
    id: root
    property var shell
    property bool quiet: false   // «не беспокоить»: показываются только срочные
    property var history: []     // для списка в «Пуске», новые сверху; живёт до перезапуска оболочки

    // копируем текст: сам объект уведомления пропадает вместе с карточкой
    function remember(notification) {
        const image = String(notification.image || "")
        const own = image.startsWith("/") || image.startsWith("file:")   // остальные картинки живут только с карточкой
        const icon = notification.appIcon || notification.desktopEntry
        const entry = { id: notification.id, title: notification.summary || notification.appName, body: notification.body,
                        picture: own ? image : icon ? Quickshell.iconPath(icon, true) : "",
                        time: Qt.formatDateTime(new Date(), "HH:mm") }
        history = [entry].concat(history.filter(old => old.id !== entry.id)).slice(0, 50)
    }

    function clear() {
        history = []
        for (const notification of Array.from(server.trackedNotifications.values)) notification.dismiss()
    }

    NotificationServer {
        id: server
        bodySupported: true
        actionsSupported: true      // только действие по щелчку, кнопок нет
        imageSupported: true
        onNotification: notification => {
            if (!notification.transient) root.remember(notification)   // в «не беспокоить» тоже запоминаем
            if (!root.quiet || notification.urgency === NotificationUrgency.Critical)
                notification.tracked = true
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
