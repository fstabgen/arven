import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import "ui"
import "ui/Style.js" as Style

// Магазин: тот же список программ, что в установщике.
// Ставит arven-store в отдельном терминале: там видно ход и sudo сам спрашивает пароль.
ColumnLayout {
    id: store
    spacing: 10

    property string root
    property var items: []
    property string category: ""
    property string status: ""

    readonly property var categories: items.map(i => i.cat).filter((c, n, all) => all.indexOf(c) === n)
    readonly property var shown: {
        const query = search.text.trim().toLowerCase()
        return items.filter(i => query ? (i.name + " " + i.about).toLowerCase().indexOf(query) >= 0
                                       : category === "" || i.cat === category)
    }
    readonly property var sources: ({ pacman: "Arch", aur: "AUR", flatpak: "Flatpak", github: "GitHub" })

    function refresh() { list.running = true }

    function install(name) {
        status = "Ставлю «" + name + "» в окне терминала"
        terminal.command = ["kitty", "-e", root + "/bin/arven-store", "install", name]
        terminal.running = true
    }

    Process {
        id: list
        command: [store.root + "/bin/arven-store", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { store.items = JSON.parse(text) } catch (error) { store.status = "Не удалось прочитать список программ" }
            }
        }
    }
    Process {
        id: terminal
        onExited: {
            store.status = ""
            store.refresh()
        }
    }

    Component.onCompleted: refresh()

    ArField {
        id: search
        Layout.fillWidth: true
        placeholderText: "Найти программу…"
    }
    Flow {
        Layout.fillWidth: true
        spacing: 4
        visible: search.text === ""
        ArButton { text: "все"; active: store.category === ""; onClicked: store.category = "" }
        Repeater {
            model: store.categories
            ArButton {
                required property string modelData
                text: modelData
                active: store.category === modelData
                onClicked: store.category = modelData
            }
        }
    }
    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 6
        model: store.shown
        ScrollBar.vertical: ScrollBar {}
        delegate: Rectangle {
            id: row
            required property var modelData
            width: ListView.view.width
            height: 56
            radius: Style.radius
            color: Style.card
            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { text: row.modelData.name; color: Style.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text {
                        text: store.sources[row.modelData.source] + " · " + row.modelData.about
                        color: Style.muted
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
                ArButton {
                    text: row.modelData.installed ? "Установлено" : "Установить"
                    primary: !row.modelData.installed
                    enabled: !row.modelData.installed && !terminal.running
                    onClicked: store.install(row.modelData.name)
                }
            }
            HoverHandler { id: hover }
            ToolTip.visible: hover.hovered
            ToolTip.delay: 700
            ToolTip.text: row.modelData.details
        }
    }
    Text {
        visible: store.status !== ""
        text: store.status
        textFormat: Text.PlainText
        color: Style.muted
        font.pixelSize: 13
    }
}
