import QtQuick

// Гирлянда: провисающий провод и лампочки, которые по очереди пригасают. Мышь не ловит.
Item {
    id: garland
    implicitHeight: 16
    property real step: 30
    property bool blinking: true
    property int phase: 0
    readonly property var colors: ["#E5734F", "#EBCB8B", "#8FBCBB", "#8A93C8"]
    readonly property int count: Math.max(0, Math.floor(width / step))
    readonly property real pitch: count ? width / count : step

    Timer { interval: 650; repeat: true; running: garland.blinking && garland.visible; onTriggered: garland.phase++ }

    Canvas {
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.strokeStyle = "#5C6A5E"
            ctx.lineWidth = 1.5
            ctx.beginPath()
            ctx.moveTo(0, 1)
            for (let i = 0; i < garland.count; i++)
                ctx.quadraticCurveTo((i + 0.5) * garland.pitch, 5, (i + 1) * garland.pitch, 1)
            ctx.stroke()
        }
    }
    Repeater {
        model: garland.count
        Item {
            id: bulb
            required property int index
            readonly property color tone: garland.colors[index % 4]
            readonly property bool lit: (index + garland.phase) % 3 !== 0
            x: (index + 0.5) * garland.pitch
            y: 2
            Rectangle { x: -7; y: -2; width: 14; height: 14; radius: 7; color: bulb.tone; opacity: bulb.lit ? 0.22 : 0; Behavior on opacity { NumberAnimation { duration: 250 } } }
            Rectangle { x: -2; y: 0; width: 4; height: 3; color: "#5C6A5E" }
            Rectangle { x: -3; y: 2; width: 6; height: 8; radius: 3; color: bulb.tone; opacity: bulb.lit ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: 250 } } }
        }
    }
}
