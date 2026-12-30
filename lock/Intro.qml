import QtQuick
import QtQuick.Shapes
import "ui"

// Перед блокировкой: справа влетает звезда, за ней планета, которая закрывает экран.
Item {
    id: intro
    clip: true

    Item {
        id: star
        width: 90
        height: 90
        property real fly: 0
        x: intro.width - (intro.width + 360) * fly
        y: intro.height * 0.28
        Rectangle {      // хвост
            x: 45
            y: 43
            width: 260
            height: 4
            radius: 2
            opacity: 0.6
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Style.accent }
                GradientStop { position: 1; color: "transparent" }
            }
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillColor: Style.text
                PathSvg { path: "M45 0Q51 39 90 45Q51 51 45 90Q39 51 0 45Q39 39 45 0Z" }
            }
        }
        RotationAnimator on rotation { from: 0; to: -180; duration: 900; running: true }
    }

    Rectangle {
        id: planet
        readonly property real full: Math.sqrt(intro.width * intro.width + intro.height * intro.height) * 1.15
        property real grow: 0          // 0 за краем справа, 1 закрыла всё
        width: full * (0.35 + 0.65 * grow)
        height: width
        radius: width / 2
        x: intro.width + (intro.width / 2 - width / 2 - intro.width) * grow
        y: intro.height / 2 - height / 2
        color: Style.accent

        // кратеры бледнеют, когда планета заполняет экран: дальше нужен ровный цвет
        Repeater {
            model: [[0.18, 0.30, 0.16], [0.34, 0.62, 0.10], [0.52, 0.18, 0.07], [0.60, 0.72, 0.13]]
            Rectangle {
                required property var modelData
                x: planet.width * modelData[0]
                y: planet.height * modelData[1]
                width: planet.width * modelData[2]
                height: width
                radius: width / 2
                color: Qt.darker(Style.accent, 1.25)
                opacity: Math.min(1, (1 - planet.grow) * 2.5)
            }
        }
    }

    ParallelAnimation {
        running: true
        NumberAnimation { target: star; property: "fly"; to: 1; duration: 800; easing.type: Easing.InOutSine }
        SequentialAnimation {
            PauseAnimation { duration: 300 }
            NumberAnimation { target: planet; property: "grow"; from: 0; to: 1; duration: 850; easing.type: Easing.InOutCubic }
        }
    }
}
