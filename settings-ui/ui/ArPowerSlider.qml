import QtQuick
import QtQuick.Shapes

// Режим питания: чем быстрее, тем толще ползунок и живее жидкость.
Item {
    id: root
    property int level: 1          // 0 тихий, 1 обычный, 2 быстрый
    property int count: 3          // без быстрого режима их два
    signal picked(int level)
    implicitHeight: 84
    implicitWidth: 320

    property real pos: 1           // положение кружка, пока тянут — любое
    property real phase: 0
    onLevelChanged: if (!area.pressed) pos = level
    Component.onCompleted: pos = level
    Behavior on pos { enabled: !area.pressed; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    // толщина зависит только от положения, а середина всегда на одной высоте
    readonly property real thick: pos <= 1 ? 8 + 22 * pos : 30 + 22 * (pos - 1)
    readonly property real middle: 30
    readonly property real travel: width - 30
    readonly property real knob: 15 + travel * pos / (count - 1)

    Timer {
        interval: 33
        repeat: true
        running: root.visible && root.pos > 0.05
        onTriggered: root.phase += 0.08 + 0.26 * Math.max(0, root.pos - 1)
    }

    Rectangle {
        y: root.middle - height / 2
        width: parent.width
        height: root.thick
        radius: height / 2
        color: Style.field
    }
    Rectangle {
        id: fill
        y: root.middle - height / 2
        width: Math.min(parent.width, root.knob + height / 2)
        height: root.thick
        radius: height / 2
        color: Style.accent
    }
    Shape {      // блик-волна внутри жидкости
        visible: root.thick > 16
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: Qt.alpha(Style.onAccent, 0.22)
            PathSvg {
                path: {
                    const left = fill.height / 2, right = Math.max(left, root.knob)
                    let d = "M" + left + " " + root.middle
                    for (let x = left; x <= right; x += 6)
                        d += " L" + x + " " + (root.middle + root.thick * 0.16 * Math.sin(x / 22 - root.phase))
                    return d + " L" + right + " " + (root.middle + root.thick * 0.36) + " L" + left + " " + (root.middle + root.thick * 0.36) + " Z"
                }
            }
        }
    }
    Repeater {      // «ветер»
        model: 8
        Rectangle {
            required property int index
            readonly property real run: Math.max(1, root.knob - 60)
            opacity: Math.max(0, root.pos - 1) * 0.8
            visible: opacity > 0
            width: 14 + (index % 3) * 10
            height: 2
            radius: 1
            color: Style.onAccent
            x: 16 + (root.phase * (26 + index % 4 * 7) + index * 83) % run
            y: root.middle + root.thick * (-0.3 + (index % 5) * 0.15)
        }
    }
    Rectangle {
        width: 30
        height: 30
        radius: area.pressed ? 10 : 15
        x: root.knob - 15
        y: root.middle - 15
        color: Style.text
        border.width: 4
        border.color: Style.accent
    }
    MouseArea {
        id: area
        width: parent.width
        height: 60
        preventStealing: true      // иначе прокрутка страницы отнимает перетаскивание
        function follow(x) { root.pos = Math.max(0, Math.min(1, (x - 15) / root.travel)) * (root.count - 1) }
        onPressed: mouse => follow(mouse.x)
        onPositionChanged: mouse => follow(mouse.x)
        onReleased: {
            const next = Math.round(root.pos)
            root.pos = next
            if (next !== root.level) root.picked(next)
        }
        onCanceled: root.pos = root.level
    }
    Repeater {
        model: ["тихий", "обычный", "быстрый"].slice(0, root.count)
        Text {
            required property string modelData
            required property int index
            y: 66
            x: (root.width - width) * index / (root.count - 1)
            text: modelData
            color: Math.round(root.pos) === index ? Style.accent : Style.muted
            font.pixelSize: 13
            font.weight: Math.round(root.pos) === index ? Font.Bold : Font.Normal
        }
    }
}
