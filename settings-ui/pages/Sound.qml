import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "../ui"

// Выход, микрофон, громкость программ и звук событий. Всё меняется сразу.
ArScrollView {
    id: page
    property var app
    property bool events: true
    property int eventVolume: 70
    property bool quietNow: false
    property bool quietSchedule: false
    property string quietFrom: "23:00"
    property string quietTo: "07:00"
    property var mutedApps: []
    property string newApp: ""
    readonly property var devices: Pipewire.nodes.values.filter(node => node.audio && !node.isStream)
    // программы, которые сейчас играют в выбранный выход
    readonly property var players: links.linkGroups.map(group => group.source).filter(node => node && node.audio)

    function loadSound() {
        if (!page.app) return
        page.events = page.app.read("sound.events") !== false
        page.eventVolume = Number(page.app.read("sound.volume") ?? 70)
        page.quietNow = page.app.read("notifications.quiet") === true
        page.quietSchedule = page.app.read("notifications.schedule") === true
        page.quietFrom = page.app.read("notifications.from") || "23:00"
        page.quietTo = page.app.read("notifications.to") || "07:00"
        page.mutedApps = (page.app.read("sound.muted_apps") || []).slice()
    }
    function commit() {
        if (!page.app) return
        page.app.write("sound.events", page.events)
        page.app.write("sound.volume", page.eventVolume)
        page.app.apply()
    }
    function writeNote(key, value) {
        if (!page.app) return
        page.app.write("notifications." + key, value)
        page.app.apply()
    }
    function addMuted() {
        const name = page.newApp.trim()
        if (!name || !page.app) return
        if (!page.mutedApps.some(item => item.toLowerCase() === name.toLowerCase())) {
            page.mutedApps = page.mutedApps.concat([name])
            page.app.write("sound.muted_apps", page.mutedApps)
            page.app.apply()
        }
        page.newApp = ""
    }
    function removeMuted(index) {
        if (!page.app) return
        page.mutedApps = page.mutedApps.filter((item, i) => i !== index)
        page.app.write("sound.muted_apps", page.mutedApps)
        page.app.apply()
    }
    onAppChanged: loadSound()
    Component.onCompleted: loadSound()

    Timer {
        id: quietSave
        interval: 180
        onTriggered: page.commit()
    }

    PwNodeLinkTracker { id: links; node: Pipewire.defaultAudioSink }
    PwObjectTracker { objects: page.devices.concat(page.players) }

    component Volume: RowLayout {
        id: volume
        property var node
        spacing: 12
        ArButton {
            implicitWidth: 64
            leftPadding: 0
            rightPadding: 0
            text: volume.node.audio && volume.node.audio.muted ? "тихо" : "звук"
            active: volume.node.audio !== null && volume.node.audio.muted
            onClicked: volume.node.audio.muted = !volume.node.audio.muted
        }
        ArSlider {
            Layout.fillWidth: true
            value: volume.node.audio ? volume.node.audio.volume : 0
            opacity: volume.node.audio && volume.node.audio.muted ? 0.4 : 1
            onMoved: next => volume.node.audio.volume = next
        }
        Text {
            text: volume.node.audio ? Math.round(volume.node.audio.volume * 100) + "%" : ""
            color: Style.text
            font.pixelSize: 13
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: 42
        }
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: 8

        // «не беспокоить»: вручную или по расписанию
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: quietCard.implicitHeight + 28
            radius: Style.radius
            color: Style.card
            ColumnLayout {
                id: quietCard
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { text: "Не беспокоить"; color: Style.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            text: "уведомления не показываются, только срочные"
                            color: Style.muted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                    }
                    ArSwitch {
                        checked: page.quietNow
                        onToggled: {
                            page.quietNow = checked
                            page.writeNote("quiet", checked)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text { text: "По расписанию"; color: Style.muted; font.pixelSize: 13; Layout.fillWidth: true }
                    ArSwitch {
                        checked: page.quietSchedule
                        onToggled: {
                            page.quietSchedule = checked
                            page.writeNote("schedule", checked)
                        }
                    }
                }
                RowLayout {
                    visible: page.quietSchedule
                    Layout.fillWidth: true
                    spacing: 8
                    Text { text: "с"; color: Style.muted; font.pixelSize: 13 }
                    ArField {
                        implicitWidth: 80
                        horizontalAlignment: TextInput.AlignHCenter
                        text: page.quietFrom
                        validator: RegularExpressionValidator { regularExpression: /([01]?\d|2[0-3]):[0-5]\d/ }
                        onEditingFinished: {
                            page.quietFrom = text
                            page.writeNote("from", text)
                        }
                    }
                    Text { text: "до"; color: Style.muted; font.pixelSize: 13 }
                    ArField {
                        implicitWidth: 80
                        horizontalAlignment: TextInput.AlignHCenter
                        text: page.quietTo
                        validator: RegularExpressionValidator { regularExpression: /([01]?\d|2[0-3]):[0-5]\d/ }
                        onEditingFinished: {
                            page.quietTo = text
                            page.writeNote("to", text)
                        }
                    }
                }
            }
        }

        // тихие приложения: уведомления приходят, но без звука
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: mutedCard.implicitHeight + 28
            radius: Style.radius
            color: Style.card
            ColumnLayout {
                id: mutedCard
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10
                Text { text: "Без звука для программ"; color: Style.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true
                    text: page.mutedApps.length ? "Уведомления этих программ приходят без звука."
                                                : "Пока ни одна программа не отключена."
                    color: Style.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                Repeater {
                    model: page.mutedApps
                    RowLayout {
                        id: mutedRow
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: mutedRow.modelData
                            color: Style.text
                            font.pixelSize: 14
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        ArButton { text: "×"; onClicked: page.removeMuted(mutedRow.index) }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ArField {
                        Layout.fillWidth: true
                        placeholderText: "Название программы, например Telegram"
                        text: page.newApp
                        onTextEdited: page.newApp = text
                        onAccepted: page.addMuted()
                    }
                    ArButton { text: "Добавить"; onClicked: page.addMuted() }
                }
            }
        }

        // звук уведомлений и других событий оболочки
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: eventCard.implicitHeight + 28
            radius: Style.radius
            color: Style.card
            ColumnLayout {
                id: eventCard
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { text: "Звук событий"; color: Style.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            text: "короткий сигнал при уведомлениях"
                            color: Style.muted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                    }
                    ArSwitch {
                        checked: page.events
                        onToggled: {
                            page.events = checked
                            page.commit()
                        }
                    }
                }
                RowLayout {
                    visible: page.events
                    Layout.fillWidth: true
                    spacing: 12
                    Text { text: "Громкость"; color: Style.muted; font.pixelSize: 13 }
                    ArSlider {
                        Layout.fillWidth: true
                        value: page.eventVolume / 100
                        onMoved: next => {
                            page.eventVolume = Math.round(next * 100)
                            if (page.app) page.app.write("sound.volume", page.eventVolume)
                            quietSave.restart()
                        }
                    }
                    Text {
                        text: page.eventVolume + "%"
                        color: Style.text
                        font.pixelSize: 13
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 42
                    }
                }
            }
        }

        Repeater {
            model: [{ title: "Выход", sink: true }, { title: "Микрофон", sink: false }]
            ColumnLayout {
                id: group
                required property var modelData
                readonly property var chosen: modelData.sink ? Pipewire.defaultAudioSink : Pipewire.defaultAudioSource
                readonly property var list: page.devices.filter(node => node.isSink === modelData.sink)
                Layout.fillWidth: true
                spacing: 6
                Text { text: group.modelData.title; color: Style.muted; font.pixelSize: 13; Layout.topMargin: 6 }
                Text {
                    visible: group.list.length === 0
                    text: "не найдено"
                    color: Style.muted
                    font.pixelSize: 13
                }
                Repeater {
                    model: group.list
                    Rectangle {
                        id: device
                        required property var modelData
                        readonly property bool current: group.chosen === modelData
                        Layout.fillWidth: true
                        implicitHeight: body.implicitHeight + 24
                        radius: Style.radius
                        color: Style.card
                        border.width: current ? 1 : 0
                        border.color: Style.accent
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (group.modelData.sink) Pipewire.preferredDefaultAudioSink = device.modelData
                                else Pipewire.preferredDefaultAudioSource = device.modelData
                            }
                        }
                        ColumnLayout {
                            id: body
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                            spacing: 8
                            RowLayout {
                                spacing: 10
                                Rectangle {
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: device.current ? Style.accent : "transparent"
                                    border.width: 1
                                    border.color: device.current ? Style.accent : Style.muted
                                }
                                Text {
                                    text: device.modelData.description || device.modelData.nickname || device.modelData.name
                                    textFormat: Text.PlainText
                                    color: Style.text
                                    font.pixelSize: 14
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                            // ползунок только у выбранного, чтобы не было стены из них
                            Volume { node: device.modelData; visible: device.current; Layout.fillWidth: true }
                        }
                    }
                }
            }
        }

        Text { text: "Программы"; color: Style.muted; font.pixelSize: 13; Layout.topMargin: 6 }
        Text {
            visible: page.players.length === 0
            text: "сейчас ничего не играет"
            color: Style.muted
            font.pixelSize: 13
        }
        Repeater {
            model: page.players
            Rectangle {
                id: player
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 76
                radius: Style.radius
                color: Style.card
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 6
                    Text {
                        text: (player.modelData.properties["application.name"] || player.modelData.name)
                            + (player.modelData.properties["media.name"] ? " · " + player.modelData.properties["media.name"] : "")
                        textFormat: Text.PlainText
                        color: Style.text
                        font.pixelSize: 14
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Volume { node: player.modelData; Layout.fillWidth: true }
                }
            }
        }
    }
}
