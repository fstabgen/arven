import QtQuick
import "ui"
import "ui/Style.js" as Style

// Заблокировать, перезагрузить, выключить. Подтверждение вырастает прямо из кнопки.
Row {
    id: root
    property var service
    property string asking: ""
    spacing: 2

    Repeater {
        model: [
            { name: "lock", title: "Заблокировать?", yes: "Заблокировать" },
            { name: "reboot", title: "Перезагрузить?", yes: "Перезагрузить" },
            { name: "poweroff", title: "Выключить?", yes: "Выключить" }
        ]
        Item {
            id: slot
            required property var modelData
            required property int index
            readonly property bool open: root.asking === modelData.name
            width: 34
            height: 34
            z: open ? 3 : 0

            Rectangle {
                anchors.fill: parent
                radius: 10
                color: slot.open || area.containsMouse ? Style.hover : "transparent"
                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    sourceSize: Qt.size(36, 36)
                    source: "file://" + root.service.shell.root + "/assets/icons/" + slot.modelData.name + ".svg"
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.asking = slot.open ? "" : slot.modelData.name
                }
            }

            Rectangle {
                id: popup
                // растёт из своей кнопки и не выходит за правый край
                readonly property real edge: (2 - slot.index) * 36
                x: slot.width - width + edge
                y: -height - 8
                width: Math.max(210, question.implicitWidth + 24)
                height: question.implicitHeight + 20
                radius: 14
                color: Style.side
                border.width: 1
                border.color: Style.line
                property real grown: slot.open ? 1 : 0.1
                opacity: slot.open ? 1 : 0
                visible: opacity > 0
                // точка роста — середина своей кнопки
                transform: Scale {
                    origin.x: popup.width - popup.edge - 17
                    origin.y: popup.height + 8
                    xScale: popup.grown
                    yScale: popup.grown
                }
                Behavior on grown { NumberAnimation { duration: root.service.speed; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: root.service.speed } }
                MouseArea { anchors.fill: parent }

                Column {
                    id: question
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: slot.modelData.title
                        color: Style.text
                        font.pixelSize: 14
                    }
                    Row {
                        spacing: 4
                        ArButton { text: "Отмена"; onClicked: root.asking = "" }
                        ArButton { text: slot.modelData.yes; primary: true; onClicked: root.service.session(slot.modelData.name) }
                    }
                    ArButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: slot.modelData.name === "poweroff"
                        text: "Выйти из сеанса"
                        onClicked: root.service.session("logout")
                    }
                }
            }
        }
    }
}
