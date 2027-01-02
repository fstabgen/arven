import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import "../ui"

// Значки и шрифт интерфейса. Списки берутся из установленных тем и шрифтов.
ColumnLayout {
    id: page
    property var app
    property var iconThemes: []
    property var fonts: []
    property string currentIcons: ""
    property string currentFont: ""
    spacing: 12

    onAppChanged: if (app) {
        currentIcons = app.read("appearance.icons") || ""
        currentFont = app.read("appearance.font") || ""
        refresh()
    }
    Component.onCompleted: if (app) refresh()

    function refresh() {
        icons.running = true
        fontList.running = true
    }
    function pickIcons(name) {
        if (!name || !app) return
        currentIcons = name
        app.write("appearance.icons", name)
        app.apply()
    }
    function pickFont(name) {
        if (!name || !app) return
        currentFont = name
        app.write("appearance.font", name)
        app.apply()
    }

    Process {
        id: icons
        command: page.app ? ["sh", "-c",
            "find /usr/share/icons \"$HOME/.local/share/icons\" -mindepth 1 -maxdepth 1 -type d -printf '%f\\n' 2>/dev/null | sort -u"] : []
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.split("\n").map(line => line.trim()).filter(line => line)
                if (page.currentIcons && list.indexOf(page.currentIcons) < 0) list.unshift(page.currentIcons)
                page.iconThemes = list.length ? list : [page.currentIcons || "Papirus-Dark"]
            }
        }
    }
    Process {
        id: fontList
        command: page.app ? ["sh", "-c",
            "fc-list : family 2>/dev/null | tr ',' '\\n' | sed 's/^ *//; s/ *$//' | sort -u"] : []
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.split("\n").map(line => line.trim()).filter(line => line)
                if (page.currentFont && list.indexOf(page.currentFont) < 0) list.unshift(page.currentFont)
                if (list.length === 0) list.push(page.currentFont || "Noto Sans")
                page.fonts = list
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: iconBox.implicitHeight + 32
        radius: 24
        color: Style.card
        ColumnLayout {
            id: iconBox
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 8
            Text { text: "Тема значков"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text {
                Layout.fillWidth: true
                text: "Значки панели, дока, «Пуска» и окон программ."
                color: Style.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            ArSelect {
                Layout.fillWidth: true
                model: page.iconThemes
                currentIndex: Math.max(0, page.iconThemes.indexOf(page.currentIcons))
                onActivated: index => page.pickIcons(page.iconThemes[index])
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: fontBox.implicitHeight + 32
        radius: 24
        color: Style.card
        ColumnLayout {
            id: fontBox
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 8
            Text { text: "Шрифт интерфейса"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text {
                Layout.fillWidth: true
                text: "Общий шрифт для меню, панели и программ."
                color: Style.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            ArSelect {
                Layout.fillWidth: true
                model: page.fonts
                currentIndex: Math.max(0, page.fonts.indexOf(page.currentFont))
                onActivated: index => page.pickFont(page.fonts[index])
            }
        }
    }

    Text {
        Layout.fillWidth: true
        text: (page.app ? page.app.status : "") || "Изменения применяются сразу; оболочка перезапустится сама."
        color: Style.muted
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }
    Item { Layout.fillHeight: true }
}
