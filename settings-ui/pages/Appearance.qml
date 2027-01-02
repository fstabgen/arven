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
    property int fontSize: 10
    property real scaleValue: 1
    readonly property var scaleCodes: [0.75, 1, 1.25, 1.5, 1.75, 2]
    readonly property var scaleNames: ["75%", "100%", "125%", "150%", "175%", "200%"]
    spacing: 12

    onAppChanged: if (app) {
        currentIcons = app.read("appearance.icons") || ""
        currentFont = app.read("appearance.font") || ""
        fontSize = Number(app.read("appearance.font_size") ?? 10)
        scaleValue = Number(app.read("appearance.scale") ?? 1)
        refresh()
    }
    Component.onCompleted: if (app) refresh()

    function pickFontSize(value) {
        if (!app) return
        const next = Math.max(8, Math.min(18, Math.round(Number(value) || 10)))
        fontSize = next
        app.write("appearance.font_size", next)
        app.apply()
    }
    function pickScale(index) {
        if (!app || index < 0 || index >= scaleCodes.length) return
        scaleValue = scaleCodes[index]
        app.write("appearance.scale", scaleValue)
        app.apply()
    }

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

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: sizeBox.implicitHeight + 32
        radius: 24
        color: Style.card
        ColumnLayout {
            id: sizeBox
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 8
            Text { text: "Размер шрифта"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text {
                Layout.fillWidth: true
                text: "Размер текста в программах GTK и Qt (8–18 pt)."
                color: Style.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            RowLayout {
                spacing: 12
                ArNumber {
                    from: 8
                    to: 18
                    step: 1
                    value: page.fontSize
                    onEdited: next => page.pickFontSize(next)
                }
                Text { text: page.fontSize + " pt"; color: Style.text; font.pixelSize: 14; Layout.fillWidth: true }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: scaleBox.implicitHeight + 32
        radius: 24
        color: Style.card
        ColumnLayout {
            id: scaleBox
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 8
            Text { text: "Масштаб интерфейса"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text {
                Layout.fillWidth: true
                text: "Увеличивает интерфейс целиком. Для панели и окон Arven применится после повторного входа."
                color: Style.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            ArSelect {
                Layout.fillWidth: true
                model: page.scaleNames
                currentIndex: Math.max(0, page.scaleCodes.indexOf(page.scaleValue))
                onActivated: index => page.pickScale(index)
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
