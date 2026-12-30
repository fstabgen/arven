import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "ui"

// После верного пароля: размытый рабочий стол и открывающийся замок.
Item {
    id: veil
    property string picture: ""    // снимок экрана, сделанный перед блокировкой
    property real open: 0          // 0 замок закрыт, 1 открыт
    // прозрачность применяется к готовой картинке, иначе сквозь корпус видно дужку
    layer.enabled: true

    Rectangle { anchors.fill: parent; color: Style.bg }
    Image {
        id: shot
        anchors.fill: parent
        source: veil.picture
        cache: false
        asynchronous: false
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: shot
        visible: shot.status === Image.Ready
        blurEnabled: true
        blur: 1
        blurMax: 64
        autoPaddingEnabled: false
    }
    Rectangle { anchors.fill: parent; color: Style.bg; opacity: 0.3 }

    Item {
        anchors.centerIn: parent
        width: 120
        height: 140
        Shape {      // дужка поднимается и отворачивается
            width: 120
            height: 80
            y: 6 - 22 * veil.open
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Style.text
                strokeWidth: 12
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathSvg { path: "M32 78V42a28 28 0 0 1 56 0V78" }
            }
            transform: Rotation { origin.x: 88; origin.y: 70; angle: 24 * veil.open }
        }
        Rectangle {
            y: 62
            width: 120
            height: 78
            radius: 26
            color: Style.accent
            Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: Style.onAccent }
        }
    }
}
