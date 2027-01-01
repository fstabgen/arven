import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import "ui"

// Громкость выхода и микрофона; ниже красным — кто их сейчас слушает.
ColumnLayout {
    id: menu
    property var shell
    property var privacy
    signal closeRequested()
    spacing: 12

    PwObjectTracker { objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource] }

    Repeater {
        model: [
            { title: "Звук", sink: true, on: "M4 9h4l5-4v14l-5-4H4zM16 9q3 3 0 6M18.500 6.500q5 5.500 0 11",
              off: "M4 9h4l5-4v14l-5-4H4zM16 9l5 6M21 9l-5 6" },
            { title: "Микрофон", sink: false, on: "M9 6a3 3 0 0 1 6 0v5a3 3 0 0 1-6 0zM5 11a7 7 0 0 0 14 0M12 18v3",
              off: "M9 6a3 3 0 0 1 6 0v5a3 3 0 0 1-6 0zM5 11a7 7 0 0 0 14 0M12 18v3M4 4l16 16" }
        ]
        ColumnLayout {
            id: group
            required property var modelData
            readonly property var node: modelData.sink ? Pipewire.defaultAudioSink : Pipewire.defaultAudioSource
            readonly property var audio: node ? node.audio : null
            readonly property bool muted: audio !== null && audio.muted
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                Text { text: group.modelData.title; color: Style.text; font.pixelSize: 14; font.weight: Font.Medium }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: group.node ? group.node.description || group.node.name : "не найдено"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Style.muted
                    font.pixelSize: 12
                }
            }
            RowLayout {
                spacing: 10
                enabled: group.audio !== null
                opacity: enabled ? 1 : 0.4
                Rectangle {
                    implicitWidth: 40
                    implicitHeight: 40
                    radius: group.muted ? 12 : 20
                    color: group.muted ? Style.accent : Style.card
                    Behavior on radius { NumberAnimation { duration: 150 } }
                    Glyph {
                        anchors.centerIn: parent
                        path: group.muted ? group.modelData.off : group.modelData.on
                        color: group.muted ? Style.onAccent : Style.text
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: group.audio.muted = !group.audio.muted
                    }
                }
                ArSlider {
                    Layout.fillWidth: true
                    value: group.audio ? group.audio.volume : 0
                    opacity: group.muted ? 0.4 : 1
                    onMoved: next => { if (group.audio) group.audio.volume = next }
                }
                Text {
                    Layout.preferredWidth: 38
                    horizontalAlignment: Text.AlignRight
                    text: group.audio ? Math.round(group.audio.volume * 100) + "%" : ""
                    color: Style.text
                    font.pixelSize: 13
                }
            }
        }
    }

    Repeater {
        model: [{ title: "Микрофон использует", apps: menu.privacy.mic },
                { title: "Камеру использует", apps: menu.privacy.camera }]
        Rectangle {
            id: warning
            required property var modelData
            visible: modelData.apps.length > 0
            Layout.fillWidth: true
            implicitHeight: lines.implicitHeight + 20
            radius: 16
            color: Qt.alpha(Style.danger, 0.16)
            RowLayout {
                id: lines
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
                spacing: 10
                Rectangle { implicitWidth: 10; implicitHeight: 10; radius: 5; color: Style.danger }
                Text {
                    Layout.fillWidth: true
                    text: warning.modelData.title + ": " + warning.modelData.apps.join(", ")
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Style.danger
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }
    }

    ArButton {
        Layout.alignment: Qt.AlignRight
        text: "Настройки звука"
        onClicked: {
            menu.closeRequested()
            Quickshell.execDetached(["env", "ARVEN_PAGE=Звук", "quickshell", "-p", menu.shell.root + "/settings-ui"])
        }
    }
}
