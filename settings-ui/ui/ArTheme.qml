import QtQuick
import "Style.js" as Style

// Луна и солнце. Значки нарисованы, чтобы не зависеть от шрифтов.
Rectangle {
    id: root
    property bool dark: true
    signal edited(bool next)
    implicitWidth: 76
    implicitHeight: 36
    radius: 18
    color: Style.card

    Rectangle {
        x: root.dark ? 4 : 40
        y: 2
        width: 32
        height: 32
        radius: 16
        color: Style.accent
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
    Repeater {
        model: 2                 // 0 — луна, 1 — солнце
        Canvas {
            required property int index
            readonly property bool on: root.dark === (index === 0)
            x: 4 + index * 36 + 7
            y: 9
            width: 18
            height: 18
            onOnChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.fillStyle = c.strokeStyle = on ? Style.onAccent : Style.muted
                c.beginPath()
                if (index === 0) {
                    c.arc(9, 9, 7, 0, 2 * Math.PI)
                    c.fill()
                    c.globalCompositeOperation = "destination-out"
                    c.beginPath()
                    c.arc(12.5, 6, 6, 0, 2 * Math.PI)
                    c.fill()
                } else {
                    c.arc(9, 9, 3.5, 0, 2 * Math.PI)
                    c.fill()
                    c.lineWidth = 1.6
                    c.lineCap = "round"
                    for (let i = 0; i < 8; i++) {
                        const a = i * Math.PI / 4
                        c.beginPath()
                        c.moveTo(9 + 5.8 * Math.cos(a), 9 + 5.8 * Math.sin(a))
                        c.lineTo(9 + 8 * Math.cos(a), 9 + 8 * Math.sin(a))
                        c.stroke()
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -9
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.dark = parent.index === 0
                    root.edited(root.dark)
                }
            }
        }
    }
}
