import QtQuick

// Режим питания: чем быстрее, тем толще ползунок и живее жидкость.
Item {
    id: root
    property int level: 1          // 0 тихий, 1 обычный, 2 быстрый
    property int count: 3          // без быстрого режима их два
    signal picked(int level)
    implicitHeight: 84
    implicitWidth: 320

    readonly property real share: level / 2
    property real phase: 0
    onPhaseChanged: liquid.requestPaint()

    Timer {
        interval: 33
        repeat: true
        running: root.visible && root.level > 0
        onTriggered: root.phase += root.level === 2 ? 0.34 : 0.09
    }

    Item {
        id: track
        width: parent.width
        height: [8, 30, 52][root.level]
        y: 28 - height / 2
        Behavior on height { NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
        onHeightChanged: liquid.requestPaint()

        Rectangle { anchors.fill: parent; radius: height / 2; color: Style.field }
        Canvas {
            id: liquid
            anchors.fill: parent
            visible: root.level > 0
            onPaint: {
                const c = getContext("2d")
                c.reset()
                if (root.level === 0) return
                const r = height / 2, fast = root.level === 2
                const end = Math.max(height, width * root.level / (root.count - 1))
                c.beginPath()
                c.roundedRect(0, 0, width, height, r, r)
                c.clip()
                // два слоя волн; волна бежит по поверхности
                for (let layer = 0; layer < 2; layer++) {
                    c.globalAlpha = layer ? 1 : 0.45
                    c.fillStyle = Style.accent
                    c.beginPath()
                    c.moveTo(0, height)
                    for (let x = 0; x <= end; x += 4) {
                        const amp = height * (fast ? 0.16 : 0.09)
                        c.lineTo(x, height * (layer ? 0.3 : 0.18) + amp * Math.sin(x / 22 - root.phase * (layer ? 1 : 1.4) + layer * 2))
                    }
                    c.lineTo(end, height)
                    c.fill()
                }
                if (!fast) return
                // «ветер»: штрихи летят сквозь жидкость
                c.globalAlpha = 0.7
                c.strokeStyle = Style.onAccent
                c.lineWidth = 2
                c.lineCap = "round"
                for (let i = 0; i < 9; i++) {
                    const len = 18 + (i % 3) * 14
                    const x = ((root.phase * (34 + i % 4 * 9) + i * 97) % (width + len)) - len
                    const y = height * (0.36 + (i % 5) * 0.12)
                    c.beginPath()
                    c.moveTo(x, y)
                    c.lineTo(x + len, y)
                    c.stroke()
                }
            }
        }
    }
    Rectangle {
        width: 30
        height: 30
        radius: area.pressed ? 10 : 15
        y: 28 - height / 2
        x: (root.width - width) * root.level / (root.count - 1)
        color: Style.text
        border.width: 4
        border.color: Style.accent
        Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: area
        width: parent.width
        height: 56
        function pick(x) {
            const next = Math.max(0, Math.min(root.count - 1, Math.round(x / width * (root.count - 1))))
            if (next !== root.level) root.picked(next)
        }
        onPressed: mouse => pick(mouse.x)
        onPositionChanged: mouse => pick(mouse.x)
    }
    Repeater {
        model: ["тихий", "обычный", "быстрый"].slice(0, root.count)
        Text {
            required property string modelData
            required property int index
            y: 64
            x: (root.width - width) * index / (root.count - 1)
            text: modelData
            color: root.level === index ? Style.accent : Style.muted
            font.pixelSize: 13
            font.weight: root.level === index ? Font.Bold : Font.Normal
        }
    }
    onLevelChanged: liquid.requestPaint()
}
