import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "ui"
import "ui/Style.js" as Style

// Уведомления: карточки в правом верхнем углу.
Scope {
    id: root
    property var shell
    property bool quiet: false   // «не беспокоить»: показываются только срочные

    NotificationServer {
        id: server
        bodySupported: true
        actionsSupported: true
        imageSupported: true
        onNotification: notification => {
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
                    Rectangle {
                        id: card
                        required property var modelData
                        readonly property bool critical: modelData.urgency === NotificationUrgency.Critical
                        readonly property string picture: modelData.image
                            || Quickshell.iconPath(modelData.appIcon || modelData.desktopEntry || "dialog-information", "dialog-information")
                        width: cards.width
                        implicitHeight: content.implicitHeight + 24
                        radius: 14
                        color: Style.bg
                        border.width: 1
                        border.color: critical ? "#BF616A" : Style.line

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
                            onClicked: {
                                const action = card.modelData.actions.find(item => item.identifier === "default")
                                if (action) action.invoke()
                                card.modelData.dismiss()
                            }
                        }
                        Row {
                            id: content
                            x: 12
                            y: 12
                            width: parent.width - 24
                            spacing: 12
                            IconImage { implicitSize: 36; source: card.picture }
                            Column {
                                width: parent.width - 48
                                spacing: 4
                                Text {
                                    width: parent.width
                                    text: card.modelData.summary || card.modelData.appName
                                    textFormat: Text.PlainText
                                    color: Style.text
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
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
                                Flow {
                                    width: parent.width
                                    spacing: 4
                                    Repeater {
                                        model: card.modelData.actions.filter(item => item.identifier !== "default")
                                        ArButton {
                                            required property var modelData
                                            text: modelData.text
                                            implicitHeight: 28
                                            onClicked: modelData.invoke()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
