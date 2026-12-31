import QtQuick
import QtQuick.Controls
import Quickshell.Widgets
import "ui"

// История уведомлений на месте плиток «Пуска».
Item {
    id: root
    property var service

    ArButton {
        id: clear
        anchors { right: parent.right; top: parent.top }
        text: "Очистить"
        enabled: root.service.notices.length > 0
        opacity: enabled ? 1 : 0.4
        onClicked: root.service.clearNotices()
    }

    ListView {
        id: list
        // на 12 px шире: ползунок стоит правее карточек и кнопки «Очистить»
        anchors { left: parent.left; right: parent.right; top: clear.bottom; topMargin: 8; bottom: parent.bottom; rightMargin: -12 }
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ArScrollBar {}
        model: root.service.notices
        delegate: Rectangle {
            id: note
            required property var modelData
            width: ListView.view.width - 12
            height: Math.max(56, words.implicitHeight + 20)
            radius: 20
            color: Style.card

            IconImage {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 28
                visible: note.modelData.picture !== ""
                source: note.modelData.picture
            }
            Rectangle {                 // своего значка нет — просто точка
                x: 24
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: Style.accent
                visible: note.modelData.picture === ""
            }
            Column {
                id: words
                x: 54
                width: parent.width - x - 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Item {
                    width: parent.width
                    height: title.implicitHeight
                    Text {
                        id: title
                        width: parent.width - time.width - 8
                        text: note.modelData.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Style.text
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }
                    Text {
                        id: time
                        anchors.right: parent.right
                        text: note.modelData.time
                        color: Style.muted
                        font.pixelSize: 11
                    }
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: note.modelData.body
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    color: Style.muted
                    font.pixelSize: 12
                }
            }
        }
    }

    Text {
        anchors.centerIn: list
        visible: list.count === 0
        text: "пока пусто"
        color: Style.muted
        font.pixelSize: 13
    }
}
