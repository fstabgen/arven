import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "ui"
import "ui/Style.js" as Style

// Лаунчер: поиск программ, снизу настройки, скриншот и питание.
Scope {
    id: service
    property var shell
    property bool active: false

    signal screenshot()

    function toggle() { active = !active }

    function launch(entry) {
        if (!entry) return
        if (entry.runInTerminal)
            // команду терминала берём из настроек, аргументы программы передаём как есть
            Quickshell.execDetached(["sh", "-c", shell.settings.apps.terminal + ' -e "$@"', "sh"].concat(Array.from(entry.command)))
        else
            entry.execute()
        active = false
    }

    // сначала совпадения с начала названия, потом остальные
    function search(text) {
        const query = text.trim().toLowerCase()
        const found = []
        for (const entry of DesktopEntries.applications.values) {
            if (entry.noDisplay) continue
            const name = entry.name.toLowerCase()
            const other = [entry.genericName, entry.id].concat(Array.from(entry.keywords || [])).join(" ").toLowerCase()
            const rank = name.startsWith(query) ? 0 : name.includes(query) ? 1 : other.includes(query) ? 2 : -1
            if (rank >= 0) found.push({ rank: rank, name: name, entry: entry })
        }
        found.sort((a, b) => a.rank - b.rank || a.name.localeCompare(b.name))
        return found.map(item => item.entry)
    }

    Loader {
        active: service.active
        sourceComponent: PanelWindow {
            id: window
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property bool powerOpen: false
            readonly property var results: service.search(input.text)

            // щелчок мимо закрывает
            MouseArea { anchors.fill: parent; onClicked: service.active = false }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(560, parent.width - 32)
                height: Math.min(520, parent.height - 120)
                radius: 18
                color: Style.bg
                border.width: 1
                border.color: Style.line
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    ArField {
                        id: input
                        Layout.fillWidth: true
                        implicitHeight: 44
                        placeholderText: "Найти программу…"
                        font.pixelSize: 16
                        Component.onCompleted: forceActiveFocus()
                        onTextChanged: list.currentIndex = 0
                        onAccepted: service.launch(window.results[list.currentIndex])
                        Keys.onEscapePressed: service.active = false
                        Keys.onUpPressed: list.decrementCurrentIndex()
                        Keys.onDownPressed: list.incrementCurrentIndex()
                    }

                    ListView {
                        id: list
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 2
                        model: window.results
                        currentIndex: 0
                        highlightMoveDuration: 0
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            width: ListView.view.width
                            height: 44
                            radius: Style.radius
                            color: ListView.isCurrentItem ? Style.card : "transparent"
                            IconImage {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                implicitSize: 26
                                source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                            }
                            Text {
                                x: 48
                                width: parent.width - 58
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.name
                                elide: Text.ElideRight
                                color: row.ListView.isCurrentItem ? Style.accent : Style.text
                                font.pixelSize: 15
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onPositionChanged: list.currentIndex = row.index
                                onClicked: service.launch(row.modelData)
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Style.line }

                    RowLayout {
                        spacing: 4
                        ArButton {
                            text: "Настройки"
                            onClicked: {
                                Quickshell.execDetached(["quickshell", "-p", service.shell.root + "/settings-ui"])
                                service.active = false
                            }
                        }
                        ArButton {
                            text: "Скриншот"
                            onClicked: { service.active = false; service.screenshot() }
                        }
                        Item { Layout.fillWidth: true }
                        Repeater {
                            model: window.powerOpen ? [
                                { text: "Выйти", command: ["pkill", "-x", "wayfire"] },
                                { text: "Перезагрузить", command: ["systemctl", "reboot"] },
                                { text: "Выключить", command: ["systemctl", "poweroff"] }
                            ] : []
                            ArButton {
                                required property var modelData
                                text: modelData.text
                                onClicked: Quickshell.execDetached(modelData.command)
                            }
                        }
                        ArButton {
                            text: window.powerOpen ? "×" : "Питание"
                            onClicked: window.powerOpen = !window.powerOpen
                        }
                    }
                }
            }
        }
    }
}
