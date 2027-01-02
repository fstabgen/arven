import QtQuick
import Quickshell
import "ui"

// Подсказка при наведении на значок: название программы и заголовки её окон.
PopupWindow {
    id: tip
    property Item owner
    property string heading: ""
    property string details: ""
    property bool below: false
    property bool open: false

    // ширину считаем по буквам, чтобы не зациклить её на ширине текста
    FontMetrics { id: headingFont; font.pixelSize: 13; font.weight: Font.DemiBold }
    FontMetrics { id: notesFont; font.pixelSize: 12 }
    readonly property real widest: {
        let width = headingFont.advanceWidth(tip.heading)
        for (const line of tip.details.split("\n"))
            width = Math.max(width, notesFont.advanceWidth(line))
        return width
    }

    anchor.item: owner
    anchor.edges: tip.below ? Edges.Bottom : Edges.Top
    anchor.gravity: tip.below ? Edges.Bottom : Edges.Top
    visible: open
    grabFocus: false
    implicitWidth: Math.min(340, Math.max(96, widest + 28))
    implicitHeight: content.implicitHeight + 32
    color: "transparent"

    Rectangle {
        id: box
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        radius: 14
        color: Style.bg
        border.width: 1
        border.color: Style.line

        Column {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 2
            Text {
                id: title
                width: parent.width
                text: tip.heading
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Style.text
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Text {
                id: notes
                width: parent.width
                visible: text !== ""
                text: tip.details
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 3
                wrapMode: Text.Wrap
                color: Style.muted
                font.pixelSize: 12
            }
        }
    }
}
