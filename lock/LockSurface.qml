import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Widgets
import "ui"

// Заблокированный экран: сначала фигура и часы. Стоит начать вводить пароль,
// как вид уезжает вправо и появляется окошко с аватаром, паролем и раскладкой.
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

    property bool instant: false      // без появления по частям (перед сном)
    // из настроек: обои, размытие, приглушение и что показывать
    property string picture: ""
    property real blur: 0.7
    property real dim: 0.4
    property bool shapes: true
    property bool media: true
    property bool charge: true
    property bool summoned: false     // окошко вызвали щелчком
    readonly property bool entering: summoned || context.buffer !== "" || context.checking
        || context.opened || context.error !== ""
    property real pan: entering ? 1 : 0
    Behavior on pan { NumberAnimation { duration: 480; easing.type: Easing.OutCubic } }

    // по очереди: фигура, часы, дата
    property real blobIn: instant ? 1 : 0
    property real clockIn: instant ? 1 : 0
    property real dateIn: instant ? 1 : 0
    SequentialAnimation {
        running: !surface.instant
        NumberAnimation { target: surface; property: "blobIn"; to: 1; duration: 420; easing.type: Easing.OutBack }
        NumberAnimation { target: surface; property: "clockIn"; to: 1; duration: 320; easing.type: Easing.OutCubic }
        NumberAnimation { target: surface; property: "dateIn"; to: 1; duration: 260; easing.type: Easing.OutCubic }
    }
    // вызвали щелчком и ничего не ввели — возвращаемся к часам
    Timer { interval: 8000; running: surface.summoned && surface.context.buffer === ""; onTriggered: surface.summoned = false }
    readonly property string home: Quickshell.env("HOME") || ""
    property string face: home + "/.face.icon"

    Timer { interval: 1000; repeat: true; running: true; onTriggered: surface.now = new Date() }
    // раскладка видна сразу: частая причина «не того пароля»
    Process {
        running: true
        command: [Quickshell.shellDir + "/../bin/arven-keyboard", "watch"]
        stdout: SplitParser { onRead: data => surface.layout = Number(data) }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: { surface.summoned = true; input.forceActiveFocus() }
    }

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
            if (surface.context.preview && !surface.entering) Qt.quit()
            surface.context.buffer = ""
            surface.context.error = ""
            surface.summoned = false
        }
        Component.onCompleted: forceActiveFocus()
    }

    Backdrop { anchors.fill: parent; picture: surface.picture; blur: surface.blur; dim: surface.dim }

    Foam {      // вторая фигура, в противоположном углу; крутится навстречу первой
        kind: 2
        tone: Style.accent
        visible: surface.shapes
        opacity: 0.3
        width: 420 * surface.unit
        height: width
        x: -width * 0.4 - surface.pan * surface.width * 0.12
        y: surface.height - height * 0.52
        scale: surface.blobIn
        RotationAnimator on rotation { from: 360; to: 0; duration: 90000; loops: Animation.Infinite; running: true }
    }

    Rectangle {      // фигура в углу: медленно вращается и «дышит» формой
        id: blob
        width: 520 * surface.unit
        height: width
        x: surface.width - width * 0.85 - surface.pan * surface.width * 0.12
        y: -height * 0.2
        scale: surface.blobIn
        visible: surface.shapes
        opacity: 0.85
        property real morph: 0.32
        radius: width * morph
        color: Style.card
        RotationAnimator on rotation { from: 0; to: 360; duration: 60000; loops: Animation.Infinite; running: true }
        SequentialAnimation on morph {
            loops: Animation.Infinite
            NumberAnimation { to: 0.5; duration: 6000; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.28; duration: 6000; easing.type: Easing.InOutSine }
        }
    }

    // первая страница: часы, дата, музыка и заряд. уезжает влево целиком
    Item {
        width: surface.width
        height: surface.height
        x: -surface.pan * surface.width * 0.6
        opacity: 1 - surface.pan

        Column {
            x: 96 * surface.unit
            y: 96 * surface.unit
            Column {
                opacity: surface.clockIn
                transform: Translate { y: (1 - surface.clockIn) * 40 }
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
            }
            Text {
                opacity: surface.dateIn
                transform: Translate { y: (1 - surface.dateIn) * 24 }
                text: surface.now.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM")
                color: Style.muted
                font.pixelSize: 24 * surface.unit
                topPadding: 16 * surface.unit
            }
        }

        Column {
            anchors { right: parent.right; bottom: parent.bottom; margins: 72 * surface.unit }
            opacity: surface.dateIn
            spacing: 8
            Rectangle {
                visible: surface.media && surface.player !== null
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
                visible: surface.charge && surface.battery !== null && surface.battery.isLaptopBattery
                anchors.right: parent.right
                width: charge.implicitWidth + 40
                height: 44
                radius: 22
                color: Style.card
                Text {
                    id: charge
                    anchors.centerIn: parent
                    text: surface.battery && surface.battery.isLaptopBattery ? "Заряд " + Math.round(surface.battery.percentage * 100) + "%" : ""
                    color: Style.text
                    font.pixelSize: 14
                }
            }
        }
    }

    // вторая страница: окошко входа
    Rectangle {
        id: card
        property real shake: 0
        width: 420
        height: column.implicitHeight + 72
        x: (surface.width - width) / 2 + (1 - surface.pan) * surface.width * 0.6 + shake
        anchors.verticalCenter: parent.verticalCenter
        visible: surface.pan > 0
        opacity: surface.pan
        radius: 40
        color: Style.card
        MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

        Column {
            id: column
            anchors.centerIn: parent
            spacing: 16

            // аватар из ~/.face.icon; без него — первая буква имени
            ClippingRectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 128
                height: 128
                radius: 64
                color: Style.soft
                Text {
                    anchors.centerIn: parent
                    visible: photo.status !== Image.Ready
                    text: (Quickshell.env("USER") || "?").charAt(0).toUpperCase()
                    color: Style.text
                    font.pixelSize: 56
                    font.weight: Font.Bold
                }
                Image {
                    id: photo
                    anchors.fill: parent
                    source: "file://" + surface.face
                    sourceSize: Qt.size(256, 256)
                    fillMode: Image.PreserveAspectCrop
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Quickshell.env("USER") || ""
                textFormat: Text.PlainText
                color: Style.text
                font.pixelSize: 20
                font.weight: Font.Bold
            }

            Row {
                spacing: 8
                Rectangle {
                    width: 276
                    height: 64
                    radius: 32
                    color: Style.soft
                    border.width: surface.wrong ? 2 : 0
                    border.color: Style.danger
                    clip: true
                    Text {
                        visible: surface.context.buffer === "" && !surface.context.checking
                        x: 26
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Пароль"
                        color: Style.muted
                        font.pixelSize: 17
                    }
                    Row {
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Repeater {
                            // фигуры постоянные и только проявляются; больше 13 не помещается
                            model: 13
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
                                    PauseAnimation { duration: (12 - mark.index) * 60 }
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
            }

            Rectangle {      // раскладка: щелчок переключает на следующую
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property var codes: String(surface.codes).split(",")
                width: 132
                height: 44
                radius: swap.pressed ? 12 : 22
                color: Style.soft
                Behavior on radius { NumberAnimation { duration: 150 } }
                Text {
                    anchors.centerIn: parent
                    text: "Раскладка: " + (surface.layout < 0 ? "??" : parent.codes[surface.layout] === "us" ? "en" : (parent.codes[surface.layout] || "??"))
                    color: Style.text
                    font.pixelSize: 14
                    font.weight: Font.Bold
                }
                MouseArea {
                    id: swap
                    anchors.fill: parent
                    onClicked: {
                        Quickshell.execDetached([Quickshell.shellDir + "/../bin/arven-keyboard", "set",
                                                 String((Math.max(0, surface.layout) + 1) % parent.codes.length)])
                        input.forceActiveFocus()
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 348
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: surface.wrong ? surface.context.error
                    : surface.context.checking ? "проверяю…"
                    : surface.context.preview ? "проба: ничего не заблокировано" : "Esc — назад"
                color: surface.wrong ? Style.danger : Style.muted
                font.pixelSize: 13
            }
        }

        SequentialAnimation {
            id: refuse
            loops: 3
            NumberAnimation { target: card; property: "shake"; to: 14; duration: 45 }
            NumberAnimation { target: card; property: "shake"; to: -14; duration: 90 }
            NumberAnimation { target: card; property: "shake"; to: 0; duration: 45 }
        }
        Connections {
            target: surface.context
            function onErrorChanged() { if (surface.context.error !== "") refuse.restart() }
        }
    }

    // раскладки и аватар — из настроек; порядок раскладок тот же, что у клавиатуры
    property string codes: "us,ru"
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || surface.home + "/.config") + "/arven/settings.json"
        printErrors: false
        onLoaded: {
            try {
                const settings = JSON.parse(text())
                surface.codes = settings.keyboard.layouts.replace(/ /g, "")
                if (settings.launcher && settings.launcher.face)
                    surface.face = settings.launcher.face.replace(/^~/, surface.home)
            } catch (error) { console.warn(error) }
        }
    }
}
