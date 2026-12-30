import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import "../ui"

// Курсор: окошко с указателем и лента под ним. Что в середине ленты, то и применяется.
ColumnLayout {
    id: page
    property var app
    property var themes: []
    property string status: ""
    property int size: 24
    readonly property var chosen: themes[ribbon.currentIndex] || null
    spacing: 16

    function refresh() { list.running = true }
    function apply() {
        if (!chosen || !chosen.installed) return
        app.write("desktop.cursor", chosen.name)
        app.write("desktop.cursor_size", size)
        app.apply()
    }
    onAppChanged: if (app) { size = app.read("desktop.cursor_size") || 24; refresh() }

    Process {
        id: list
        command: page.app ? [page.app.root + "/bin/arven-cursors", "list"] : []
        stdout: StdioCollector {
            onStreamFinished: {
                const keep = page.chosen ? page.chosen.name : (page.app.read("desktop.cursor") || "breeze_cursors")
                try { page.themes = JSON.parse(text) } catch (error) { page.status = "Не получилось прочитать темы"; return }
                ribbon.currentIndex = Math.max(0, page.themes.findIndex(item => item.name === keep))
                ribbon.positionViewAtIndex(ribbon.currentIndex, ListView.SnapPosition)
            }
        }
    }
    Process {
        id: fetch
        stderr: StdioCollector { id: errors }
        onExited: exitCode => {
            page.status = exitCode === 0 ? "Скачано" : errors.text.trim()
            if (exitCode === 0) page.refresh()
        }
    }

    Rectangle {      // окошко с выбранным курсором
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 240
        implicitHeight: 200
        radius: 40
        color: Style.card
        Image {
            anchors.centerIn: parent
            width: 96
            height: 96
            fillMode: Image.PreserveAspectFit
            visible: page.chosen !== null && page.chosen.installed
            source: page.chosen && page.chosen.file ? "file://" + page.chosen.file : ""
        }
        ArButton {
            anchors.centerIn: parent
            visible: page.chosen !== null && !page.chosen.installed
            enabled: !fetch.running
            primary: true
            text: fetch.running ? "Скачиваю…" : "Скачать"
            onClicked: {
                page.status = ""
                fetch.command = [page.app.root + "/bin/arven-cursors", "install", page.chosen.name]
                fetch.running = true
            }
        }
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        text: page.chosen ? page.chosen.title : ""
        color: Style.text
        font.pixelSize: 18
        font.weight: Font.Bold
    }

    ListView {
        id: ribbon
        Layout.fillWidth: true
        implicitHeight: 96
        orientation: ListView.Horizontal
        clip: true
        spacing: 12
        model: page.themes
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: width / 2 - 48
        preferredHighlightEnd: width / 2 + 48
        snapMode: ListView.SnapToItem
        highlightMoveDuration: 220
        onMovementEnded: page.apply()

        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool current: ListView.isCurrentItem
            width: 96
            height: 96
            Item {      // всё, что не под окошком, размыто
                id: face
                anchors.fill: parent
                layer.enabled: !cell.current
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 24 }
                opacity: cell.current ? 1 : 0.55
                Rectangle {
                    anchors.fill: parent
                    radius: cell.current ? 28 : 48
                    color: cell.current ? Style.soft : Style.card
                    border.width: cell.current ? 2 : 0
                    border.color: Style.accent
                    Behavior on radius { NumberAnimation { duration: 200 } }
                }
                Image {
                    anchors.centerIn: parent
                    width: 48
                    height: 48
                    fillMode: Image.PreserveAspectFit
                    source: cell.modelData.file ? "file://" + cell.modelData.file : ""
                }
                Text {
                    anchors.centerIn: parent
                    visible: !cell.modelData.installed
                    text: "↓"
                    color: Style.text
                    font.pixelSize: 28
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: { ribbon.currentIndex = cell.index; page.apply() }
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Text { text: "Размер"; color: Style.muted; font.pixelSize: 13 }
        Repeater {
            model: [24, 32, 48]
            ArButton {
                required property int modelData
                text: modelData
                active: page.size === modelData
                onClicked: { page.size = modelData; page.apply() }
            }
        }
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        text: page.status || "Свои темы кладите в ~/.local/share/icons, они появятся здесь"
        textFormat: Text.PlainText
        color: Style.muted
        font.pixelSize: 12
    }
    Item { Layout.fillHeight: true }
}
