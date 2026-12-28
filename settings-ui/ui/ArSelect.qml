import QtQuick
import QtQuick.Controls
import "Style.js" as Style

// Тёмный выпадающий список.
ComboBox {
    id: box
    implicitHeight: 36
    implicitWidth: 220
    contentItem: Text { leftPadding: 12; text: box.displayText; color: Style.text; font.pixelSize: 14; verticalAlignment: Text.AlignVCenter }
    indicator: Text { x: box.width - 26; anchors.verticalCenter: parent.verticalCenter; text: "▾"; color: Style.muted }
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
