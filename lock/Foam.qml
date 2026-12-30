import QtQuick
import QtQuick.Shapes
import "ui"

// Одна фигура MD3: 0 круг, 1 скруглённый квадрат, 2 печенька, 3 капсула.
Item {
    id: foam
    property int kind: 0
    property color tone: Style.accent

    Rectangle {
        visible: foam.kind !== 2
        anchors.centerIn: parent
        width: parent.width
        height: foam.kind === 3 ? parent.height * 0.55 : parent.height
        radius: foam.kind === 1 ? width * 0.3 : height / 2
        color: foam.tone
    }
    Shape {
        visible: foam.kind === 2
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: foam.tone
            PathSvg {
                path: {
                    const r = foam.width / 2
                    let d = ""
                    for (let i = 0; i <= 96; i++) {
                        const a = i / 96 * 2 * Math.PI, k = r * (0.9 + 0.1 * Math.cos(9 * a))
                        d += (i ? " L" : "M") + (r + k * Math.cos(a)).toFixed(1) + " " + (r + k * Math.sin(a)).toFixed(1)
                    }
                    return d + " Z"
                }
            }
        }
    }
}
