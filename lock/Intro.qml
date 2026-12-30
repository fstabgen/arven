import QtQuick
import QtQuick.Shapes
import "ui"

// Перед блокировкой: сверху вниз льётся «вода» цвета экрана блокировки с пеной из фигур MD3.
Item {
    id: intro
    clip: true
    property real flow: 0          // 0 вода над экраном, 1 залила всё
    property real time: 0
    readonly property real front: flow * (height + 320) - 60

    NumberAnimation on flow { to: 1; duration: 1100; easing.type: Easing.InOutSine }
    NumberAnimation on time { from: 0; to: 12; duration: 1200 }

    // три слоя волн: дальние чуть впереди и светлее, передний — сам фон
    Repeater {
        model: 3
        Item {
            id: layer
            required property int index
            readonly property color tone: [Style.soft, Style.card, Style.bg][index]
            readonly property real edge: intro.front + (2 - index) * 46
            width: intro.width
            Rectangle { width: parent.width; height: Math.max(0, layer.edge); color: layer.tone }
            Shape {
                y: layer.edge - 1
                // гребень шире экрана и катится вбок
                x: -((intro.time * (30 + layer.index * 18)) % 240)
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: layer.tone
                    PathSvg {
                        path: {
                            let d = "M0 0"
                            for (let x = 0; x < intro.width + 240; x += 240) d += " q60 70 120 20 q60 -50 120 -20"
                            return d + " L" + (intro.width + 480) + " 0 Z"
                        }
                    }
                }
            }
        }
    }

    // пена: фигуры идут вместе с фронтом воды, каждая покачивается по-своему
    Repeater {
        model: 44
        Foam {
            required property int index
            readonly property real seed: (index * 0.618) % 1
            width: 22 + (index * 37 % 58)
            height: width
            kind: index % 4
            tone: [Style.accent, Style.soft, Style.text, Style.accent, Style.card][index % 5]
            x: intro.width * (index + seed) / 44 - width / 2
            y: intro.front + 20 + (index * 53 % 110) - 55 + 14 * Math.sin(intro.time * 2 + index)
            rotation: index * 40 + intro.time * (index % 2 ? 22 : -22)
        }
    }
}
