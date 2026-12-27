import QtQuick
import QtQuick.Shapes

// Первое приветствие Arven Desktop: знак, название и главные клавиши.
// Только QtQuick, без Quickshell: сцену можно открыть и проверить отдельно.
Rectangle {
    id: scene
    color: "black"
    focus: true

    property string version: "01.1"
    property var keys: ({})          // раздел keys из настроек
    property int step: 0             // 0 приветствие, 1 клавиши
    property bool keep: false
    property real rise: 0
    property real title: 0
    property real hello: 0
    signal finished(bool keep)

    readonly property real unit: Math.min(width / 1280, height / 720)
    function pretty(value, fallback) {
        return (value || fallback).split("|")[0].trim()
            .replace(/<super>/g, "Win").replace(/<shift>/g, "Shift").replace(/<alt>/g, "Alt").replace(/<ctrl>/g, "Ctrl")
            .replace(/KEY_SYSRQ/g, "PrtSc").replace(/KEY_/g, "").trim().split(/\s+/).join(" + ")
    }

    function next() {
        if (intro.running) { intro.complete(); return }
        if (step < 1) step += 1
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
        NumberAnimation { target: scene; property: "rise"; to: 1; duration: 1400; easing.type: Easing.OutCubic }
        NumberAnimation { target: scene; property: "title"; to: 1; duration: 900 }
        PauseAnimation { duration: 300 }
        NumberAnimation { target: scene; property: "hello"; to: 1; duration: 900 }
    }

    // две горы из знака Arven (те же точки, что в assets/make-logo.py)
    Shape {
        id: mountains
        readonly property real k: 0.62 * scene.unit
        width: 560 * k
        height: 334 * k
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.22 + (1 - scene.rise) * 40 * scene.unit
        opacity: scene.step === 0 ? scene.rise : 0
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "white"
            strokeColor: "transparent"
            scale: Qt.size(mountains.k, mountains.k)
            PathSvg { path: "M280 0 L545 229 L503 270 L280 80 L57 270 L15 229 Z" }
        }
        ShapePath {
            fillColor: "white"
            strokeColor: "transparent"
            scale: Qt.size(mountains.k, mountains.k)
            PathSvg { path: "M280 172 L434 312 L370 334 L280 252 L190 334 L126 312 Z" }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.60
        spacing: 18 * scene.unit
        visible: scene.step === 0
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: scene.title
            text: "arven v" + scene.version
            color: "white"
            font.pixelSize: 40 * scene.unit
            font.letterSpacing: 14 * scene.unit
            font.weight: Font.Light
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: scene.hello
            text: "добро пожаловать"
            color: "#b8b8b8"
            font.pixelSize: 18 * scene.unit
            font.letterSpacing: 4 * scene.unit
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 12 * scene.unit
        visible: scene.step === 1
        Repeater {
            model: [
                [scene.pretty(scene.keys.launcher, "<super> KEY_D"), "пуск и поиск"],
                [scene.pretty(scene.keys.terminal, "<super> KEY_Q"), "терминал"],
                [scene.pretty(scene.keys.browser, "<super> KEY_F"), "браузер"],
                [scene.pretty(scene.keys.settings, "<super> KEY_I"), "настройки"],
                [scene.pretty(scene.keys.close, "<super> KEY_C"), "закрыть окно"],
                ["Alt + Tab", "переключить окна"],
                ["Win + 1…9", "рабочие столы"],
                [scene.pretty(scene.keys.server, "<super> KEY_DELETE").replace("DELETE", "Del"), "серверный режим"],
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
        text: (scene.step < 1 ? "enter дальше" : "enter начать") + " · esc пропустить"
        color: "#707070"
        font.pixelSize: 15 * scene.unit
    }
}
