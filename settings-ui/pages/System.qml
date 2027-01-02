import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../ui"
import "System.js" as Hardware

// О компьютере и об Arven.
ArScrollView {
    id: page
    property var app
    property var info: ({})
    property string version: ""
    property bool update: false
    property string settingsStatus: ""
    readonly property bool laptop: UPower.displayDevice !== null && UPower.displayDevice.isLaptopBattery

    function runSettings(mode) {
        if (!page.app || settingsTool.running) return
        page.settingsStatus = mode === "export" ? "Сохраняю…" : "Загружаю…"
        settingsTool.mode = mode
        settingsTool.command = [page.app.root + "/bin/arven-apply", mode === "export" ? "--export" : "--import"]
        settingsTool.running = true
    }

    Process {
        id: settingsTool
        property string mode: ""
        stdout: StdioCollector { id: settingsOut }
        stderr: StdioCollector { id: settingsErr }
        onExited: exitCode => {
            if (exitCode === 0) {
                if (settingsTool.mode === "export") {
                    page.settingsStatus = "Настройки сохранены в ~/arven-settings.json"
                } else {
                    page.settingsStatus = "Настройки загружены из ~/arven-settings.json"
                    if (page.app) page.app.reloadSettings()
                }
            } else {
                page.settingsStatus = (settingsErr.text || settingsOut.text).trim() || "Не получилось"
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", [
            "echo \"host=$(uname -n)\"",
            "echo \"kernel=$(uname -r)\"",
            "echo \"cpu=$(sed -n 's/^model name[^:]*: //p' /proc/cpuinfo | head -1)\"",
            "awk '/MemTotal/ {printf \"ram=%.1f ГиБ\\n\", $2/1048576}' /proc/meminfo",
            "df -Pk / | awk 'NR==2 {printf \"disk=%.0f из %.0f ГиБ занято\\n\", $3/1048576, $2/1048576}'",
            // все видеокарты: у ноутбука их бывает две
            "lspci 2>/dev/null | sed -n 's/^.*\\(VGA compatible\\|3D\\|Display\\) controller: /gpu=/p'"
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: page.info = Hardware.parse(text)
        }
    }
    FileView {
        path: page.app ? page.app.root + "/VERSION" : ""
        onLoaded: page.version = text().trim()
    }
    // та же проверка, что в Arven Update: строка level= значит есть обновление
    Process {
        running: page.app !== undefined && page.app !== null
        command: page.app ? [page.app.root + "/bin/arven-update", "--status"] : []
        stdout: StdioCollector { onStreamFinished: page.update = /^level=/m.test(text) }
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: 16

        // большой ноутбук или монитор
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Season.hat ? 42 : 0     // место для шапки
            implicitWidth: 360
            implicitHeight: 224
            Rectangle {
                id: screen
                anchors.horizontalCenter: parent.horizontalCenter
                width: 300
                height: 190
                radius: 18
                color: Style.side
                border.width: 8
                border.color: Style.soft
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    text: page.info.host || "Arven"
                    textFormat: Text.PlainText
                    color: Style.accent
                    font.pixelSize: 36
                    font.weight: Font.Bold
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 16
                }
            }
            Rectangle {      // корпус ноутбука
                visible: page.laptop
                anchors.top: screen.bottom
                width: parent.width
                height: 18
                radius: 9
                color: Style.hover
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 64; height: 6; radius: 3; color: Style.soft }
            }
            Rectangle { visible: !page.laptop; anchors { top: screen.bottom; horizontalCenter: parent.horizontalCenter } width: 24; height: 24; color: Style.hover }
            Rectangle { visible: !page.laptop; anchors { bottom: parent.bottom; bottomMargin: -10; horizontalCenter: parent.horizontalCenter } width: 120; height: 10; radius: 5; color: Style.hover }
            // новогодняя шапка набекрень на левом углу экрана
            SantaHat {
                visible: Season.hat
                x: screen.x - 30
                y: -35
                rotation: -24
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 6
            rowSpacing: 6
            Repeater {
                model: [["Процессор", "cpu"], ["Видеокарта", "gpu"], ["Память", "ram"], ["Диск", "disk"], ["Ядро", "kernel"], ["Система", ""]]
                Rectangle {
                    id: card
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true      // соседние карточки одной высоты
                    Layout.preferredWidth: 1
                    implicitHeight: Math.max(72, lines.implicitHeight + 28)
                    radius: 20
                    color: Style.card
                    Column {
                        id: lines
                        anchors { left: parent.left; right: parent.right; margins: 16; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Text { text: card.modelData[0]; color: Style.muted; font.pixelSize: 12 }
                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: card.modelData[1] ? (page.info[card.modelData[1]] || "—") : "Arven Linux"
                            color: Style.text
                            font.pixelSize: 14
                        }
                    }
                }
            }
        }

        Rectangle {
            id: badge
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: label.implicitWidth + 48
            implicitHeight: 52
            radius: 26
            color: page.update ? "#F2CC60" : Style.soft
            Text {
                id: label
                anchors.centerIn: parent
                text: "Arven " + (page.version || "—") + (page.update ? "  ·  есть обновление" : "")
                color: page.update ? "#2B2200" : Style.text
                font.pixelSize: 15
                font.weight: Font.Bold
            }
            SequentialAnimation on scale {
                running: page.update
                loops: Animation.Infinite
                onStopped: badge.scale = 1
                NumberAnimation { to: 1.07; duration: 700; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
            }
            MouseArea {
                anchors.fill: parent
                enabled: page.update
                cursorShape: page.update ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: Quickshell.execDetached(["quickshell", "-p", page.app.root + "/update-ui"])
            }
        }

        // экспорт и импорт всех настроек одним файлом
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: backup.implicitHeight + 28
            radius: 20
            color: Style.card
            ColumnLayout {
                id: backup
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                spacing: 10
                Text { text: "Настройки"; color: Style.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true
                    text: "Экспорт и импорт всех настроек Arven одним файлом ~/arven-settings.json."
                    color: Style.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    spacing: 8
                    ArButton {
                        text: "Экспорт настроек"
                        primary: true
                        enabled: page.app !== undefined && page.app !== null && !settingsTool.running
                        onClicked: page.runSettings("export")
                    }
                    ArButton {
                        text: "Импорт настроек"
                        enabled: page.app !== undefined && page.app !== null && !settingsTool.running
                        onClicked: page.runSettings("import")
                    }
                }
                Text {
                    visible: page.settingsStatus !== ""
                    Layout.fillWidth: true
                    text: page.settingsStatus
                    textFormat: Text.PlainText
                    color: Style.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
