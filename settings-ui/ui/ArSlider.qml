import QtQuick
import "Style.js" as Style

// Толстый ползунок от 0 до 1. Тянуть, щёлкнуть или крутить колесом.
Item {
    id: slider
    property real value: 0
    property color fill: Style.accent
    signal moved(real value)
    implicitHeight: 24
    implicitWidth: 220

    function set(next) { moved(Math.max(0, Math.min(1, next))) }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 8
        radius: 4
        color: Style.line
        Rectangle {
            width: Math.max(height, parent.width * Math.max(0, Math.min(1, slider.value)))
            height: parent.height
            radius: 4
            color: slider.fill
        }
    }
    Rectangle {
        x: (slider.width - width) * Math.max(0, Math.min(1, slider.value))
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
        radius: 9
        color: Style.text
        scale: area.pressed ? 1.2 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        onPressed: mouse => slider.set((mouse.x - 9) / (width - 18))
        onPositionChanged: mouse => slider.set((mouse.x - 9) / (width - 18))
        onWheel: wheel => slider.set(slider.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
    }
}
