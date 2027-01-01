import QtQuick
import QtQuick.Layouts
import Quickshell
import "ui"

// Меню Wi-Fi: текущее подключение с данными и список сетей.
ColumnLayout {
    id: menu
    property var shell
    property var net
    property string chosen: ""
    signal closeRequested()
    spacing: 10

    // пока раскрыта сеть, список не обновляется: иначе пересоздастся строка и пропадёт набранный пароль
    property var shown: []
    function sync() { if (chosen === "") shown = net.list }
    onChosenChanged: sync()
    Component.onCompleted: { sync(); net.rescan() }

    Connections {
        target: menu.net
        function onListChanged() { menu.sync() }
        function onFailedChanged() { if (menu.net.failed !== "") menu.chosen = menu.net.failed }
    }

    // строка после этого пересоздаётся, поэтому имя и пароль берём заранее
    function join(ssid, password) {
        net.connect(ssid, password)
        chosen = ""
    }

    RowLayout {
        Layout.leftMargin: 4
        spacing: 8
        Text { text: "Wi-Fi"; color: Style.text; font.pixelSize: 18; font.weight: Font.Medium; Layout.fillWidth: true }
        ArButton { text: "Обновить"; enabled: menu.net.powered; onClicked: menu.net.rescan() }
        ArSwitch { checked: menu.net.powered; onToggled: menu.net.toggle(checked) }
    }

    // данные активного подключения
    Rectangle {
        visible: menu.net.online
        Layout.fillWidth: true
        implicitHeight: data.implicitHeight + 24
        radius: 20
        color: Style.soft
        ColumnLayout {
            id: data
            readonly property bool cable: menu.net.wired !== null && menu.net.wired.state.startsWith("connected")
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12; leftMargin: 16; rightMargin: 16 }
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: data.cable ? "Кабель" : menu.net.wifi ? menu.net.wifi.connection : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Style.text
                font.pixelSize: 15
                font.weight: Font.Medium
            }
            Repeater {
                model: [["Адрес", menu.net.info.address], ["Шлюз", menu.net.info.gateway], ["DNS", menu.net.info.dns],
                        ["Сигнал", !data.cable && menu.net.current ? menu.net.current.signal + "%" : ""],
                        ["Скорость", !data.cable && menu.net.current ? menu.net.current.rate : ""],
                        ["Частота", !data.cable && menu.net.current ? menu.net.current.frequency : ""]]
                    .filter(row => row[1])
                RowLayout {
                    id: line
                    required property var modelData
                    Text { text: line.modelData[0]; color: Style.muted; font.pixelSize: 12; Layout.preferredWidth: 72 }
                    Text {
                        Layout.fillWidth: true
                        text: line.modelData[1]
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Style.text
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    ListView {
        Layout.fillWidth: true
        implicitHeight: Math.min(contentHeight, 260)
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: menu.net.powered ? menu.shown : []
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool open: menu.chosen === modelData.ssid
            readonly property bool known: menu.net.saved.includes(modelData.ssid)
            width: ListView.view.width
            height: content.implicitHeight + 16
            radius: 24
            color: open || area.containsMouse ? Style.card : "transparent"

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: menu.chosen = row.open ? "" : row.modelData.ssid
            }
            ColumnLayout {
                id: content
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 8 }
                spacing: 6
                RowLayout {
                    spacing: 12
                    Glyph {
                        path: row.modelData.signal > 66 ? "M3 9q9-8 18 0M6 13q6-5 12 0M9.500 16.500q2.500-2 5 0M12 20h.01"
                            : row.modelData.signal > 33 ? "M6 13q6-5 12 0M9.500 16.500q2.500-2 5 0M12 20h.01"
                            : "M9.500 16.500q2.500-2 5 0M12 20h.01"
                        color: row.modelData.active ? Style.accent : Style.text
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.ssid
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: row.modelData.active ? Style.accent : Style.text
                            font.pixelSize: 14
                        }
                        Text {
                            text: row.modelData.active ? "подключено" : row.known ? "сохранена"
                                : row.modelData.secure ? "с паролем" : "открытая"
                            color: Style.muted
                            font.pixelSize: 11
                        }
                    }
                    ArButton {
                        implicitHeight: 32
                        text: row.modelData.active ? "Отключить" : "Подключить"
                        onClicked: {
                            if (row.modelData.active) { menu.chosen = ""; menu.net.disconnect() }
                            else if (row.modelData.secure && !row.known) menu.chosen = row.modelData.ssid
                            else menu.net.connect(row.modelData.ssid, "")
                        }
                    }
                }
                RowLayout {
                    visible: row.open && row.modelData.secure && !row.modelData.active
                    ArField {
                        id: password
                        Layout.fillWidth: true
                        echoMode: TextInput.Password
                        placeholderText: "пароль"
                        onAccepted: if (text) menu.join(row.modelData.ssid, text)
                        onVisibleChanged: if (visible) forceActiveFocus()
                    }
                    ArButton {
                        text: "OK"
                        primary: true
                        enabled: password.text !== ""
                        onClicked: menu.join(row.modelData.ssid, password.text)
                    }
                }
                ArButton {
                    visible: row.open && row.known
                    Layout.alignment: Qt.AlignRight
                    implicitHeight: 32
                    text: "Забыть сеть"
                    onClicked: { const ssid = row.modelData.ssid; menu.net.forget(ssid); menu.chosen = "" }
                }
            }
        }
    }

    Text {
        visible: text !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 4
        text: menu.net.status || (!menu.net.powered ? "Wi-Fi выключен" : menu.net.list.length === 0 ? "Сетей не видно" : "")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Style.muted
        font.pixelSize: 13
    }

    ArButton {
        Layout.alignment: Qt.AlignRight
        text: "Настройки Wi-Fi"
        onClicked: {
            menu.closeRequested()
            Quickshell.execDetached(["env", "ARVEN_PAGE=Wi-Fi", "quickshell", "-p", menu.shell.root + "/settings-ui"])
        }
    }
}
