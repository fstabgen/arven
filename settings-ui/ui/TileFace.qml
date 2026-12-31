import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Widgets

// Вид плиток «Пуска»: один и тот же в самом «Пуске» и в настройках.
Item {
    id: face
    property var tile: ({ type: "clock" })
    property var stats: ({})
    property bool running: true
    property var weather: ({ temperature: "−3°", text: "Погода" })

    readonly property string kind: tile.type
    readonly property var entry: kind === "app" ? DesktopEntries.heuristicLookup(tile.id) : null
    function iconFor(id) {
        const found = DesktopEntries.heuristicLookup(id)
        return Quickshell.iconPath(found ? found.icon : id, "application-x-executable")
    }
    // «печенька» MD3: круг с волнистым краем
    function cookie(r, waves, depth) {
        let path = ""
        for (let i = 0; i <= 120; i++) {
            const a = i / 120 * 2 * Math.PI, d = r + depth * Math.cos(a * waves)
            path += (i ? " L" : "M") + (r + depth + d * Math.cos(a)).toFixed(2) + " " + (r + depth + d * Math.sin(a)).toFixed(2)
        }
        return path + " Z"
    }

    SystemClock { id: time; precision: SystemClock.Minutes }

    Shape {
        visible: (face.kind === "clock" && !Season.tiles) || face.kind === "weather"
        readonly property real r: Math.min(face.width, face.height) / 2 - 10
        anchors.centerIn: parent
        width: 2 * (r + 5)
        height: width
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: face.kind === "clock" ? Style.accent : Style.soft
            PathSvg { path: face.cookie(Math.max(1, Math.min(face.width, face.height) / 2 - 10), face.kind === "clock" ? 12 : 6, 5) }
        }
    }
    // в сезон часы — ёлочный шар
    Item {
        visible: face.kind === "clock" && Season.tiles
        anchors.fill: parent
        readonly property real d: Math.min(width, height) - 30
        Rectangle {     // петелька
            x: (parent.width - width) / 2; y: (parent.height - parent.d) / 2 - 8
            width: 14; height: 14; radius: 7
            color: "transparent"; border.width: 2; border.color: Style.gold
        }
        Rectangle {
            id: ball
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 6
            width: parent.d; height: width; radius: width / 2
            color: "#B94A3E"
            Rectangle { x: parent.width * 0.16; y: parent.height * 0.2; width: parent.width * 0.14; height: width * 1.6; radius: width / 2; rotation: 35; color: "#FFFFFF"; opacity: 0.25 }
        }
        Rectangle {     // крышечка
            x: (parent.width - width) / 2; y: ball.y - 5
            width: 28; height: 11; radius: 3; color: Style.gold
        }
    }
    Column {
        anchors.verticalCenterOffset: Season.tiles ? 6 : 0
        visible: face.kind === "clock"
        anchors.centerIn: parent
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(time.date, "HH\nmm")
            horizontalAlignment: Text.AlignHCenter
            color: Season.tiles ? "#FFFFFF" : Style.onAccent
            font.pixelSize: 40
            font.weight: Font.Bold
            lineHeight: 0.85
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: time.date.toLocaleDateString(Qt.locale("ru_RU"), "ddd, d MMM")
            color: Season.tiles ? "#FFFFFF" : Style.onAccent
            font.pixelSize: 12
        }
    }
    Column {
        visible: face.kind === "weather"
        anchors.centerIn: parent
        width: parent.width - 32
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: face.weather.temperature
            color: Style.text
            font.pixelSize: 40
            font.weight: Font.Medium
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: face.weather.text
            color: Style.muted
            font.pixelSize: 11
        }
    }

    // программа, папка, группа: значок в фигуре и подпись
    Item {
        anchors.fill: parent
        visible: ["app", "folder", "group"].includes(face.kind)
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            width: 48
            height: 48
            radius: face.kind === "folder" ? 16 : 24
            color: Style.soft
            IconImage {
                anchors.centerIn: parent
                visible: face.kind !== "group"
                implicitSize: 32
                source: !visible ? "" : face.kind === "app" ? face.iconFor(face.tile.id)
                                                            : Quickshell.iconPath("folder", "application-x-executable")
            }
            Grid {
                anchors.centerIn: parent
                columns: 2
                spacing: 2
                Repeater {
                    model: face.kind === "group" ? face.tile.items.slice(0, 4) : []
                    IconImage { required property string modelData; implicitSize: 16; source: face.iconFor(modelData) }
                }
            }
        }
        Text {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 6 }
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            color: Style.text
            font.pixelSize: 11
            text: face.kind === "app" ? (face.entry ? face.entry.name : face.tile.id)
                : face.kind === "group" ? face.tile.name
                : face.kind === "folder" ? (face.tile.path === "~" ? "Домой" : face.tile.path.replace(/\/+$/, "").split("/").pop()) : ""
        }
    }

    // переключатели и счётчики: включённое заливается акцентом и меняет форму
    Rectangle {
        id: toggle
        readonly property var look: ({
            wifi: [face.stats.wifi_on ? (face.stats.wifi || "Wi-Fi") : "Wi-Fi", !!face.stats.wifi_on,
                   "M3 9q9-8 18 0M6 13q6-5 12 0M9.5 16.5q2.500-2 5 0M12 20h.01"],
            bluetooth: ["Bluetooth", !!face.stats.bt_on, "M7 7l10 10-5 4V3l5 4L7 17"],
            server: ["Сервер", false, "M4 4h16v6H4zM4 14h16v6H4zM8 7h.01M8 17h.01"],
            screenshot: ["Скриншот", false, "M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5"],
            lock: ["Замок", false, "M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4"],
            awake: ["Не спать", !!face.stats.awake, "M4 9h13v6a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5zM17 10h1a3 3 0 0 1 0 6h-1M8 3v3M12 3v3"],
            night: ["Ночной свет", !!face.stats.night && face.stats.night !== "off", "M20 14A8 8 0 1 1 10 4a7 7 0 0 0 10 10z"],
            profile: [face.stats.profile === PowerProfile.PowerSaver ? "Тихий" : face.stats.profile === PowerProfile.Performance ? "Быстрый" : "Обычный",
                      face.stats.profile === PowerProfile.Performance, "M13 2L4 14h7l-1 8 9-12h-7z"],
            disk: ["Диск " + face.percent(face.stats.disk), false, "M4 5h16v14H4zM4 13h16M8 16h.01"],
            battery: [face.percent(face.stats.battery), false, "M3 8h15v8H3zM21 11v2M6 11v2M9 11v2"]
        })[face.kind]
        readonly property bool on: look !== undefined && look[1]
        anchors.fill: parent
        visible: look !== undefined
        radius: on ? 18 : 28
        color: on ? Style.accent : "transparent"
        Behavior on radius { NumberAnimation { duration: 180 } }
        Behavior on color { ColorAnimation { duration: 180 } }
        Shape {
            x: (parent.width - 24) / 2
            y: 16
            width: 24
            height: 24
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: toggle.on ? Style.onAccent : Style.accent
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: toggle.look ? toggle.look[2] : "" }
            }
        }
        Text {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: toggle.look ? toggle.look[0] : ""
            color: toggle.on ? Style.onAccent : Style.text
            font.pixelSize: 11
        }
    }

    // система: три толстые полосы с подписями внутри
    Column {
        visible: face.kind === "system"
        anchors.centerIn: parent
        width: parent.width - 20
        spacing: 8
        Repeater {
            model: [["M4 7h16v9H4zM8 16v3M12 16v3M16 16v3M8 10v3M12 10v3M16 10v3", face.stats.ram, face.percent(face.stats.ram)], ["M7 7h10v10H7zM10 10h4v4h-4zM9 3v4M15 3v4M9 17v4M15 17v4M3 9h4M3 15h4M17 9h4M17 15h4", face.stats.cpu, face.percent(face.stats.cpu)],
                    ["M10 14V5a2 2 0 0 1 4 0v9a4 4 0 1 1-4 0zM12 10v7", face.stats.temp, face.stats.temp == null ? "—" : Math.round(face.stats.temp) + "°"]]
            Rectangle {
                id: bar
                required property var modelData
                width: parent.width
                height: 40
                radius: 20
                color: Style.soft
                Rectangle {
                    width: Math.max(height, parent.width * Math.min(100, bar.modelData[1] || 0) / 100)
                    height: parent.height
                    radius: 20
                    color: Style.accent
                    opacity: 0.35
                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
                Shape {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Style.text
                        strokeWidth: 1.8
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: bar.modelData[0] }
                    }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: bar.modelData[2]; color: Style.text; font.pixelSize: 13; font.weight: Font.Bold
                }
            }
        }
    }

    // календарь: сегодня в круге
    Column {
        id: calendar
        visible: face.kind === "calendar"
        anchors.centerIn: parent
        spacing: 4
        readonly property date today: time.date
        readonly property int offset: (new Date(today.getFullYear(), today.getMonth(), 1).getDay() + 6) % 7
        readonly property int days: new Date(today.getFullYear(), today.getMonth() + 1, 0).getDate()
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.locale("ru_RU").standaloneMonthName(calendar.today.getMonth())
            color: Style.accent
            font.pixelSize: 13
            font.weight: Font.Bold
        }
        Row {
            Repeater {
                model: ["пн", "вт", "ср", "чт", "пт", "сб", "вс"]
                Text {
                    required property string modelData
                    width: 22
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Style.muted
                    font.pixelSize: 10
                }
            }
        }
        Grid {
            columns: 7
            Repeater {
                model: face.kind === "calendar" ? calendar.offset + calendar.days : 0
                Rectangle {
                    required property int index
                    readonly property int day: index - calendar.offset + 1
                    readonly property bool now: day === calendar.today.getDate()
                    width: 22
                    height: 19
                    radius: 10
                    color: now ? Style.accent : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: parent.day > 0 ? parent.day : ""
                        color: parent.now ? Style.onAccent : Style.text
                        font.pixelSize: 11
                    }
                }
            }
        }
    }

    Text {
        id: matrix
        visible: face.kind === "matrix"
        anchors.centerIn: parent
        color: Style.accent
        font.family: "JetBrains Mono"
        font.pixelSize: 11
        text: "0110100101101001\n1001011010010110\n0101100110100101"
        Timer {
            interval: 180
            repeat: true
            running: face.kind === "matrix" && face.running
            onTriggered: matrix.text = matrix.text.replace(/[01]/g, () => Math.random() < 0.5 ? "0" : "1")
        }
    }

    // снежная шапка поверх любой плитки, кроме шара с часами
    SnowCap {
        visible: Season.tiles && face.kind !== "clock"
        width: parent.width
        height: 20
        seed: face.kind.length * 5 + face.kind.charCodeAt(0)
    }

    function percent(value) { return value === undefined || value === null ? "—" : Math.round(value) + "%" }
}
