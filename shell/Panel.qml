import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import "ui"
import "ui/Style.js" as Style

PanelWindow {
    id: panel
    property var shell
    readonly property var options: shell.settings.panel
    readonly property bool top: options.position === "top"
    readonly property var space: shell.workspaces[screen.name]

    anchors { left: true; right: true; top: panel.top; bottom: !panel.top }
    margins { left: 8; right: 8; top: panel.top ? 6 : 0; bottom: panel.top ? 0 : 6 }
    implicitHeight: options.height
    color: "transparent"

    // Виджеты в настройках перечислены через пробел: так задаются состав и порядок.
    function widgets(text) {
        const known = { launcher: launcher, workspaces: spaces, windows: windows, clock: clock,
                        tray: tray, volume: volume, battery: battery, settings: settingsButton, power: power }
        return text.split(" ").filter(name => known[name]).map(name => known[name])
    }

    component Section: RowLayout {
        id: section
        property var items
        spacing: 8
        Repeater {
            model: section.items
            Loader {
                required property var modelData
                sourceComponent: modelData
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Style.radius
        color: Style.bg
        border.width: 1
        border.color: Style.line

        Section {
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            items: panel.widgets(panel.options.left)
        }
        Section {
            anchors.centerIn: parent
            items: panel.widgets(panel.options.center)
        }
        Section {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            items: panel.widgets(panel.options.right)
        }
    }

    Component {
        id: launcher
        Rectangle {
            implicitWidth: 34
            implicitHeight: 30
            radius: 10
            color: launcherArea.containsMouse ? Style.hover : "transparent"
            Image {
                anchors.centerIn: parent
                width: 22
                height: 22
                source: "file://" + panel.shell.root + "/assets/mark.svg"
                sourceSize: Qt.size(44, 44)
                fillMode: Image.PreserveAspectFit
            }
            MouseArea {
                id: launcherArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: Quickshell.execDetached(["sh", "-c", panel.shell.settings.apps.launcher])
            }
        }
    }

    Component {
        id: spaces
        Row {
            spacing: 5
            Repeater {
                model: panel.space ? panel.space.count : 0
                Rectangle {
                    id: dot
                    required property int index
                    readonly property bool current: panel.space !== undefined && panel.space.current === index
                    width: current ? 34 : 24
                    height: 24
                    radius: 12
                    color: current ? Style.accent : spaceArea.containsMouse ? Style.hover : Style.card
                    Behavior on width { NumberAnimation { duration: 140 } }
                    Text {
                        anchors.centerIn: parent
                        text: dot.index + 1
                        color: dot.current ? Style.onAccent : Style.muted
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: spaceArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: Quickshell.execDetached([panel.shell.root + "/bin/arven-workspaces", "go",
                                                            String(panel.space.id), String(dot.index)])
                    }
                }
            }
        }
    }

    Component {
        id: windows
        Row {
            spacing: 4
            Repeater {
                model: ToplevelManager.toplevels
                Rectangle {
                    id: task
                    required property var modelData
                    readonly property var entry: DesktopEntries.heuristicLookup(modelData.appId)
                    width: 34
                    height: 30
                    radius: 10
                    color: modelData.activated ? Style.card : taskArea.containsMouse ? Style.hover : "transparent"
                    opacity: modelData.minimized ? 0.5 : 1
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 20
                        source: Quickshell.iconPath(task.entry ? task.entry.icon : task.modelData.appId, "application-x-executable")
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: task.modelData.activated ? 14 : 4
                        height: 3
                        radius: 2
                        color: task.modelData.activated ? Style.accent : Style.muted
                    }
                    MouseArea {
                        id: taskArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => {
                            const window = task.modelData
                            if (mouse.button === Qt.MiddleButton) window.close()
                            else if (window.activated) window.minimized = true
                            else { window.minimized = false; window.activate() }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: clock
        Text {
            text: Qt.formatDateTime(time.date, "HH:mm  •  d MMM")
            color: Style.text
            font.pixelSize: 14
            font.weight: Font.DemiBold
            SystemClock { id: time; precision: SystemClock.Minutes }
        }
    }

    Component {
        id: tray
        Row {
            spacing: 6
            Repeater {
                model: SystemTray.items
                MouseArea {
                    id: item
                    required property var modelData
                    width: 22
                    height: 22
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton || modelData.onlyMenu) {
                            const point = item.mapToItem(null, 0, 0)
                            modelData.display(panel, point.x, point.y)
                        } else modelData.activate()
                    }
                    IconImage { anchors.centerIn: parent; implicitSize: 18; source: item.modelData.icon }
                }
            }
        }
    }

    Component {
        id: volume
        // щелчок: выключить звук, колесо: громкость
        Text {
            id: label
            readonly property var sink: Pipewire.defaultAudioSink
            text: !sink || !sink.audio ? "Звук —" : sink.audio.muted ? "Без звука" : "Звук " + Math.round(sink.audio.volume * 100) + "%"
            color: Style.text
            font.pixelSize: 13
            PwObjectTracker { objects: [label.sink] }
            MouseArea {
                anchors.fill: parent
                onClicked: if (label.sink && label.sink.audio) label.sink.audio.muted = !label.sink.audio.muted
                onWheel: wheel => {
                    if (!label.sink || !label.sink.audio) return
                    const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                    label.sink.audio.volume = Math.max(0, Math.min(1, label.sink.audio.volume + step))
                }
            }
        }
    }

    Component {
        id: battery
        Text {
            readonly property var device: UPower.displayDevice
            readonly property bool present: device !== null && device.isLaptopBattery
            visible: present
            text: present ? "Заряд " + Math.round(device.percentage * 100) + "%" : ""
            color: present && device.percentage < 0.15 ? "#BF616A" : Style.text
            font.pixelSize: 13
        }
    }

    Component {
        id: settingsButton
        ArButton {
            text: "⚙"
            implicitWidth: 34
            implicitHeight: 30
            leftPadding: 0
            rightPadding: 0
            onClicked: Quickshell.execDetached(["quickshell", "-p", panel.shell.root + "/settings-ui"])
        }
    }

    Component {
        id: power
        // первый щелчок раскрывает действия
        Row {
            id: menu
            property bool open: false
            spacing: 2
            Repeater {
                model: menu.open ? [
                    { text: "Выйти", command: ["pkill", "-x", "wayfire"] },
                    { text: "Перезагрузить", command: ["systemctl", "reboot"] },
                    { text: "Выключить", command: ["systemctl", "poweroff"] }
                ] : []
                ArButton {
                    required property var modelData
                    text: modelData.text
                    implicitHeight: 30
                    onClicked: Quickshell.execDetached(modelData.command)
                }
            }
            ArButton {
                text: menu.open ? "×" : "Питание"
                implicitHeight: 30
                onClicked: menu.open = !menu.open
            }
        }
    }
}
