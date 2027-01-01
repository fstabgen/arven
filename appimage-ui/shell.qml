//@ pragma Env QT_QUICK_CONTROLS_STYLE = Basic
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

// Окно AppImage: с файлом спрашивает, что с ним делать, без файла показывает установленные.
ShellRoot {
    id: app
    readonly property string file: Quickshell.env("ARVEN_APPIMAGE") || ""
    readonly property string tool: (Quickshell.env("ARVEN_DIR") || (Quickshell.shellDir + "/..")) + "/bin/arven-appimage"
    property var facts: null
    property var items: []
    property string state: ""       // "", busy, done, failed

    function act(args) {
        app.state = "busy"
        worker.command = [tool].concat(args)
        worker.running = true
    }

    Process {
        running: true
        command: app.file ? [app.tool, "info", app.file] : [app.tool, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const got = JSON.parse(text)
                    if (app.file) app.facts = got
                    else app.items = got
                } catch (error) { app.state = "failed" }
            }
        }
    }
    Process {
        id: worker
        onExited: code => {
            const verb = worker.command[1]
            if (code !== 0) app.state = "failed"
            else if (verb === "run") Qt.quit()
            else if (verb === "remove") {
                app.items = app.items.filter(i => i.id !== worker.command[2])
                app.state = ""
            } else app.state = "done"
        }
    }

    FloatingWindow {
        title: "AppImage"
        implicitWidth: 520
        implicitHeight: app.file ? 260 : 480
        color: Style.bg
        onClosed: if (app.state !== "busy") Qt.quit()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            Text {
                text: app.file ? (app.facts ? app.facts.name : "…") : "Программы AppImage"
                textFormat: Text.PlainText
                color: Style.text
                font.pixelSize: 24
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                visible: app.file !== ""
                text: !app.facts ? ""
                    : !app.facts.ok ? "Это не AppImage."
                    : app.state === "busy" ? "Подождите…"
                    : app.state === "done" ? "Готово: программа есть в «Пуске»."
                    : app.state === "failed" ? "Не получилось."
                    : app.facts.size + " МБ. Файл не из репозиториев Arch: открывайте, только если доверяете тому, откуда его скачали."
                textFormat: Text.PlainText
                color: Style.muted
                font.pixelSize: 14
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            ListView {
                visible: app.file === ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: app.items
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    width: ListView.view.width
                    height: 52
                    radius: Style.radius
                    color: Style.card
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        Text {
                            text: row.modelData.name
                            textFormat: Text.PlainText
                            color: Style.text
                            font.pixelSize: 14
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        ArButton { text: "Удалить"; onClicked: app.act(["remove", row.modelData.id]) }
                    }
                }
            }
            Text {
                visible: app.file === "" && app.items.length === 0
                text: "Пока пусто. Откройте скачанный файл .AppImage двойным щелчком."
                color: Style.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            Item { visible: app.file !== ""; Layout.fillHeight: true }
            RowLayout {
                visible: app.file !== ""
                Layout.alignment: Qt.AlignRight
                ArButton { text: app.state === "done" ? "Закрыть" : "Отмена"; enabled: app.state !== "busy"; onClicked: Qt.quit() }
                ArButton {
                    text: "Запустить без установки"
                    visible: !!app.facts && app.facts.ok && app.state === ""
                    onClicked: app.act(["run", app.file])
                }
                ArButton {
                    primary: true
                    text: app.facts && app.facts.update ? "Обновить" : "Установить"
                    visible: !!app.facts && app.facts.ok && app.state === ""
                    onClicked: app.act(["install", app.file])
                }
            }
        }
    }
}
