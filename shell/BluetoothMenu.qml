import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import "ui"

// Меню Bluetooth: подключение, поиск и данные устройства.
ColumnLayout {
    id: menu
    property var shell
    property string chosen: ""
    property string status: ""
    property bool searching: false
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter !== null && adapter.enabled
    // подключённые, потом знакомые, потом найденные; безымянные незнакомые не нужны
    readonly property var devices: !powered ? [] : adapter.devices.values
        .filter(device => device.paired || device.deviceName !== "")
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))
    signal closeRequested()
    spacing: 10

    // поиск, начатый из меню, не должен идти после его закрытия
    Component.onDestruction: if (searching && adapter) adapter.discovering = false

    function toggle(device) {
        status = ""
        if (device.connected) device.disconnect()
        else if (device.paired) device.connect()
        else if (!pairing.running) {
            status = "Подключаю " + device.name + "…"
            // bluetoothctl приносит с собой агента сопряжения; адрес идёт аргументом
            pairing.command = ["sh", "-c", 'bluetoothctl pair "$1"; bluetoothctl trust "$1" && bluetoothctl connect "$1"',
                               "sh", device.address]
            pairing.running = true
        }
    }

    Process {
        id: pairing
        onExited: exitCode => menu.status = exitCode === 0 ? "" : "Не получилось подключить"
    }
    Timer {
        interval: 20000
        running: menu.searching
        onTriggered: { menu.searching = false; if (menu.adapter) menu.adapter.discovering = false }
    }

    RowLayout {
        Layout.leftMargin: 4
        spacing: 8
        Text { text: "Bluetooth"; color: Style.text; font.pixelSize: 18; font.weight: Font.Medium; Layout.fillWidth: true }
        ArButton {
            text: menu.searching ? "Стоп" : "Искать"
            enabled: menu.powered
            onClicked: {
                menu.searching = !menu.searching
                menu.adapter.discovering = menu.searching
            }
        }
        ArSwitch {
            enabled: menu.adapter !== null
            checked: menu.powered
            onToggled: menu.adapter.enabled = checked
        }
    }

    ListView {
        Layout.fillWidth: true
        implicitHeight: Math.min(contentHeight, 320)
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: menu.devices
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool open: menu.chosen === modelData.address
            readonly property string charge: modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "%" : ""
            width: ListView.view.width
            height: content.implicitHeight + 16
            radius: 24
            color: open || area.containsMouse ? Style.card : "transparent"

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.chosen = row.open ? "" : row.modelData.address
            }
            ColumnLayout {
                id: content
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 8 }
                spacing: 6
                RowLayout {
                    spacing: 12
                    Glyph {
                        path: "M7 7l10 10-5 4V3l5 4L7 17"
                        color: row.modelData.connected ? Style.accent : Style.text
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: row.modelData.connected ? Style.accent : Style.text
                            font.pixelSize: 14
                        }
                        Text {
                            text: row.modelData.state === BluetoothDeviceState.Connecting ? "подключается…"
                                : row.modelData.connected ? "подключено" + (row.charge ? " · заряд " + row.charge : "")
                                : row.modelData.paired ? "сохранено" : "новое"
                            color: Style.muted
                            font.pixelSize: 11
                        }
                    }
                    ArButton {
                        implicitHeight: 32
                        text: row.modelData.connected ? "Отключить" : "Подключить"
                        onClicked: menu.toggle(row.modelData)
                    }
                }
                RowLayout {
                    visible: row.open
                    Text {
                        Layout.fillWidth: true
                        text: "Адрес: " + row.modelData.address + (row.modelData.icon ? "\nТип: " + row.modelData.icon : "")
                        textFormat: Text.PlainText
                        color: Style.muted
                        font.pixelSize: 12
                    }
                    ArButton {
                        visible: row.modelData.paired
                        implicitHeight: 32
                        text: "Забыть"
                        onClicked: row.modelData.forget()
                    }
                }
            }
        }
    }

    Text {
        visible: text !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 4
        text: menu.adapter === null ? "Адаптер не найден или служба не запущена: sudo systemctl enable --now bluetooth"
            : menu.adapter.state === BluetoothAdapterState.Blocked ? "Адаптер заблокирован: rfkill unblock bluetooth"
            : !menu.powered ? "Bluetooth выключен"
            : menu.status || (menu.devices.length === 0 ? "Устройств пока нет" : "")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Style.muted
        font.pixelSize: 13
    }

    ArButton {
        Layout.alignment: Qt.AlignRight
        text: "Настройки Bluetooth"
        onClicked: {
            menu.closeRequested()
            Quickshell.execDetached(["env", "ARVEN_PAGE=Bluetooth", "quickshell", "-p", menu.shell.root + "/settings-ui"])
        }
    }
}
