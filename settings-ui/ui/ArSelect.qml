import QtQuick
import QtQuick.Controls
import QtQuick.Shapes

// Тёмный выпадающий список.
ComboBox {
    id: box
    implicitHeight: 36
    implicitWidth: 220
    contentItem: Text { leftPadding: 12; text: box.displayText; color: Style.text; font.pixelSize: 14; verticalAlignment: Text.AlignVCenter }
    indicator: Shape {
        x: box.width - width - 14
        y: (box.height - height) / 2
        width: 16
        height: 10
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Style.muted
            strokeWidth: 2.5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: "M2 2l6 6 6-6" }
        }
    }
    background: Rectangle { radius: Style.radius; color: Style.card; border.color: Style.line }
    delegate: ItemDelegate {
        required property string modelData
        required property int index
        width: box.width
        contentItem: Text { text: modelData; color: Style.text; font.pixelSize: 14 }
        background: Rectangle { color: box.highlightedIndex === index ? Style.hover : "transparent" }
    }
    popup: Popup {
        y: box.height + 4
        width: box.width
        implicitHeight: Math.min(contentItem.implicitHeight + 12, 260)
        padding: 6
        contentItem: ListView { clip: true; implicitHeight: contentHeight; model: box.delegateModel; currentIndex: box.highlightedIndex }
        background: Rectangle { radius: Style.radius; color: Style.card; border.color: Style.line }
    }
}
