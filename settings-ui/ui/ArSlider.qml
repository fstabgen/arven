import QtQuick

// Толстый ползунок от 0 до 1. Тянуть, щёлкнуть или крутить колесом.
Item {
    id: slider
    property real value: 0
    property color fill: Style.accent
    signal moved(real value)
    implicitHeight: 44
    implicitWidth: 220

    function set(next) { moved(Math.max(0, Math.min(1, next))) }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 16
        radius: 8
        color: Style.line
        Item {
            // середина ручки: 3 + (ширина - 6) * значение
            width: 3 + (parent.width - 6) * Math.max(0, Math.min(1, slider.value))
            height: parent.height
            clip: true
            Rectangle {
                width: slider.width
                height: parent.height
                radius: 8
                color: slider.fill
            }
        }
    }
    Rectangle {
        x: (slider.width - width) * Math.max(0, Math.min(1, slider.value))
        anchors.verticalCenter: parent.verticalCenter
        width: area.pressed ? 4 : 6
        height: 36
        radius: 3
        color: slider.fill
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        onPressed: mouse => slider.set((mouse.x - 3) / (width - 6))
        onPositionChanged: mouse => slider.set((mouse.x - 3) / (width - 6))
        onWheel: wheel => slider.set(slider.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
    }
}
