import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "../ui"
import "../ui/Style.js" as Style

// Выход, микрофон и громкость каждой программы. Всё меняется сразу.
ScrollView {
    id: page
    readonly property var devices: Pipewire.nodes.values.filter(node => node.audio && !node.isStream)
    // программы, которые сейчас играют в выбранный выход
    readonly property var players: links.linkGroups.map(group => group.source).filter(node => node && node.audio)
    clip: true
    contentWidth: availableWidth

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
