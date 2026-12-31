import QtQuick
import QtQuick.Shapes
import "ui"

// Перед блокировкой: сверху вниз льётся фон экрана блокировки с пеной из фигур MD3.
// В новогодний сезон вместо воды и пены приходит метель.
Item {
    id: intro
    clip: true
    property real flow: 0          // 0 вода над экраном, 1 залила всё
    property real time: 0
    property string picture: ""
    property real blur: 0.7
    property real dim: 0.4
    readonly property real front: flow * (height + 320) - 60

    NumberAnimation on flow { to: 1; duration: 1100; easing.type: Easing.InOutSine }
    NumberAnimation on time { from: 0; to: 12; duration: 1200 }

    // «вода»: фон стоит на месте, а открывается сверху вниз
    Item {
        width: intro.width
        height: Math.max(0, Math.min(intro.height, intro.front))
        clip: true
        Backdrop {
            width: intro.width
            height: intro.height
            picture: intro.picture
            blur: intro.blur
            dim: intro.dim
        }
    }

    // гребни волн под краем воды: дальний чуть ниже и светлее
    Repeater {
        model: 2
        Shape {
            id: crest
            required property int index
            y: intro.front - 1 + (1 - index) * 34
            x: -((intro.time * (30 + index * 22)) % 240)
            opacity: index ? 0.95 : 0.6
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillColor: Season.blizzard ? (crest.index ? "#EEF3FB" : "#AEBDD9")
                                          : crest.index ? Style.card : Style.soft
                PathSvg {
                    path: {
                        let d = "M0 0"
                        for (let x = 0; x < intro.width + 240; x += 240) d += " q60 70 120 20 q60 -50 120 -20"
                        return d + " Z"
                    }
                }
            }
        }
    }

    // пена: фигуры идут вместе с фронтом воды, каждая покачивается по-своему
    Repeater {
        model: Season.blizzard ? 0 : 44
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

    Loader {
        anchors.fill: parent
        active: Season.blizzard
        sourceComponent: Blizzard { front: intro.front; time: intro.time }
    }
}
