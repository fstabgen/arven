import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import "ui"

// Заблокированный экран в духе MD3: крупные часы, пароль капсулой,
// каждый набранный знак — своя фигура.
Item {
    id: surface
    property var context
    property date now: new Date()
    property int layout: -1
    readonly property real unit: Math.min(width / 1280, height / 720)
    readonly property bool wrong: context.error !== ""
    readonly property color tone: wrong ? Style.danger : Style.accent
    readonly property var player: Mpris.players.values.length ? Mpris.players.values[0] : null
    readonly property var battery: UPower.displayDevice

    Timer { interval: 1000; repeat: true; running: true; onTriggered: surface.now = new Date() }
    // раскладка видна сразу: частая причина «не того пароля»
    Process {
        running: true
        command: [Quickshell.shellDir + "/../bin/arven-keyboard", "watch"]
        stdout: SplitParser { onRead: data => surface.layout = Number(data) }
    }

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

    Rectangle { anchors.fill: parent; color: Style.bg }
    Rectangle {      // большая фигура справа медленно вращается и «дышит» формой
        id: blob
        width: 520 * surface.unit
        height: width
        x: surface.width - width * 0.85
        y: -height * 0.2
        property real morph: 0.32      // доля от ширины: окно ещё не знает своего размера при запуске
        radius: width * morph
        color: Style.card
        RotationAnimator on rotation { from: 0; to: 360; duration: 60000; loops: Animation.Infinite; running: true }
        SequentialAnimation on morph {
            loops: Animation.Infinite
            NumberAnimation { to: 0.5; duration: 6000; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.28; duration: 6000; easing.type: Easing.InOutSine }
        }
    }

    Column {
        x: 96 * surface.unit
        y: 72 * surface.unit
        Text {
            text: Qt.formatTime(surface.now, "HH")
            color: Style.accent
            font.pixelSize: 210 * surface.unit
            font.weight: Font.Bold
            height: font.pixelSize * 0.9
        }
        Text {
            text: Qt.formatTime(surface.now, "mm")
            color: Style.text
            font.pixelSize: 210 * surface.unit
            font.weight: Font.Bold
            height: font.pixelSize * 0.95
        }
        Text {
            text: surface.now.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM")
            color: Style.muted
            font.pixelSize: 24 * surface.unit
            topPadding: 16 * surface.unit
        }
    }

    Row {
        id: entry
        property real shake: 0
        x: 96 * surface.unit
        anchors { bottom: parent.bottom; bottomMargin: 72 * surface.unit }
        spacing: 8
        transform: Translate { x: entry.shake }

        Rectangle {
            width: 340
            height: 64
            radius: 32
            color: Style.soft
            border.width: surface.wrong ? 2 : 0
            border.color: Style.danger
            clip: true
            Text {
                visible: surface.context.buffer === "" && !surface.context.checking
                x: 28
                anchors.verticalCenter: parent.verticalCenter
                text: "Пароль"
                color: Style.muted
                font.pixelSize: 17
            }
            Row {
                x: 24
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Repeater {
                    // фигуры постоянные и только проявляются; больше 14 не помещается
                    model: 14
                    Rectangle {
                        id: mark
                        required property int index
                        readonly property bool on: surface.context.checking || index < surface.context.buffer.length
                        width: 15
                        height: 15
                        radius: [8, 4, 2][index % 3]
                        rotation: index % 3 === 2 ? 45 : 0
                        color: surface.tone
                        scale: on ? 1 : 0
                        visible: scale > 0
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                        SequentialAnimation on opacity {
                            running: surface.context.checking
                            loops: Animation.Infinite
                            onStopped: mark.opacity = 1
                            PauseAnimation { duration: mark.index * 60 }
                            NumberAnimation { to: 0.25; duration: 250 }
                            NumberAnimation { to: 1; duration: 250 }
                            PauseAnimation { duration: (13 - mark.index) * 60 }
                        }
                    }
                }
            }
        }
        Rectangle {
            width: 64
            height: 64
            radius: go.pressed ? 16 : 32
            color: surface.tone
            Behavior on radius { NumberAnimation { duration: 150 } }
            Text { anchors.centerIn: parent; text: "→"; color: Style.onAccent; font.pixelSize: 28 }
            MouseArea { id: go; anchors.fill: parent; onClicked: surface.context.submit() }
        }
        Rectangle {
            width: 64
            height: 64
            radius: 20
            color: Style.card
            Text {
                anchors.centerIn: parent
                readonly property var codes: String(surface.codes).split(",")
                text: surface.layout < 0 ? "??" : codes[surface.layout] === "us" ? "en" : (codes[surface.layout] || "??")
                color: Style.text
                font.pixelSize: 17
                font.weight: Font.Bold
            }
        }

        SequentialAnimation {
            id: refuse
            loops: 3
            NumberAnimation { target: entry; property: "shake"; to: 14; duration: 45 }
            NumberAnimation { target: entry; property: "shake"; to: -14; duration: 90 }
            NumberAnimation { target: entry; property: "shake"; to: 0; duration: 45 }
        }
        Connections {
            target: surface.context
            function onErrorChanged() { if (surface.context.error !== "") refuse.restart() }
        }
    }

    // коды раскладок из настроек: порядок тот же, что у клавиатуры
    property string codes: "us,ru"
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/arven/settings.json"
        printErrors: false
        onLoaded: {
            try { surface.codes = JSON.parse(text()).keyboard.layouts.replace(/ /g, "") } catch (error) { console.warn(error) }
        }
    }

    Text {
        x: 96 * surface.unit
        anchors { bottom: entry.top; bottomMargin: 14 }
        text: surface.wrong ? surface.context.error
            : surface.context.checking ? "проверяю…"
            : surface.context.preview ? "проба: ничего не заблокировано, esc — выйти" : ""
        color: surface.wrong ? Style.danger : Style.muted
        font.pixelSize: 15
    }

    Column {
        anchors { right: parent.right; bottom: parent.bottom; margins: 72 * surface.unit }
        spacing: 8
        Rectangle {
            visible: surface.player !== null
            anchors.right: parent.right
            width: 320
            height: 64
            radius: 32
            color: Style.soft
            Text {
                anchors { left: parent.left; right: play.left; verticalCenter: parent.verticalCenter; leftMargin: 24; rightMargin: 8 }
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: surface.player ? (surface.player.trackTitle || surface.player.identity) : ""
                color: Style.text
                font.pixelSize: 14
            }
            Rectangle {
                id: play
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                width: 48
                height: 48
                radius: surface.player && surface.player.isPlaying ? 14 : 24
                color: Style.accent
                Behavior on radius { NumberAnimation { duration: 200 } }
                Text {
                    anchors.centerIn: parent
                    text: surface.player && surface.player.isPlaying ? "II" : "▶"
                    color: Style.onAccent
                    font.pixelSize: 16
                    font.weight: Font.Bold
                }
                MouseArea { anchors.fill: parent; onClicked: if (surface.player) surface.player.togglePlaying() }
            }
        }
        Rectangle {
            visible: surface.battery !== null && surface.battery.isLaptopBattery
            anchors.right: parent.right
            width: charge.implicitWidth + 40
            height: 44
            radius: 22
            color: Style.card
            Text {
                id: charge
                anchors.centerIn: parent
                text: visible && surface.battery ? "Заряд " + Math.round(surface.battery.percentage * 100) + "%" : ""
                color: Style.text
                font.pixelSize: 14
            }
        }
    }

    // пароль подошёл: акцент заливает экран
    Rectangle {
        anchors.centerIn: parent
        width: surface.context.opened ? surface.width * 2.4 : 0
        height: width
        radius: width / 2
        color: Style.accent
        Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.InCubic } }
    }
}
