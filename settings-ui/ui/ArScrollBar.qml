import QtQuick
import QtQuick.Controls

// Тонкий ползунок. Ему оставляют место справа, чтобы он не лежал на кнопках.
ScrollBar {
    id: bar
    implicitWidth: 10
    padding: 3
    minimumSize: 0.08
    background: null
    contentItem: Rectangle {
        implicitWidth: 4
        radius: 2
        color: bar.pressed ? Style.accent : bar.hovered ? Style.muted : Style.hover
        opacity: bar.size < 1 ? 1 : 0
    }
}
