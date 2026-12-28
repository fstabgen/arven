import QtQuick
import Quickshell.Widgets
import "Style.js" as Style

// Одна строка обоев. ListView создаёт только видимые миниатюры,
// поэтому картинки подгружаются по три, пока их листают.
Item {
    id: root
    property var model: []
    property string current: ""
    property string builtin: ""          // папка встроенных обоев
    signal chosen(string name)
    readonly property real cell: list.width / 3
    implicitHeight: cell * 9 / 16

    function page(step) {
        const limit = Math.max(0, list.contentWidth - list.width)
        slide.to = Math.max(0, Math.min(limit, (slide.running ? slide.to : list.contentX) + step * list.width))
        slide.restart()
    }
    NumberAnimation { id: slide; target: list; property: "contentX"; duration: 260; easing.type: Easing.OutCubic }

    ArButton {
        width: 32
        leftPadding: 0
        rightPadding: 0
        anchors.verticalCenter: parent.verticalCenter
        text: "‹"
        enabled: !list.atXBeginning
        onClicked: root.page(-1)
    }
    ArButton {
        width: 32
        leftPadding: 0
        rightPadding: 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: "›"
        enabled: !list.atXEnd
        onClicked: root.page(1)
    }
    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: 36
        anchors.rightMargin: 36
        orientation: ListView.Horizontal
        interactive: false
        clip: true
        cacheBuffer: 0
        model: root.model
        delegate: Item {
            id: thumb
            required property string modelData
            width: root.cell
            height: list.height
            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: Style.radius
                color: Style.card
                border.width: 2
                border.color: root.current === thumb.modelData ? Style.accent : "transparent"
                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Style.radius - 4
                    color: "transparent"
                    Image {
                        anchors.fill: parent
                        asynchronous: true
                        source: "file://" + (thumb.modelData.startsWith("/") ? "" : root.builtin) + thumb.modelData
                        sourceSize.width: 320
                        fillMode: Image.PreserveAspectCrop
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.chosen(thumb.modelData)
                }
            }
        }
    }
}
