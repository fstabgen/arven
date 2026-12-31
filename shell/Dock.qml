import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "ui"
import "js/Dock.js" as Dock

// Док (panel.mode = "dock"). Виден, пока окна его не задевают; если окно заезжает на его место,
// прячется и выезжает поверх, когда курсор подводят к нижнему краю.
// Место на экране он не занимает.
PanelWindow {
    id: dock
    property var shell
    readonly property var space: shell.workspaces[screen.name]
    // какое-то окно этого стола заезжает на место дока
    readonly property bool covered: {
        if (space === undefined) return false
        const left = (screen.width - box.width) / 2 / screen.width
        return Dock.covered(space.windows, space.current,
                            { left: left, right: 1 - left, top: 1 - (size + 6) / screen.height })
    }
    readonly property bool shown: !covered || shell.launcherOpen || hover.hovered || linger.running
    readonly property int size: shell.dockHeight
    readonly property var items: Dock.items(shell.settings.panel.pinned, Array.from(ToplevelManager.toplevels.values),
                                            name => DesktopEntries.heuristicLookup(name))

    anchors { left: true; right: true; bottom: true }
    implicitHeight: size + 8
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    // мышь ловится только под самим доком; у спрятанного — тонкой полоской у края
    mask: Region { item: zone }

    function show(window) {
        window.minimized = false
        window.activate()
    }

    // щелчок: запустить, показать, свернуть или перейти к следующему окну программы
    function press(item) {
        const list = item.windows
        if (!list.length) return item.entry.execute()
        const at = list.findIndex(window => window.activated)
        if (at < 0) show(list[0])
        else if (list.length > 1) show(list[(at + 1) % list.length])
        else list[0].minimized = true
    }

    Item {
        anchors.fill: parent
        HoverHandler {
            id: hover
            onHoveredChanged: if (!hovered) linger.restart()
        }
    }
    Timer { id: linger; interval: 350 }

    Item {
        id: zone
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: box.width
        height: dock.shown ? parent.height : 2
    }

    Rectangle {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        width: row.implicitWidth + 16
        height: dock.size
        y: dock.shown ? dock.height - height - 6 : dock.height
        visible: y < dock.height
        radius: 18
        color: Qt.alpha(Style.bg, (dock.shell.settings.panel.opacity ?? 100) / 100)
        border.width: 1
        border.color: Style.line
        Behavior on y { NumberAnimation { duration: dock.shell.settings.animations.enabled ? 180 : 0; easing.type: Easing.OutCubic } }

        Garland {
            z: 1
            x: 12
            width: parent.width - 24
            visible: Season.garland
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: dock.items
                Rectangle {
                    id: app
                    required property var modelData
                    readonly property bool active: modelData.windows.some(window => window.activated)
                    width: dock.size - 12
                    height: width
                    radius: 12
                    color: area.containsMouse ? Style.hover : active ? Style.card : "transparent"
                    IconImage {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -2
                        implicitSize: parent.width - 14
                        source: Quickshell.iconPath(app.modelData.icon, "application-x-executable")
                    }
                    // точка под запущенной программой
                    Rectangle {
                        visible: app.modelData.windows.length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: app.active ? 14 : 4
                        height: 4
                        radius: 2
                        color: app.active ? Style.accent : Style.muted
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => {
                            // средней кнопкой — ещё одно окно
                            if (mouse.button === Qt.MiddleButton) { if (app.modelData.entry) app.modelData.entry.execute() }
                            else dock.press(app.modelData)
                        }
                    }
                }
            }

            Rectangle {
                visible: dock.items.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: dock.size - 24
                color: Style.line
            }

            Rectangle {
                width: dock.size - 12
                height: width
                radius: 12
                color: start.containsMouse ? Style.hover : "transparent"
                Image {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    height: width
                    source: "file://" + dock.shell.root + "/assets/mark.svg"
                    sourceSize: Qt.size(64, 64)
                    fillMode: Image.PreserveAspectFit
                }
                MouseArea {
                    id: start
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: dock.shell.openLauncher()
                }
            }
        }
    }
}
