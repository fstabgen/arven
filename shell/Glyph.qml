import QtQuick
import QtQuick.Shapes
import "ui"

// Линейный значок 24×24 из SVG-пути.
Item {
    id: glyph
    property string path: ""
    property color color: Style.text
    property int size: 20
    implicitWidth: size
    implicitHeight: size
    Shape {
        width: 24
        height: 24
        scale: glyph.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: glyph.color
            strokeWidth: 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: glyph.path }
        }
    }
}
