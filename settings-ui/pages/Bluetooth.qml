import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import "../ui"
import "Net.js" as Net

// Устройства через bluetoothctl. Ввод PIN-кода пока не поддерживается.
ColumnLayout {
    id: page
    spacing: 10

    property bool available: true
    property bool powered: false
    property var list: []
    property var connected: ({})
    property string status: ""

    function refresh() { show.running = true }

    function run(argv, message) {
        if (action.running) return
        status = message
        action.command = argv
        action.running = true
    }

    function toggle(device) {
        if (connected[device.mac]) {
            run(["bluetoothctl", "disconnect", device.mac], "Отключаю…")
            return
        }
        // имя и адрес идут аргументами, а не текстом команды
        run(["sh", "-c", 'bluetoothctl pair "$1"; bluetoothctl trust "$1" && bluetoothctl connect "$1"', "sh", device.mac],
            "Подключаю " + device.name + "…")
    }

    // без службы bluetoothctl ждёт вечно, поэтому с таймаутом
    Process {
        id: show
        command: ["timeout", "3", "bluetoothctl", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                page.available = text.indexOf("Controller ") >= 0
                page.powered = text.indexOf("Powered: yes") >= 0
                if (page.available) { all.running = true; active.running = true }
            }
        }
    }
    Process {
        id: all
        command: ["timeout", "3", "bluetoothctl", "devices"]
        stdout: StdioCollector { onStreamFinished: page.list = Net.devices(text) }
    }
    Process {
        id: active
        command: ["timeout", "3", "bluetoothctl", "devices", "Connected"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {}
                for (const device of Net.devices(text)) found[device.mac] = true
                page.connected = found
            }
        }
    }
    Process {
        id: action
        onExited: exitCode => {
            page.status = exitCode === 0 ? "Готово" : "Не получилось"
            page.refresh()
        }
    }

    Component.onCompleted: refresh()

    RowLayout {
        visible: page.available
        spacing: 12
        Layout.leftMargin: 20
        Layout.rightMargin: 8
        Text { text: "Bluetooth"; color: Style.text; font.pixelSize: 14; Layout.fillWidth: true }
        ArButton { text: "Искать 10 секунд"; enabled: page.powered; onClicked: page.run(["bluetoothctl", "--timeout", "10", "scan", "on"], "Ищу устройства…") }
        ArSwitch {
            checked: page.powered
            onToggled: page.run(["bluetoothctl", "power", checked ? "on" : "off"], "")
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 6
        model: page.available && page.powered ? page.list : []
        delegate: Rectangle {
            id: row
            required property var modelData
            width: ListView.view.width
            height: 56
            radius: 28
            color: Style.card
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 8      // как зазор над и под кнопкой
                spacing: 12
                Text {
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    color: page.connected[row.modelData.mac] ? Style.accent : Style.text
                    font.pixelSize: 14
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                ArButton {
                    text: page.connected[row.modelData.mac] ? "Отключить" : "Подключить"
                    onClicked: page.toggle(row.modelData)
                }
            }
        }
    }

    Text {
        text: page.available ? page.status
            : "Адаптер не найден или служба не запущена: sudo systemctl enable --now bluetooth"
        color: Style.muted
        font.pixelSize: 13
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
}
