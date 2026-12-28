import QtQuick
import "ui/Style.js" as Style

// Цвет кнопки: взрывается из неё на всё окно и потом втягивается обратно.
Item {
    id: flood
    property Item source                // кнопка, из которой идёт цвет
    property bool on: false
    property color tint: Style.accent
    property real amount: on ? 1 : 0
    property point centre: Qt.point(width / 2, height / 2)
    readonly property real reach: Math.hypot(Math.max(centre.x, width - centre.x), Math.max(centre.y, height - centre.y))

    function aim() { if (source) centre = source.mapToItem(flood, source.width / 2, source.height / 2) }
    onOnChanged: {
        aim()
        if (on) burst.restart()
    }

    Behavior on amount {
        NumberAnimation { duration: flood.on ? 650 : 850; easing.type: flood.on ? Easing.OutQuart : Easing.InOutCubic }
    }

    Rectangle {
        readonly property real size: 2 * (95 + (flood.reach - 95) * flood.amount)
        visible: flood.amount > 0.001
        x: flood.centre.x - size / 2
        y: flood.centre.y - size / 2
        width: size
        height: size
        radius: size / 2
        color: flood.tint
    }

    // брызги в момент взрыва
    property real spray: 1
    NumberAnimation { id: burst; target: flood; property: "spray"; from: 0; to: 1; duration: 750; easing.type: Easing.OutCubic }
    Repeater {
        model: 36
        Rectangle {
            required property int index
            readonly property real angle: index / 36 * 2 * Math.PI + (index % 3) * 0.11
            readonly property real far: 160 + (index * 53) % 230
            readonly property real away: 80 + far * flood.spray
            x: flood.centre.x + Math.cos(angle) * away - width / 2
            y: flood.centre.y + Math.sin(angle) * away - height / 2
            width: (6 + index % 4 * 4) * (1 - flood.spray)
            height: width
            radius: width / 2
            color: index % 2 ? Style.onAccent : Style.text
            visible: flood.spray < 0.99
        }
    }
}
