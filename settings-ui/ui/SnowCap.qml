import QtQuick
import QtQuick.Shapes

// Снежная шапка на плитке: скруглена как сама плитка, снизу подтёки.
Shape {
    id: cap
    property real corner: 24
    property int seed: 0
    preferredRendererType: Shape.CurveRenderer

    function outline(w, r) {
        const base = 9, parts = Math.max(3, Math.round(w / 24))
        // боковые края идут ровно по дуге угла плитки
        const inset = r - Math.sqrt(Math.max(0, r * r - (r - base) * (r - base)))
        let d = "M" + inset + " " + base + " C" + inset + " " + base * 0.2 + " " + r * 0.55 + " 0 " + r + " 0 L" + (w - r) + " 0 "
            + "C" + (w - r * 0.55) + " 0 " + (w - inset) + " " + base * 0.2 + " " + (w - inset) + " " + base
        const span = (w - 2 * inset) / parts
        for (let i = 0; i < parts; i++) {
            const right = w - inset - i * span, deep = base + 3 + ((seed + i * 7) % 4) * 2
            d += " Q" + (right - span / 2) + " " + (i % 2 ? base - 2 : deep) + " " + (right - span) + " " + base
        }
        return d + " Z"
    }

    ShapePath {
        strokeColor: "transparent"
        fillColor: "#EEF3FB"
        PathSvg { path: cap.width > 0 ? cap.outline(cap.width, Math.min(cap.corner, cap.width / 2)) : "" }
    }
}
