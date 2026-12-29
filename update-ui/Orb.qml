import QtQuick
import "ui"

// Большая круглая кнопка обновления.
// mode: "idle" обычная · "ready" светится и пульсирует · "back" возврат: то же, но тише · "filling" наполняется жидкостью · "reboot" красная
Item {
    id: orb
    implicitWidth: 190
    implicitHeight: 190

    property string mode: "idle"
    property string label: ""
    property real level: 0              // 0..1
    property bool enabled_: true
    property color tint: Style.accent
    readonly property bool glowing: mode === "ready" || mode === "back"
    readonly property real strength: mode === "back" ? 0.55 : 1     // насколько яркое свечение
    readonly property color red: "#E0707A"
    readonly property bool pressed: area.pressed
    signal clicked()

    property real phase: 0
    NumberAnimation on phase { from: 0; to: 2 * Math.PI; duration: 1400; loops: Animation.Infinite; running: orb.mode === "filling" }
    onPhaseChanged: liquid.requestPaint()
    onLevelChanged: liquid.requestPaint()
    onModeChanged: liquid.requestPaint()
    onTintChanged: liquid.requestPaint()

    property real pulse: 0
    SequentialAnimation on pulse {
        running: orb.glowing
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 900; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: 900; easing.type: Easing.InOutSine }
    }

    // свечение: несколько прозрачных кругов один в другом
    Repeater {
        model: 6
        Rectangle {
            required property int index
            anchors.centerIn: parent
            width: orb.width + (index + 1) * (6 + 6 * orb.pulse * orb.strength)
            height: width
            radius: width / 2
            color: orb.tint
            opacity: orb.glowing ? (0.05 + 0.04 * orb.pulse) * (1 - index / 7) * orb.strength : 0
        }
    }

    Item {
        id: body
        anchors.fill: parent
        scale: orb.glowing ? 1 + 0.04 * orb.pulse * orb.strength : area.pressed ? 0.96 : area.containsMouse ? 1.02 : 1
        Behavior on scale { enabled: !orb.glowing; NumberAnimation { duration: 140 } }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: orb.glowing ? orb.tint : orb.mode === "reboot" ? orb.red
                 : orb.mode === "filling" ? Style.bg : Style.card
            border.width: orb.mode === "idle" ? 1 : 0
            border.color: Style.line
            Behavior on color { ColorAnimation { duration: 350 } }
        }
        Canvas {
            id: liquid
            anchors.fill: parent
            anchors.margins: 9          // тёмный ободок отделяет кнопку от залитого окна
            visible: orb.mode === "filling"
            onPaint: {
                const c = getContext("2d"), w = width, h = height
                c.reset()
                c.beginPath()
                c.arc(w / 2, h / 2, w / 2, 0, 2 * Math.PI)
                c.clip()
                for (const wave of [{ shift: Math.PI, alpha: 0.45 }, { shift: 0, alpha: 1 }]) {
                    const top = h * (1 - orb.level), high = 7 * Math.min(1, 6 * orb.level * (1 - orb.level) + 0.15)
                    c.beginPath()
                    c.moveTo(0, h)
                    for (let x = 0; x <= w; x += 4)
                        c.lineTo(x, top + high * Math.sin(x / w * 2 * Math.PI + orb.phase + wave.shift))
                    c.lineTo(w, h)
                    c.closePath()
                    c.globalAlpha = wave.alpha
                    c.fillStyle = orb.tint
                    c.fill()
                }
            }
        }
        Text {
            id: caption
            anchors.centerIn: parent
            text: orb.label
            color: orb.glowing || orb.mode === "reboot" ? Style.dark
                 : orb.mode === "filling" ? orb.tint : Style.text
            font.pixelSize: orb.mode === "filling" ? 34 : 19
            font.weight: Font.DemiBold
        }
        // та же надпись тёмным там, где её уже накрыла жидкость
        Item {
            visible: orb.mode === "filling"
            clip: true
            y: 9 + (body.height - 18) * (1 - orb.level)
            width: body.width
            height: Math.max(0, body.height - 9 - y)
            Text {
                x: caption.x
                y: caption.y - parent.y
                text: caption.text
                font: caption.font
                color: Style.dark
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: orb.enabled_ && orb.mode !== "filling"
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: orb.clicked()
    }
}
