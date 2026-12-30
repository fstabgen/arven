import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import "../ui"
import "Net.js" as Net

// Сети через nmcli. Пароль передаётся на вход программы, а не в командной строке.
ColumnLayout {
    id: page
    spacing: 10

    property bool powered: true
    property var list: []
    property string chosen: ""
    property string secret: ""
    property string status: ""

    function refresh(rescan) {
        radio.running = true
        scan.command = ["nmcli", "-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "device", "wifi", "list",
                        "--rescan", rescan ? "yes" : "auto"]
        scan.running = true
    }

    function run(argv, password, message) {
        if (action.running) return
        status = message
        secret = password
        action.command = argv
        action.running = true
    }

    function connect(net, password) {
        const argv = password === "" ? ["nmcli", "device", "wifi", "connect", net.ssid]
                                     : ["nmcli", "--ask", "device", "wifi", "connect", net.ssid]
        run(argv, password, "Подключаюсь к " + net.ssid + "…")
    }

    Process {
        id: radio
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector { onStreamFinished: page.powered = text.trim() === "enabled" }
    }
    Process {
        id: scan
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector { onStreamFinished: page.list = Net.networks(text) }
    }
    Process {
        id: action
        stdinEnabled: true
        onStarted: if (page.secret !== "") { write(page.secret + "\n"); page.secret = "" }
        stderr: StdioCollector { id: errors }
        onExited: exitCode => {
            page.status = exitCode === 0 ? "Готово" : "Не получилось: " + errors.text.trim()
            if (exitCode === 0) page.chosen = ""
            page.refresh(false)
        }
    }

    Component.onCompleted: refresh(false)

    RowLayout {
        Text { text: "Wi-Fi"; color: Style.text; font.pixelSize: 14; Layout.fillWidth: true }
        ArButton { text: "Обновить"; enabled: page.powered; onClicked: page.refresh(true) }
        ArSwitch {
            checked: page.powered
            onToggled: page.run(["nmcli", "radio", "wifi", checked ? "on" : "off"], "", "")
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 6
        model: page.powered ? page.list : []
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool open: page.chosen === modelData.ssid
            width: ListView.view.width
            height: content.implicitHeight + 16
            radius: 28
            color: Style.card

            ColumnLayout {
                id: content
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 20
                anchors.rightMargin: 8
                RowLayout {
                    spacing: 12
                    Text {
                        text: row.modelData.ssid
                        textFormat: Text.PlainText
                        color: row.modelData.active ? Style.accent : Style.text
                        font.pixelSize: 14
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: (row.modelData.secure ? "с паролем · " : "открытая · ") + row.modelData.signal + "%"
                        color: Style.muted
                        font.pixelSize: 12
                    }
                    ArButton {
                        text: row.modelData.active ? "Забыть" : "Подключить"
                        onClicked: {
                            if (row.modelData.active) page.run(["nmcli", "connection", "delete", "id", row.modelData.ssid], "", "")
                            else if (row.modelData.secure) page.chosen = row.open ? "" : row.modelData.ssid
                            else page.connect(row.modelData, "")
                        }
                    }
                }
                RowLayout {
                    visible: row.open
                    ArField {
                        id: password
                        Layout.fillWidth: true
                        echoMode: TextInput.Password
                        placeholderText: "пароль (пусто = сохранённый)"
                        onAccepted: page.connect(row.modelData, text)
                    }
                    ArButton { text: "OK"; primary: true; onClicked: page.connect(row.modelData, password.text) }
                }
            }
        }
    }

    Text {
        text: page.status || (page.list.length === 0 ? "Сетей не видно" : "")
        textFormat: Text.PlainText
        color: Style.muted
        font.pixelSize: 13
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
}
