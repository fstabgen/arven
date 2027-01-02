import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../ui"

// Автозапуск: команды, которые выполняются при входе в Arven, и настройки буфера обмена.
ArScrollView {
    id: page
    property var app
    property var items: []
    property string entry: ""
    property bool clipboardEnabled: true
    property bool clipboardKeep: false

    function load() {
        if (!page.app) return
        const list = page.app.read("autostart")
        page.items = Array.isArray(list) ? list.slice() : []
        page.clipboardEnabled = page.app.read("clipboard.enabled") !== false
        page.clipboardKeep = page.app.read("clipboard.keep") === true
    }
    function save() {
        if (!page.app) return
        page.app.write("autostart", page.items.slice())
        page.app.apply()
    }
    function add() {
        const command = page.entry.trim()
        if (!command) return
        page.items = page.items.concat([command])
        page.entry = ""
        page.save()
    }
    function remove(index) {
        page.items = page.items.filter((item, i) => i !== index)
        page.save()
    }
    function setClipboard(key, value) {
        if (!page.app) return
        page.app.write("clipboard." + key, value)
        page.app.apply()
    }

    onAppChanged: load()
    Component.onCompleted: load()

    ColumnLayout {
        width: page.availableWidth
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: autoCard.implicitHeight + 28
            radius: Style.radius
            color: Style.card
            ColumnLayout {
                id: autoCard
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10
                Text { text: "Автозапуск"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true
                    text: "Команды запускаются при входе в Arven. Каждая — как в терминале."
                    color: Style.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                Text {
                    visible: page.items.length === 0
                    text: "Пока пусто"
                    color: Style.muted
                    font.pixelSize: 13
                }
                Repeater {
                    model: page.items
                    RowLayout {
                        id: autoRow
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: autoRow.modelData
                            color: Style.text
                            font.pixelSize: 14
                            font.family: "JetBrains Mono"
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        ArButton { text: "×"; onClicked: page.remove(autoRow.index) }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ArField {
                        Layout.fillWidth: true
                        placeholderText: "Команда, например: telegram-desktop"
                        text: page.entry
                        onTextEdited: page.entry = text
                        onAccepted: page.add()
                    }
                    ArButton { text: "Добавить"; onClicked: page.add() }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: clipCard.implicitHeight + 28
            radius: Style.radius
            color: Style.card
            ColumnLayout {
                id: clipCard
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10
                Text { text: "Буфер обмена"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        text: "История буфера обмена"
                        color: Style.muted
                        font.pixelSize: 13
                        Layout.fillWidth: true
                    }
                    ArSwitch {
                        checked: page.clipboardEnabled
                        onToggled: {
                            page.clipboardEnabled = checked
                            page.setClipboard("enabled", checked)
                        }
                    }
                }
                RowLayout {
                    visible: page.clipboardEnabled
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        text: "Помнить историю после выхода"
                        color: Style.muted
                        font.pixelSize: 13
                        Layout.fillWidth: true
                    }
                    ArSwitch {
                        checked: page.clipboardKeep
                        onToggled: {
                            page.clipboardKeep = checked
                            page.setClipboard("keep", checked)
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: (page.app ? page.app.status : "") || "Изменения применяются сразу."
            color: Style.muted
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }
        Item { Layout.fillHeight: true }
    }
}
