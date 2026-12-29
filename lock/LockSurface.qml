import QtQuick
import "ui"

// Что видно на заблокированном экране: часы и «планета», вокруг которой каждый
// набранный знак зажигает спутник. Пока пароль проверяется, спутники кружатся.
Item {
    id: surface
    property var context
    property date now: new Date()

    readonly property color ring: context.error !== "" ? "#E0707A" : context.opened ? Style.fresh : Style.accent
    readonly property int moons: context.checking || context.opened ? 8 : Math.min(context.buffer.length, 24)

    Timer { interval: 1000; repeat: true; running: true; onTriggered: surface.now = new Date() }

    MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

    // сам пароль нигде не рисуется
    TextInput {
        id: input
        width: 1
        height: 1
        opacity: 0
        focus: true
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        readOnly: surface.context.checking || surface.context.opened
        text: surface.context.buffer
        onTextEdited: { surface.context.buffer = text; surface.context.error = "" }
        onAccepted: surface.context.submit()
        Keys.onEscapePressed: {
            if (surface.context.preview) Qt.quit()
            else surface.context.buffer = ""
        }
        Component.onCompleted: forceActiveFocus()
    }

    Column {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: planet.top; bottomMargin: 56 }
        spacing: 2
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(surface.now, "hh:mm")
            color: Style.text
            font.pixelSize: 96
            font.weight: Font.Light
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: surface.now.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM")
            color: Style.muted
            font.pixelSize: 17
        }
    }

    Item {
        id: planet
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 70
        width: 150
        height: 150
        property real shake: 0
        transform: Translate { x: planet.shake }

        Rectangle {
            anchors.centerIn: parent
            width: surface.context.opened ? surface.width * 2.4 : 104
            height: width
            radius: width / 2
            color: surface.context.opened ? Style.fresh : Style.card
            border.width: surface.context.opened ? 0 : 2
            border.color: surface.ring
            Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.InCubic } }
            Behavior on border.color { ColorAnimation { duration: 180 } }
        }

        Item {
            id: orbit
            anchors.fill: parent
            visible: !surface.context.opened
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 1100
                loops: Animation.Infinite
                running: surface.context.checking
                onRunningChanged: if (!running) orbit.rotation = 0
            }
            Repeater {
                // спутники постоянные и только проявляются: так не мигают уже набранные
                model: 24
                Rectangle {
                    required property int index
                    // от верха по часовой стрелке; после 24 знаков круг уже полный
                    readonly property real angle: index / (surface.context.checking ? 8 : 24) * 2 * Math.PI - Math.PI / 2
                    x: orbit.width / 2 + Math.cos(angle) * 72 - width / 2
                    y: orbit.height / 2 + Math.sin(angle) * 72 - height / 2
                    width: 9
                    height: 9
                    radius: 5
                    color: surface.ring
                    scale: index < surface.moons ? 1 : 0
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                }
            }
        }

        SequentialAnimation {
            id: refuse
            loops: 3
            NumberAnimation { target: planet; property: "shake"; to: 14; duration: 45 }
            NumberAnimation { target: planet; property: "shake"; to: -14; duration: 90 }
            NumberAnimation { target: planet; property: "shake"; to: 0; duration: 45 }
        }
        Connections {
            target: surface.context
            function onErrorChanged() { if (surface.context.error !== "") refuse.restart() }
        }
    }

    Text {
        anchors { horizontalCenter: parent.horizontalCenter; top: planet.bottom; topMargin: 34 }
        text: surface.context.error !== "" ? surface.context.error
            : surface.context.checking ? "проверяю…"
            : surface.context.opened ? ""
            : surface.context.preview ? "проба: ничего не заблокировано, esc — выйти" : "введите пароль и нажмите enter"
        color: surface.context.error !== "" ? "#E0707A" : Style.muted
        font.pixelSize: 14
    }
}
