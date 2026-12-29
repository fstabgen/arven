import QtQuick
import Quickshell.Services.UPower
import "ui/Style.js" as Style

// Содержимое плиток-виджетов. Только показывает: нажатия обрабатывает LauncherTiles.
// data приходит из `arven-server stats`, running = «Пуск» открыт.
Item {
    id: root
    property string kind
    property var stats: ({})
    property bool running: true

    function percent(value) { return value === undefined || value === null ? "—" : Math.round(value) + "%" }

    // память, процессор, температура
    Column {
        visible: root.kind === "system"
        anchors.centerIn: parent
        width: parent.width - 28
        spacing: 14
        Repeater {
            model: root.kind !== "system" ? [] : [
                { name: "ram", share: root.stats.ram, text: root.stats.ram_text || "—" },
                { name: "cpu", share: root.stats.cpu, text: root.percent(root.stats.cpu) },
                { name: "темп.", share: root.stats.temp, text: root.stats.temp == null ? "нет датчика" : Math.round(root.stats.temp) + " °C" }
            ]
            Column {
                id: bar
                required property var modelData
                width: parent.width
                spacing: 5
                Item {
                    width: parent.width
                    height: 15
                    Text { text: bar.modelData.name; color: Style.muted; font.pixelSize: 12 }
                    Text { anchors.right: parent.right; text: bar.modelData.text; color: Style.text; font.pixelSize: 12 }
                }
                Rectangle {
                    width: parent.width
                    height: 5
                    radius: 2
                    color: Style.line
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(100, bar.modelData.share || 0)) / 100
                        height: parent.height
                        radius: 2
                        color: Style.accent
                    }
                }
            }
        }
    }

    // нули и единицы
    Text {
        id: matrix
        visible: root.kind === "matrix"
        anchors.centerIn: parent
        color: "#7FD88F"
        font.family: "JetBrains Mono"
        font.pixelSize: 11
        lineHeight: 1.05
        function shuffle() {
            const lines = []
            for (let y = 0; y < 5; y++) {
                let line = ""
                for (let x = 0; x < 22; x++) line += Math.random() < 0.5 ? "0" : "1"
                lines.push(line)
            }
            text = lines.join("\n")
        }
        Timer {
            interval: 180
            repeat: true
            triggeredOnStart: true
            running: root.kind === "matrix" && root.running
            onTriggered: matrix.shuffle()
        }
    }

    // месяц, неделя с понедельника
    Column {
        visible: root.kind === "calendar"
        anchors.centerIn: parent
        spacing: 4
        readonly property date today: new Date()
        readonly property int offset: (new Date(today.getFullYear(), today.getMonth(), 1).getDay() + 6) % 7
        readonly property int days: new Date(today.getFullYear(), today.getMonth() + 1, 0).getDate()
        id: calendar
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: ["январь", "февраль", "март", "апрель", "май", "июнь", "июль", "август", "сентябрь",
                   "октябрь", "ноябрь", "декабрь"][calendar.today.getMonth()]
            color: Style.accent
            font.pixelSize: 12
        }
        Grid {
            columns: 7
            Repeater {
                model: root.kind === "calendar" ? 7 + calendar.offset + calendar.days : 0
                Text {
                    required property int index
                    readonly property int day: index - 6 - calendar.offset
                    width: 22
                    height: index < 7 ? 16 : 19
                    horizontalAlignment: Text.AlignHCenter
                    text: index < 7 ? ["пн", "вт", "ср", "чт", "пт", "сб", "вс"][index] : day > 0 ? day : ""
                    color: day === calendar.today.getDate() ? Style.accent : index < 7 ? Style.muted : Style.text
                    font.bold: day === calendar.today.getDate()
                    font.pixelSize: 11
                }
            }
        }
    }

    // маленькие плитки: значок или число сверху, подпись снизу
    Item {
        anchors.fill: parent
        readonly property var look: ({
            wifi: [root.stats.wifi_on ? "⦿" : "○", root.stats.wifi_on ? (root.stats.wifi || "Wi-Fi") : "Wi-Fi выкл."],
            bluetooth: [root.stats.bt_on ? "ᛒ" : "○", root.stats.bt_on ? "Bluetooth" : "BT выкл."],
            server: ["▤", "сервер"],
            disk: [root.percent(root.stats.disk), root.stats.disk_text || "диск"],
            battery: [root.percent(root.stats.battery), root.stats.battery === null ? "нет батареи" : "батарея"],
            screenshot: ["⛶", "скриншот"],
            lock: ["✱✱✱", "замок"],
            awake: ["☕", root.stats.awake ? "не сплю" : "не засыпать"],
            night: ["☾", ({ on: "ночной свет", schedule: "свет по часам" })[root.stats.night] || "свет выкл."],
            profile: root.stats.profile === PowerProfile.PowerSaver ? ["▁", "тихий"]
                   : root.stats.profile === PowerProfile.Performance ? ["▇", "быстрый"] : ["▄", "обычный"]
        })[root.kind]
        visible: look !== undefined
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            text: parent.look ? parent.look[0] : ""
            // выключенный кофе бледный
            color: Style.accent
            opacity: (root.kind === "awake" && !root.stats.awake) || (root.kind === "night" && root.stats.night === "off") ? 0.4 : 1
            font.pixelSize: 22
        }
        Text {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            leftPadding: 4
            rightPadding: 4
            elide: Text.ElideRight
            text: parent.look ? parent.look[1] : ""
            textFormat: Text.PlainText
            color: Style.text
            font.pixelSize: 11
        }
    }
}
