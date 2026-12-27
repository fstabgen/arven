import QtQuick
import QtQuick.Shapes

// Первое приветствие Arven Desktop: горы, название, пара фраз и главные клавиши.
// Только QtQuick, без Quickshell: сцену можно открыть и проверить отдельно.
Rectangle {
    id: scene
    color: "black"
    focus: true

    property string version: "01.1"
    property var keys: ({})          // раздел keys из настроек
    property int step: 0             // 0 приветствие, 1 речь, 2 клавиши
    property bool keep: false
    property real rise: 0
    property real title: 0
    property real hello: 0
    signal finished(bool keep)

    readonly property real unit: Math.min(width / 1280, height / 720)
    readonly property var speech: [
        "это твоя система.",
        "здесь нет лишнего: ставь только то, что нужно тебе.",
        "всё можно настроить, и ничего не обязательно.",
        "начнём с пары клавиш."
    ]

    function pretty(value, fallback) {
        return (value || fallback).split("|")[0].trim()
            .replace(/<super>/g, "Win").replace(/<shift>/g, "Shift").replace(/<alt>/g, "Alt").replace(/<ctrl>/g, "Ctrl")
            .replace(/KEY_SYSRQ/g, "PrtSc").replace(/KEY_/g, "").trim().split(/\s+/).join(" + ")
    }

    function next() {
        if (intro.running) { intro.complete(); return }
        if (step < 2) step += 1
        else finished(keep)
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) finished(keep)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) next()
        event.accepted = true
    }
    MouseArea { anchors.fill: parent; onClicked: scene.next() }

    SequentialAnimation {
        id: intro
        running: true
        PauseAnimation { duration: 500 }
        NumberAnimation { target: scene; property: "rise"; to: 1; duration: 1800; easing.type: Easing.OutCubic }
        NumberAnimation { target: scene; property: "title"; to: 1; duration: 900 }
        PauseAnimation { duration: 300 }
        NumberAnimation { target: scene; property: "hello"; to: 1; duration: 900 }
    }

    // две горы на весь экран, выезжают снизу
    Shape {
        id: mountains
        width: scene.width
        height: scene.height
        y: (1 - scene.rise) * scene.height
        opacity: scene.step === 0 ? 1 : 0.07
        preferredRendererType: Shape.CurveRenderer
        Behavior on opacity { NumberAnimation { duration: 700 } }

        ShapePath {
            fillColor: "white"
            strokeColor: "transparent"
            startX: 0; startY: mountains.height
            PathLine { x: mountains.width * 0.33; y: mountains.height * 0.50 }
            PathLine { x: mountains.width * 0.66; y: mountains.height }
        }
        // вторая отделена от первой чёрной гранью
        ShapePath {
            fillColor: "white"
            strokeColor: "black"
            strokeWidth: 10 * scene.unit
            joinStyle: ShapePath.MiterJoin
            startX: mountains.width * 0.34; startY: mountains.height + 20
            PathLine { x: mountains.width * 0.66; y: mountains.height * 0.62 }
            PathLine { x: mountains.width; y: mountains.height + 20 }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.14
        spacing: 26 * scene.unit
        visible: scene.step === 0
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: scene.title
            text: "arven v" + scene.version
            color: "white"
            font.pixelSize: 64 * scene.unit
            font.letterSpacing: 14 * scene.unit
            font.weight: Font.Light
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: scene.hello
            text: "добро пожаловать"
            color: "#b8b8b8"
            font.pixelSize: 24 * scene.unit
            font.letterSpacing: 4 * scene.unit
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 24 * scene.unit
        visible: scene.step === 1
        Repeater {
            model: scene.step === 1 ? scene.speech : []
            Text {
                id: phrase
                required property string modelData
                required property int index
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData
                color: "white"
                opacity: 0
                font.pixelSize: 26 * scene.unit
                SequentialAnimation on opacity {
                    PauseAnimation { duration: phrase.index * 1100 }
                    NumberAnimation { to: 1; duration: 800 }
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 12 * scene.unit
        visible: scene.step === 2
        Repeater {
            model: [
                [scene.pretty(scene.keys.launcher, "<super> KEY_D"), "пуск и поиск"],
                [scene.pretty(scene.keys.terminal, "<super> KEY_Q"), "терминал"],
                [scene.pretty(scene.keys.browser, "<super> KEY_F"), "браузер"],
                [scene.pretty(scene.keys.settings, "<super> KEY_I"), "настройки"],
                [scene.pretty(scene.keys.close, "<super> KEY_C"), "закрыть окно"],
                ["Alt + Tab", "переключить окна"],
                ["Win + 1…9", "рабочие столы"],
                ["Win + мышь", "двигать окно, правой кнопкой менять размер"],
                [scene.pretty(scene.keys.screenshot, "<super> <shift> KEY_S"), "скриншот"]
            ]
            Row {
                id: hint
                required property var modelData
                spacing: 24 * scene.unit
                Text {
                    width: 220 * scene.unit
                    horizontalAlignment: Text.AlignRight
                    text: hint.modelData[0]
                    color: "white"
                    font.pixelSize: 20 * scene.unit
                    font.weight: Font.DemiBold
                }
                Text {
                    width: 420 * scene.unit
                    text: hint.modelData[1]
                    color: "#a0a0a0"
                    font.pixelSize: 20 * scene.unit
                }
            }
        }

        Item { width: 1; height: 24 * scene.unit }

        // по умолчанию приветствие больше не появится
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12 * scene.unit
            Rectangle {
                width: 22 * scene.unit; height: width
                color: scene.keep ? "white" : "transparent"
                border.color: "white"
                Text { anchors.centerIn: parent; visible: scene.keep; text: "✓"; color: "black"; font.pixelSize: 16 * scene.unit }
                MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: scene.keep = !scene.keep }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "показывать при следующем входе"
                color: "#a0a0a0"
                font.pixelSize: 17 * scene.unit
                MouseArea { anchors.fill: parent; onClicked: scene.keep = !scene.keep }
            }
        }
    }

    Text {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 24 * scene.unit
        opacity: scene.hello
        text: (scene.step < 2 ? "enter дальше" : "enter начать") + " · esc пропустить"
        color: "#707070"
        font.pixelSize: 15 * scene.unit
    }
}
