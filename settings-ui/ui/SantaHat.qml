import QtQuick
import QtQuick.Shapes

// Новогодняя шапка: красный колпак с загнутым кончиком, меховой край и помпон.
Item {
    implicitWidth: 116
    implicitHeight: 80

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: "#C9453B"
            PathSvg { path: "M14 64 C20 26 44 4 68 6 C90 8 104 28 108 50 L94 52 C92 42 88 36 82 34 L88 64 Z" }
        }
        ShapePath {     // складка
            strokeColor: "transparent"
            fillColor: "#A8362F"
            PathSvg { path: "M82 34 L88 64 L68 64 C78 56 82 45 82 34 Z" }
        }
    }
    Rectangle { x: 4; y: 56; width: 96; height: 22; radius: 11; color: "#F4F7FD" }
    Rectangle { x: 90; y: 44; width: 24; height: 24; radius: 12; color: "#F4F7FD"; border.width: 1; border.color: "#C9D4EA" }
}
