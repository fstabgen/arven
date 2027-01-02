import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../ui"

// Принтеры: список из CUPS и запуск настройки принтеров.
ArScrollView {
    id: page
    property var app
    property string printers: ""
    property bool haveTool: false
    property bool cupsActive: false
    property bool loaded: false

    function refresh() {
        statusProc.running = true
        listProc.running = true
    }
    onAppChanged: refresh()
    Component.onCompleted: refresh()

    Process {
        id: statusProc
        command: ["sh", "-c",
            "command -v system-config-printer >/dev/null 2>&1 && echo tool=1 || echo tool=0; "
            + "systemctl is-active cups 2>/dev/null | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                page.haveTool = lines[0] === "tool=1"
                page.cupsActive = (lines[1] || "").trim() === "active"
            }
        }
    }
    Process {
        id: listProc
        command: ["sh", "-c",
            "if command -v lpstat >/dev/null 2>&1; then lpstat -a 2>/dev/null; else echo no-lpstat; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                page.printers = text.trim()
                page.loaded = true
            }
        }
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: printerCard.implicitHeight + 28
            radius: Style.radius
            color: Style.card
            ColumnLayout {
                id: printerCard
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10
                Text { text: "Принтеры"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true
                    text: page.printers === "no-lpstat" || page.printers === ""
                        ? "Принтеры не найдены."
                        : page.printers
                    textFormat: Text.PlainText
                    color: Style.muted
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    font.family: "JetBrains Mono"
                }
                Text {
                    visible: page.loaded && !page.haveTool
                    Layout.fillWidth: true
                    text: "Для настройки принтеров установите «Принтеры» (system-config-printer) из магазина."
                    color: Style.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                Text {
                    visible: page.loaded && page.haveTool && !page.cupsActive
                    Layout.fillWidth: true
                    text: "Служба печати CUPS не запущена: sudo systemctl enable --now cups"
                    color: Style.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    spacing: 8
                    ArButton {
                        text: "Настроить принтеры"
                        primary: true
                        enabled: page.haveTool
                        opacity: enabled ? 1 : 0.4
                        onClicked: Quickshell.execDetached(["system-config-printer"])
                    }
                    ArButton {
                        text: "Обновить"
                        onClicked: page.refresh()
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: "Список берётся из CUPS. Настройка открывает system-config-printer."
            color: Style.muted
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }
        Item { Layout.fillHeight: true }
    }
}
