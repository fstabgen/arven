import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../ui"
import "../ui/Style.js" as Style
import "Displays.js" as Displays

// Экраны рисуются как есть: их можно перетаскивать. Новый режим держится 15 секунд,
// и если его не подтвердить (картинки нет), всё возвращается назад.
ScrollView {
    id: page
    property var app
    property var screens: []
    property int picked: 0
    property bool changed: false
    property int countdown: 0         // секунд до отката, 0 — ждать нечего
    property var before: []
    property var night: null
    property string problem: ""
    readonly property var screen: screens[picked]
    readonly property int enabledCount: screens.filter(s => s.enabled).length
    clip: true
    contentWidth: availableWidth

    onCountdownChanged: if (app) app.locked = countdown > 0
    onAppChanged: if (app && app.loaded) night = Object.assign({}, app.values.night)

    function refresh() { query.running = true }

    function edit(change) {
        const next = JSON.parse(JSON.stringify(screens))
        change(next[picked], next)
        screens = next
        changed = true
    }

    function save(displays) {
        app.values.displays = displays
        app.apply()
    }

    function applyScreens() {
        save(Displays.store(screens, app.values.displays))
        changed = false
        countdown = 15
    }

    function keep() { countdown = 0; reload.restart() }

    function revert() {
        countdown = 0
        save(Displays.revert(before))
        reload.restart()
    }

    function setNight(key, value) {
        const next = Object.assign({}, night)
        next[key] = value
        night = next
        nightSave.restart()
    }

    Process {
        id: query
        command: ["wlr-randr", "--json"]
        stderr: StdioCollector { id: complaint }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.screens = Displays.parse(text)
                    page.before = Displays.parse(text)
                    page.picked = Math.min(page.picked, Math.max(0, page.screens.length - 1))
                    page.changed = false
                    page.problem = ""
                } catch (error) {
                    page.problem = "Не удалось узнать про экраны. " + complaint.text.trim()
                }
            }
        }
    }
    // Wayfire перечитывает конфиг не мгновенно
    Timer { id: reload; interval: 1200; onTriggered: page.refresh() }
    Timer { id: nightSave; interval: 400; onTriggered: { page.app.values.night = page.night; page.app.apply() } }
    Timer {
        interval: 1000
        repeat: true
        running: page.countdown > 0
        onTriggered: if (page.countdown > 1) page.countdown--; else page.revert()
    }

    Component.onCompleted: refresh()
    // окно закрыли, не подтвердив, — тоже возвращаем как было
    Component.onDestruction: if (countdown > 0) {
        app.values.displays = Displays.revert(before)
        Quickshell.execDetached([app.root + "/bin/arven-apply", "--save", JSON.stringify(app.values)])
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: 14

        Text {
            visible: page.problem !== ""
            text: page.problem
            color: Style.muted
            font.pixelSize: 13
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }

        // ---------- «стол» с мониторами ----------
        Rectangle {
            id: desk
            Layout.fillWidth: true
            implicitHeight: 220
            radius: Style.radius
            color: Style.card
            readonly property var box: {
                const on = page.screens.filter(s => s.enabled)
                if (!on.length) return { x: 0, y: 0, w: 1920, h: 1080 }
                const x = Math.min(...on.map(s => s.x)), y = Math.min(...on.map(s => s.y))
                return { x: x, y: y, w: Math.max(...on.map(s => s.x + Displays.size(s).w)) - x,
                         h: Math.max(...on.map(s => s.y + Displays.size(s).h)) - y }
            }
            readonly property real zoom: Math.min((width - 80) / box.w, (height - 60) / box.h)

            Repeater {
                model: page.screens
                Rectangle {
                    id: monitor
                    required property var modelData
                    required property int index
                    readonly property var real: Displays.size(modelData)
                    visible: modelData.enabled
                    width: real.w * desk.zoom - 4
                    height: real.h * desk.zoom - 4
                    x: (desk.width - desk.box.w * desk.zoom) / 2 + (modelData.x - desk.box.x) * desk.zoom
                    y: (desk.height - desk.box.h * desk.zoom) / 2 + (modelData.y - desk.box.y) * desk.zoom
                    radius: 8
                    color: Style.bg
                    border.width: page.picked === index ? 2 : 1
                    border.color: page.picked === index ? Style.accent : Style.muted
                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: monitor.index + 1
                            color: page.picked === monitor.index ? Style.accent : Style.text
                            font.pixelSize: 28
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: monitor.modelData.name
                            color: Style.muted
                            font.pixelSize: 11
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        cursorShape: page.enabledCount > 1 ? Qt.SizeAllCursor : Qt.ArrowCursor
                        drag.target: page.enabledCount > 1 && page.countdown === 0 ? monitor : null
                        property real startX
                        property real startY
                        onPressed: { startX = monitor.x; startY = monitor.y }
                        onReleased: {
                            const dx = Math.round((monitor.x - startX) / desk.zoom)
                            const dy = Math.round((monitor.y - startY) / desk.zoom)
                            const i = monitor.index
                            page.picked = i
                            if (dx || dy)
                                page.edit((screen, all) => Object.assign(screen, Displays.snap(all, i, screen.x + dx, screen.y + dy)))
                        }
                    }
                }
            }
        }

        // ---------- выключенные ----------
        Row {
            spacing: 6
            Repeater {
                model: page.screens
                ArButton {
                    required property var modelData
                    required property int index
                    visible: !modelData.enabled
                    text: (index + 1) + " · " + modelData.name + " выключен"
                    active: page.picked === index
                    onClicked: page.picked = index
                }
            }
        }

        // ---------- выбранный ----------
        ColumnLayout {
            visible: page.screen !== undefined
            enabled: page.countdown === 0
            spacing: 10
            Layout.fillWidth: true

            RowLayout {
                Text {
                    text: page.screen ? page.screen.title : ""
                    textFormat: Text.PlainText
                    color: Style.text
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                ArSwitch {
                    checked: page.screen ? page.screen.enabled : true
                    // последний экран выключить нельзя
                    enabled: !checked || page.enabledCount > 1
                    onToggled: page.edit((screen, all) => {
                        screen.enabled = checked
                        if (checked) {
                            screen.x = Math.max(...all.filter(s => s.enabled && s !== screen).map(s => s.x + Displays.size(s).w), 0)
                            screen.y = 0
                        }
                    })
                }
            }
            GridLayout {
                columns: 2
                columnSpacing: 20
                visible: page.screen !== undefined && page.screen.enabled

                Text { text: "Разрешение"; color: Style.muted; font.pixelSize: 14 }
                ArSelect {
                    readonly property var list: page.screen ? Displays.resolutions(page.screen) : []
                    model: list
                    currentIndex: page.screen ? list.indexOf(page.screen.width + "x" + page.screen.height) : -1
                    onActivated: index => {
                        const parts = list[index].split("x").map(Number)
                        page.edit(screen => {
                            screen.width = parts[0]
                            screen.height = parts[1]
                            screen.refresh = Displays.rates(screen, parts[0], parts[1])[0]
                        })
                    }
                }
                Text { text: "Частота"; color: Style.muted; font.pixelSize: 14 }
                ArSelect {
                    readonly property var list: page.screen ? Displays.rates(page.screen, page.screen.width, page.screen.height) : []
                    model: list.map(r => Math.round(r) + " Гц")
                    currentIndex: page.screen ? list.findIndex(r => Math.round(r) === Math.round(page.screen.refresh)) : -1
                    onActivated: index => { const rate = list[index]; page.edit(screen => screen.refresh = rate) }
                }
                Text { text: "Масштаб"; color: Style.muted; font.pixelSize: 14 }
                Row {
                    spacing: 4
                    Repeater {
                        model: Displays.SCALES
                        ArButton {
                            required property real modelData
                            text: Math.round(modelData * 100) + "%"
                            leftPadding: 10
                            rightPadding: 10
                            primary: page.screen !== undefined && Math.abs(page.screen.scale - modelData) < 0.01
                            onClicked: page.edit(screen => screen.scale = modelData)
                        }
                    }
                }
                Text { text: "Поворот"; color: Style.muted; font.pixelSize: 14 }
                Row {
                    spacing: 4
                    Repeater {
                        model: ["normal", "90", "180", "270"]
                        ArButton {
                            required property string modelData
                            text: modelData === "normal" ? "0°" : modelData + "°"
                            leftPadding: 10
                            rightPadding: 10
                            primary: page.screen !== undefined && page.screen.transform === modelData
                            onClicked: page.edit(screen => screen.transform = modelData)
                        }
                    }
                }
            }
        }

        RowLayout {
            visible: page.countdown === 0
            Layout.fillWidth: true
            Text {
                text: page.app ? page.app.status : ""
                color: Style.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            ArButton { text: "Применить"; primary: true; enabled: page.changed; onClicked: page.applyScreens() }
        }

        // ---------- подтверждение ----------
        Rectangle {
            visible: page.countdown > 0
            Layout.fillWidth: true
            implicitHeight: 64
            radius: Style.radius
            color: Style.soft
            clip: true
            Rectangle {
                anchors.bottom: parent.bottom
                height: 3
                width: parent.width * page.countdown / 15
                color: Style.accent
                Behavior on width { NumberAnimation { duration: 1000 } }
            }
            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                Text {
                    text: "Всё видно? Вернётся через " + page.countdown + " с"
                    color: Style.text
                    font.pixelSize: 14
                    Layout.fillWidth: true
                }
                ArButton { text: "Вернуть"; onClicked: page.revert() }
                ArButton { text: "Оставить"; primary: true; onClicked: page.keep() }
            }
        }

        // ---------- ночной свет ----------
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Style.line }
        ColumnLayout {
            visible: page.night !== null
            spacing: 10
            Layout.fillWidth: true
            RowLayout {
                Text { text: "Ночной свет"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold; Layout.fillWidth: true }
                Repeater {
                    model: [["off", "выкл."], ["on", "всегда"], ["schedule", "по часам"]]
                    ArButton {
                        required property var modelData
                        text: modelData[1]
                        primary: page.night !== null && page.night.mode === modelData[0]
                        onClicked: page.setNight("mode", modelData[0])
                    }
                }
            }
            RowLayout {
                visible: page.night !== null && page.night.mode !== "off"
                spacing: 12
                Text { text: "теплота"; color: Style.muted; font.pixelSize: 13 }
                ArSlider {
                    Layout.fillWidth: true
                    // правее — теплее: от 6000 К до 2500 К
                    value: page.night ? (6000 - page.night.temperature) / 3500 : 0
                    fill: Qt.rgba(1, 0.85 - value * 0.35, 0.7 - value * 0.55, 1)
                    onMoved: next => page.setNight("temperature", Math.round((6000 - next * 3500) / 100) * 100)
                }
                Text { text: page.night ? page.night.temperature + " К" : ""; color: Style.text; font.pixelSize: 13 }
            }
            RowLayout {
                visible: page.night !== null && page.night.mode === "schedule"
                spacing: 8
                Repeater {
                    model: [["from", "с"], ["to", "до"]]
                    RowLayout {
                        id: time
                        required property var modelData
                        Text { text: time.modelData[1]; color: Style.muted; font.pixelSize: 13 }
                        ArField {
                            implicitWidth: 80
                            horizontalAlignment: TextInput.AlignHCenter
                            text: page.night ? page.night[time.modelData[0]] : ""
                            validator: RegularExpressionValidator { regularExpression: /([01]?\d|2[0-3]):[0-5]\d/ }
                            onEditingFinished: page.setNight(time.modelData[0], text)
                        }
                    }
                }
            }
        }
    }
}
